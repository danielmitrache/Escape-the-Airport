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

-- A party departs together: everyone in it who would board now (in the game, loaded, not in a run)
-- must have the departure unlocked. Player attributes replicate, so the client shows the same answer.
local function boardsNow(member: Player): boolean
	return member.Parent ~= nil and member:GetAttribute("DataLoaded") == true and member:GetAttribute("RunId") == nil
end

-- The members who keep this departure locked for their party (empty when it is open to all of them).
function Progression.Blockers(members: { Player }, startGate: any): { Player }
	local blockers = {}
	for _, member in members do
		if boardsNow(member) and not Progression.IsUnlocked((member:GetAttribute("BestGate") :: number?) or 0, startGate) then
			table.insert(blockers, member)
		end
	end
	return blockers
end

-- The deepest departure open to every member who would board now (always at least the main terminal).
function Progression.BestCommon(members: { Player }): any?
	local lowest = math.huge
	for _, member in members do
		if boardsNow(member) then lowest = math.min(lowest, (member:GetAttribute("BestGate") :: number?) or 0) end
	end
	return Progression.BestUnlocked(if lowest == math.huge then 0 else lowest)
end

-- At most `limit` characters, cut with an ellipsis (display names can hold any UTF-8).
local function clip(text: string, limit: number): string
	local length = utf8.len(text)
	if not length or length <= limit then return text end
	local cut = utf8.offset(text, limit) :: number
	return string.sub(text, 1, cut - 1) .. "…"
end

-- Who blocks, short enough that "LOCKED FOR " + this stays on one line of the gate's status strip
-- at the same size as its other messages (~32 characters): one name in full (display names are at
-- most 20), else the first one shortened and how many more.
function Progression.BlockerNames(blockers: { Player }): string
	if #blockers == 0 then return "" end
	local first = string.upper(blockers[1].DisplayName)
	if #blockers == 1 then return clip(first, 20) end
	return `{clip(first, 13)} +{#blockers - 1}`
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
