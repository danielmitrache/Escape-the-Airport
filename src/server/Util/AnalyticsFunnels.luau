--!strict
-- Only server-validated milestones are sent. Roblox deduplicates onboarding across visits.
local Analytics = game:GetService("AnalyticsService")
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local Config = require(game:GetService("ReplicatedStorage").Shared.Config).Analytics
local Funnels = {}

local onboarding = {
	Terminal = {1, "Tutorial started"}, Door1 = {2, "Entered tutorial terminal"},
	Flashlight = {3, "Opened first door"}, PizzaPickup = {4, "Used flashlight"},
	PizzaEat = {5, "Picked up pizza"}, Door2 = {6, "Ate pizza"},
	Keycard = {7, "Entered staff room"}, Suitcase = {8, "Found keycard"},
	Door3 = {9, "Collected suitcase"}, Exit = {10, "Unlocked exit route"},
	UpgradeBattery = {11, "Extracted with suitcase"}, UpgradeMalaise = {12, "Bought battery upgrade"},
	Hatch = {13, "Bought malaise upgrade"}, Release = {14, "Started hatching"},
	FirstDoor = {15, "Released first ghost"}, Income = {16, "Learned terminal entry"},
	UpgradeShop = {17, "Learned ghost income"}, OtherDoors = {18, "Learned run upgrades"},
	Collection = {19, "Learned rarity progression"}, Done = {20, "Tutorial completed"},
}
local seen: { [Player]: { [string]: boolean } } = {}

local function send(callback: () -> ())
	if not Config.Enabled or RunService:IsStudio() then return end
	task.spawn(function()
		local ok, failure = pcall(callback)
		if not ok then warn(`[AnalyticsFunnels] {failure}`) end
	end)
end

function Funnels.Onboarding(player: Player, step: string)
	local milestone = onboarding[step]
	if not milestone then return end
	local steps = seen[player] or {}
	seen[player] = steps
	if steps[step] then return end
	steps[step] = true
	send(function() Analytics:LogOnboardingFunnelStepEvent(player, milestone[1], milestone[2]) end)
end

function Funnels.Skipped(player: Player, step: string)
	-- Logging the last onboarding step here would falsely complete every earlier step.
	send(function() Analytics:LogCustomEvent(player, "TutorialSkipped", 1, { CustomField01 = step }) end)
end

function Funnels.RunStep(player: Player, run: any, step: number)
	if run.tutorial then return end
	local state = run.data.Analytics
	if not state then
		state = { Session = HttpService:GenerateGUID(false), Seen = {} }
		run.data.Analytics = state
	end
	local reached = state.Seen[player] or {}
	state.Seen[player] = reached
	if reached[step] then return end
	reached[step] = true
	local names = { "Entered terminal", "Opened first door", "Collected suitcase", "Extracted with loot" }
	send(function() Analytics:LogFunnelStepEvent(player, Config.RunFunnelName, state.Session, step, names[step]) end)
end

Players.PlayerRemoving:Connect(function(player) seen[player] = nil end)
return Funnels
