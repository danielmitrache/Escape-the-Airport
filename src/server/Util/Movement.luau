--!strict
-- A player's walk speed has more than one source: the base speed, what they carry (suitcases) and,
-- later, shop upgrades. They all set attributes on the Player; this turns them into WalkSpeed.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config") :: ModuleScript) :: any
local Perks = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Perks") :: ModuleScript) :: any
local GodMode = require(ReplicatedStorage.Shared.GodMode)

local Movement = {}

function Movement.Refresh(player: Player)
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return
	end
	local bonus = (player:GetAttribute("SpeedBonus") :: number?) or 0
	local carried = (player:GetAttribute("SuitcaseCount") :: number?) or 0
	-- Perks (Robux and locker gear): a speed multiplier, and suitcases weighing less.
	local slow = carried * Config.Suitcases.SlowPerSuitcase * Perks.Get(player, "SlowMult")
	local speed = math.max(4, (Config.Movement.WalkSpeed + bonus) * Perks.Get(player, "SpeedMult") - slow)
	-- The ward's purge gas (PurgeService).
	speed *= (player:GetAttribute("GasSlow") :: number?) or 1
	humanoid.WalkSpeed = speed * (if GodMode.IsActive(player) then 2 else 1)
end

return Movement
