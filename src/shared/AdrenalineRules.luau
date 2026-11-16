--!strict
local Config = require(script.Parent.Config).Adrenaline
local Rules = {}

function Rules.Timing(level: number): (number, number)
	local index = math.clamp(math.floor(level), 1, #Config.Durations)
	return Config.Durations[index], Config.Cooldowns[index]
end

return Rules
