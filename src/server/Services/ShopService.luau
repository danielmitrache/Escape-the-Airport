--!strict
-- The MILES DESK: Miles and the upgrades bought with them. The server owns the Player's Miles and
-- Upgrade_<Id> (level) attributes. Run upgrades are sold at the desk, base capacity at each cell.
-- DataService saves the balance and levels together with each player's profile.
-- Effects: FlashlightService and MalaiseService read the levels through this module; walking speed
-- goes through the SpeedBonus attribute and Util/Movement.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunServiceRoblox = game:GetService("RunService")
local TextChatService = game:GetService("TextChatService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = (require(Shared:WaitForChild("Config") :: ModuleScript) :: any).Shop
local AllConfig = require(Shared:WaitForChild("Config") :: ModuleScript) :: any
local PerkEvents = require(script.Parent.Parent.Util.PerkEvents) :: any
local Teleport = require(script.Parent.Parent.Util.Teleport)
local Movement = require(script.Parent.Parent:WaitForChild("Util"):WaitForChild("Movement") :: ModuleScript) :: any
local RunService = require(script.Parent:WaitForChild("RunService") :: ModuleScript) :: any
local Feedback = require(script.Parent.Parent:WaitForChild("Util"):WaitForChild("Feedback") :: ModuleScript) :: any
local Perks = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Perks") :: ModuleScript) :: any
local PIZZA_MAX: number = (require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Config") :: ModuleScript) :: any).Pizza.MaxCarried

local ShopService = {}

local products: { [string]: any } = {}
local Funnels = require(script.Parent.Parent.Util.AnalyticsFunnels)
-- When each player last took the "you can afford" nudge's GO to the desk (first-upgrade analytics).
local lastGo: { [Player]: number } = {}
local lastBuy: { [Player]: number } = {}
local cellProducts: { [string]: boolean } = {}

local function getLevel(player: Player, id: string): number
	return (player:GetAttribute(`Upgrade_{id}`) :: number?) or 0
end

-- The share an upgrade adds, e.g. 0.4 for two levels of +20%.
function ShopService.GetBonus(player: Player, id: string): number
	local product = products[id]
	return if product then getLevel(player, id) * product.PerLevel else 0
end

local function applyEffects(player: Player)
	player:SetAttribute("SpeedBonus", ShopService.GetBonus(player, "Speed"))
	Movement.Refresh(player)
end

local function isAtShop(player: Player, baseUpgrade: boolean): boolean
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local hangar = workspace:FindFirstChild("Hangar")
	local shop: Model?
	local distance = Config.MaxDistance
	if baseUpgrade then
		local index = player:GetAttribute("CellIndex")
		local cells = hangar and hangar:FindFirstChild("Cells")
		local cell = cells and index and cells:FindFirstChild(`Cell_{index}`)
		if not cell or cell:GetAttribute("OwnerUserId") ~= player.UserId then return false end
		shop = cell:FindFirstChild("UpgradeStation") :: Model?
		distance = Config.BaseMaxDistance
	else
		shop = hangar and hangar:FindFirstChild("Shop") :: Model?
	end
	local desk = shop and shop.PrimaryPart
	return root ~= nil and desk ~= nil and (root.Position - desk.Position).Magnitude <= distance
		and character:FindFirstChildOfClass("Humanoid") ~= nil
		and (character:FindFirstChildOfClass("Humanoid") :: Humanoid).Health > 0
end

local function onBuy(player: Player, id: unknown)
	local now = os.clock()
	if now - (lastBuy[player] or 0) < Config.BuyCooldown then
		return
	end
	lastBuy[player] = now
	if typeof(id) ~= "string" then
		return
	end
	local product = products[id]
	if not product or player:GetAttribute("DataLoaded") ~= true or player:GetAttribute("RunId") ~= nil then
		return
	end
	local tutorialStep = player:GetAttribute("TutorialStep")
	local required = if tutorialStep == "UpgradeBattery" then "Battery" elseif tutorialStep == "UpgradeMalaise" then "Malaise" else nil
	if required and id ~= required then
		Feedback.Send(player, "PurchaseFailed", { id = id, reason = "BUY THE HIGHLIGHTED TUTORIAL UPGRADE FIRST" })
		return
	end
	if not isAtShop(player, cellProducts[id] == true) then
		return
	end
	local bestGate = (player:GetAttribute("BestGate") :: number?) or 0
	if product.UnlockGate and bestGate < product.UnlockGate then
		Feedback.Send(player, "PurchaseFailed", { id = id, reason = `UNLOCKS AT GATE {product.UnlockGate}` })
		return
	end
	local level = getLevel(player, id)
	local price = product.Prices[level + 1]
	local miles = (player:GetAttribute("Miles") :: number?) or 0
	if not price then
		Feedback.Send(player, "PurchaseFailed", { id = id, reason = "MAX LEVEL" })
		return
	end
	if miles < price then
		Feedback.Send(player, "PurchaseFailed", { id = id, reason = `NEED ${math.ceil(price - miles)} MORE` })
		return
	end
	-- The player's first upgrade ever (every level still 0): analytics, with what it was, how many
	-- real runs they had started, and whether the "you can afford" nudge's GO had brought them here.
	local firstEver = true
	for otherId in products do
		if getLevel(player, otherId) > 0 then firstEver = false break end
	end
	player:SetAttribute("Miles", miles - price)
	player:SetAttribute(`Upgrade_{id}`, level + 1)
	if firstEver then
		local nudged = os.clock() - (lastGo[player] or -math.huge) < Config.NudgedWithinSeconds
		Funnels.Event(player, "FirstUpgrade", level + 1, {
			CustomField01 = id,
			CustomField02 = `Run{(player:GetAttribute("RealRuns") :: number?) or 0}`,
			CustomField03 = if nudged then "nudge" else "direct",
		})
	end
	Feedback.Send(player, "Purchase", { id = id, name = product.Name, level = level + 1, max = #product.Prices })
	applyEffects(player)
	if cellProducts[id] then PerkEvents.Fire(player) end
	print(`[ShopService] {player.Name} bought {id} level {level + 1} for {price} Miles`)
end

local function setupDebugCommand()
	if not RunServiceRoblox:IsStudio() then
		return
	end
	local command = Instance.new("TextChatCommand")
	command.Name = "MilesCommand"
	command.PrimaryAlias = Config.DebugCommand
	command.Triggered:Connect(function(source: TextSource, message: string)
		local player = Players:GetPlayerByUserId(source.UserId)
		local amount = tonumber(string.match(message, "%d+")) or 1000
		if player then
			player:SetAttribute("Miles", ((player:GetAttribute("Miles") :: number?) or 0) + amount)
			print(`[ShopService] debug: {player.Name} +{amount} Miles`)
		end
	end)
	command.Parent = TextChatService

	local reset = Instance.new("TextChatCommand")
	reset.Name = "ResetUpgradesCommand"
	reset.PrimaryAlias = "/resetupgrades"
	reset.Triggered:Connect(function(source: TextSource)
		local player = Players:GetPlayerByUserId(source.UserId)
		if not player or player:GetAttribute("DataLoaded") ~= true then return end
		if player:GetAttribute("RunId") ~= nil then
			warn("[ShopService] /resetupgrades: return to the hangar first")
			return
		end
		for id in products do
			player:SetAttribute(`Upgrade_{id}`, 0)
		end
		-- Clear any retired upgrade attributes left on the current player too.
		for attribute in player:GetAttributes() do
			if string.sub(attribute, 1, 8) == "Upgrade_" then
				player:SetAttribute(attribute, 0)
			end
		end
		applyEffects(player)
		PerkEvents.Fire(player)
		print(`[ShopService] {player.Name}: all upgrades reset to level 0 (Miles unchanged)`)
	end)
	reset.Parent = TextChatService

	local gateCommand = Instance.new("TextChatCommand")
	gateCommand.Name = "SetGateCommand"
	gateCommand.PrimaryAlias = "/setgate"
	gateCommand.Triggered:Connect(function(source: TextSource, message: string)
		local player = Players:GetPlayerByUserId(source.UserId)
		if not player or player:GetAttribute("DataLoaded") ~= true then return end
		if player:GetAttribute("RunId") ~= nil then
			warn("[ShopService] /setgate: return to the hangar first")
			return
		end
		local value = string.match(message, "^%S+%s+(%d+)%s*$")
		local gate = if value then tonumber(value) else nil
		if not gate or gate > 1000000 then
			warn("[ShopService] Usage: /setgate <gate>, e.g. /setgate 0, 20, 35, 60 or 90 (also sets terminal access)")
			return
		end
		-- Terminal access follows BestGate too.
		player:SetAttribute("BestGate", gate)
		player:SetAttribute("BestExtractionGate", gate)
		print(`[ShopService] {player.Name}: testing BestGate = {gate} (terminal access follows it)`)
	end)
	gateCommand.Parent = TextChatService

	-- Preview a hangar nudge right now (LobbyNudgesController): /nudge upgrade | friends | offer [productId]
	local nudge = Instance.new("TextChatCommand")
	nudge.Name = "NudgeCommand"
	nudge.PrimaryAlias = "/nudge"
	nudge.Triggered:Connect(function(source: TextSource, message: string)
		local player = Players:GetPlayerByUserId(source.UserId)
		if not player then return end
		local kind, id = string.match(message, "^%S+%s+(%a+)%s*(%S*)")
		if kind ~= "upgrade" and kind ~= "friends" and kind ~= "offer" then
			warn("[ShopService] Usage: /nudge upgrade | friends | offer [productId, e.g. MilesL, Revives3, NightVision]")
			return
		end
		Feedback.Send(player, "DebugNudge", { kind = kind, id = if id ~= "" then id else nil })
	end)
	nudge.Parent = TextChatService
end

-- Saving (DataService): Miles and upgrade levels as a plain table, and back.
function ShopService.Export(player: Player): any
	local upgrades = {}
	for id in products do
		upgrades[id] = getLevel(player, id)
	end
	return { Miles = (player:GetAttribute("Miles") :: number?) or 0, Upgrades = upgrades }
end

function ShopService.Import(player: Player, data: any)
	player:SetAttribute("Miles", data.Miles or 0)
	for id, product in products do
		local level = (data.Upgrades and data.Upgrades[id]) or 0
		player:SetAttribute(`Upgrade_{id}`, math.clamp(level, 0, #product.Prices))
	end
	applyEffects(player)
end

function ShopService.Init()
	local stations = require(script.Parent.Parent.Util.BaseUpgradeStations)
	for _, cell in workspace.Hangar.Cells:GetChildren() do
		if cell:IsA("Model") then stations.Build(cell) end
	end
	for _, product in Config.Products do
		products[product.Id] = product
	end
	for _, product in AllConfig.Cell.Upgrades do
		products[product.Id] = product
		cellProducts[product.Id] = true
	end
	local remote = (ReplicatedStorage:WaitForChild("Remotes") :: Folder):WaitForChild("BuyUpgrade") :: RemoteEvent
	remote.OnServerEvent:Connect(onBuy)
	-- GO on the "you can afford" nudge (LobbyNudgesController): only from the hangar, alive, out of
	-- the tutorial and not boarding; lands the player in front of the Upgrade Desk's counter.
	local go = (ReplicatedStorage:WaitForChild("Remotes") :: Folder):WaitForChild("GoToUpgradeDesk") :: RemoteEvent
	go.OnServerEvent:Connect(function(player: Player)
		local now = os.clock()
		if now - (lastGo[player] or 0) < AllConfig.LobbyNudges.TeleportCooldown then return end
		lastGo[player] = now
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local hangar = workspace:FindFirstChild("Hangar")
		local shop = hangar and hangar:FindFirstChild("Shop") :: Model?
		local counter = shop and shop.PrimaryPart
		if not character or not humanoid or humanoid.Health <= 0 or not counter
			or player:GetAttribute("DataLoaded") ~= true or player:GetAttribute("RunId") ~= nil
			or player:GetAttribute("BoardingTerminal") ~= nil or player:GetAttribute("TutorialStep") ~= "Done" then
			return
		end
		local front = counter.Position + counter.CFrame.LookVector * 6 + Vector3.new(0, 3, 0)
		Teleport.To(character, CFrame.lookAt(front, Vector3.new(counter.Position.X, front.Y, counter.Position.Z)))
	end)
	Players.PlayerRemoving:Connect(function(player: Player) lastGo[player] = nil end)
	local function onPlayerAdded(player: Player)
		player:SetAttribute("Miles", 0)
		for id in products do
			player:SetAttribute(`Upgrade_{id}`, 0)
		end
		applyEffects(player)
	end
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end
	Players.PlayerRemoving:Connect(function(player: Player)
		lastBuy[player] = nil
	end)
	-- Starting pizza: PACKED LUNCH (one slice per level) plus any perk that supplies some.
	RunService.OnPlayerEnteredRun(function(run, player: Player)
		if run.tutorial then
			return
		end
		local slices = math.min(Perks.Get(player, "StartPizza") + ShopService.GetBonus(player, "PackedLunch"), PIZZA_MAX)
		if slices > 0 then
			player:SetAttribute("PizzaCount", slices)
		end
	end)
	setupDebugCommand()
end

function ShopService.Start() end

return ShopService
