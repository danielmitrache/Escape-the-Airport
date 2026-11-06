--!strict
-- The hatching machines and ghosts as this client sees them: each machine's display counts down
-- from the server's ReadyAt (server time), only the cell's owner sees the Hatch and Release prompts,
-- and ghosts float gently (a Cancelled one flickers). The server owns every state and checks every
-- prompt.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local GHOST_TAG = "Ghost"
local OWN_PROMPTS = { HatchPrompt = true, ReleasePrompt = true }
local FLOAT_HEIGHT = 0.35
local FLOAT_SPEED = 1.4
local DISPLAY_INTERVAL = 0.25

local HatchController = {}

-- Each joint (its rest C0 kept for reference); poses go on Transform, locally.
type Motors = { [string]: { motor: Motor6D, rest: CFrame } }

local function angles(x: number, y: number, z: number): CFrame
	return CFrame.Angles(x, y, z)
end

local function set(motors: Motors, name: string, cframe: CFrame)
	local motor = motors[name]
	if motor then
		motor.motor.Transform = cframe
	end
end

-- A small idle per ghost type, posed through the rig's joints. t is seconds, with each ghost's own phase.
local IDLES: { [string]: (t: number, motors: Motors) -> () } = {
	["The Napper"] = function(t, m)
		set(m, "Neck", angles(-0.45 + math.sin(t * 0.8) * 0.06, 0, 0.2))
		set(m, "Waist", angles(-0.12, 0, 0))
	end,
	["Backpacker"] = function(t, m)
		set(m, "Neck", angles(0, math.sin(t * 0.6) * 0.7, 0))
	end,
	["Lost Kid"] = function(t, m)
		set(m, "RightShoulder", angles(2.7, 0, 0.15 + math.sin(t * 1.5) * 0.1))
		set(m, "LeftShoulder", angles(math.sin(t * 2) * 0.4, 0, 0))
		set(m, "Neck", angles(0.25, math.sin(t) * 0.3, 0))
	end,
	["Businessman"] = function(t, m)
		local checking = math.sin(t * 0.5) > 0.5
		set(m, "LeftShoulder", if checking then angles(1.3, 0, 0.7) else CFrame.identity)
		set(m, "LeftElbow", if checking then angles(1.2, 0, 0) else CFrame.identity)
		set(m, "Neck", if checking then angles(-0.4, 0.3, 0) else CFrame.identity)
	end,
	["The Surfer"] = function(t, m)
		-- Riding a wave that is not there: arms out, knees bent, swaying to keep balance.
		local sway = math.sin(t * 1.1)
		set(m, "LeftShoulder", angles(0, 0, -1.3 + sway * 0.25))
		set(m, "RightShoulder", angles(0, 0, 1.3 + sway * 0.25))
		set(m, "Waist", angles(0.15, 0.5, sway * 0.12))
		set(m, "LeftHip", angles(0.35, 0, 0))
		set(m, "RightHip", angles(0.35, 0, 0))
		set(m, "LeftKnee", angles(-0.6, 0, 0))
		set(m, "RightKnee", angles(-0.6, 0, 0))
		set(m, "Neck", angles(0, -0.4, 0))
	end,
	["Influencer"] = function(t, m)
		set(m, "RightShoulder", angles(2.3, 0, -0.3))
		set(m, "RightElbow", angles(0.7, 0, 0))
		set(m, "Waist", angles(0, math.sin(t * 1.4) * 0.2, 0))
		set(m, "Neck", angles(0.15, -0.3, math.sin(t * 1.4) * 0.1))
	end,
	["Flight Attendant"] = function(t, m)
		set(m, "RightShoulder", angles(math.max(0, math.sin(t * 1.2)) * 1.6, 0, 0))
		set(m, "LeftShoulder", angles(math.max(0, -math.sin(t * 1.2)) * 1.6, 0, 0))
	end,
	["Pilot"] = function(t, m)
		local saluting = math.cos(t * 0.4) > 0.7
		set(m, "RightShoulder", if saluting then angles(2.2, 0, 0.7) else CFrame.identity)
		set(m, "RightElbow", if saluting then angles(2, 0, 0) else CFrame.identity)
	end,
	["The DJ"] = function(t, m)
		set(m, "Neck", angles(math.abs(math.sin(t * 4)) * 0.3, 0, 0))
		set(m, "RightShoulder", angles(2.4, 0, 0.4))
		set(m, "RightElbow", angles(2.1, 0, 0))
	end,
	["The Cleaner"] = function(t, m)
		local sweep = math.sin(t * 2)
		set(m, "RightShoulder", angles(0.8 + sweep * 0.35, 0, 0))
		set(m, "LeftShoulder", angles(0.8 + sweep * 0.35, 0, 0))
		set(m, "Waist", angles(0, sweep * 0.35, 0))
	end,
	["Final Call"] = function(t, m)
		set(m, "RightShoulder", angles(2.8, 0, 0.25))
		set(m, "RightElbow", angles(0.45 + math.sin(t * 4) * 0.45, 0, 0))
	end,
	["Still Waiting"] = function(t, m)
		set(m, "LeftHip", angles(1.57, 0, 0))
		set(m, "RightHip", angles(1.57, 0, 0))
		set(m, "LeftKnee", angles(-1.57, 0, 0))
		set(m, "RightKnee", angles(-1.57, 0, 0))
		set(m, "LeftShoulder", angles(0.7, 0, 0))
		set(m, "RightShoulder", angles(0.7, 0, 0))
		set(m, "Neck", angles(-0.2 + math.sin(t * 0.5) * 0.05, 0, 0))
	end,
}
-- Seated types sink onto their pads instead of floating.
local SEATED = { ["Still Waiting"] = 1.4 }

local player: Player
local ghosts: { [Model]: { base: CFrame, phase: number, motors: Motors, idle: ((number, Motors) -> ())?, drop: number, lastLift: number? } } = {}

local function formatTime(seconds: number): string
	seconds = math.max(0, math.ceil(seconds))
	local hours = seconds // 3600
	local minutes = (seconds % 3600) // 60
	local rest = seconds % 60
	if hours > 0 then
		return string.format("%d:%02d:%02d", hours, minutes, rest)
	end
	return string.format("%02d:%02d", minutes, rest)
end

local function getCellOf(instance: Instance): Model?
	local current: Instance? = instance
	while current and not (current:IsA("Model") and string.match(current.Name, "^Cell_%d+$")) do
		current = current.Parent
	end
	return current :: Model?
end

local function isMine(instance: Instance): boolean
	local cell = getCellOf(instance)
	return cell ~= nil and cell:GetAttribute("OwnerUserId") == player.UserId
end

-- Hatch/Release prompts only for the cell's owner; the server's state decides Release on top.
local function watchPrompt(prompt: Instance)
	if not prompt:IsA("ProximityPrompt") or not OWN_PROMPTS[prompt.Name] then
		return
	end
	local function apply()
		local cell = getCellOf(prompt)
		local owned = cell ~= nil and cell:GetAttribute("OwnerUserId") == player.UserId
		if prompt.Name == "ReleasePrompt" then
			local machine = prompt.Parent :: Instance
			prompt.Enabled = owned and machine:GetAttribute("State") == "Ready"
		else
			prompt.Enabled = owned
		end
	end
	local cell = getCellOf(prompt)
	if cell then
		cell:GetAttributeChangedSignal("OwnerUserId"):Connect(apply)
	end
	if prompt.Name == "ReleasePrompt" and prompt.Parent then
		prompt.Parent:GetAttributeChangedSignal("State"):Connect(apply)
		prompt:GetPropertyChangedSignal("Enabled"):Connect(function()
			-- The server turns it on for everyone; keep it to the owner.
			if prompt.Enabled and not isMine(prompt) then
				prompt.Enabled = false
			end
		end)
	end
	apply()
end

-- The collector shows what piled up and how fast it grows.
local function refreshCollectors(hangar: Instance)
	local cells = hangar:FindFirstChild("Cells")
	if not cells then
		return
	end
	for _, cell in cells:GetChildren() do
		local collector = cell:FindFirstChild("Collector")
		local label = collector and collector:FindFirstChildWhichIsA("TextLabel", true)
		if label then
			local unclaimed = math.floor((cell:GetAttribute("Unclaimed") :: number?) or 0)
			local rate = (cell:GetAttribute("MilesRate") :: number?) or 0
			label.Text = if rate > 0 then `{unclaimed}\n+{rate}/s` else "MILES"
		end
	end
end

local function refreshDisplays(hangar: Instance)
	refreshCollectors(hangar)
	local time = workspace:GetServerTimeNow()
	for _, machine in hangar:GetDescendants() do
		if machine:IsA("BasePart") and machine.Parent and machine.Parent.Name == "HatchSlots" then
			local display = machine:FindFirstChild("Display")
			local gui = display and display:FindFirstChild("TimerGui")
			local label = gui and gui:FindFirstChild("Text") :: TextLabel?
			if label then
				local state = machine:GetAttribute("State")
				if state == "Running" then
					label.Text = formatTime(((machine:GetAttribute("ReadyAt") :: number?) or time) - time)
					label.TextColor3 = Color3.fromRGB(140, 190, 255)
				elseif state == "Ready" then
					label.Text = "READY"
					label.TextColor3 = Color3.fromRGB(120, 235, 130)
				else
					label.Text = "EMPTY"
					label.TextColor3 = Color3.fromRGB(160, 160, 150)
				end
			end
		end
	end
end

-- The rig's joints. A ghost's tag can arrive before its parts, so this is retried until they are in.
local function scanMotors(model: Model): Motors
	local motors: Motors = {}
	for _, motor in model:GetDescendants() do
		if motor:IsA("Motor6D") then
			motors[motor.Name] = { motor = motor, rest = motor.C0 }
		end
	end
	return motors
end

local function addGhost(instance: Instance)
	if not instance:IsA("Model") then
		return
	end
	local ghostType = instance:GetAttribute("type") :: string?
	ghosts[instance] = {
		base = instance:GetPivot(),
		phase = math.random() * math.pi * 2,
		motors = scanMotors(instance),
		idle = ghostType and IDLES[ghostType],
		drop = ghostType and SEATED[ghostType] or 0,
	}
end

function HatchController.Start()
	player = Players.LocalPlayer
	local hangar = workspace:WaitForChild("Hangar")
	hangar.DescendantAdded:Connect(watchPrompt)
	for _, descendant in hangar:GetDescendants() do
		watchPrompt(descendant)
	end

	task.spawn(function()
		while true do
			refreshDisplays(hangar)
			task.wait(DISPLAY_INTERVAL)
		end
	end)

	CollectionService:GetInstanceAddedSignal(GHOST_TAG):Connect(addGhost)
	CollectionService:GetInstanceRemovedSignal(GHOST_TAG):Connect(function(instance: Instance)
		ghosts[instance :: Model] = nil
	end)
	for _, ghost in CollectionService:GetTagged(GHOST_TAG) do
		addGhost(ghost)
	end
	RunService.RenderStepped:Connect(function()
		local t = os.clock()
		for ghost, state in ghosts do
			if ghost.Parent then
				local lift = if state.drop > 0
					then -state.drop
					else math.sin(t * FLOAT_SPEED + state.phase) * FLOAT_HEIGHT + FLOAT_HEIGHT
				if state.idle and not state.motors.RightShoulder then
					state.motors = scanMotors(ghost)
					-- The pivot may have been read before the root arrived.
					state.base = ghost:GetPivot() * CFrame.new(0, -(state.lastLift or 0), 0)
				end
				state.lastLift = lift
				ghost:PivotTo(state.base * CFrame.new(0, lift, 0))
				if ghost:GetAttribute("mutation") == "Cancelled" and math.random() < 0.04 then
					local hidden = math.random() < 0.5
					for _, part in ghost:GetDescendants() do
						if part:IsA("BasePart") and part.Name ~= "HumanoidRootPart" then
							part.LocalTransparencyModifier = if hidden then 0.8 else 0
						end
					end
				end
			end
		end
	end)
	-- Poses go on after the engine's own animation step, which would otherwise put the joints back.
	RunService.PreSimulation:Connect(function()
		local t = os.clock()
		for ghost, state in ghosts do
			if ghost.Parent and state.idle and state.motors.RightShoulder then
				state.idle(t + state.phase, state.motors)
			end
		end
	end)
end

return HatchController
