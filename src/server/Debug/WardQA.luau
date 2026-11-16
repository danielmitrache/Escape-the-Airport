--!strict
-- Reversible Studio integration check through the same callbacks used by the prompts.
local RS = game:GetService("ReplicatedStorage")
local Services = script.Parent.Parent.Services
local Runs = require(Services.RunService)
local Rooms = require(Services.RoomService)
local Ward = require(Services.WardService)
local Inspection = require(Services.InspectionService)
local Advance = require(script.Parent.RunRevampQA)
local QA = {}

-- Leave a real solo run at the Audit for native failure/retry checks. Uses the same door and
-- mechanism guards as Integration; no deadlines, clearances or failure state are bypassed.
function QA.VisitAudit(): string
	assert(game:GetService("RunService"):IsStudio(), "Studio only")
	local player = assert(game.Players:GetPlayers()[1])
	assert(not Runs.GetRun(player), "Leave the current run first")
	local wasGod = player:GetAttribute("DebugGodMode")
	player:SetAttribute("DebugGodMode", true)
	local ok, failure = pcall(function()
		assert(Runs.Enter(player, 26), "Could not enter the ward")
		task.wait(1.7)
		local run = assert(Runs.GetRun(player))
		for gate = 26, 40 do
			assert(Advance.Advance(player, gate) == gate, "Traversal stopped before the Audit")
			local room = assert(Rooms.GetRoom(run, gate))
			local model = room:FindFirstChild("Gimmick")
			if model then
				for i = 1, 3 do
					local button = model:FindFirstChild(`Button{i}`)
					if button and button:IsA("BasePart") then
						assert(player.Character):PivotTo(button.CFrame + Vector3.new(0, 2.2, 4))
						task.wait(0.06)
						assert(Ward.DebugActivate(player, room, i), "Ward control refused")
					end
				end
			end
		end
	end)
	player:SetAttribute("DebugGodMode", wasGod)
	assert(ok, tostring(failure))
	return "at gate 40; Audit guards and native scan remain active"
end

function QA.Integration(): any
	local player = assert(game.Players:GetPlayers()[1])
	assert(player:GetAttribute("DataLoaded") == true and not Runs.GetRun(player), "Loaded player outside a run required")
	local attributes = player:GetAttributes()
	local arrival = assert(player.Character):GetPivot()
	local config = (require(RS.Shared.Config) :: any).Inspection
	local original = { config.MoveSeconds, config.WarningSeconds, config.ScanSeconds }
	config.MoveSeconds, config.WarningSeconds, config.ScanSeconds = 0.8, 0.2, 0.4
	local report = { Models = {} :: { string }, Mechanisms = {} :: { string } }
	local ok, failure = xpcall(function()
		player:SetAttribute("DebugGodMode", true)
		assert(Runs.Enter(player, 26), "Could not board ward departure")
		task.wait(1.7)
		local run = assert(Runs.GetRun(player))
		local function stand(part: BasePart)
			assert(player.Character):PivotTo(part.CFrame + Vector3.new(0, 2.2, 4))
			task.wait(0.06)
		end
		local lastMechanism = -math.huge
		for gate = 26, 50 do
			assert(Advance.Advance(player, gate) == gate, "Traversal stopped before target")
			local room = assert(Rooms.GetRoom(run, gate))
			table.insert(report.Models, room:GetAttribute("Template") :: string)
			local kind = room:GetAttribute("EscapeGimmick") :: string?
			if kind then
				local model = room:FindFirstChild("Gimmick") :: Folder
				stand(room.Door.PrimaryPart :: BasePart)
				assert(not Rooms.DebugOpenDoor(run, player), "Puzzle door opened before clearance")
				local exit = room:FindFirstChild("ExitDoor") :: Model?
				if exit then
					assert(not ((exit.PrimaryPart :: BasePart):FindFirstChildOfClass("ProximityPrompt") :: ProximityPrompt).Enabled)
				end
				stand(model.Button1 :: BasePart)
				assert(not Ward.DebugActivate(player, room, 2), "Distant control accepted")
				assert(gate - lastMechanism > 4, "Clearance rooms too close together")
				lastMechanism = gate
				local count = 0
				while model:FindFirstChild(`Button{count + 1}`) do count += 1 end
				assert(count >= 2, "A clearance room needs two controls or more")
				-- Any order: the last control first.
				stand(model:FindFirstChild(`Button{count}`) :: BasePart)
				if kind ~= "Shutters" then
					assert(Ward.DebugActivate(player, room, count))
					assert(not Ward.DebugActivate(player, room, count), "Repeated control accepted")
				end
				for control = 1, (if kind == "Shutters" then count else count - 1) do
					assert(room:GetAttribute("GimmickCleared") ~= true, "Released before every control")
					stand(model:FindFirstChild(`Button{control}`) :: BasePart)
					assert(Ward.DebugActivate(player, room, control), `Control {control} refused`)
				end
				assert(room:GetAttribute("GimmickCleared") == true)
				assert(not Ward.DebugActivate(player, room, 1), "Completed mechanism reactivated")
				if kind == "Shutters" then
					assert(not (model.Shutter1 :: BasePart).CanCollide and not (model.Shutter2 :: BasePart).CanCollide)
				end
				task.wait(0.06) -- Attribute signals resume deferred EXIT listeners.
				if exit then assert(((exit.PrimaryPart :: BasePart):FindFirstChildOfClass("ProximityPrompt") :: ProximityPrompt).Enabled) end
				table.insert(report.Mechanisms, kind)
			elseif room:GetAttribute("RunChallenge") == "InspectionSweep" then
				for control = 1, 3 do
					stand((room.Challenge :: Folder):FindFirstChild(`Clearance{control}`) :: BasePart)
					local untilAt = os.clock() + 5
					while room:GetAttribute("InspectionPhase") ~= "Move" and os.clock() < untilAt do task.wait(0.03) end
					assert(Inspection.DebugAuthorize(player, room, control))
				end
				assert(room:GetAttribute("ChallengeCleared") == true)
			end
		end
		assert(Advance.Advance(player, 51) == 51, "Transition to night terminal failed")
		local expected = require(RS.Shared.RunRevamp).FeatureAt(51)
		assert(Rooms.GetRoom(run, 51):GetAttribute("Template") == expected, "Wrong authored arrival for the night terminal")
	end, debug.traceback)
	config.MoveSeconds, config.WarningSeconds, config.ScanSeconds = table.unpack(original)
	if Runs.GetRun(player) then Runs.End(player, "Left", "ward QA cleanup") end
	local finalMiles = player:GetAttribute("Miles")
	for name in player:GetAttributes() do if attributes[name] == nil then player:SetAttribute(name, nil) end end
	for name, value in attributes do if name ~= "Miles" then player:SetAttribute(name, value) end end
	player:SetAttribute("Miles", finalMiles)
	if player.Character then player.Character:PivotTo(arrival) end
	local profile = require(Services.DataService).GetProfile(player)
	if profile then
		profile.Data.BestGate = attributes.BestGate or 0
		profile.Data.BestExtractionGate = attributes.BestExtractionGate or 0
	end
	assert(ok, tostring(failure))
	return report
end

return QA
