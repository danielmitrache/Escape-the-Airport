--!strict
-- Getting back up after fainting, where it happened, with everything carried. Two ways:
--   GUARDIAN ANGEL (pass): Perks Revives free revives per run, used at once;
--   SECOND WIND (product): a revive token, bought ahead or on the spot.
-- With neither, the player is down for DownedSeconds (Downed = true, frozen) with SECOND WIND on
-- offer (Feedback "Downed"); if a token arrives in time they get up, otherwise the run ends.
-- Getting up: Malaise to ReviveMalaise and ReviveShieldSeconds in which nothing makes them faint.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AllConfig = require(Shared:WaitForChild("Config") :: ModuleScript) :: any
local Config = AllConfig.Monetization
local Perks = require(Shared:WaitForChild("Perks") :: ModuleScript) :: any
local Services = script.Parent
local RunService = require(Services:WaitForChild("RunService") :: ModuleScript) :: any
local ExitService = require(Services:WaitForChild("ExitService") :: ModuleScript) :: any
local MalaiseService = require(Services:WaitForChild("MalaiseService") :: ModuleScript) :: any
local MonetizationService = require(Services:WaitForChild("MonetizationService") :: ModuleScript) :: any
local Feedback = require(Services.Parent:WaitForChild("Util"):WaitForChild("Feedback") :: ModuleScript) :: any

local ReviveService = {}

-- Free revives used in the current run, and players who gave up while down.
local used: { [Player]: number } = {}
local gaveUp: { [Player]: boolean } = {}

local function setFrozen(player: Player, frozen: boolean)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		root.Anchored = frozen
	end
end

local function getUp(player: Player, how: string)
	player:SetAttribute("Downed", nil)
	setFrozen(player, false)
	MalaiseService.Set(player, Config.ReviveMalaise)
	player:SetAttribute("ReviveShieldUntil", workspace:GetServerTimeNow() + Config.ReviveShieldSeconds)
	Feedback.Send(player, "Revived", { how = how, shield = Config.ReviveShieldSeconds })
	print(`[ReviveService] {player.Name} got back up ({how})`)
end

local function intercept(player: Player, reason: string): boolean
	local run = RunService.GetRun(player)
	if not run or run.tutorial then
		return false
	end
	local free = Perks.Get(player, "Revives") - (used[player] or 0)
	if free > 0 then
		used[player] = (used[player] or 0) + 1
		getUp(player, "GuardianAngel")
		return true
	end
	if MonetizationService.UseReviveToken(player) then
		getUp(player, "SecondWind")
		return true
	end
	-- Down, with a few seconds to buy SECOND WIND.
	player:SetAttribute("Downed", true)
	setFrozen(player, true)
	local deadline = workspace:GetServerTimeNow() + Config.DownedSeconds
	Feedback.Send(player, "Downed", { deadline = deadline, reason = reason })
	gaveUp[player] = nil
	task.spawn(function()
		while
			player.Parent
			and player:GetAttribute("Downed") == true
			and not gaveUp[player]
			and workspace:GetServerTimeNow() < deadline
		do
			task.wait(0.2)
		end
		gaveUp[player] = nil
		if player.Parent and player:GetAttribute("Downed") == true then
			player:SetAttribute("Downed", nil)
			setFrozen(player, false)
			ExitService.EndFaint(player, reason)
		end
	end)
	return true
end

-- A token bought while down gets the player up at once; bought any other time, it waits for the
-- next faint.
local function onReviveBought(player: Player)
	if player:GetAttribute("Downed") == true and RunService.GetRun(player) and MonetizationService.UseReviveToken(player) then
		getUp(player, "SecondWind")
	end
end

function ReviveService.Init()
	ExitService.SetFaintInterceptor(intercept)
	MonetizationService.OnReviveBought(onReviveBought)
	-- GIVE UP on the SECOND WIND window: no need to wait out the seconds.
	local remote = (ReplicatedStorage:WaitForChild("Remotes") :: Folder):WaitForChild("GiveUp") :: RemoteEvent
	remote.OnServerEvent:Connect(function(player: Player)
		if player:GetAttribute("Downed") == true then
			gaveUp[player] = true
		end
	end)
	RunService.OnPlayerEnteredRun(function(_run, player: Player)
		used[player] = 0
		player:SetAttribute("Downed", nil)
		player:SetAttribute("ReviveShieldUntil", nil)
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		used[player] = nil
		gaveUp[player] = nil
	end)
end

function ReviveService.Start() end

return ReviveService
