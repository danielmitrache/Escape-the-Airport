--!strict
-- Getting back up after fainting, where it happened, with everything carried. Two ways:
--   GUARDIAN ANGEL (pass): Perks Revives free revives per run, used at once;
--   SECOND WIND (product): a revive token, bought ahead or on the spot.
-- With neither, the player is down for DownedSeconds (Downed = true, frozen) with SECOND WIND on
-- offer (Feedback "Downed"); if a token arrives in time they get up, otherwise the run ends.
-- Getting up: Malaise to ReviveMalaise and ReviveShieldSeconds in which nothing makes them faint.

local MarketplaceService = game:GetService("MarketplaceService")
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
-- REVIVE pressed while down: the clock stops (left: the seconds it had) while the purchase window is
-- open, and for a while after a purchase, for the receipt. It never stops for longer than CHECKOUT_MAX.
type Checkout = { left: number, since: number, receiptBy: number? }
local checkouts: { [Player]: Checkout } = {}
local CHECKOUT_MAX = 120
local RECEIPT_WAIT = 20

local function secondWindId(): number
	for _, entry in Config.Products do
		if entry.Id == "SecondWind" then
			return entry.ProductId or 0
		end
	end
	return 0
end

local function setFrozen(player: Player, frozen: boolean)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		root.Anchored = frozen
	end
end

local function getUp(player: Player, how: string)
	checkouts[player] = nil
	player:SetAttribute("DownedUntil", nil)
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
	player:SetAttribute("DownedUntil", deadline)
	Feedback.Send(player, "Downed", { deadline = deadline, reason = reason })
	gaveUp[player] = nil
	checkouts[player] = nil
	task.spawn(function()
		while player.Parent and player:GetAttribute("Downed") == true and not gaveUp[player] do
			local now = workspace:GetServerTimeNow()
			local checkout = checkouts[player]
			if checkout then
				-- Stopped: the deadline moves with the clock.
				deadline = now + checkout.left
				player:SetAttribute("DownedUntil", deadline)
				if now - checkout.since > CHECKOUT_MAX or (checkout.receiptBy and now > checkout.receiptBy) then
					checkouts[player] = nil
					Feedback.Send(player, "Downed", { deadline = deadline, reason = reason })
				end
			elseif now >= deadline then
				break
			end
			task.wait(0.2)
		end
		gaveUp[player] = nil
		checkouts[player] = nil
		player:SetAttribute("DownedUntil", nil)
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
	-- REVIVE on the faint screen: the server opens the purchase window, and stops the clock meanwhile.
	local buy = (ReplicatedStorage:WaitForChild("Remotes") :: Folder):WaitForChild("BuySecondWind") :: RemoteEvent
	buy.OnServerEvent:Connect(function(player: Player)
		local id = secondWindId()
		if player:GetAttribute("Downed") ~= true or checkouts[player] or id <= 0 or not RunService.GetRun(player) then
			return
		end
		local now = workspace:GetServerTimeNow()
		local deadline = (player:GetAttribute("DownedUntil") :: number?) or (now + 3)
		checkouts[player] = { left = math.max(3, deadline - now), since = now }
		Feedback.Send(player, "DownedPaused", {})
		local ok = pcall(MarketplaceService.PromptProductPurchase, MarketplaceService, player, id)
		if not ok then
			checkouts[player] = nil
		end
	end)
	MarketplaceService.PromptProductPurchaseFinished:Connect(function(userId: number, productId: number, purchased: boolean)
		local player = Players:GetPlayerByUserId(userId)
		local checkout = player and checkouts[player]
		if not player or not checkout or productId ~= secondWindId() then
			return
		end
		if purchased then
			-- Still stopped until the receipt gets them up (or RECEIPT_WAIT runs out).
			checkout.receiptBy = workspace:GetServerTimeNow() + RECEIPT_WAIT
		else
			-- Closed without buying: the clock runs again from where it stopped.
			checkout.receiptBy = workspace:GetServerTimeNow()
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
		checkouts[player] = nil
	end)
end

function ReviveService.Start() end

return ReviveService
