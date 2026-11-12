--!strict
-- Clearance mechanisms on the authored ward models: two or three controls in different parts of the
-- room release the gate. No order, no timer, no reset: they ask the player to explore the room, not
-- to solve an escape room. Kinds (EscapeGimmick): Dual (circuits), Pressure (relief valves), Triple
-- (archive terminals), Contacts (capacitor contacts), Shutters (each control raises a shutter).
-- RoomService spaces these rooms out (Config.Ward). All decisions stay on the server.
local RS = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Config = (require(RS.Shared.Config) :: any).Ward
local Rooms = require(script.Parent.RoomService)
local Runs = require(script.Parent.RunService)
local Feedback = require(script.Parent.Parent.Util.Feedback)
local WardService = {}
local handlers: { [BasePart]: (Player) -> boolean } = {}
local GREEN = Color3.fromRGB(121, 244, 179)
local AMBER = Color3.fromRGB(241, 188, 90)
local LABELS = {
	Pressure = { "RELIEF VALVE", "Close valve" },
	Triple = { "TERMINAL", "Authorize" },
	Contacts = { "CONTACT", "Close contact" },
	Shutters = { "SHUTTER RELEASE", "Raise shutter" },
	Dual = { "CIRCUIT", "Restore" },
}

local function setup(room: Model, index: number, run: any)
	local kind = room:GetAttribute("EscapeGimmick") :: string
	local model = room:FindFirstChild("Gimmick") :: Folder
	local COUNT = 0
	while model:FindFirstChild(`Button{COUNT + 1}`) do
		COUNT += 1
	end
	local label = LABELS[kind] or LABELS.Dual
	local active: { [number]: boolean } = {}
	local bases: { BasePart } = {}
	local progress = 0
	local statuses: { TextLabel } = {}
	local doorPrompt = (room.Door.PrimaryPart :: BasePart):FindFirstChildOfClass("ProximityPrompt") :: ProximityPrompt
	room:SetAttribute("GimmickCleared", false)
	room:SetAttribute("GimmickProgress", 0)
	doorPrompt.ActionText = "Restore clearance first"
	for _, part in room:GetDescendants() do
		if part:IsA("BasePart") and part.Name == "PuzzleStatus" then
			local label = part:FindFirstChildWhichIsA("TextLabel", true)
			if label then table.insert(statuses, label) end
		end
	end
	local function text(value: string, color: Color3)
		for _, label in statuses do label.Text, label.TextColor3 = value, color end
	end
	text(`CLEARANCE {progress}/{COUNT}`, AMBER)
	for i = 1, COUNT do
		local base = assert(model:FindFirstChild(`Button{i}`)) :: BasePart
		bases[i] = base
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "WardMechanism"
		prompt.ObjectText = `{label[1]} {string.char(64 + i)}`
		prompt.ActionText = label[2]
		prompt.HoldDuration, prompt.MaxActivationDistance = Config.ButtonHold, 9
		prompt.RequiresLineOfSight = false
		prompt.Exclusivity = Enum.ProximityPromptExclusivity.OnePerButton
		prompt.Parent = base
		local function activate(player: Player): boolean
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			if run.ended or not room.Parent or Runs.GetRun(player) ~= run or Runs.IsInTransition(player)
				or Rooms.GetCurrentDoor(run) ~= index or player:GetAttribute("InWing") ~= nil
				or player:GetAttribute("Downed") == true or not root or not root:IsA("BasePart")
				or not humanoid or humanoid.Health <= 0 or humanoid.SeatPart ~= nil
				or (root.Position - base.Position).Magnitude > Config.MaxDistance
				or Rooms.GetRoomAt(run, root.Position) ~= room
				or room:GetAttribute("GimmickCleared") == true or active[i] then return false end
			active[i], progress = true, progress + 1
			prompt.Enabled = false
			(model:FindFirstChild(`Lamp{i}`) :: BasePart).Color = GREEN
			room:SetAttribute("GimmickProgress", progress)
			Feedback.Send(player, "WardMechanism", { action = "Switch", part = base })
			local shutter = if kind == "Shutters" then model:FindFirstChild(`Shutter{i}`) else nil
			if shutter and shutter:IsA("BasePart") then
				-- Up into its housing; never closes again, so it cannot trap anyone.
				shutter.CanCollide = false
				TweenService:Create(shutter, TweenInfo.new(1), { CFrame = shutter.CFrame + Vector3.new(0, 12.5, 0) }):Play()
				Feedback.Send(player, "WardMechanism", { action = "Gate", part = shutter })
			end
			if progress == COUNT then
				room:SetAttribute("GimmickCleared", true)
				doorPrompt.ActionText, doorPrompt.ObjectText = "Open", "Clearance restored"
				text("CLEARANCE RESTORED / GATE RELEASED", GREEN)
				Feedback.Send(player, "WardMechanism", { action = "Gate", part = room.Door.PrimaryPart })
				if kind == "Pressure" then
					local water = room:FindFirstChild("SumpWater", true)
					if water and water:IsA("BasePart") then TweenService:Create(water, TweenInfo.new(2), { Transparency = 0.9 }):Play() end
				end
			else
				text(`CLEARANCE {progress}/{COUNT}`, AMBER)
			end
			return true
		end
		handlers[base] = activate
		prompt.Triggered:Connect(activate)
	end
	room.Destroying:Connect(function()
		for _, base in bases do handlers[base] = nil end
	end)
end

function WardService.Init()
	Rooms.OnRoomGenerated(function(room: Model, index: number, run: any)
		if room:GetAttribute("EscapeGimmick") then setup(room, index, run) end
	end)
end

function WardService.DebugActivate(player: Player, room: Model, control: number): boolean
	assert(game:GetService("RunService"):IsStudio(), "Studio only")
	local folder = room:FindFirstChild("Gimmick")
	local part = folder and folder:FindFirstChild(`Button{control}`)
	local fn = part and handlers[part :: BasePart]
	return if fn then fn(player) else false
end

function WardService.Start() end
return WardService
