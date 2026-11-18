--!strict
-- Retention: the daily reward and the one-time favorite prompt.
--
-- Daily reward (Config.Daily): a claim every AvailableEvery seconds; more than BreakAfter seconds
-- after the last one and the streak starts again at day 1. Seven days repeat; day 7 gives a Legendary
-- suitcase, a Mythic one on every MythicEvery-th claim in a row. The server owns the streak (in the
-- profile: Daily = { Streak, LastClaim }), validates every claim and grants it; clients get
-- DailyStreak / DailyNextAt / DailyBreakAt (os.time) to draw the window.
--
-- Favorite prompt (Config.Favorite): once per player ever, after their first extraction with a
-- suitcase outside the tutorial, or else once they have played AfterPlaySeconds in total. The client
-- shows Roblox's prompt when the hangar is calm (FavoritePromptController) and reports the result.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RobloxRunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AllConfig = require(Shared:WaitForChild("Config") :: ModuleScript) :: any
local Config = AllConfig.Daily
local FavoriteConfig = AllConfig.Favorite
local CashPacks = require(Shared:WaitForChild("CashPacks") :: ModuleScript) :: any
local Economy = require(Shared:WaitForChild("Economy") :: ModuleScript) :: any
local Services = script.Parent
local DataService = require(Services:WaitForChild("DataService") :: ModuleScript) :: any
local MonetizationService = require(Services:WaitForChild("MonetizationService") :: ModuleScript) :: any
local HatchService = require(Services:WaitForChild("HatchService") :: ModuleScript) :: any
local RunService = require(Services:WaitForChild("RunService") :: ModuleScript) :: any
local Feedback = require(Services.Parent.Util.Feedback) :: any
local Funnels = require(Services.Parent.Util.AnalyticsFunnels) :: any

local RetentionService = {}
local lastClaimTry: { [Player]: number } = {}
local PLAY_TICK = 15

------------------------------------------------------------------ daily reward
local function dailyOf(data: any): any
	data.Daily = data.Daily or { Streak = 0, LastClaim = 0 }
	data.Daily.Streak = data.Daily.Streak or 0
	data.Daily.LastClaim = data.Daily.LastClaim or 0
	return data.Daily
end

-- Claims in a row as things stand now: a window missed by more than BreakAfter breaks the streak.
local function streakNow(daily: any, now: number): number
	if daily.LastClaim > 0 and now - daily.LastClaim > Config.BreakAfter then return 0 end
	return daily.Streak
end

-- What the claim after `streak` claims in a row gives (a copy of Config.Daily.Days[day], plus Day).
function RetentionService.RewardFor(streak: number): any
	local day = streak % #Config.Days + 1
	local reward = table.clone(Config.Days[day])
	if reward.Kind == "Suitcase" and day == #Config.Days and (streak + 1) % Config.MythicEvery == 0 then
		reward.Rarity = "Mythic"
	end
	reward.Day = day
	return reward
end

local function publish(player: Player, data: any)
	local daily = dailyOf(data)
	local now = os.time()
	local streak = streakNow(daily, now)
	local waiting = streak > 0 and now - daily.LastClaim < Config.AvailableEvery
	player:SetAttribute("DailyStreak", streak)
	player:SetAttribute("DailyNextAt", if waiting then daily.LastClaim + Config.AvailableEvery else 0)
	player:SetAttribute("DailyBreakAt", if streak > 0 then daily.LastClaim + Config.BreakAfter else 0)
end

-- Gives a reward; returns whether it was given and the line to show.
local function give(player: Player, reward: any): (boolean, string)
	if reward.Kind == "Cash" then
		local amount = math.max(reward.Min, math.floor(CashPacks.Rate(player) * reward.Minutes * 60))
		return MonetizationService.GrantReward(player, { Miles = amount }), `+{Economy.FormatCash(amount)}`
	elseif reward.Kind == "Revive" then
		local count = reward.Count or 1
		return MonetizationService.GrantReward(player, { Revive = count }), `+{count} {if count == 1 then "REVIVE" else "REVIVES"}`
	elseif reward.Kind == "Boost" then
		return MonetizationService.GrantReward(player, { Boost = reward.Boost }), `2× CASH FOR {reward.Minutes} MINUTES`
	elseif reward.Kind == "Suitcase" then
		local gate = math.max(1, (player:GetAttribute("BestGate") :: number?) or 1)
		local delivered = HatchService.Deliver(player, { { rarity = reward.Rarity, gate = gate } })
		return delivered > 0, `{string.upper(reward.Rarity)} SUITCASE`
	end
	return false, ""
end

local function claim(player: Player)
	local clock = os.clock()
	if clock - (lastClaimTry[player] or 0) < 1 then return end
	lastClaimTry[player] = clock
	if player:GetAttribute("DataLoaded") ~= true or player:GetAttribute("RunId") ~= nil
		or player:GetAttribute("TutorialStep") ~= "Done" then return end
	local profile = DataService.GetProfile(player)
	if not profile then return end
	local data = profile.Data
	local daily = dailyOf(data)
	local now = os.time()
	local streak = streakNow(daily, now)
	if streak > 0 and now - daily.LastClaim < Config.AvailableEvery then
		publish(player, data)
		return
	end
	local reward = RetentionService.RewardFor(streak)
	-- Recorded before the grant (which never yields), and put back if it could not be given.
	local before = { Streak = daily.Streak, LastClaim = daily.LastClaim }
	daily.Streak, daily.LastClaim = streak + 1, now
	local given, text = give(player, reward)
	if not given then
		daily.Streak, daily.LastClaim = before.Streak, before.LastClaim
		Feedback.Send(player, "PurchaseFailed", { reason = "YOUR REWARD COULD NOT BE GIVEN, TRY AGAIN" })
		publish(player, data)
		return
	end
	publish(player, data)
	Feedback.Send(player, "DailyClaimed", { day = reward.Day, streak = daily.Streak, text = text, kind = reward.Kind, rarity = reward.Rarity })
	Funnels.Event(player, "DailyClaim", 1, { CustomField01 = `Day{reward.Day}`, CustomField02 = `Week{math.min(5, (daily.Streak - 1) // #Config.Days + 1)}` })
	print(`[RetentionService] {player.Name}: daily day {reward.Day} (streak {daily.Streak}): {text}`)
end

------------------------------------------------------------------ favorite prompt
local function promptFavorite(player: Player, why: string, force: boolean?)
	local profile = DataService.GetProfile(player)
	if not profile then return end
	if profile.Data.FavoritePrompted and not force then return end
	profile.Data.FavoritePrompted = true
	Feedback.Send(player, "PromptFavorite", {})
	Funnels.Event(player, "FavoritePromptShown", 1, { CustomField01 = why })
end

-- Studio / RunTester: set the streak and how long ago the last claim was, then publish it.
function RetentionService.DebugSet(player: Player, streak: number, secondsAgo: number): boolean
	local profile = DataService.GetProfile(player)
	if not profile then return false end
	local daily = dailyOf(profile.Data)
	daily.Streak = streak
	daily.LastClaim = if secondsAgo < 0 then 0 else os.time() - secondsAgo
	publish(player, profile.Data)
	return true
end

------------------------------------------------------------------ Studio commands
local function studioCommands()
	if not RobloxRunService:IsStudio() then return end
	local command = Instance.new("TextChatCommand")
	command.Name, command.PrimaryAlias = "DailyCommand", "/daily"
	command.Triggered:Connect(function(source: TextSource, message: string)
		local player = Players:GetPlayerByUserId(source.UserId)
		local profile = player and DataService.GetProfile(player)
		if not player or not profile then return end
		local daily = dailyOf(profile.Data)
		local action, value = string.match(message, "^%S+%s+(%a+)%s*(%d*)")
		if action == "reset" then
			daily.Streak, daily.LastClaim = 0, 0
		elseif action == "ready" then
			-- The next reward can be claimed now, keeping the streak.
			daily.LastClaim = os.time() - Config.AvailableEvery
		elseif action == "day" and tonumber(value) then
			-- The next claim is that day (1-28), claimable now.
			daily.Streak = math.clamp(tonumber(value) :: number, 1, 28) - 1
			daily.LastClaim = if daily.Streak > 0 then os.time() - Config.AvailableEvery else 0
		elseif action == "break" then
			daily.LastClaim = os.time() - Config.BreakAfter - 60
		else
			warn("[RetentionService] Usage: /daily reset | ready | day <1-28> | break")
			return
		end
		publish(player, profile.Data)
		print(`[RetentionService] {player.Name}: /daily {action} {value} -> streak {daily.Streak}`)
	end)
	command.Parent = game:GetService("TextChatService")
	local favorite = Instance.new("TextChatCommand")
	favorite.Name, favorite.PrimaryAlias = "FavoriteCommand", "/favorite"
	favorite.Triggered:Connect(function(source: TextSource)
		local player = Players:GetPlayerByUserId(source.UserId)
		if player then promptFavorite(player, "Studio", true) end
	end)
	favorite.Parent = game:GetService("TextChatService")
end

function RetentionService.Init()
	DataService.OnLoaded(function(player: Player, profile: any)
		publish(player, profile.Data)
	end)
	local remotes = ReplicatedStorage:WaitForChild("Remotes") :: Folder
	local claimRemote = remotes:WaitForChild("ClaimDaily") :: RemoteEvent
	claimRemote.OnServerEvent:Connect(claim)
	local result = remotes:WaitForChild("FavoriteResult") :: RemoteEvent
	result.OnServerEvent:Connect(function(player: Player, value: unknown)
		if typeof(value) ~= "string" then return end
		Funnels.Event(player, "FavoritePromptResult", 1, { CustomField01 = string.sub(value, 1, 24) })
	end)
	-- The first extraction with a suitcase outside the tutorial: a good moment to ask.
	RunService.OnPlayerLeftRun(function(run: any, player: Player, kind: string)
		if run.tutorial or kind ~= "Extracted" then return end
		if ((player:GetAttribute("LastRunSuitcases") :: number?) or 0) > 0 then
			promptFavorite(player, "FirstExtraction")
		end
	end)
	-- Total play time, for the fallback (and kept for later use).
	task.spawn(function()
		while true do
			task.wait(PLAY_TICK)
			for _, player in Players:GetPlayers() do
				local profile = player:GetAttribute("DataLoaded") == true and DataService.GetProfile(player)
				if profile then
					profile.Data.PlaySeconds = (profile.Data.PlaySeconds or 0) + PLAY_TICK
					if not profile.Data.FavoritePrompted and profile.Data.PlaySeconds >= FavoriteConfig.AfterPlaySeconds
						and player:GetAttribute("RunId") == nil and player:GetAttribute("TutorialStep") == "Done" then
						promptFavorite(player, "Playtime")
					end
				end
			end
		end
	end)
	Players.PlayerRemoving:Connect(function(player: Player) lastClaimTry[player] = nil end)
	studioCommands()
end

function RetentionService.Start() end
return RetentionService
