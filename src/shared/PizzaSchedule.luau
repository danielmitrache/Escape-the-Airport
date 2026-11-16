--!strict
-- Evenly spaced supply stops, with bounded jitter and a fixed quota per block of rooms.
local Config = require(script.Parent.Config) :: any

local Schedule = {}

function Schedule.Build(first: number, last: number, minimum: number, maximum: number, rng: Random): {[number]: boolean}
	local count = rng:NextInteger(minimum, maximum)
	local spacing = (last - first + 1) / count
	local stops: {[number]: boolean} = {}
	for i = 1, count do
		local center = first + (i - 0.5) * spacing
		local gate = math.clamp(math.floor(center + rng:NextNumber(-0.15, 0.15) * spacing), first, last)
		assert(not stops[gate], "Pizza supply stops overlap")
		stops[gate] = true
	end
	return stops
end

-- The block a room belongs to (Config.Pizza.Blocks, then EndlessBlock-room blocks) and its quota.
function Schedule.Block(index: number): (number, number, number)
	local pizza = Config.Pizza
	for _, block in pizza.Blocks do
		if index >= block.First and index <= block.Last then
			return block.First, block.Last, block.Stops
		end
	end
	local first = pizza.EndlessFirst + math.floor(math.max(0, index - pizza.EndlessFirst) / pizza.EndlessBlock) * pizza.EndlessBlock
	return first, first + pizza.EndlessBlock - 1, pizza.EndlessStops
end

return Schedule
