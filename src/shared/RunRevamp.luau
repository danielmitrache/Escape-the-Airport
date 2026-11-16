--!strict
-- Districts use the same boundaries as departures and suitcase rarity.
local Config = require(script.Parent.Config)
local Revamp = {}

local difficulty = {
	{ Blackout = {1, 4}, Lock = {1, 4}, Queue = {0, 1}, Malaise = 0.85, Interval = {75, 115} },
	{ Blackout = {2, 5}, Lock = {2, 6}, Queue = {1, 9}, Malaise = 1.00, Interval = {70, 110} },
	{ Blackout = {3, 6}, Lock = {3, 7}, Queue = {3, 17}, Malaise = 1.10, Interval = {62, 100} },
	{ Blackout = {4, 6}, Lock = {4, 7}, Queue = {2, 8}, Malaise = 1.20, Interval = {55, 90} },
	{ Blackout = {5, 6}, Lock = {4, 6}, Queue = {3, 17}, Malaise = 1.30, Interval = {48, 80} },
}

local features: {[number]: string} = {
	[11] = "BaggageDescent",
	[20] = "BaggageCompactor",
	[26] = "InspectionIntake",
	[40] = "InspectionSweep",
	[51] = "SecurityOffice",
}
local challenges: {[number]: string} = {
	[20] = "BaggageCompactor",
	[40] = "InspectionSweep",
}

function Revamp.DistrictIndex(gate: number): number
	for i = #Config.Terminals.Departures, 2, -1 do
		if gate >= Config.Terminals.Departures[i].StartGate then return i end
	end
	return 1
end

function Revamp.District(gate: number)
	return Config.Terminals.Departures[Revamp.DistrictIndex(gate)]
end

function Revamp.Difficulty(gate: number)
	return difficulty[Revamp.DistrictIndex(gate)]
end

function Revamp.FeatureAt(gate: number): string?
	return features[gate]
end

function Revamp.ChallengeAt(gate: number): string?
	return challenges[gate]
end

-- Two straight rooms give a wide, fixed room clearance from the last turn.
function Revamp.IsApproach(gate: number): boolean
	return features[gate + 1] ~= nil or features[gate + 2] ~= nil
end

export type Bag = {Rng: Random, Red: number, Black: number, FullRed: number, FullBlack: number}

function Revamp.Bag(seed: number): Bag
	return {Rng = Random.new(seed), Red = 0, Black = 0, FullRed = 0, FullBlack = 0}
end

function Revamp.Draw(bag: Bag, odds: {number}): boolean
	local red, black = odds[1], odds[2]
	if red == 0 then return false end
	if red ~= bag.FullRed or black ~= bag.FullBlack or bag.Red + bag.Black == 0 then
		bag.Red, bag.Black, bag.FullRed, bag.FullBlack = red, black, red, black
	end
	if bag.Rng:NextInteger(1, bag.Red + bag.Black) <= bag.Red then
		bag.Red -= 1
		return true
	end
	bag.Black -= 1
	return false
end

-- Keep each full bag's quota while leaving a clear room after an encounter.
function Revamp.DrawSpaced(bag: Bag, odds: {number}, blocked: boolean): boolean
	if odds[1] == 0 then return false end
	assert(odds[1] <= odds[2], "Spaced encounters need at least as many clear rooms")
	local encounter = Revamp.Draw(bag, odds)
	if blocked and encounter then
		-- Defer this encounter by consuming a clear-room ticket instead.
		bag.Red += 1
		bag.Black -= 1
		return false
	elseif not encounter and bag.Red > bag.Black + 1 then
		-- Leave enough clear tickets to separate every remaining encounter.
		bag.Black += 1
		bag.Red -= 1
		return true
	end
	return encounter
end

return Revamp
