--!strict
local RS = game:GetService("ReplicatedStorage")
local Revamp = require(RS.Shared.RunRevamp)
local Rules = require(RS.Shared.TerminalProgression)
local Services = script.Parent.Parent.Services
local Rooms = require(Services.RoomService)
local Runs = require(Services.RunService)
local Power = require(Services.PowerService)
local Keys = require(Services.KeycardService)
local QA = {}

function QA.Generation(samples: number?): any
	local total, specials = 0, 0
	local seeds = samples or 6
	for sample = 1, seeds do
		local start = if sample % 3 == 0 then 26 elseif sample % 3 == 1 then 1 else 51
		local seed = 867013 + sample * 11339
		local run = assert(Runs.CreateDetached(start, seed), "No Studio run slot available")
		local ok, failure = pcall(function()
			for gate = start, 94 do
				assert(Rooms.DebugAdvanceDetached(run, gate), `Seed {seed}, start {start}: generation stalled before gate {gate + 5}`)
				local room = assert(Rooms.GetRoom(run, gate))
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
				if Power.WillLoseLights(run, gate) and room:GetAttribute("Locked") then
					assert(not room:GetAttribute("Queue"), `Three threats stacked at {gate}`)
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
	return {Seeds = seeds, Gates = total, Challenges = specials, Odds = odds}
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
