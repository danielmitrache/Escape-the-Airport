--!strict
local RS = game:GetService("ReplicatedStorage")
local Revamp = require(RS.Shared.RunRevamp)
local Rules = require(RS.Shared.TerminalProgression)
local Services = script.Parent.Parent.Services
local Rooms = require(Services.RoomService)
local Runs = require(Services.RunService)
local Power = require(Services.PowerService)
local Keys = require(Services.KeycardService)
local SeatAvailability = require(Services.Parent.Util.SeatAvailability)
local MinimumSeats = require(RS.Shared.Config).Seat.MinimumPerThreeRooms
local QA = {}

local function checkSeats(recent: {number}, room: Model, gate: number)
	table.insert(recent, SeatAvailability.Count(room))
	if #recent > 3 then table.remove(recent, 1) end
	if #recent == 3 then
		assert(recent[1] + recent[2] + recent[3] >= MinimumSeats, `Not enough seats in rooms {gate - 2}..{gate}`)
	end
end

function QA.Endless(samples: number?): any
	local Rules = require(RS.Shared.EndlessRules)
	local Config = require(RS.Shared.Config)
	local sources: {[number]: number} = {}
	local graphs: {[number]: number} = {}
	local blocks, gas, shadows, wings = 0, 0, 0, 0
	for sample = 1, samples or 3 do
		local run = assert(Runs.CreateDetached(81, 910003 + sample * 7919), "No Studio run slot available")
		local slices = 0
		local lastGasGate = -math.huge
		local lastEyeGate = -math.huge
		local recentSeats = {}
		local previousTemplate: string? = nil
		local ok, failure = pcall(function()
			for gate = 81, 170 do
				assert(Rooms.DebugAdvanceDetached(run, gate), `Endless generation stalled at {gate}`)
				local room = assert(Rooms.GetRoom(run, gate))
				checkSeats(recentSeats, room, gate)
				local template = room:GetAttribute("Template") :: string
				assert(template ~= previousTemplate, `Repeated room {template} at {gate}`)
				previousTemplate = template
				if room:GetAttribute("Queue") then
					assert(gate - lastEyeGate > 1, `Consecutive eye rooms at {gate - 1} and {gate}`)
					lastEyeGate = gate
				end
				local source = room:GetAttribute("SourceDistrict") :: number
				assert(source and source >= 1 and source <= 4, `Invalid endless source at {gate}`)
				sources[source] = (sources[source] or 0) + 1
				if not graphs[source] and room:GetAttribute("ClosedCircuit") ~= true then
					local nodes = require(Services.BlindSpotService).DebugGraph(room, gate)
					assert(nodes > 0, `No shadow floor graph for {room:GetAttribute("Template")}`)
					graphs[source] = nodes
				end
				assert(Rules.SourceDistrict(room) == source, "Source metadata mismatch")
				for _, child in room:GetChildren() do
					if child:IsA("Model") and child.Name == "PizzaSlice" then slices += 1 end
				end
				if room:GetAttribute("PurgeVents") then
					assert(not room:GetAttribute("Locked") and room:GetAttribute("KeycardPoint") == nil
						and Keys.GetCardPart(run, gate) == nil, `Gas room {gate} requires a keycard`)
					assert(gate - lastGasGate > 1, `Consecutive gas rooms at {gate - 1} and {gate}`)
					lastGasGate = gate
					gas += 1
				end
				if room:GetAttribute("BlindSpot") then shadows += 1 end
				local wing = run.wings:FindFirstChild(`Wing_{gate}`)
				if wing then
					wings += 1
					if wing:GetAttribute("Mimic") then assert(source == 2, "Mimic in wrong room family") end
					if wing:GetAttribute("Lab") then assert(source == 3, "Lab in wrong room family") end
				end
				local first, last = Rules.SupplyRange(gate)
				assert(last - first + 1 == Config.Endless.PizzaBlockSize)
				if gate == last then
					assert(slices >= 2 and slices <= 3, `Wrong endless pizza quota at {gate}: {slices}`)
					slices = 0
					blocks += 1
				end
				if gate % 5 == 0 then task.wait() end
			end
		end)
		Runs.DestroyDetached(run)
		assert(ok, tostring(failure))
		task.wait()
	end
	for source = 1, 4 do assert(sources[source], `Missing source family {source}`) end
	return {Blocks = blocks, Sources = sources, Graphs = graphs, Gas = gas, BlindSpots = shadows, Wings = wings}
end

function QA.PizzaSchedule(samples: number?): any
	local Schedule = require(RS.Shared.PizzaSchedule)
	local checks = 0
	-- Every block start up to gate 160, from Schedule.Block itself.
	local starts: {number} = {}
	local gate = 1
	while gate <= 160 do
		local first, last = Schedule.Block(gate)
		assert(first == gate, "Pizza blocks leave a gap")
		table.insert(starts, first)
		gate = last + 1
	end
	for seed = 1, samples or 1000 do
		for _, start in starts do
			local first, last, quota = Schedule.Block(start)
			local stops = Schedule.Build(first, last, quota, quota, Random.new(seed))
			local gates = {}
			for stop in stops do
				assert(stop >= first and stop <= last and stop % 1 == 0, "Pizza outside its block")
				table.insert(gates, stop)
			end
			table.sort(gates)
			assert(#gates == quota, "Wrong pizza stop quota")
			local spacing = (last - first + 1) / #gates
			for i, stop in gates do
				local center = first + (i - 0.5) * spacing
				assert(math.abs(stop - center) <= 0.15 * spacing + 1, "Uneven pizza supply")
			end
			checks += 1
		end
		if seed % 100 == 0 then task.wait() end
	end
	return {Checks = checks}
end

function QA.Generation(samples: number?): any
	local total, specials, gas = 0, 0, 0
	local seeds = samples or 6
	for sample = 1, seeds do
		local start = if sample % 3 == 0 then 26 elseif sample % 3 == 1 then 1 else 51
		local seed = 867013 + sample * 11339
		local run = assert(Runs.CreateDetached(start, seed), "No Studio run slot available")
		local lastGasGate = -math.huge
		local lastEyeGate = -math.huge
		local recentSeats = {}
		local previousTemplate: string? = nil
		local ok, failure = pcall(function()
			for gate = start, 94 do
				assert(Rooms.DebugAdvanceDetached(run, gate), `Seed {seed}, start {start}: generation stalled before gate {gate + 5}`)
				local room = assert(Rooms.GetRoom(run, gate))
				checkSeats(recentSeats, room, gate)
				local template = room:GetAttribute("Template") :: string
				assert(template ~= previousTemplate, `Repeated room {template} at {gate}`)
				previousTemplate = template
				if room:GetAttribute("Queue") then
					assert(gate - lastEyeGate > 1, `Consecutive eye rooms at {gate - 1} and {gate}`)
					lastEyeGate = gate
				end
				if room:GetAttribute("PurgeVents") then
					assert(not room:GetAttribute("Locked") and room:GetAttribute("KeycardPoint") == nil
						and Keys.GetCardPart(run, gate) == nil, `Gas room {gate} requires a keycard`)
					assert(gate - lastGasGate > 1, `Consecutive gas rooms at {gate - 1} and {gate}`)
					lastGasGate = gate
					gas += 1
				end
				assert(room:GetAttribute("DistrictStart") == Revamp.District(gate).StartGate, `Wrong district at {gate}`)
				local feature = Revamp.FeatureAt(gate)
				if feature then assert(room:GetAttribute("Template") == feature, `Missing {feature} at {gate}`) end
				if Rules.RequiresExit(run, gate) then assert(room:FindFirstChild("ExitDoor"), `Missing extraction at {gate}`) end
				if Revamp.ChallengeAt(gate) then
					assert(room:GetAttribute("RunChallenge") == feature)
					assert(room:FindFirstChildWhichIsA("ProximityPrompt", true))
					assert(not Power.WillLoseLights(run, gate) and not room:GetAttribute("Locked") and not room:GetAttribute("Queue"))
					specials += 1
				end
				total += 1
				if gate % 8 == 0 then task.wait() end
			end
		end)
		Runs.DestroyDetached(run)
		assert(ok, tostring(failure))
		task.wait()
	end
	local odds: {any} = {}
	for _, gate in {1, 11, 26, 51, 81} do
		local profile = Revamp.Difficulty(gate)
		local result = {}
		for _, kind in {"Blackout", "Lock", "Queue"} do
			local pair = (profile :: any)[kind]
			local bag = Revamp.Bag(481 + gate)
			local count = 0
			for _ = 1, pair[1] + pair[2] do if Revamp.Draw(bag, pair) then count += 1 end end
			assert(count == pair[1], `Wrong bag draw at {gate}: {kind}`)
			result[kind] = count / (pair[1] + pair[2])
		end
		table.insert(odds, {Gate = gate, Rates = result, Malaise = profile.Malaise})
	end
	return {Seeds = seeds, Gates = total, Challenges = specials, Gas = gas, Odds = odds}
end

-- Per district, over many detached runs from gate 1: rooms, rooms with an EXIT, pizza slices.
-- Arrival-only exits are not counted apart: this is what a player walking through sees.
function QA.Census(samples: number?, lastGate: number?): any
	local seeds = samples or 8
	local last = lastGate or 50
	local stats: { [number]: { Rooms: number, Exits: number, Slices: number, Runs: number, MinSlices: number, MaxGap: number } } = {}
	for sample = 1, seeds do
		local seed = 424242 + sample * 7919
		local run = assert(Runs.CreateDetached(1, seed), "No Studio run slot available")
		local seen: { [number]: boolean } = {}
		local perRun: { [number]: number } = {}
		local gap = 0
		local ok, failure = pcall(function()
			for gate = 1, last do
				assert(Rooms.DebugAdvanceDetached(run, gate), `Seed {seed}: generation stalled at {gate}`)
				local room = assert(Rooms.GetRoom(run, gate))
				local district = Revamp.DistrictIndex(gate)
				local s = stats[district] or { Rooms = 0, Exits = 0, Slices = 0, Runs = 0, MinSlices = math.huge, MaxGap = 0 }
				stats[district] = s
				if not seen[district] then
					seen[district] = true
					s.Runs += 1
				end
				s.Rooms += 1
				if room:FindFirstChild("ExitDoor") then
					s.Exits += 1
					gap = 0
				elseif gate >= 4 then
					gap += 1
					s.MaxGap = math.max(s.MaxGap, gap)
				end
				for _, d in room:GetDescendants() do
					if d.Name == "PizzaSlice" and d:IsA("Model") then
						s.Slices += 1
						perRun[district] = (perRun[district] or 0) + 1
					end
				end
				local nextGate = gate + 1
				if Revamp.DistrictIndex(nextGate) ~= district or gate == last then
					s.MinSlices = math.min(s.MinSlices, perRun[district] or 0)
					if district <= 4 and Revamp.DistrictIndex(nextGate) ~= district then
						local count = perRun[district] or 0
						assert(count >= 2 and count <= 3, `Pizza quota failed: seed {seed}, D{district}, slices {count}`)
					end
				end
				if gate % 8 == 0 then task.wait() end
			end
		end)
		Runs.DestroyDetached(run)
		assert(ok, tostring(failure))
		task.wait()
	end
	local report = {}
	for district, s in stats do
		table.insert(report, string.format("D%d: exits %d/%d rooms (%.0f%%, longest gap %d), slices %.1f per run (min %d)",
			district, s.Exits, s.Rooms, s.Exits / s.Rooms * 100, s.MaxGap, s.Slices / s.Runs, s.MinSlices))
	end
	table.sort(report)
	return table.concat(report, "\n")
end

-- Use the real door guard and room callbacks. Pause at a challenge for the player's prompt test.
function QA.Advance(player: Player, destination: number): number
	local run = assert(Runs.GetRun(player), "Enter a Studio test run first")
	local character = assert(player.Character)
	while Rooms.GetCurrentDoor(run) < destination do
		local index = Rooms.GetCurrentDoor(run)
		local room = assert(Rooms.GetRoom(run, index))
		if room:GetAttribute("RunChallenge") and room:GetAttribute("ChallengeCleared") ~= true then return index end
		if room:GetAttribute("EscapeGimmick") and room:GetAttribute("GimmickCleared") ~= true then return index end
		local card = Keys.GetCardPart(run, index)
		if card then
			character:PivotTo(card.CFrame + Vector3.new(0, 3, 0))
			Keys.DebugTakeCard(player, run, index)
		end
		local door = room.Door.PrimaryPart :: BasePart
		character:PivotTo(door.CFrame * CFrame.new(0, -2.5, 5))
		assert(Rooms.DebugOpenDoor(run, player), `Door {index} failed in Studio traversal`)
		task.wait()
	end
	local room = assert(Rooms.GetRoom(run, destination))
	local entrance = room.PrimaryPart :: BasePart
	character:PivotTo(entrance.CFrame * CFrame.new(0, 3 - entrance.Size.Y / 2, -6))
	return destination
end

function QA.TryChallengeDoor(player: Player): boolean
	local run = assert(Runs.GetRun(player))
	local room = assert(Rooms.GetRoom(run, Rooms.GetCurrentDoor(run)))
	assert(room:GetAttribute("RunChallenge"), "Not at a challenge")
	local door = room.Door.PrimaryPart :: BasePart
	assert(player.Character):PivotTo(door.CFrame * CFrame.new(0, -2.5, 5))
	return Rooms.DebugOpenDoor(run, player)
end

return QA
