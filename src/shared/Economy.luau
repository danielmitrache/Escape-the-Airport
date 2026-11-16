--!strict
-- The numbers of the economy, the same on server and client: what a ghost makes, what things
-- sell for, and how they are written. The server pays from these; clients only display them.

local Config = require(script.Parent:WaitForChild("Config") :: ModuleScript) :: any

local Economy = {}

-- A ghost type's entry in Config.Ghosts.Types, or nil.
function Economy.FindType(rarity: string, name: string?): any?
	for _, entry in Config.Ghosts.Types[rarity] or {} do
		if entry.Name == name then return entry end
	end
	return nil
end

-- Miles a second of a type, before mutation and destination.
function Economy.TypeRate(rarity: string, name: string?): number
	local entry = Economy.FindType(rarity, name)
	return if entry then entry.Rate or 0 else 0
end

-- Miles a second of a ghost: its type's rate, times its mutation's bonus, times the rare
-- destination's. data needs type, rarity, mutation and destination.
function Economy.GhostRate(data: any): number
	local ghosts = Config.Ghosts
	local rate = Economy.TypeRate(data.rarity, data.type)
	rate *= ghosts.MutationMultiplier[data.mutation] or 1
	if table.find(ghosts.RareDestinations, data.destination) then
		rate *= ghosts.RareDestinationMultiplier
	end
	return rate
end

-- What a suitcase of this rarity makes on average: its types' rates by their weights.
function Economy.AverageRate(rarity: string): number
	local total, weights = 0, 0
	for _, entry in Config.Ghosts.Types[rarity] or {} do
		local weight = entry.Weight or 1
		total += (entry.Rate or 0) * weight
		weights += weight
	end
	return if weights > 0 then total / weights else 0
end

function Economy.GhostPrice(data: any): number
	return math.floor(Economy.GhostRate(data) * Config.Sell.GhostSecondsOfProduction)
end

function Economy.SuitcasePrice(rarity: string): number
	local rate = Economy.AverageRate(rarity)
	if rate <= 0 then rate = Economy.AverageRate("Common") end
	return math.floor(rate * Config.Sell.SuitcaseSecondsOfProduction)
end

-- Compact display only. Balances and purchase prices retain their exact values.
function Economy.FormatNumber(value: number): string
	local sign = if value < 0 then "-" else ""
	local amount = math.abs(value)
	if amount < 999.5 then return sign .. tostring(math.floor(amount + 0.5)) end
	local suffixes = { "K", "M", "B", "T", "Qa", "Qi" }
	local index = 1
	amount /= 1000
	while amount >= 1000 and index < #suffixes do amount /= 1000 index += 1 end
	local digits = if amount < 10 then 2 else 1
	local precision = 10 ^ digits
	amount = math.floor(amount * precision + 0.5) / precision
	if amount >= 1000 and index < #suffixes then amount /= 1000 index += 1 digits = 2 end
	local text = string.format(`%.{digits}f`, amount)
	text = string.gsub(string.gsub(text, "0+$", ""), "%.$", "")
	return sign .. text .. suffixes[index]
end

-- Money as players read it: "$1.2M". (The balance is still stored as the Miles attribute.)
function Economy.FormatCash(value: number): string
	local text = Economy.FormatNumber(value)
	if string.sub(text, 1, 1) == "-" then return "-$" .. string.sub(text, 2) end
	return "$" .. text
end

-- Money per second: "+$1.2K/s".
function Economy.FormatRate(perSecond: number): string
	return `+{Economy.FormatCash(perSecond)}/s`
end

return Economy
