--!strict
-- Analytics for real runs: the run funnel (every run), the onboarding steps after the tutorial
-- (the first real run's door, suitcase and extraction, then the 2nd to 4th real runs; only after a
-- completed tutorial, as with FirstRealRun), and a RunEnded custom event for every real run: how it
-- ended (Extracted / Fainted / Left the game), whether it was assisted (NewPlayerAssist), why or
-- with what (the faint's reason, or "loot" / "no loot"), with the gate reached as its value.
local Services = script.Parent
local Runs = require(Services.RunService)
local Rooms = require(Services.RoomService)
local Funnels = require(Services.Parent.Util.AnalyticsFunnels)
local FunnelService = {}
local connections: { [Player]: RBXScriptConnection } = {}

-- The onboarding steps for the Nth real run's start (NewPlayerAssistService numbers them).
local RUN_STARTS = { [2] = "SecondRealRun", [3] = "ThirdRealRun", [4] = "FourthRealRun" }

local function completedTutorial(player: Player): boolean
	return player:GetAttribute("TutorialOutcome") == "completed"
end

-- During the player's first real run (and only after a completed tutorial): an onboarding step.
local function firstRunStep(player: Player, run: any, step: string)
	local numbers = run.data.RealRunNumber
	if numbers and numbers[player] == 1 and completedTutorial(player) then
		Funnels.Onboarding(player, step)
	end
end

function FunnelService.Init()
	Runs.OnPlayerEnteredRun(function(run, player: Player)
		if run.tutorial then return end
		-- The first run after the tutorial (the player's first real one), once per player ever.
		if player:GetAttribute("DataLoaded") == true and player:GetAttribute("FirstRealRun") ~= true then
			player:SetAttribute("FirstRealRun", true)
			Funnels.FirstRealRun(player, (player:GetAttribute("TutorialOutcome") :: string?) or "", run.data.CoopGroupSize or #run.players)
		end
		local numbers = run.data.RealRunNumber
		local start = numbers and RUN_STARTS[numbers[player]]
		if start and completedTutorial(player) then
			Funnels.Onboarding(player, start)
		end
		Funnels.RunStep(player, run, 1)
		if connections[player] then connections[player]:Disconnect() end
		connections[player] = player:GetAttributeChangedSignal("SuitcaseCount"):Connect(function()
			if Runs.GetRun(player) == run and (player:GetAttribute("SuitcaseCount") or 0) > 0 then
				Funnels.RunStep(player, run, 3)
				firstRunStep(player, run, "FirstRunSuitcase")
			end
		end)
	end)
	Rooms.OnDoorOpened(function(_, player: Player, run)
		Funnels.RunStep(player, run, 2)
		firstRunStep(player, run, "FirstRunDoor")
	end)
	Runs.OnPlayerLeftRun(function(run, player: Player, kind: string)
		if connections[player] then connections[player]:Disconnect(); connections[player] = nil end
		if run.tutorial then return end
		local delivered = (player:GetAttribute("LastRunSuitcases") :: number?) or 0
		if kind == "Extracted" and delivered > 0 then
			Funnels.RunStep(player, run, 4)
			firstRunStep(player, run, "FirstRunExtract")
		end
		local carried = if kind == "Extracted" then delivered else (player:GetAttribute("SuitcaseCount") :: number?) or 0
		local reasons = run.data.EndReasons
		local reason = reasons and reasons[player]
		Funnels.Event(player, "RunEnded", (player:GetAttribute("ReachedGate") :: number?) or run.startGate, {
			CustomField01 = kind,
			CustomField02 = if run.data.Assisted == true then "assisted" else "normal",
			CustomField03 = if kind == "Fainted" and reason then string.sub(reason, 1, 40)
				elseif carried > 0 then "loot" else "no loot",
		})
	end)
end

function FunnelService.Start() end
return FunnelService
