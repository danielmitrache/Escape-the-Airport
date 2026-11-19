--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config") :: ModuleScript) :: any
local Services = script:WaitForChild("Services")

local function load(name: string): any
	return require(Services:WaitForChild(name) :: ModuleScript) :: any
end

-- Init order is also the order of the per-run and per-room callbacks.
local services = {
	load("RoomService"),
	load("RunService"),
	load("RunChallengeService"),
	load("InspectionService"),
	load("WardService"),
	load("BoardService"),
	load("ExitService"),
	load("PowerService"),
	-- After the ward's mechanisms (WardService) mark their rooms, before The Queue picks its own.
	load("PurgeService"),
	load("FlashlightService"),
	load("MalaiseService"),
	load("TogetherService"),
	-- KeycardService, then SuitcaseService, then ItemService: keycards, then suitcases claim their
	-- points before batteries are placed.
	load("KeycardService"),
	load("SuitcaseService"),
	load("CarouselService"),
	load("MimicService"),
	load("LabService"),
	load("ItemService"),
	load("CleanerService"),
	-- CLOSED CIRCUIT's shadow. It picks its rooms before The Queue, which skips rooms marked BlindSpot.
	load("BlindSpotService"),
	load("WingService"),
	load("EntityService"),
	load("DelaySlipService"),
	load("SeatService"),
	load("HangarService"),
	load("PartyService"),
	load("TerminalService"),
	load("HatchService"),
	load("ShopService"),
	load("AdrenalineService"),
	load("GhostBuyerService"),
	load("RecordService"),
	load("TutorialService"),
	load("NewPlayerAssistService"),
	load("FunnelService"),
	load("DataService"),
	-- Robux and pass toggles, once profiles exist.
	load("MonetizationService"),
	load("RetentionService"),
	load("GroupRewardService"),
	load("PassToggleService"),
	load("ReviveService"),
	load("SpectateViewService"),
	load("LeaderboardService"),
	load("NpcService"),
}
-- The Queue (M8); off with Config.Queue.Enabled.
if Config.Queue.Enabled then
	table.insert(services, load("QueueService"))
end
-- Developer command: Studio testers and the experience owner.
table.insert(services, require(script.Debug.GodCommand))
-- Developer command: /newplayer makes your profile a first-time player's (backup kept; /newplayer restore).
table.insert(services, require(script.Debug.NewPlayerCommand))
-- Studio-only test hook; it does nothing outside Studio.
table.insert(services, require(script:WaitForChild("Debug"):WaitForChild("RunTester") :: ModuleScript) :: any)

-- Fixes to the authored ward models, before RoomService reads the templates.
require(script:WaitForChild("Util"):WaitForChild("WardFixes") :: ModuleScript).Apply()
require(script:WaitForChild("Util"):WaitForChild("WardDressing") :: ModuleScript).Apply()
require(script:WaitForChild("Util"):WaitForChild("MainTerminalDressing") :: ModuleScript).Apply()

for _, service in services do
	service.Init()
end

for _, service in services do
	service.Start()
end
