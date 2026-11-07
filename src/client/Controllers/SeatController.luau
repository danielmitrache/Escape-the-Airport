--!strict
-- Sitting down: Q (or a button on touch screens) asks the server for the nearest free seat.
-- A small hint shows when a seat is in reach. Standing up is the usual jump.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TouchButtons = require(script.Parent:WaitForChild("TouchButtons") :: ModuleScript) :: any
local Config = (require(Shared:WaitForChild("Config") :: ModuleScript) :: any).Seat

local ACTION = "Sit"
local HINT_INTERVAL = 0.15

local SeatController = {}

local player: Player
local overlapParams: OverlapParams

local function getHumanoidAndRoot(): (Humanoid?, BasePart?)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	return humanoid, root
end

-- Occupant does not replicate, so the hint only says a seat is near; the server picks a free one.
local function isSeatNear(root: BasePart): boolean
	for _, part in workspace:GetPartBoundsInRadius(root.Position, Config.MaxDistance, overlapParams) do
		if part:IsA("Seat") and not part.Disabled then
			return true
		end
	end
	return false
end

function SeatController.Start()
	player = Players.LocalPlayer
	local remote = (ReplicatedStorage:WaitForChild("Remotes") :: Folder):WaitForChild("RequestSit") :: RemoteEvent
	local hint = (player:WaitForChild("PlayerGui") :: PlayerGui):WaitForChild("SeatHUD"):WaitForChild("Label") :: TextLabel

	overlapParams = OverlapParams.new()
	overlapParams.FilterType = Enum.RaycastFilterType.Include
	overlapParams.FilterDescendantsInstances = { workspace:WaitForChild("Runs") }

	ContextActionService:BindAction(ACTION, function(_, state: Enum.UserInputState)
		if state == Enum.UserInputState.Begin then
			remote:FireServer()
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.KeyCode.Q)
	TouchButtons.Add("Sit", 3, function()
		remote:FireServer()
	end)

	task.spawn(function()
		while true do
			task.wait(HINT_INTERVAL)
			local humanoid, root = getHumanoidAndRoot()
			hint.Visible = humanoid ~= nil
				and root ~= nil
				and humanoid.Health > 0
				and humanoid.SeatPart == nil
				and player:GetAttribute("Hidden") ~= true
				and isSeatNear(root)
		end
	end)
end

return SeatController
