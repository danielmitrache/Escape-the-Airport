--!strict
local Config = require(script.Parent.Config)
local Rules = {}

function Rules.SourceDistrict(template: Model): number?
	local districts = (template:GetAttribute("Districts") :: string?) or "1,5"
	local minimum = (template:GetAttribute("MinIndex") :: number?) or 1
	local maximum = (template:GetAttribute("MaxIndex") :: number?) or math.huge
	for _, value in string.split(districts, ",") do
		local district = tonumber(value)
		if district and district >= 1 and district <= 4 then
			local first = Config.Terminals.Departures[district].StartGate
			local last = Config.Terminals.Departures[district + 1].StartGate - 1
			if minimum <= last and maximum >= first then return district end
		end
	end
	return nil
end

function Rules.SupplyRange(index: number): (number, number)
	local first = Config.Terminals.Departures[5].StartGate
	local length = Config.Endless.PizzaBlockSize
	local start = first + math.floor((index - first) / length) * length
	return start, start + length - 1
end

return Rules
