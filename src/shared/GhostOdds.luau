--!strict
-- How rare a ghost is: the odds of that very ghost (type, mutation, destination) coming out of a
-- suitcase from its gate. The same rules as a real release (GhostService.Roll, SuitcaseService):
-- rarity from the depth table at the suitcase's gate (or the lucky break's chance where the table
-- has none), then a type by its weight, a mutation and a destination. Luck upgrades and droughts
-- are left out: these are the odds of the thing itself. Used by the release cut scene ("ONE IN …")
-- and the RAREST GHOST board, which also packs the ghost into one whole number (Encode / Decode).

local Config = require(script.Parent:WaitForChild("Config") :: ModuleScript) :: any

local GhostOdds = {}

local function depthBonus(gate: number): number
	return 1 + gate / Config.Ghosts.DepthFactor
end

function GhostOdds.MutationChance(name: string, gate: number): number
	local bonus = depthBonus(gate)
	local total, mine = 0, 0
	for _, mutation in Config.Ghosts.Mutations do
		local weight = if mutation.Name == "None" then mutation.Weight else mutation.Weight * bonus
		total += weight
		if mutation.Name == name then
			mine = weight
		end
	end
	return mine / total
end

function GhostOdds.DestinationChance(name: string, gate: number): number
	local rare = math.min(1, Config.Ghosts.RareDestinationChance * depthBonus(gate))
	if table.find(Config.Ghosts.RareDestinations, name) then
		return rare / #Config.Ghosts.RareDestinations
	end
	return (1 - rare) / #Config.Ghosts.Destinations
end

function GhostOdds.RarityChance(rarity: string, gate: number): number
	local suitcases = Config.Suitcases
	local row = suitcases.Depth[1]
	for _, entry in suitcases.Depth do
		if gate >= entry.MinGate then
			row = entry
		end
	end
	local total = 0
	for _, weight in row.Weights do
		total += weight
	end
	for i, entry in suitcases.Rarities do
		if entry.Name == rarity and row.Weights[i] > 0 then
			return row.Weights[i] / total
		end
	end
	for _, tier in suitcases.LuckyBreak.Tiers do
		if tier.Rarity == rarity then
			return tier.Chance
		end
	end
	return 1
end

-- data: type, rarity, mutation, destination, gate.
function GhostOdds.Chance(data: any): number
	local gate = tonumber(data.gate) or 1
	local total, mine = 0, 0
	for _, entry in Config.Ghosts.Types[data.rarity] or {} do
		local weight = entry.Weight or 1
		total += weight
		if entry.Name == data.type then mine = weight end
	end
	return GhostOdds.RarityChance(data.rarity, gate) * (if total > 0 then mine / total else 0)
		* GhostOdds.MutationChance(data.mutation or "None", gate) * GhostOdds.DestinationChance(data.destination or "", gate)
end

-- "One in N", as a whole number.
function GhostOdds.OneIn(chance: number): number
	return math.max(1, math.floor(1 / math.max(chance, 1e-12) + 0.5))
end

-- The RAREST GHOST board keeps one whole number per player (an OrderedDataStore): the odds, then
-- the ghost's type, mutation and destination as indexes in Config, in the last five digits. The
-- odds are capped so the number stays exact.
local PACK = 100000
local MAX_ONE_IN = 9e10

local function allTypes(): { { rarity: string, name: string } }
	local list = {}
	for _, rarity in Config.Suitcases.Rarities do
		for _, entry in Config.Ghosts.Types[rarity.Name] or {} do
			table.insert(list, { rarity = rarity.Name, name = entry.Name })
		end
	end
	return list
end

local function allDestinations(): { string }
	local list = table.clone(Config.Ghosts.Destinations)
	for _, name in Config.Ghosts.RareDestinations do
		table.insert(list, name)
	end
	return list
end

function GhostOdds.Encode(data: any, oneIn: number): number
	local typeIndex, mutationIndex, destinationIndex = 0, 0, 0
	for i, entry in allTypes() do
		if entry.name == data.type and entry.rarity == data.rarity then typeIndex = i end
	end
	for i, mutation in Config.Ghosts.Mutations do
		if mutation.Name == data.mutation then mutationIndex = i - 1 end
	end
	destinationIndex = table.find(allDestinations(), data.destination) or 0
	return math.floor(math.min(oneIn, MAX_ONE_IN)) * PACK + math.min(typeIndex, 99) * 1000 + math.min(mutationIndex, 9) * 100 + math.min(destinationIndex, 99)
end

-- What Encode packed: oneIn, and type, rarity, mutation and destination (nil when unknown).
function GhostOdds.Decode(value: number): any
	local oneIn = value // PACK
	local rest = value % PACK
	local kind = allTypes()[rest // 1000]
	local mutation = Config.Ghosts.Mutations[(rest % 1000) // 100 + 1]
	return {
		oneIn = oneIn,
		type = kind and kind.name,
		rarity = kind and kind.rarity,
		mutation = mutation and mutation.Name or "None",
		destination = allDestinations()[rest % 100],
	}
end

return GhostOdds
