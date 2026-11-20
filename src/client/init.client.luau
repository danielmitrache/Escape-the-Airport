--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config") :: ModuleScript) :: any
local Controllers = script:WaitForChild("Controllers")

local function load(name: string): any
	return require(Controllers:WaitForChild(name) :: ModuleScript) :: any
end

local controllers = {
	load("FeedbackController"),
	load("BoardUIController"),
	load("ExitFadeController"),
	load("AtmosphereController"),
	load("DistrictController"),
	load("InspectionController"),
	load("WardController"),
	load("MainTerminalController"),
	load("ClosedCircuitController"),
	load("BlindSpotController"),
	load("ToolbeltController"),
	load("AdrenalineController"),
	load("PurgeController"),
	load("LabController"),
	load("ConveyorController"),
	load("AnnouncementController"),
	load("AnnouncementTeachController"),
	load("KeycardController"),
	load("DoorController"),
	load("MalaiseController"),
	load("TogetherController"),
	load("FlashlightController"),
	load("GasBeamController"),
	load("SeatController"),
	load("PizzaController"),
	load("PersonalPickupController"),
	load("CleanerController"),
	load("MimicController"),
	load("LockerController"),
	load("HangarController"),
	load("OfflineReminderController"),
	load("OfflineMilesController"),
	load("DailyRewardController"),
	load("FavoritePromptController"),
	load("LobbyNudgesController"),
	load("PartyController"),
	load("TerminalController"),
	load("PlayController"),
	load("BoardingController"),
	load("SuitcaseController"),
	load("HatchController"),
	load("ShopController"),
	load("BaseUpgradeController"),
	load("RegistryController"),
	load("GhostChoiceController"),
	load("GhostBuyerController"),
	load("RackFullController"),
	load("ItemShopController"),
	load("GhostsController"),
	load("SecondWindController"),
	load("FaintCardController"),
	load("CoopReviveController"),
	load("SpectateController"),
	load("KeycardXrayController"),
	load("PizzaXrayController"),
	load("HangarMenuController"),
	load("NametagController"),
	load("AuraController"),
	load("SoundCueController"),
	load("TutorialController"),
	load("NewPlayerAssistController"),
	load("MenuMouseController"),
	load("CameraFeelController"),
	load("HudChipController"),
	load("RunHudController"),
	load("UIPolishController"),
	load("LeaderboardController"),
	load("NpcController"),
	load("MobileLayoutController"),
	load("GamepadController"),
	load("UIStyleController"),
	load("GhostPreviewController"),
}
-- The Queue (M8); off with Config.Queue.Enabled.
if Config.Queue.Enabled then
	table.insert(controllers, load("QueueController"))
end

for _, controller in controllers do
	controller.Start()
end
