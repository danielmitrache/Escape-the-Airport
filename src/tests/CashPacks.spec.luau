--!strict
-- Run the real calculator, perks and monetization service with mocked marketplace/profile I/O.
return function(packsSource: string, perksSource: string, moneySource: string, config: any): any
	local checks = 0
	local function check(value: boolean, message: string)
		checks += 1
		assert(value, message)
	end
	local function clone(value)
		if type(value) ~= "table" then return value end
		local copy = {}
		for key, item in value do copy[key] = clone(item) end
		return copy
	end
	local function signal()
		local listeners = {}
		return {
			Connect = function(_, fn) table.insert(listeners, fn) end,
			Fire = function(_, ...) for _, fn in listeners do fn(...) end end,
		}
	end
	local owned = {}
	local function fixture(saved: any?): any
		local now, guid, suppressSave = 100, 0, false
		local attrs = { CellIndex = 1, DataLoaded = true, Miles = 0 }
		local player: any = { UserId = 123, Name = "CashPackRegression" }
		function player:GetAttribute(key) return attrs[key] end
		function player:SetAttribute(key, value) attrs[key] = value end
		local players = { PlayerAdded = signal(), PlayerRemoving = signal(), GetPlayers = function() return {} end,
			GetPlayerByUserId = function(_, id) return if id == player.UserId then player else nil end }
		player.Parent = players
		local world = Instance.new("Folder")
		table.insert(owned, world)
		local hangar = Instance.new("Folder"); hangar.Name, hangar.Parent = "Hangar", world
		local cells = Instance.new("Folder"); cells.Name, cells.Parent = "Cells", hangar
		local cell = Instance.new("Model"); cell.Name, cell.Parent = "Cell_1", cells
		cell:SetAttribute("OwnerUserId", 123); cell:SetAttribute("MilesRate", 10)
		local profile: any = { Data = saved and clone(saved) or { Purchases = {}, CashPackQuotes = {}, Bought = {},
			Credits = { Revive = 0, FinishHatch = 0 }, Boosts = {}, Unlocks = {}, StudioPasses = {} }, LastSavedData = {} }
		function profile:IsActive() return true end
		function profile:Save()
			if not suppressSave then self.LastSavedData = clone(self.Data) end
		end
		local loaded
		local function child(self, key) return assert(self[key], key) end
		local remotes = { WaitForChild = child, ClaimOfflineMiles = { OnServerEvent = signal() }, BuyCashPack = { OnServerEvent = signal() },
			RefreshPasses = { OnServerEvent = signal() }, RequestGamePass = { OnServerEvent = signal() } }
		local shared = { WaitForChild = child, Config = "config", CashPacks = "packs", Perks = "perks" }
		local util = { WaitForChild = child, Feedback = "feedback", PerkEvents = "events", OfflineMiles = "offline", PassOwnership = "ownership" }
		local services = { WaitForChild = child, DataService = "data", HatchService = "hatch", Parent = { WaitForChild = child, Util = util } }
		local prompts, errors = {}, {}
		local market: any = { PromptProductPurchaseFinished = signal(), PromptGamePassPurchaseFinished = signal() }
		function market:PromptProductPurchase(who, id)
			check(who == player, "Wrong payer")
			for _, product in config.Monetization.Products do
				if product.ProductId == id and product.Grant.ProductionCash then
					local quote = profile.LastSavedData.CashPackQuotes[product.Id]
					check(quote and quote.Amount > 0, "Payment opened before the quote was saved")
				end
			end
			table.insert(prompts, id)
		end
		local modules: any = {
			ownership = { New = function() return { Refresh = function() end, RequestPurchase = function() end, PromptFinished = function() end } end },
			config = config, offline = {}, events = { Fire = function() end },
			feedback = { Send = function(_, kind) if kind == "PurchaseFailed" then table.insert(errors, kind) end end },
			data = { GetProfile = function() return profile end, WaitForProfile = function() return profile end,
				OnLoaded = function(callback) loaded = callback end },
			hatch = { OnFinishRequested = function() end },
		}
		local engine = { Players = players, ReplicatedStorage = { WaitForChild = child, Shared = shared, Remotes = remotes },
			MarketplaceService = market, RunService = { IsStudio = function() return false end }, TextChatService = {},
			HttpService = { GenerateGUID = function() guid += 1; return tostring(guid) end } }
		local environment = setmetatable({
			game = { GetService = function(_, name) return assert(engine[name], name) end },
			script = { Parent = shared },
			require = function(key) return assert(modules[key], key) end,
			workspace = { FindFirstChild = function(_, name) return world:FindFirstChild(name) end, GetServerTimeNow = function() return now end },
			os = { clock = function() return now end }, task = { wait = function(seconds) now += seconds; return seconds end, spawn = function() end, defer = function() end },
			print = function() end,
		}, { __index = getfenv() })
		local function load(source)
			local fn = assert(loadstring(source)); setfenv(fn, environment); return fn()
		end
		modules.perks = load(perksSource)
		modules.packs = load(packsSource)
		environment.script = { Parent = services }
		local money = load(moneySource)
		money.Init()
		loaded(player, profile)
		local f: any = { player = player, attrs = attrs, cell = cell, profile = profile, market = market,
			prompts = prompts, errors = errors, packs = modules.packs, money = money }
		function f.buy(id, amount)
			now += 1
			remotes.BuyCashPack.OnServerEvent:Fire(player, id, amount)
		end
		function f.receipt(productId, purchaseId)
			return market.ProcessReceipt({ PlayerId = 123, ProductId = productId, PurchaseId = purchaseId })
		end
		function f.blockSave() suppressSave = true end
		return f
	end
	local ok, failure = pcall(function()
		local f = fixture()
		local medium
		for _, product in config.Monetization.Products do
			if product.Grant.ProductionCash then
				for _, rate in { 1, 10, 1234.567, 5000000 } do
					check(f.packs.Amount(product, rate) == math.floor(rate * (7200 * product.Price / 19 * (product.Bonus or 1))), "Wrong cash amount for price and bonus")
				end
				check(f.packs.Amount(product, 0) == 0 and f.packs.Amount(product, -1) == 0, "Nonpositive production paid cash")
				check(f.packs.Amount(product, math.huge) == 0 and f.packs.Amount(product, 0/0) == 0, "Invalid production paid cash")
			end
			if product.Id == "MilesM" then medium = product end
		end
		check(f.packs.Amount(medium, 10) == 79200, "19 Robux does not buy two hours plus its 10% bonus")
		f.attrs.Pass_DoubleMiles = true
		f.attrs.Boost_DoubleMilesHour = 200
		check(f.packs.Rate(f.player) == 40, "Pass/boost production multipliers missing or doubled")
		f.attrs.PassOff_DoubleMiles = true
		check(f.packs.Rate(f.player) == 20, "Disabled production pass still counted")
		f.attrs.Boost_DoubleMilesHour, f.attrs.Pass_DoubleMiles = nil, nil
		f.cell:SetAttribute("OwnerUserId", 999)
		check(f.packs.Rate(f.player) == 0, "Another player's production was used")
		f.cell:SetAttribute("OwnerUserId", 123)
		f.buy("MilesM", 999999)
		check(#f.prompts == 0 and next(f.profile.Data.CashPackQuotes) == nil, "Client forged its cash quote")
		f.buy("MilesM", 79200)
		check(#f.prompts == 1 and f.attrs.CashPackBusy == true and f.attrs.Miles == 0, "Checkout paid early or failed to lock")
		f.buy("MilesS", 34105)
		check(#f.prompts == 1, "A second checkout replaced the pending one")
		local saved = clone(f.profile.LastSavedData)
		f.cell:SetAttribute("MilesRate", 1)
		check(f.receipt(medium.ProductId, "paid-1") == Enum.ProductPurchaseDecision.PurchaseGranted, "Receipt not granted")
		check(f.attrs.Miles == 79200 and f.attrs.CashPackBusy == nil and f.attrs.CashQuote_MilesM == nil, "Receipt did not honor/clear saved quote")
		f.receipt(medium.ProductId, "paid-1")
		check(f.attrs.Miles == 79200, "Retry awarded the cash twice")
		local rejoined = fixture(saved)
		rejoined.cell:SetAttribute("MilesRate", 0)
		check(rejoined.attrs.CashQuote_MilesM == 79200, "Rejoin lost the promised amount")
		rejoined.receipt(medium.ProductId, "paid-late")
		check(rejoined.attrs.Miles == 79200, "Delayed receipt lost the saved amount")
		local cancelled = fixture()
		cancelled.buy("MilesM", 79200)
		cancelled.market.PromptProductPurchaseFinished:Fire(123, medium.ProductId, false)
		check(cancelled.attrs.Miles == 0 and cancelled.attrs.CashPackBusy == nil and next(cancelled.profile.Data.CashPackQuotes) == nil, "Cancellation paid or kept checkout locked")
		cancelled.cell:SetAttribute("MilesRate", 20)
		cancelled.buy("MilesM", 158400)
		check(cancelled.attrs.CashQuote_MilesM == 158400, "Next purchase reused a cancelled quote")
		local noSave = fixture()
		noSave.blockSave(); noSave.buy("MilesM", 79200)
		check(#noSave.prompts == 0 and noSave.attrs.CashPackBusy == nil, "Unsaved cash offer opened a payment")
		local zero = fixture()
		zero.cell:SetAttribute("MilesRate", 0)
		zero.buy("MilesM", 0)
		check(#zero.prompts == 0, "Zero-income checkout charged the player")
		check(zero.receipt(medium.ProductId, "external") == Enum.ProductPurchaseDecision.NotProcessedYet, "Zero-income external receipt was acknowledged for no cash")
		check(#zero.profile.Data.Purchases == 0, "Deferred receipt was marked as granted")
		zero.cell:SetAttribute("MilesRate", 5)
		check(zero.receipt(medium.ProductId, "external") == Enum.ProductPurchaseDecision.PurchaseGranted and zero.attrs.Miles == 39600, "External receipt could not resume with production")
	end)
	for _, item in owned do item:Destroy() end
	assert(ok, tostring(failure))
	return { Checks = checks, Failures = {} }
end
