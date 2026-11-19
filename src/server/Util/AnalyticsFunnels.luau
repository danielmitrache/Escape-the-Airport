--!strict
-- Only server-validated milestones are sent. Roblox deduplicates onboarding across visits.
local Analytics = game:GetService("AnalyticsService")
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local Config = require(game:GetService("ReplicatedStorage").Shared.Config).Analytics
local Funnels = {}

-- Keyed by the step reached; the name says what was just done. Renumbered on 2026-11-19 (no
-- upgrade lessons or hangar explanations any more): compare the funnel by date from then on.
local onboarding = {
	Terminal = {1, "Tutorial started"}, Door1 = {2, "Entered tutorial run"},
	Flashlight = {3, "Opened first door"}, PizzaPickup = {4, "Used flashlight"},
	PizzaEat = {5, "Picked up pizza"}, Door2 = {6, "Ate pizza"},
	Keycard = {7, "Entered staff room"}, Suitcase = {8, "Found keycard"},
	Door3 = {9, "Collected suitcase"}, Exit = {10, "Unlocked exit route"},
	Hatch = {11, "Extracted with suitcase"}, Release = {12, "Started hatching"},
	NextRun = {13, "Released first ghost"}, Done = {14, "Tutorial completed"},
	-- After the tutorial: the first run of their own (solo or with friends). FirstRealRun below.
	FirstRealRun = {15, "Started first real run"},
	-- In that first real run, then the next real runs (FunnelService; the first three are assisted).
	FirstRunDoor = {16, "First real run: opened a door"},
	FirstRunSuitcase = {17, "First real run: picked up a suitcase"},
	FirstRunExtract = {18, "First real run: extracted with loot"},
	SecondRealRun = {19, "Started second real run"},
	ThirdRealRun = {20, "Started third real run"},
	FourthRealRun = {21, "Started fourth real run"},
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

-- The player's first run outside the tutorial, solo or with a party; called once per player ever.
-- Only a completed tutorial continues the onboarding funnel: logging its last step after a skip would mark
-- every tutorial step as done. Everyone also gets a custom event, broken down by how the tutorial
-- ended (completed / skipped / legacy for profiles from before it was kept) and by solo / party.
function Funnels.FirstRealRun(player: Player, outcome: string, groupSize: number)
	if outcome == "completed" then Funnels.Onboarding(player, "FirstRealRun") end
	local fields = {
		CustomField01 = if outcome == "" then "legacy" else outcome,
		CustomField02 = if groupSize > 1 then "party" else "solo",
	}
	send(function() Analytics:LogCustomEvent(player, "FirstRealRun", 1, fields) end)
end

-- A plain custom event (retention: daily claims, the favorite prompt). Nothing is sent from Studio.
function Funnels.Event(player: Player, name: string, value: number, fields: { [string]: string }?)
	send(function() Analytics:LogCustomEvent(player, name, value, fields) end)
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
