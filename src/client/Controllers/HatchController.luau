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

local player: Player
local ghosts: { [Model]: { base: CFrame, phase: number } } = {}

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

local function refreshDisplays(hangar: Instance)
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

local function addGhost(instance: Instance)
	if instance:IsA("Model") then
		ghosts[instance] = { base = instance:GetPivot(), phase = math.random() * math.pi * 2 }
	end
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
				local lift = math.sin(t * FLOAT_SPEED + state.phase) * FLOAT_HEIGHT + FLOAT_HEIGHT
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
end

return HatchController
