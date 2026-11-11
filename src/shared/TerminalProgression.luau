--!strict
-- Shared rules; access and progression are enforced on the server.
local Config = (require(script.Parent.Config) :: any).Terminals
local Progression = {}

function Progression.Find(startGate: any): any?
	for _, departure in Config.Departures do
		if departure.StartGate == startGate then return departure end
	end
	return nil
end

function Progression.IsUnlocked(bestExtraction: number, startGate: any): boolean
	local departure = Progression.Find(startGate)
	return departure ~= nil and bestExtraction >= departure.UnlockGate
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

return Progression
