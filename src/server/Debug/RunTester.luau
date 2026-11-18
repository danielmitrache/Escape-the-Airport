--!strict
-- Studio-only test hook: runs without players, to check that several runs live side by side.
-- Invoke ServerStorage/RunTester (a BindableFunction) from the command bar or a test script:
--   create, options   -> id of a detached run; optional {startGate = 51, seed = 941251}
--   generate, id, n   -> generates that run's rooms up to n; returns how many it has
--   destroy, id       -> removes it
--   report            -> one line per run: slot, origin, rooms, wings, gate
--   enter             -> the first player into a run, as through the terminal gate
--   finish, kind      -> the first player out of their run ("Extracted" or "Fainted")
--   deliver, rarities -> suitcases to the first player's cell, as if carried out ("Epic,Common")
--   grant / ungrant, id -> a game pass to the first player (Config.Monetization.Passes)
--   buy, id           -> a developer product, as if bought (Config.Monetization.Products)
--   faint             -> the first player faints in their run, as if Malaise got them
--   resetProgress     -> the first player loses every pass and Miles-desk upgrade (ghosts stay)
--   takeSuitcase, m   -> the first player takes suitcase model m, as its prompt would
--   takeBattery, m    -> the first player takes battery model m, as its prompt would
--   openDoor          -> the first player opens their current door, as its prompt would
--   queueHere, _, n   -> The Queue appears in the first player's room, n studs ahead (default 14)
--   announce          -> The Announcement starts now in the first player's run

local Players = game:GetService("Players")
local RunServiceRoblox = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Services = script.Parent.Parent:WaitForChild("Services")
local RunService = require(Services:WaitForChild("RunService") :: ModuleScript) :: any
local RoomService = require(Services:WaitForChild("RoomService") :: ModuleScript) :: any
local HatchService = require(Services:WaitForChild("HatchService") :: ModuleScript) :: any
local MonetizationService = require(Services:WaitForChild("MonetizationService") :: ModuleScript) :: any
local ExitService = require(Services:WaitForChild("ExitService") :: ModuleScript) :: any
local ShopService = require(Services:WaitForChild("ShopService") :: ModuleScript) :: any

local RunTester = {}

local function report(): string
	local lines = {}
	for id, run in RunService.GetRuns() do
		table.insert(
			lines,
			string.format(
				"run %d slot %d originY %d players %d rooms %d wings %d gate %d",
				id,
				run.slot,
				run.origin.Y,
				#run.players,
				#run.rooms:GetChildren(),
				#run.wings:GetChildren(),
				RunService.GetGate(run)
			)
		)
	end
	table.sort(lines)
	return table.concat(lines, "\n")
end

function RunTester.Init()
	if not RunServiceRoblox:IsStudio() then
		return
	end
	require(script.Parent:WaitForChild("CutsceneCommand") :: ModuleScript).Init()
	require(script.Parent:WaitForChild("GhostGrantCommand") :: ModuleScript).Init()
	local hook = Instance.new("BindableFunction")
	hook.Name = "RunTester"
	hook.OnInvoke = function(command: string, id: any, n: number?): any
		if command == "coopTogetherReport" then
			local player = (if type(id) == "number" then Players:GetPlayerByUserId(id) else nil) or Players:GetPlayers()[1]
			local run = player and RunService.GetRun(player)
			if not run then return nil end
			require(Services.TogetherService).DebugStep(run)
			local report = {}
			for _, member in run.players do
				table.insert(report, { userId = member.UserId, gate = RoomService.GetPlayerRoomIndex(run, member),
					gap = member:GetAttribute("CoopGap"), rear = member:GetAttribute("CoopRear"),
					pressure = member:GetAttribute("CoopPressure"), names = member:GetAttribute("CoopRearNames") })
			end
			return report
		end
		if command == "announce" then
			local player = Players:GetPlayers()[1]
			local run = player and RunService.GetRun(player)
			if not run then return false end
			require(Services.EntityService).DebugAnnounce(run)
			return true
		end
		if command == "coopPreviewFaint" then
			return require(script.Parent.CoopQA).PreviewFaint(assert(Players:GetPlayers()[1]))
		end
		if command == "coopSpectate" then
			local player = Players:GetPlayerByUserId(id)
			return player ~= nil and require(Services.ReviveService).DebugSpectate(player)
		end
		if command == "coopSpectateTarget" then
			local player = Players:GetPlayerByUserId(id.player)
			return player ~= nil and require(Services.ReviveService).DebugSelectTarget(player, id.target)
		end
		-- Co-op hooks select real clients by UserId and keep all normal server guards.
		if command == "coopEnter" then
			local group = {}
			for _, userId in id do
				local player = Players:GetPlayerByUserId(userId)
				if player then table.insert(group, player) end
			end
			return #RunService.EnterGroup(group)
		end
		if command == "coopFaint" then
			local player = Players:GetPlayerByUserId(id)
			if player then ExitService.Faint(player, "Studio co-op test") end
			return player ~= nil and player:GetAttribute("Downed") == true
		end
		if command == "coopHelp" then
			local helper, target = Players:GetPlayerByUserId(id.helper), Players:GetPlayerByUserId(id.target)
			return helper ~= nil and target ~= nil and require(Services.ReviveService).DebugHelp(helper, target, id.cancel)
		end
		if command == "coopTake" then
			local player = Players:GetPlayerByUserId(id.player)
			if not player then return false end
			local alreadyTaken = id.model:GetAttribute(`Taken_{player.UserId}`) == true
			require(Services.SuitcaseService).DebugTake(player, id.model)
			return not alreadyTaken and id.model:GetAttribute(`Taken_{player.UserId}`) == true
		end
		if command == "coopPickupTest" then return require(script.Parent.CoopQA).Pickup(id) end
		if command == "coopReviveTest" then
			local helper, target = Players:GetPlayerByUserId(id.helper), Players:GetPlayerByUserId(id.target)
			assert(helper and target, "Select two connected clients by UserId")
			return require(script.Parent.CoopQA).Revive(helper, target)
		end
		if command == "revampTest" then return require(script.Parent.RunRevampQA).Generation(n) end
		if command == "labMix" then return require(script.Parent.LabQA).Mix(n) end
		if command == "labLive" then return require(script.Parent.LabQA).Live() end
		if command == "labVisit" then return require(script.Parent.LabQA).Visit() end
		if command == "runCensus" then return require(script.Parent.RunRevampQA).Census(id, n) end
		if command == "pizzaScheduleTest" then return require(script.Parent.RunRevampQA).PizzaSchedule(id) end
		if command == "endlessTest" then return require(script.Parent.RunRevampQA).Endless(id) end
		if command == "adrenalineTest" then return require(script.Parent.AdrenalineQA).Integration() end
		if command == "wardIntegrationTest" then return require(script.Parent.WardQA).Integration() end
		if command == "auditVisit" then return require(script.Parent.WardQA).VisitAudit() end
		if command == "revampAdvance" then return require(script.Parent.RunRevampQA).Advance(Players:GetPlayers()[1], n or 20) end
		if command == "turnValve" then
			local player = Players:GetPlayers()[1]
			local run = player and RunService.GetRun(player)
			local Rooms = require(script.Parent.Parent.Services.RoomService)
			local room = run and Rooms.GetRoom(run, Rooms.GetCurrentDoor(run))
			return room ~= nil and require(script.Parent.Parent.Services.RunChallengeService).DebugTurnValve(player, room, tostring(id))
		end
		if command == "inspectionTerminal" then
			local player = Players:GetPlayers()[1]
			local run = player and RunService.GetRun(player)
			local room = run and RoomService.GetRoom(run, RoomService.GetCurrentDoor(run))
			return room ~= nil and require(Services.InspectionService).DebugAuthorize(player, room, tonumber(id) or 1)
		end
		if command == "wardControl" then
			local player = Players:GetPlayers()[1]
			local run = player and RunService.GetRun(player)
			local room = run and RoomService.GetRoom(run, RoomService.GetCurrentDoor(run))
			return room ~= nil and require(Services.WardService).DebugActivate(player, room, tonumber(id) or 1)
		end
		-- Every room that can have a wing gets one from now on (the bag of balls always draws red).
		if command == "forceWings" then
			local player = Players:GetPlayers()[1]
			local run = player and RunService.GetRun(player)
			if run and run.data.Wings then
				run.data.Wings.redBalls, run.data.Wings.blackBalls = 1000, 0
				return true
			end
			return false
		end
		-- The Queue appears in the first player's current room, n studs ahead of them (default 14).
		if command == "queueHere" then
			local player = Players:GetPlayers()[1]
			local run = player and RunService.GetRun(player)
			local room = run and RoomService.GetRoom(run, RoomService.GetCurrentDoor(run))
			return room ~= nil and require(Services.QueueService).DebugAppear(run, room, player, n or 14)
		end
		if command == "openDoor" then
			local player = Players:GetPlayers()[1]
			local run = player and RunService.GetRun(player)
			return run ~= nil and require(script.Parent.Parent.Services.RoomService).DebugOpenDoor(run, player)
		end
		if command == "revampTryDoor" then return require(script.Parent.RunRevampQA).TryChallengeDoor(Players:GetPlayers()[1]) end
		if command == "terminalTest" then return require(script.Parent.TerminalQA).Generation() end
		if command == "terminalGalleryTest" then return require(script.Parent.TerminalQA).Gallery() end
		if command == "terminalIntegrationTest" then return require(script.Parent.TerminalQA).Integration() end
		if command == "ghostGallery" then return require(script.Parent.GhostRevampQA).Gallery():GetFullName() end
		if command == "ghostAudit" then return require(script.Parent.GhostRevampQA).Audit() end
		if command == "ghostAuraTest" then return require(script.Parent.GhostRevampQA).Aura() end
		if command == "equipBestTest" then return HatchService.DebugTestEquipBest(Players:GetPlayers()[1]) end
		if command == "ghostRoamTest" then return require(script.Parent.GhostRevampQA).Roam() end
		if command == "shopTest" then
			local player = Players:GetPlayers()[1]
			return player and { HatchService.DebugTestShop(player), MonetizationService.DebugTestGrants() }
		end
		-- Reversible cell QA: use the live service state, including stored ghosts.
		if command == "cellSnapshot" then
			local player = Players:GetPlayers()[1]
			return player and HatchService.Export(player)
		elseif command == "cellRestore" then
			local player = Players:GetPlayers()[1]
			if player then
				HatchService.Import(player, id :: any)
				require(Services.Parent.Util.PerkEvents).Fire(player)
			end
			return true
		end
		if command == "create" then
			-- Optional Studio-only options make sector QA reproduce an exact start and seed.
			local options = if type(id) == "table" then id else {}
			local run = RunService.CreateDetached(options.startGate, options.seed)
			return run and run.id
		elseif command == "generate" then
			local run = RunService.GetRunById(id)
			if run then
				RoomService.GenerateUpTo(run, n or 10)
				return #run.rooms:GetChildren()
			end
		elseif command == "destroy" then
			local run = RunService.GetRunById(id)
			if run then
				RunService.DestroyDetached(run)
				return true
			end
		elseif command == "report" then
			return report()
		elseif command == "enter" then
			-- The first player into a run, as through the terminal gate.
			local player = Players:GetPlayers()[1]
			return player ~= nil and RunService.Enter(player, if type(id)=="number" then id else nil)
		elseif command == "finish" then
			-- The first player out of their run: "Extracted" or "Fainted".
			local player = Players:GetPlayers()[1]
			if player and RunService.GetRun(player) then
				RunService.End(player, (id :: any) or "Extracted", "left through RunTester")
				return true
			end
		elseif command == "deliver" then
			local player = Players:GetPlayers()[1]
			local suitcases = {}
			for rarity in string.gmatch(tostring(id or ""), "[^,]+") do
				table.insert(suitcases, { rarity = rarity, gate = 10 })
			end
			return player ~= nil and HatchService.Deliver(player, suitcases)
		elseif command == "grant" or command == "ungrant" then
			local player = Players:GetPlayers()[1]
			return player ~= nil and MonetizationService.DebugGrant(player, tostring(id), command == "grant")
		elseif command == "buy" then
			local player = Players:GetPlayers()[1]
			return player ~= nil and MonetizationService.DebugBuy(player, tostring(id))
		elseif command == "takeBattery" then
			local player = Players:GetPlayers()[1]
			if player then
				require(Services:WaitForChild("ItemService") :: ModuleScript).DebugTakeBattery(player, id :: any)
			end
			return true
		elseif command == "takeSuitcase" then
			local player = Players:GetPlayers()[1]
			if player then
				require(Services:WaitForChild("SuitcaseService") :: ModuleScript).DebugTake(player, id :: any)
				return true
			end
		elseif command == "resetProgress" then
			local player = Players:GetPlayers()[1]
			if player then
				ShopService.Import(player, { Miles = player:GetAttribute("Miles"), Upgrades = {} })
				local reset = MonetizationService.DebugResetPasses(player)
				-- Ghosts beyond the smaller cell go to storage.
				HatchService.Import(player, HatchService.Export(player))
				require(Services.Parent.Util.PerkEvents).Fire(player)
				return reset
			end
		elseif command == "dailySet" then
			-- The daily reward: id = streak (claims in a row), n = seconds since the last claim (-1: never).
			local player = Players:GetPlayers()[1]
			return player ~= nil and require(Services:WaitForChild("RetentionService") :: ModuleScript).DebugSet(player, id :: number, n or -1)
		elseif command == "faint" then
			local player = Players:GetPlayers()[1]
			if player then
				-- An optional reason (id) exercises a real cause, e.g. the one-time faint card.
				ExitService.Faint(player, if type(id) == "string" then id else "fainted through RunTester")
				return true
			end
		end
		return nil
	end
	hook.Parent = ServerStorage
end

function RunTester.Start() end

return RunTester
