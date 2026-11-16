--!strict
-- Execute in Studio with the real RoomService source; geometry is covered by generation QA.
return function(source: string): any
	local checks = 0
	local function check(value: boolean, message: string)
		assert(value, message)
		checks += 1
	end
	local weighted = assert(source:match("(local function weightOf.-)\nlocal function overlapsExistingRooms"))
	local choose = assert(loadstring(weighted .. "\nreturn takeWeighted"))()
	local function model(name: string, weight: number): any
		local attrs = { Weight = weight, MinIndex = 1, Districts = "1,5", RoomType = "Corridor", HasExitDoor = true }
		return { Name = name, GetAttribute = function(_, key) return attrs[key] end }
	end
	local pool = { model("A", 1), model("B", 2), model("C", 3), model("D", 4), model("E", 100) }
	local counts = {}
	for seed = 1, 20 do
		local state = { usedCount = {}, rng = Random.new(seed) }
		for _ = 1, 1000 do
			local selected = choose(state, table.clone(pool))
			state.usedCount[selected.Name] = (state.usedCount[selected.Name] or 0) + 1
		end
		for _, room in pool do
			check(state.usedCount[room.Name] == 200, "Eligible room frequencies diverged")
			counts[room.Name] = (counts[room.Name] or 0) + state.usedCount[room.Name]
		end
	end
	local state = { usedCount = { A = 40, B = 2, C = 30, D = 20, E = 100 }, rng = Random.new(1) }
	check(choose(state, table.clone(pool)).Name == "B", "High weight crowded out the least-used eligible room")
	local candidates = assert(source:match("(local function getCandidates.-)\nlocal function byName"))
	local prefix = [[
		local Revamp={DistrictIndex=function(_)return 1 end,IsApproach=function(_)return false end}
		local EndlessRules={SourceDistrict=function(_)return 1 end}
		local WardConfig={MinGap=4,MaxPerDistrict=4}
		local function isRareDrawn(...)return true end
		local function getTurn(_)return 0 end
		local templates=...
	]]
	local getCandidates = assert(loadstring(prefix .. candidates .. "\nreturn getCandidates"))(pool)
	local roomState = {
		recentModels = { "A", "B", "C" }, lastRoomType = "Other", lastTurn = 0,
		nextUnrecorded = 60, lastUnrecorded = -math.huge, lastGimmick = -math.huge,
		usedUnique = {}, gimmicks = {},
	}
	for _, relaxed in { false, true } do
		local available = getCandidates({ startGate = 1 }, roomState, 10, not relaxed, false, relaxed)
		for _, room in available do check(room.Name ~= "A", "Immediate repeat allowed in fallback") end
		check(#available > 0, "Repeat guard removed all alternatives")
	end
	return { Checks = checks, Draws = 20000, Counts = counts, Result = "PASS" }
end
