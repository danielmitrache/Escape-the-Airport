--!strict
local RunService = game:GetService("RunService")
local GodMode = {}

function GodMode.CanUse(player: Player): boolean
	return RunService:IsStudio() or (game.CreatorType == Enum.CreatorType.User and player.UserId == game.CreatorId)
end

function GodMode.IsActive(player: Player): boolean
	return player:GetAttribute("DebugGodMode") == true and GodMode.CanUse(player)
end

return GodMode
