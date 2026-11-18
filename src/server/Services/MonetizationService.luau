--!strict
-- Robux. Game passes (Pass_<Id> on the Player, checked when they join and when bought in game),
-- developer products (granted in ProcessReceipt) and timed boosts (Boost_<Id> = the server time
-- they end, kept in the profile, so they keep running while the player is away).
--
-- A purchase is granted once and never lost: the receipt id goes into the profile with what it
-- gave, and Roblox is told "granted" only after a save that holds it. A receipt seen again (a
-- retry) is not granted again; until the save, Roblox keeps retrying.
--
-- Studio only: "/grant <PassId>", "/ungrant <PassId>" and "/buy <ProductId>" in chat, for testing
-- before the products exist (their ids are 0 in Config.Monetization).

local HttpService = game:GetService("HttpService")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunServiceRoblox = game:GetService("RunService")
local TextChatService = game:GetService("TextChatService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AllConfig = require(Shared:WaitForChild("Config") :: ModuleScript) :: any
local Config = AllConfig.Monetization
local Services = script.Parent
local DataService = require(Services:WaitForChild("DataService") :: ModuleScript) :: any
local HatchService = require(Services:WaitForChild("HatchService") :: ModuleScript) :: any
local Util = Services.Parent:WaitForChild("Util")
local Feedback = require(Util:WaitForChild("Feedback") :: ModuleScript) :: any
local PerkEvents = require(Util:WaitForChild("PerkEvents") :: ModuleScript) :: any
local OfflineMiles = require(Util.OfflineMiles)
local CashPacks = require(Shared:WaitForChild("CashPacks") :: ModuleScript)
local PassOwnership = require(Util.PassOwnership)

local MonetizationService = {}

local passesById: { [string]: any } = {}
local passesByGamePass: { [number]: any } = {}
local productsById: { [string]: any } = {}
local productsByProductId: { [number]: any } = {}
local reviveCallbacks: { (player: Player) -> () } = {}
local offlineCheckouts: { [Player]: { Id: string, Previous: any } } = {}
local cashCheckouts: { [Player]: { Id: string, QuoteId: string } } = {}
local lastCashRequest: { [Player]: number } = {}

local function now(): number
	return workspace:GetServerTimeNow()
end

local function addMiles(player: Player, amount: number)
	player:SetAttribute("Miles", ((player:GetAttribute("Miles") :: number?) or 0) + amount)
end

local function publishCashQuotes(player: Player, data: any)
	for _, product in Config.Products do
		if product.Grant.ProductionCash then
			local quote = data.CashPackQuotes and data.CashPackQuotes[product.Id]
			player:SetAttribute(`CashQuote_{product.Id}`, if quote then quote.Amount else nil)
		end
	end
end

local function cancelCashCheckout(player: Player, profile: any, checkout: any)
	if cashCheckouts[player] ~= checkout then return end
	local quotes = profile.Data.CashPackQuotes
	local quote = quotes and quotes[checkout.Id]
	if quote and quote.Id == checkout.QuoteId then quotes[checkout.Id] = nil end
	cashCheckouts[player] = nil
	player:SetAttribute("CashPackBusy", nil)
	publishCashQuotes(player, profile.Data)
end

local function buyCashPack(player: Player, id: unknown, shownAmount: unknown)
	if typeof(id) ~= "string" or typeof(shownAmount) ~= "number" or cashCheckouts[player] then return end
	local time = os.clock()
	if time - (lastCashRequest[player] or -math.huge) < 0.5 then return end
	lastCashRequest[player] = time
	local product = productsById[id]
	local profile = DataService.GetProfile(player)
	if not product or not product.Grant.ProductionCash or product.ProductId <= 0
		or not profile or not profile:IsActive() or player:GetAttribute("DataLoaded") ~= true then return end
	local data = profile.Data
	data.CashPackQuotes = data.CashPackQuotes or {}
	local quote = data.CashPackQuotes[id]
	local amount = if quote then quote.Amount else CashPacks.Amount(product, CashPacks.Rate(player))
	if amount <= 0 or shownAmount ~= amount then
		Feedback.Send(player, "PurchaseFailed", { reason = "Your income changed. Check the cash amount and try again." })
		return
	end
	if not quote then
		quote = { Id = HttpService:GenerateGUID(false), Amount = amount }
		data.CashPackQuotes[id] = quote
	end
	local checkout = { Id = id, QuoteId = quote.Id }
	cashCheckouts[player] = checkout
	player:SetAttribute("CashPackBusy", true)
	publishCashQuotes(player, data)
	-- Save the offered amount before Roblox can charge the player.
	profile:Save()
	local deadline = os.clock() + 15
	while profile:IsActive() and player.Parent == Players and os.clock() < deadline do
		if cashCheckouts[player] ~= checkout then return end
		local saved = profile.LastSavedData.CashPackQuotes
		local savedQuote = saved and saved[id]
		if savedQuote and savedQuote.Id == quote.Id and savedQuote.Amount == amount then
			local ok = pcall(MarketplaceService.PromptProductPurchase, MarketplaceService, player, product.ProductId)
			if ok then return end
			break
		end
		task.wait(0.1)
	end
	cancelCashCheckout(player, profile, checkout)
	Feedback.Send(player, "PurchaseFailed", { reason = "Cash purchase could not start. Please try again." })
end

local function publishCredits(player: Player, data: any)
	player:SetAttribute("ReviveTokens", data.Credits.Revive or 0)
	player:SetAttribute("FinishHatchTokens", data.Credits.FinishHatch or 0)
	local bought = {}
	for id in data.Bought do
		table.insert(bought, id)
	end
	player:SetAttribute("Bought", table.concat(bought, ","))
end

local function setPass(player: Player, pass: any, owned: boolean)
	local profile = DataService.GetProfile(player)
	if profile then
		profile.Data.OwnedPasses = profile.Data.OwnedPasses or {}
		profile.Data.OwnedPasses[pass.Id] = if owned then true else nil
	end
	if (player:GetAttribute(`Pass_{pass.Id}`) == true) ~= owned then
		player:SetAttribute(`Pass_{pass.Id}`, if owned then true else nil)
		PerkEvents.Fire(player)
	end
end

local ownership = PassOwnership.New(Config.Passes, setPass)

-- Adds a boost's time to whatever is left of it.
local function addBoost(player: Player, data: any, id: string)
	local boost = Config.Boosts[id]
	if not boost then
		return
	end
	local ends = math.max(now(), data.Boosts[id] or 0) + boost.Seconds
	data.Boosts[id] = ends
	player:SetAttribute(`Boost_{id}`, ends)
	PerkEvents.Fire(player)
end

-- What a product gives. data is the profile's data, so it is saved with the receipt.
local function grant(player: Player, data: any, product: any, quiet: boolean?, receiptId: string?): boolean?
	-- Once hides the shop offer; every distinct paid receipt must still deliver its purchase.
	if product.Once and data.Bought[product.Id] and not receiptId then return end
	local what = product.Grant
	-- Prepare the ghost before awarding currency; a failed delivery can then retry safely.
	if what.StarterGhost then HatchService.GrantStarterGhost(player, receiptId) end
	if what.ProductionCash then
		local quote = data.CashPackQuotes and data.CashPackQuotes[product.Id]
		local amount = if quote then quote.Amount else CashPacks.Amount(product, CashPacks.Rate(player))
		-- A receipt from outside the shop waits for production instead of awarding zero cash.
		if not (amount > 0 and amount < math.huge) then return false end
		addMiles(player, amount)
		if quote then data.CashPackQuotes[product.Id] = nil end
		local checkout = cashCheckouts[player]
		if checkout and checkout.Id == product.Id then
			cashCheckouts[player] = nil
			player:SetAttribute("CashPackBusy", nil)
		end
		publishCashQuotes(player, data)
	end
	if what.Miles then
		addMiles(player, what.Miles)
	end
	if what.DoubleOffline then
		OfflineMiles.GrantDouble(player, data)
		offlineCheckouts[player] = nil
		player:SetAttribute("OfflineDoubleBusy", nil)
	end
	for _, id in what.Boosts or {} do
		addBoost(player, data, id)
	end
	if what.Skip then
		local target = data.PendingFinishHatch
		data.PendingFinishHatch = {}
		if not target or not target.Machine or not HatchService.FinishHatch(player, target) then
			-- Natural completion, release, or a late receipt: keep the purchased finish for the next chosen hatch.
			data.Credits.FinishHatch = (data.Credits.FinishHatch or 0) + 1
		end
	end
	if what.Revive then
		data.Credits.Revive = (data.Credits.Revive or 0) + what.Revive
	end
	if what.Unlock and passesById[what.Unlock] then
		data.Unlocks[what.Unlock] = true
		setPass(player, passesById[what.Unlock], true)
	end
	if product.Once then
		data.Bought[product.Id] = true
	end
	publishCredits(player, data)
	if quiet then return end
	-- Notifications and rescue callbacks cannot interrupt the receipt's durable grant.
	task.defer(function()
		-- The STARTER PACK has its own celebration (StarterPackCelebration).
		if not what.StarterGhost then
			Feedback.Send(player, "RobuxPurchase", { name = product.Name, revive = what.Revive ~= nil and player:GetAttribute("Downed") == true })
		end
		print(`[MonetizationService] {player.Name} got {product.Id}`)
		if what.Revive then
			for _, callback in reviveCallbacks do
				task.spawn(callback, player)
			end
		end
	end)
end

local function processReceipt(info: any): Enum.ProductPurchaseDecision
	local player = Players:GetPlayerByUserId(info.PlayerId)
	local product = productsByProductId[info.ProductId]
	if not player or not product then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local profile = DataService.WaitForProfile(player, 15)
	if not profile or not profile:IsActive() or player:GetAttribute("DataLoaded") ~= true then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local data = profile.Data
	local id = info.PurchaseId
	-- Keep durable deduplication separate from the bounded, recent purchase history.
	data.ReceiptLedger = data.ReceiptLedger or {}
	if not data.ReceiptLedger[id] and not table.find(data.Purchases, id) then
		if grant(player, data, product, false, id) == false then
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
		table.insert(data.Purchases, id)
		while #data.Purchases > Config.ReceiptHistory do
			table.remove(data.Purchases, 1)
		end
	end
	data.ReceiptLedger[id] = true
	-- Granted only once a save holds the receipt.
	profile:Save()
	local deadline = os.clock() + 20
	while os.clock() < deadline and profile:IsActive() do
		if (profile.LastSavedData.ReceiptLedger or {})[id] or table.find(profile.LastSavedData.Purchases or {}, id) then
			return Enum.ProductPurchaseDecision.PurchaseGranted
		end
		task.wait(0.5)
	end
	return Enum.ProductPurchaseDecision.NotProcessedYet
end

local function cancelOfflineCheckout(player: Player, profile: any, id: string)
	local checkout = offlineCheckouts[player]
	if not checkout or checkout.Id ~= id then return end
	local data = profile.Data
	if data.OfflineDouble.Id == id then data.OfflineDouble = checkout.Previous end
	offlineCheckouts[player] = nil
	OfflineMiles.Publish(player, data)
	player:SetAttribute("OfflineDoubleBusy", nil)
end

local function claimOfflineMiles(player: Player, choice: unknown, shownAmount: unknown)
	if choice ~= "Collect" and choice ~= "Double" then return end
	local profile = DataService.GetProfile(player)
	if not profile or not profile:IsActive() or player:GetAttribute("DataLoaded") ~= true
		or player:GetAttribute("OfflineClaimEligible") ~= true
		or player:GetAttribute("RunId") ~= nil or offlineCheckouts[player] then return end
	local data = profile.Data
	local amount = OfflineMiles.Amount(data)
	if amount <= 0 or shownAmount ~= amount then return end
	if choice == "Collect" then
		if OfflineMiles.Collect(player, data) then profile:Save() end
		return
	end
	local product = productsById.DoubleOfflineMiles
	if not product or product.ProductId <= 0 or data.OfflineDoubleCredits > 0 then return end
	local id = HttpService:GenerateGUID(false)
	offlineCheckouts[player] = { Id = id, Previous = data.OfflineDouble }
	data.OfflineDouble = { Id = id, Amount = amount }
	player:SetAttribute("OfflineDoubleBusy", true)
	-- Confirm the quoted amount is on disk before allowing a Robux charge.
	profile:Save()
	local deadline = os.clock() + 15
	while profile:IsActive() and player.Parent == Players and os.clock() < deadline do
		local checkout = offlineCheckouts[player]
		if not checkout or checkout.Id ~= id then return end
		if player:GetAttribute("RunId") ~= nil then break end
		local saved = profile.LastSavedData.OfflineDouble
		if saved and saved.Id == id then
			local ok = pcall(MarketplaceService.PromptProductPurchase, MarketplaceService, player, product.ProductId)
			if ok then return end
			break
		end
		task.wait(0.2)
	end
	if profile:IsActive() and player.Parent == Players then
		cancelOfflineCheckout(player, profile, id)
	end
end

local function checkPasses(player: Player)
	ownership.Refresh(player)
end

-- Restore entitlements before DataService calculates offline earnings.
local function onLoaded(player: Player, profile: any)
	local data = profile.Data
	data.ReceiptLedger = data.ReceiptLedger or {}
	for _, id in data.Purchases do data.ReceiptLedger[id] = true end
	publishCashQuotes(player, data)
	-- An abandoned purchase dialog must not lock the hatcher on the next session.
	-- A delayed receipt without a target becomes a saved finish credit.
	data.PendingFinishHatch = {}
	local time = now()
	for id, ends in data.Boosts do
		if Config.Boosts[id] and ends > time then
			player:SetAttribute(`Boost_{id}`, ends)
		end
	end
	-- Known permanent entitlements are available before offline income is calculated.
	for _, pass in Config.Passes do
		if (data.OwnedPasses or {})[pass.Id] or player:GetAttribute(`Pass_{pass.Id}`) == true then setPass(player, pass, true) end
	end
	-- On the first visit with a cash pass, the join-time ownership request may still be in flight.
	-- Do not calculate a lower offline payout just because that request finished after the profile.
	if ownership.Check and player:GetAttribute("Pass_DoubleMiles") ~= true then
		while player.Parent and player:GetAttribute("PassChecking_DoubleMiles") == true do task.wait(0.1) end
		if player.Parent and player:GetAttribute("PassChecked_DoubleMiles") ~= true then ownership.Check(player, "DoubleMiles") end
	end
	for id in data.Unlocks do
		if passesById[id] then
			player:SetAttribute(`Pass_{id}`, true)
		end
	end
	if RunServiceRoblox:IsStudio() then
		for id in data.StudioPasses do
			if passesById[id] then
				player:SetAttribute(`Pass_{id}`, true)
			end
		end
	end
	publishCredits(player, data)
	PerkEvents.Fire(player)
end

-- A revive token is spent (ReviveService); false when there is none.
-- A free reward (RetentionService's daily reward): Miles, saved revives and/or a boost, granted and
-- published like a purchase's. Saved with the profile like everything else in it.
function MonetizationService.GrantReward(player: Player, reward: { Miles: number?, Revive: number?, Boost: string? }): boolean
	local profile = DataService.GetProfile(player)
	if not profile then return false end
	local data = profile.Data
	if reward.Miles and reward.Miles > 0 then addMiles(player, math.floor(reward.Miles)) end
	if reward.Revive and reward.Revive > 0 then data.Credits.Revive = (data.Credits.Revive or 0) + reward.Revive end
	if reward.Boost then addBoost(player, data, reward.Boost) end
	publishCredits(player, data)
	return true
end

function MonetizationService.UseReviveToken(player: Player): boolean
	local profile = DataService.GetProfile(player)
	local credits = profile and profile.Data.Credits
	if not credits or (credits.Revive or 0) <= 0 then
		return false
	end
	credits.Revive -= 1
	publishCredits(player, profile.Data)
	return true
end

-- A revive token was just bought (SECOND WIND).
function MonetizationService.OnReviveBought(callback: (player: Player) -> ())
	table.insert(reviveCallbacks, callback)
end

local function setupDebugCommands()
	if not RunServiceRoblox:IsStudio() then
		return
	end
	local function command(alias: string, handler: (player: Player, id: string) -> ())
		local chat = Instance.new("TextChatCommand")
		chat.Name = `Monetization{alias}`
		chat.PrimaryAlias = alias
		chat.Triggered:Connect(function(source: TextSource, message: string)
			local player = Players:GetPlayerByUserId(source.UserId)
			local id = string.match(message, "^%S+%s+(%S+)")
			if player and id then
				handler(player, id)
			end
		end)
		chat.Parent = TextChatService
	end
	command(Config.GrantCommand, function(player, id)
		local pass = passesById[id]
		local profile = DataService.GetProfile(player)
		if pass and profile then
			profile.Data.StudioPasses[id] = true
			setPass(player, pass, true)
			Feedback.Send(player, "RobuxPurchase", { name = pass.Name })
			print(`[MonetizationService] debug: {player.Name} has {id}`)
		end
	end)
	command(Config.UngrantCommand, function(player, id)
		local pass = passesById[id]
		local profile = DataService.GetProfile(player)
		if pass and profile then
			profile.Data.StudioPasses[id] = nil
			setPass(player, pass, false)
			print(`[MonetizationService] debug: {player.Name} no longer has {id}`)
		end
	end)
	command(Config.BuyCommand, function(player, id)
		local product = productsById[id]
		local profile = DataService.GetProfile(player)
		if product and profile then
			grant(player, profile.Data, product)
		end
	end)
end

-- Studio tests (Debug): a pass given or taken, as /grant and /ungrant do.
function MonetizationService.DebugGrant(player: Player, id: string, owned: boolean): boolean
	local pass = passesById[id]
	local profile = DataService.GetProfile(player)
	if not RunServiceRoblox:IsStudio() or not pass or not profile then
		return false
	end
	profile.Data.StudioPasses[id] = if owned then true else nil
	setPass(player, pass, owned)
	return true
end

-- Studio tests (Debug): every pass taken away, to play as a new player would.
function MonetizationService.DebugResetPasses(player: Player): boolean
	local profile = DataService.GetProfile(player)
	if not RunServiceRoblox:IsStudio() or not profile then
		return false
	end
	profile.Data.StudioPasses, profile.Data.Unlocks, profile.Data.PassesOff = {}, {}, {}
	for _, pass in Config.Passes do
		setPass(player, pass, false)
	end
	return true
end

-- Studio tests (Debug): a product granted as if bought.
function MonetizationService.DebugBuy(player: Player, id: string): boolean
	local product = productsById[id]
	local profile = DataService.GetProfile(player)
	if not RunServiceRoblox:IsStudio() or not product or not profile then
		return false
	end
	return grant(player, profile.Data, product) ~= false
end

-- Exercise the same grant function using disposable attributes and profile data, without saves or remotes.
function MonetizationService.DebugTestGrants(): string
	assert(RunServiceRoblox:IsStudio(), "Studio only")
	local testProducts: {[string]: any} = {}
	for _, product in Config.Products do testProducts[product.Id] = product end
	local attrs: { [string]: any } = {}
	local fake = {
		GetAttribute = function(_self: any, name: string): any return attrs[name] end,
		SetAttribute = function(_self: any, name: string, value: any) attrs[name] = value end,
	} :: any
	local data = { Credits = { Revive = 0, FinishHatch = 0 }, Bought = {}, Boosts = {}, Unlocks = {}, PendingFinishHatch = {} }
	for _, id in { "SecondWind", "Revives3", "Revives5", "Revives10" } do
		local product = testProducts[id]
		assert(product, `Missing {id}`)
		local before = data.Credits.Revive
		grant(fake, data, product, true)
		assert(data.Credits.Revive == before + product.Grant.Revive)
	end
	assert(data.Credits.Revive == 19 and attrs.ReviveTokens == 19)
	grant(fake, data, testProducts.SkipHatch, true)
	assert(data.Credits.FinishHatch == 1 and attrs.FinishHatchTokens == 1, "Late receipt lost its finish credit")
	local starter = table.clone(testProducts.StarterPack)
	starter.Grant = table.clone(starter.Grant)
	starter.Grant.StarterGhost = nil -- Ghost grant is covered by HatchService's isolated storage test.
	local beforeMiles = (attrs.Miles :: number?) or 0
	grant(fake, data, starter, true)
	grant(fake, data, starter, true)
	assert(attrs.Miles == beforeMiles + starter.Grant.Miles and data.Credits.Revive == 22, "Once-only pack granted twice")
	return "PASS: 1/3/5/10 revive grants, published balances, late-receipt finish credit, Starter Pack once-only"
end

function MonetizationService.Init()
	for _, pass in Config.Passes do
		passesById[pass.Id] = pass
		if pass.GamePassId and pass.GamePassId > 0 then
			passesByGamePass[pass.GamePassId] = pass
		end
	end
	-- A pass still sold as a developer product: bought once, it unlocks the pass for good.
	local products = table.clone(Config.Products)
	for _, pass in Config.Passes do
		if pass.ProductId and pass.ProductId > 0 then
			table.insert(products, {
				Id = `{pass.Id}Unlock`,
				Name = pass.Name,
				ProductId = pass.ProductId,
				Price = pass.Price,
				Once = true,
				Grant = { Unlock = pass.Id },
			})
		end
	end
	for _, product in products do
		productsById[product.Id] = product
		if product.ProductId and product.ProductId > 0 then
			productsByProductId[product.ProductId] = product
		end
		-- Pending receipts from replaced products still grant the same purchase.
		for _, legacyId in product.LegacyProductIds or {} do
			productsByProductId[legacyId] = product
		end
	end
	MarketplaceService.ProcessReceipt = processReceipt
	local claimRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("ClaimOfflineMiles") :: RemoteEvent
	claimRemote.OnServerEvent:Connect(claimOfflineMiles)
	local cashRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("BuyCashPack") :: RemoteEvent
	cashRemote.OnServerEvent:Connect(buyCashPack)
	local refreshPasses = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("RefreshPasses") :: RemoteEvent
	refreshPasses.OnServerEvent:Connect(checkPasses)
	local requestPass = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("RequestGamePass") :: RemoteEvent
	requestPass.OnServerEvent:Connect(ownership.RequestPurchase)
	Players.PlayerRemoving:Connect(function(player: Player)
		offlineCheckouts[player] = nil
		cashCheckouts[player] = nil
		lastCashRequest[player] = nil
	end)
	HatchService.OnFinishRequested(function(player: Player, machine: BasePart)
		local profile = DataService.GetProfile(player)
		local target = HatchService.GetFinishTarget(player, machine)
		if not profile or not profile:IsActive() or not target then return end
		local data = profile.Data
		if (data.Credits.FinishHatch or 0) > 0 then
			if HatchService.FinishHatch(player, target) then
				data.Credits.FinishHatch -= 1
				publishCredits(player, data)
			end
			return
		end
		if data.PendingFinishHatch and data.PendingFinishHatch.Machine then return end
		local product = productsById.SkipHatch
		if not product or product.ProductId <= 0 then return end
		data.PendingFinishHatch = target
		profile:Save()
		local ok = pcall(MarketplaceService.PromptProductPurchase, MarketplaceService, player, product.ProductId)
		if not ok then data.PendingFinishHatch = {} end
	end)
	MarketplaceService.PromptProductPurchaseFinished:Connect(function(userId: number, productId: number, purchased: boolean)
		local cashProduct = productsByProductId[productId]
		if cashProduct and cashProduct.Grant.ProductionCash then
			local player = Players:GetPlayerByUserId(userId)
			local checkout = player and cashCheckouts[player]
			local profile = player and DataService.GetProfile(player)
			if not purchased and player and checkout and checkout.Id == cashProduct.Id and profile then
				cancelCashCheckout(player, profile, checkout)
			end
			return
		end
		local offlineProduct = productsById.DoubleOfflineMiles
		if offlineProduct and productId == offlineProduct.ProductId then
			local player = Players:GetPlayerByUserId(userId)
			local checkout = player and offlineCheckouts[player]
			local profile = player and DataService.GetProfile(player)
			if not purchased and player and checkout and profile then
				cancelOfflineCheckout(player, profile, checkout.Id)
			end
			return
		end
		local product = productsById.SkipHatch
		if purchased or not product or productId ~= product.ProductId then return end
		local player = Players:GetPlayerByUserId(userId)
		local profile = player and DataService.GetProfile(player)
		if profile then profile.Data.PendingFinishHatch = {} end
	end)
	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player: Player, gamePassId: number, purchased: boolean)
		local pass = passesByGamePass[gamePassId]
		if purchased and pass then
			setPass(player, pass, true)
			Feedback.Send(player, "RobuxPurchase", { name = pass.Name })
		end
		ownership.PromptFinished(player, gamePassId)
	end)
	Players.PlayerAdded:Connect(checkPasses)
	for _, player in Players:GetPlayers() do
		checkPasses(player)
	end
	DataService.OnLoaded(onLoaded)
	setupDebugCommands()
end

function MonetizationService.Start()
	-- Boosts that run out change perks too.
	task.spawn(function()
		while true do
			task.wait(1)
			local time = now()
			for _, player in Players:GetPlayers() do
				for id in Config.Boosts do
					local ends = player:GetAttribute(`Boost_{id}`) :: number?
					if ends and ends <= time then
						player:SetAttribute(`Boost_{id}`, nil)
						local profile = DataService.GetProfile(player)
						if profile then
							profile.Data.Boosts[id] = nil
						end
						PerkEvents.Fire(player)
					end
				end
			end
		end
	end)
end

return MonetizationService
