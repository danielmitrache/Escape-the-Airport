--!strict
-- The numbers of the economy, the same on server and client: what a ghost makes, what things
-- sell for, and how they are written. The server pays from these; clients only display them.

local Config = require(script.Parent:WaitForChild("Config") :: ModuleScript) :: any

local Economy = {}

-- Miles per hour of a ghost: its rarity's rate, times its mutation's bonus, times the rare
-- destination's. data needs rarity, mutation and destination.
function Economy.GhostPerHour(data: any): number
	local ghosts = Config.Ghosts
	local rate = ghosts.MilesPerHour[data.rarity] or 0
	rate *= ghosts.MutationMultiplier[data.mutation] or 1
	if table.find(ghosts.RareDestinations, data.destination) then
		rate *= ghosts.RareDestinationMultiplier
	end
	return rate
end

-- The same, per second: what production adds up.
function Economy.GhostRate(data: any): number
	return Economy.GhostPerHour(data) / 3600
end

function Economy.GhostPrice(data: any): number
	return math.floor(Economy.GhostPerHour(data) * Config.Sell.GhostHoursOfProduction)
end

function Economy.SuitcasePrice(rarity: string): number
	local prices = Config.Sell.SuitcasePrices
	return prices[rarity] or prices.Common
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

-- A rate in Miles per second, written per hour: "+1,200/h".
function Economy.FormatRate(perSecond: number): string
	return `+{Economy.FormatNumber(perSecond * 3600)}/h`
end

return Economy
