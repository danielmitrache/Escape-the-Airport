--!strict
-- Sitting down: Q (or a button on touch screens) asks the server for the nearest free seat.
-- When a seat is in reach a small hint shows on a computer, and the touch button lights up on a
-- phone. Standing up is the usual jump.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TouchButtons = require(script.Parent:WaitForChild("TouchButtons") :: ModuleScript) :: any
local Windows = require(script.Parent:WaitForChild("WindowUtil") :: ModuleScript) :: any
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

	-- The controller's D-pad down (GamepadController).
	SeatController.Sit = function() remote:FireServer() end
	hint.Text = "[Q] SIT"
	hint.TextSize = 20

	overlapParams = OverlapParams.new()
	overlapParams.FilterType = Enum.RaycastFilterType.Include
	overlapParams.FilterDescendantsInstances = { workspace:WaitForChild("Runs") }

	ContextActionService:BindAction(ACTION, function(_, state: Enum.UserInputState)
		if state == Enum.UserInputState.Begin then
			remote:FireServer()
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.KeyCode.Q)
	local sitButton = TouchButtons.Add("Sit", 3, function()
		remote:FireServer()
	end)

	task.spawn(function()
		while true do
			task.wait(HINT_INTERVAL)
			local humanoid, root = getHumanoidAndRoot()
			local canSit = humanoid ~= nil
				and root ~= nil
				and humanoid.Health > 0
				and humanoid.SeatPart == nil
				and player:GetAttribute("Hidden") ~= true
				and isSeatNear(root)
			hint.Visible = canSit and not Windows.IsMobile()
			TouchButtons.SetEnabled(sitButton, canSit)
		end
	end)
end

return SeatController
