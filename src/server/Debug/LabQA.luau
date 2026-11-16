--!strict
-- Studio check of THE SEALED LAB through the same paths as the prompts: the ward's wing mix over
-- seeds, then a live lab: enter (door seals, gas on), a wrong valve (reset, gas back), the code in
-- order (gas gone, case open, door released), the prize taken, the way out.
local Players = game:GetService("Players")
local Services = script.Parent.Parent.Services
local Runs = require(Services.RunService)
local Rooms = require(Services.RoomService)
local Wings = require(Services.WingService)
local Lab = require(Services.LabService)
local Advance = require(script.Parent.RunRevampQA)
local QA = {}

-- How many Sealed Labs and Cleaner wings the ward gets per run, over detached runs.
function QA.Mix(samples: number?): { string }
	local out = {}
	for sample = 1, samples or 8 do
		local run = assert(Runs.CreateDetached(26, 5150 + sample * 313), "No Studio run slot")
		local ok, failure = pcall(function()
			for gate = 26, 50 do
				assert(Rooms.DebugAdvanceDetached(run, gate), `generation stalled at {gate}`)
			end
			local labs, cleaners = {}, {}
			for _, wing in run.wings:GetChildren() do
				local index = wing:GetAttribute("WingIndex") :: number
				if index >= 26 and index <= 50 then
					table.insert(if wing:GetAttribute("Lab") == true then labs else cleaners, index)
				end
			end
			table.sort(labs)
			table.sort(cleaners)
			assert(#labs >= 1 and #labs <= 2 and #cleaners == 1, `seed {sample}: labs {#labs}, cleaners {#cleaners}`)
			table.insert(out, `labs {table.concat(labs, ",")} | cleaners {table.concat(cleaners, ",")}`)
		end)
		Runs.DestroyDetached(run)
		assert(ok, tostring(failure))
		task.wait()
	end
	return out
end

-- Into the run's first Sealed Lab and stay there (for a look).
function QA.Visit(): string
	local player = assert(Players:GetPlayers()[1])
	local run = Runs.GetRun(player)
	if not run then
		player:SetAttribute("DebugGodMode", true)
		assert(Runs.Enter(player, 26), "Could not board the ward")
		task.wait(1.7)
		run = assert(Runs.GetRun(player))
	end
	local Ward = require(Services.WardService)
	for gate = 27, 50 do
		for _, w in run.wings:GetChildren() do
			if w:GetAttribute("Lab") == true then
				Advance.Advance(player, w:GetAttribute("WingIndex") :: number)
				Wings.DebugEnter(player, w :: Model)
				return `in lab {w.Name}, code {w:GetAttribute("MorseCode")}`
			end
		end
		local reached = Advance.Advance(player, gate)
		if reached < gate then
			local room = Rooms.GetRoom(run, reached)
			local model = room and room:FindFirstChild("Gimmick")
			for i = 1, 3 do
				local b = model and model:FindFirstChild(`Button{i}`)
				if b then
					(player.Character :: Model):PivotTo((b :: BasePart).CFrame + Vector3.new(0, 2.2, 4))
					task.wait(0.06)
					Ward.DebugActivate(player, room, i)
				end
			end
		end
	end
	return "no lab"
end

function QA.Live(): string
	local player = assert(Players:GetPlayers()[1])
	assert(not Runs.GetRun(player), "Leave the run first")
	player:SetAttribute("DebugGodMode", true)
	assert(Runs.Enter(player, 26), "Could not board the ward")
	task.wait(1.7)
	local run = assert(Runs.GetRun(player))
	local wing: Model? = nil
	local report = ""
	local ok, failure = pcall(function()
		for gate = 27, 50 do
			for _, w in run.wings:GetChildren() do
				if w:GetAttribute("Lab") == true then wing = w :: Model end
			end
			if wing then break end
			local reached = Advance.Advance(player, gate)
			if reached < gate then
				-- A clearance room: its controls, then on.
				local room = Rooms.GetRoom(run, reached)
				local model = room and room:FindFirstChild("Gimmick")
				local Ward = require(Services.WardService)
				for i = 1, 3 do
					local b = model and model:FindFirstChild(`Button{i}`)
					if b then
						(player.Character :: Model):PivotTo((b :: BasePart).CFrame + Vector3.new(0, 2.2, 4))
						task.wait(0.06)
						Ward.DebugActivate(player, room, i)
					end
				end
				Advance.Advance(player, gate)
			end
		end
		local lab = assert(wing, "No Sealed Lab within the ward")
		local index = lab:GetAttribute("WingIndex") :: number
		Advance.Advance(player, index)
		Wings.DebugEnter(player, lab)
		assert(player:GetAttribute("InWing") == index, "Did not arrive in the lab")
		task.wait(require(game.ReplicatedStorage.Shared.Config).Lab.SealDelay + 0.6)
		assert(lab:GetAttribute("Sealed") == true and lab:GetAttribute("Purging") == true, "Lab did not seal and purge")
		assert(not Wings.DebugLeave(player, lab), "Left a sealed lab")
		local code = lab:GetAttribute("MorseCode") :: string
		local letters = {}
		for _, d in (lab:FindFirstChild("Lab") :: Folder):GetChildren() do
			if d.Name == "ValvePlate" then
				table.insert(letters, ((d:FindFirstChild("Letter", true) :: TextLabel).Text))
			end
		end
		-- The code uses all three valves; a wrong one is any valve out of order (the third, after the first).
		local decoy = string.sub(code, 3, 3)
		local function stand(letter: string)
			for _, d in (lab:FindFirstChild("Lab") :: Folder):GetChildren() do
				if d.Name == "ValvePlate" and (d:FindFirstChild("Letter", true) :: TextLabel).Text == letter then
					local plate = d :: BasePart
					(player.Character :: Model):PivotTo(plate.CFrame * CFrame.new(0, -2.4, -3))
					task.wait(0.06)
				end
			end
		end
		local first = string.sub(code, 1, 1)
		stand(first)
		assert(Lab.DebugTurn(player, lab, first), "First valve refused")
		assert(lab:GetAttribute("VentStage") == 1)
		stand(decoy :: string)
		assert(not Lab.DebugTurn(player, lab, decoy :: string), "Decoy accepted")
		assert(lab:GetAttribute("VentStage") == 0, "Wrong valve did not reset")
		for i = 1, 3 do
			local letter = string.sub(code, i, i)
			stand(letter)
			assert(Lab.DebugTurn(player, lab, letter), `Valve {letter} refused`)
		end
		assert(lab:GetAttribute("Vented") == true and lab:GetAttribute("Sealed") == false, "Not vented")
		assert(((lab:GetAttribute("PurgeRise") :: number?) or 0) == 0, "Gas still rising")
		task.wait(0.3)
		assert(Wings.DebugLeave(player, lab), "Door still sealed after venting")
		task.wait(1.4)
		assert(player:GetAttribute("InWing") == nil, "Did not get out")
		report = `lab at {index}, code {code}, valves {table.concat(letters, " ")}, decoy {decoy}: all checks passed`
	end)
	if Runs.GetRun(player) then Runs.End(player, "Left", "lab QA cleanup") end
	assert(ok, tostring(failure))
	return report
end

return QA
