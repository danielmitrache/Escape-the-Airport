--!strict
-- Shared rules; access and progression are enforced on the server.
local AllConfig = require(script.Parent.Config) :: any
local Config = AllConfig.Terminals
local Progression = {}

function Progression.Find(startGate: any): any?
	for _, departure in Config.Departures do
		if departure.StartGate == startGate then return departure end
	end
	return nil
end

-- Access follows the deepest gate the player has reached (BestGate), extracted or not.
function Progression.IsUnlocked(bestGate: number, startGate: any): boolean
	local departure = Progression.Find(startGate)
	return departure ~= nil and bestGate >= departure.UnlockGate
end

-- The deepest departure this record unlocks (always at least the main terminal).
function Progression.BestUnlocked(bestGate: number): any?
	local result = nil
	for _, departure in Config.Departures do
		if bestGate >= departure.UnlockGate and (not result or departure.StartGate > result.StartGate) then
			result = departure
		end
	end
	return result
end

function Progression.IsArrival(run: any, index: number): boolean
	return not run.tutorial and run.startGate > 1 and index < run.startGate + Config.ArrivalSafeRooms
end

function Progression.CanExit(run: any, index: number): boolean
	return run.startGate == 1 or index >= run.startGate + Config.MinDoorsBeforeExit
end

function Progression.RequiresExit(run: any, index: number): boolean
	if run.tutorial or not Progression.CanExit(run, index) then return false end
	if run.startGate > 1 and index == run.startGate + Config.MinDoorsBeforeExit then return true end
	for _, departure in Config.Departures do
		if departure.UnlockGate > 0 and index == departure.UnlockGate then return true end
	end
	return false
end

function Progression.RewardGates(startGate: number, reachedGate: number): number
	-- Preserve the original gate-1 economy; advanced departures never pay for skipped gates.
	return if startGate == 1 then reachedGate else math.max(0, reachedGate - startGate)
end

-- Price each reached gate in its own district; advanced arrivals never pay for skipped gates.
function Progression.RewardCash(startGate: number, reachedGate: number): number
	local first = if startGate == 1 then 1 else startGate + 1
	local total = 0
	for i, departure in Config.Departures do
		local nextDeparture = Config.Departures[i + 1]
		local firstPaid = math.max(first, departure.StartGate)
		local lastPaid = math.min(reachedGate, if nextDeparture then nextDeparture.StartGate - 1 else reachedGate)
		if lastPaid >= firstPaid then
			total += (lastPaid - firstPaid + 1) * AllConfig.Runs.MilesPerGate * departure.RunRewardMultiplier
		end
	end
	return total
end

return Progression
