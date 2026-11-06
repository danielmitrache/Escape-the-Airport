--!strict
-- A player's walk speed has more than one source: the base speed, what they carry (suitcases) and,
-- later, shop upgrades. They all set attributes on the Player; this turns them into WalkSpeed.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config") :: ModuleScript) :: any

local Movement = {}

function Movement.Refresh(player: Player)
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return
	end
	local bonus = (player:GetAttribute("SpeedBonus") :: number?) or 0
	local carried = (player:GetAttribute("SuitcaseCount") :: number?) or 0
	humanoid.WalkSpeed = Config.Movement.WalkSpeed + bonus - carried * Config.Suitcases.SlowPerSuitcase
end

return Movement
