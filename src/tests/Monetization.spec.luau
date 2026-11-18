--!strict
-- Real receipt, offline, cash and perk code; marketplace and persistence are deterministic boundaries.
return function(sources: { [string]: string }, config: any): any
	local checks, cases, failures = 0, 0, {}
	local function check(ok: boolean, message: string) checks += 1; assert(ok, message) end
	local function clone(value)
		if type(value) ~= "table" then return value end
		local result = {}
		for key, item in value do result[key] = clone(item) end
		return result
	end
	local function signal()
		local callbacks = {}
		return { Connect = function(_, fn) table.insert(callbacks, fn) end,
			Fire = function(_, ...) for _, fn in callbacks do fn(...) end end }
	end
	local products = {}
	for _, product in config.Monetization.Products do products[product.Id] = product end
	local function fixture(saved: any?): any
		local now, serial, saveBlocked, active, failPrompt, failGhost = 100, 0, false, true, false, false
		local ownsCashPass, studio = false, false
		local attrs = { DataLoaded = true, Miles = saved and saved.Miles or 0 }
		local player: any = { Name = "MonetizationAudit", UserId = 123 }
		function player:GetAttribute(name) return attrs[name] end
		function player:SetAttribute(name, value) attrs[name] = value end
		local players = { PlayerAdded = signal(), PlayerRemoving = signal(), GetPlayers = function() return {} end,
			GetPlayerByUserId = function(_, id) return if id == 123 and player.Parent then player else nil end }
		player.Parent = players
		local data = saved and clone(saved) or { Miles = 0, Purchases = {}, Bought = {}, Boosts = {}, Unlocks = {},
			StudioPasses = {}, PassesOff = {}, Credits = { Revive = 0, FinishHatch = 0 },
			PendingFinishHatch = {}, CashPackQuotes = {}, OfflineMiles = 1000, OfflineDouble = {}, OfflineDoubleCredits = 0,
			Cell = { GhostInventory = {} } }
		local profile: any = { Data = data, LastSavedData = clone(data) }
		function profile:IsActive() return active end
		function profile:Save()
			data.Miles = attrs.Miles
			if not saveBlocked then self.LastSavedData = clone(data) end
		end
		local loaded, finishRequested
		local prompts, feedback, callbacks, ghosts = {}, {}, {}, 0
		local target = { Machine = "Slot_1", ReadyAt = 1000 }
		local canFinish = true
		local market: any = { PromptProductPurchaseFinished = signal(), PromptGamePassPurchaseFinished = signal() }
		function market:PromptProductPurchase(_, id)
			if failPrompt then error("Prompt unavailable") end
			table.insert(prompts, id)
		end
		local function child(self, name) return assert(self[name], name) end
		local remotes = { WaitForChild = child }
		for _, name in { "ClaimOfflineMiles", "BuyCashPack", "RefreshPasses", "RequestGamePass" } do remotes[name] = { OnServerEvent = signal() } end
		local shared = { WaitForChild = child, Config = "Config", Perks = "Perks", CashPacks = "CashPacks" }
		local util = { WaitForChild = child, Feedback = "Feedback", PerkEvents = "PerkEvents", OfflineMiles = "OfflineMiles", PassOwnership = "PassOwnership" }
		local services = { WaitForChild = child, DataService = "DataService", HatchService = "HatchService", Parent = { WaitForChild = child, Util = util } }
		local modules: any = {
			Config = config,
			DataService = { GetProfile = function() return profile end, WaitForProfile = function() return profile end,
				OnLoaded = function(fn) loaded = fn end },
			HatchService = { OnFinishRequested = function(fn) finishRequested = fn end,
				GetFinishTarget = function() return if canFinish then clone(target) else nil end,
				FinishHatch = function(_, selected)
					if canFinish and selected.Machine == target.Machine and selected.ReadyAt == target.ReadyAt then canFinish = false; return true end
					return false
				end,
				GrantStarterGhost = function()
					if failGhost then error("Ghost unavailable") end
					ghosts += 1; data.Cell.GhostInventory[tostring(ghosts)] = clone(config.Monetization.StarterGhost)
				end },
			Feedback = { Send = function(_, kind, payload) table.insert(feedback, { kind = kind, payload = payload }) end },
			PerkEvents = { Fire = function() end },
			PassOwnership = { New = function() return { Refresh = function() end, RequestPurchase = function() end, PromptFinished = function() end,
				Check = function(_, id) attrs[`Pass_{id}`] = if ownsCashPass then true else nil; attrs[`PassChecked_{id}`] = true; return ownsCashPass end } end },
		}
		local engine = { Players = players, MarketplaceService = market,
			ReplicatedStorage = { WaitForChild = child, Shared = shared, Remotes = remotes },
			RunService = { IsStudio = function() return studio end }, TextChatService = {},
			HttpService = { GenerateGUID = function() serial += 1; return tostring(serial) end } }
		local environment = setmetatable({ game = { GetService = function(_, name) return assert(engine[name], name) end },
			require = function(name) return assert(modules[name], name) end, script = { Parent = shared },
			workspace = { GetServerTimeNow = function() return now end }, os = { clock = function() return now end },
			task = { spawn = function(fn, ...) fn(...) end, defer = function(fn, ...) fn(...) end,
				wait = function(seconds) now += seconds or 0.03; return seconds end }, print = function() end,
		}, { __index = getfenv() })
		local function load(name)
			local fn = assert(loadstring(sources[name])); setfenv(fn, environment); return fn()
		end
		modules.Perks = load("Perks")
		modules.CashPacks = { Rate = function() return 10 end, Amount = function(product, rate) return math.floor(rate * 7200 * product.Price / 19 * (product.Bonus or 1)) end }
		modules.OfflineMiles = load("OfflineMiles")
		environment.script = { Parent = services }
		local money = load("Money")
		money.Init(); loaded(player, profile)
		money.OnReviveBought(function() table.insert(callbacks, true) end)
		local f: any = { player = player, attrs = attrs, data = data, profile = profile, prompts = prompts,
			feedback = feedback, market = market, money = money, perks = modules.Perks, offline = modules.OfflineMiles, callbacks = callbacks }
		function f.receipt(id, purchase)
			local productId = if type(id) == "number" then id else products[id].ProductId
			return market.ProcessReceipt({ PlayerId = 123, ProductId = productId, PurchaseId = purchase })
		end
		function f.blockSave(value) saveBlocked = value end
		function f.active(value) active = value end
		function f.failPrompt(value) failPrompt = value end
		function f.failGhost(value) failGhost = value end
		function f.finish() finishRequested(player, {}) end
		function f.target(value) canFinish = value end
		function f.ghosts() return ghosts end
		function f.advance(seconds) now += seconds end
		function f.loadCashPass() ownsCashPass = true; attrs.PassChecked_DoubleMiles = nil; loaded(player, profile) end
		function f.studio(value) studio = value end
		function f.claim(choice) attrs.OfflineClaimEligible = true; remotes.ClaimOfflineMiles.OnServerEvent:Fire(player, choice, f.offline.Amount(data)) end
		return f
	end
	local function case(name, fn)
		cases += 1
		local ok, err = pcall(fn)
		if not ok then table.insert(failures, name .. ": " .. tostring(err)) end
	end
	for _, id in { "SecondWind", "Revives3", "Revives5", "Revives10" } do
		case(id .. " amount, persistence and retry", function()
			local f = fixture()
			check(f.receipt(id, "revive") == Enum.ProductPurchaseDecision.PurchaseGranted, "Receipt deferred")
			local amount = products[id].Grant.Revive
			check(f.data.Credits.Revive == amount and f.attrs.ReviveTokens == amount, "Wrong token count")
			check(f.profile.LastSavedData.Credits.Revive == amount, "Tokens not saved")
			f.receipt(id, "revive")
			check(f.data.Credits.Revive == amount and #f.callbacks == 1, "Retry duplicated revive")
			check(f.money.UseReviveToken(f.player) and f.data.Credits.Revive == amount - 1, "Token cannot be consumed")
			local rejoined = fixture(f.profile.LastSavedData)
			check(rejoined.attrs.ReviveTokens == amount, "Saved tokens missing on rejoin")
		end)
	end
	case("legacy revive and keycard receipts", function()
		local f = fixture()
		f.receipt(3729561878, "old-revive"); check(f.attrs.ReviveTokens == 1, "Old revive rejected")
		f.receipt(3729563453, "old-xray"); check(f.attrs.Pass_KeycardXray and f.data.Unlocks.KeycardXray, "Old xray rejected")
		local rejoined = fixture(f.profile.LastSavedData)
		check(rejoined.attrs.Pass_KeycardXray, "Legacy entitlement lost on rejoin")
	end)
	case("Starter Pack delivers all parts once per receipt", function()
		local f = fixture()
		f.receipt("StarterPack", "starter")
		check(f.attrs.Miles == 1000000 and f.data.Credits.Revive == 3 and f.ghosts() == 1, "Incomplete starter pack")
		check(f.data.Bought.StarterPack and f.attrs.Bought == "StarterPack", "Repeat purchase button not hidden")
		f.receipt("StarterPack", "starter")
		check(f.attrs.Miles == 1000000 and f.ghosts() == 1, "Receipt retry duplicated starter")
	end)
	case("second distinct paid Starter Pack is never swallowed", function()
		local f = fixture()
		f.receipt("StarterPack", "first"); f.receipt("StarterPack", "second")
		check(f.attrs.Miles == 2000000 and f.data.Credits.Revive == 6 and f.ghosts() == 2, "Valid second charge granted nothing")
	end)
	case("failed starter delivery can retry without duplicating cash", function()
		local f = fixture(); f.failGhost(true)
		pcall(f.receipt, "StarterPack", "retry-starter")
		f.failGhost(false); f.receipt("StarterPack", "retry-starter")
		check(f.attrs.Miles == 1000000 and f.ghosts() == 1 and f.attrs.ReviveTokens == 3, "Failed grant duplicated part of the purchase")
	end)
	case("receipt waits for durable save and retries once", function()
		local f = fixture(); f.blockSave(true)
		check(f.receipt("Revives3", "unsaved") == Enum.ProductPurchaseDecision.NotProcessedYet, "Unsaved grant acknowledged")
		check(f.attrs.ReviveTokens == 3, "Grant absent before save retry")
		f.blockSave(false)
		check(f.receipt("Revives3", "unsaved") == Enum.ProductPurchaseDecision.PurchaseGranted and f.attrs.ReviveTokens == 3, "Save retry duplicated grant")
	end)
	case("receipts reject missing player, inactive profile and unknown products", function()
		local f = fixture(); f.active(false)
		check(f.receipt("SecondWind", "inactive") == Enum.ProductPurchaseDecision.NotProcessedYet, "Inactive grant accepted")
		f.active(true); f.attrs.DataLoaded = false
		check(f.receipt("SecondWind", "unloaded") == Enum.ProductPurchaseDecision.NotProcessedYet, "Unloaded grant accepted")
		f.attrs.DataLoaded = true; f.player.Parent = nil
		check(f.receipt("SecondWind", "left") == Enum.ProductPurchaseDecision.NotProcessedYet, "Departed grant accepted")
		f.player.Parent = true
		check(f.receipt(99999999, "unknown") == Enum.ProductPurchaseDecision.NotProcessedYet and f.attrs.ReviveTokens == 0, "Unknown product consumed")
	end)
	case("receipt retries remain idempotent beyond the recent history window", function()
		local f = fixture()
		for i = 1, config.Monetization.ReceiptHistory + 2 do f.receipt("SecondWind", "history-" .. i) end
		local expected = f.attrs.ReviveTokens
		f.receipt("SecondWind", "history-1")
		check(f.attrs.ReviveTokens == expected, "Old receipt paid twice after history eviction")
	end)
	case("hour boost stacks time, expires and survives rejoin", function()
		local f = fixture(); f.receipt("DoubleMilesHour", "hour1")
		check(f.attrs.Boost_DoubleMilesHour == 3700 and f.perks.Get(f.player, "MilesMult") == 2, "Boost not active")
		f.receipt("DoubleMilesHour", "hour1"); check(f.attrs.Boost_DoubleMilesHour == 3700, "Retry extended boost")
		f.receipt("DoubleMilesHour", "hour2"); check(f.attrs.Boost_DoubleMilesHour == 7300, "Second hour did not stack")
		f.attrs.Pass_DoubleMiles = true; check(f.perks.Get(f.player, "MilesMult") == 4, "Pass and boost do not stack")
		f.advance(8000); check(f.perks.Get(f.player, "MilesMult") == 2, "Expired boost still applies")
		local rejoined = fixture(f.profile.LastSavedData)
		check(rejoined.attrs.Boost_DoubleMilesHour == 7300, "Rejoin lost remaining boost")
	end)
	case("selected hatch, cancellation and delayed finish credit", function()
		local f = fixture(); f.finish()
		check(#f.prompts == 1 and f.data.PendingFinishHatch.Machine == "Slot_1", "Selected hatch prompt missing")
		f.receipt("SkipHatch", "finish"); check(f.data.Credits.FinishHatch == 0 and not f.data.PendingFinishHatch.Machine, "Selected hatch not finished")
		f.receipt("SkipHatch", "finish"); check(f.data.Credits.FinishHatch == 0, "Retry created finish credit")
		local g = fixture(); g.finish(); g.market.PromptProductPurchaseFinished:Fire(123, products.SkipHatch.ProductId, false)
		check(not g.data.PendingFinishHatch.Machine, "Cancel locked hatch checkout")
		g.receipt("SkipHatch", "late"); check(g.attrs.FinishHatchTokens == 1, "Late hatch credit lost")
		g.target(true); g.finish(); check(g.attrs.FinishHatchTokens == 0 and #g.prompts == 1, "Saved finish credit charged again")
	end)
	case("failed hatch prompt unlocks retry", function()
		local f = fixture(); f.failPrompt(true); f.finish()
		check(not f.data.PendingFinishHatch.Machine, "Prompt error locked finish target")
		f.failPrompt(false); f.finish(); check(#f.prompts == 1, "Hatch prompt cannot retry")
	end)
	case("offline double honors its quote and receipt retry", function()
		local f = fixture(); f.claim("Double")
		check(#f.prompts == 1 and f.attrs.OfflineDoubleBusy, "Offline checkout missing")
		f.data.OfflineMiles += 500
		f.receipt("DoubleOfflineMiles", "offline")
		check(f.attrs.Miles == 2000 and f.data.OfflineMiles == 500 and not f.attrs.OfflineDoubleBusy, "Wrong offline quote grant")
		f.receipt("DoubleOfflineMiles", "offline"); check(f.attrs.Miles == 2000, "Offline double duplicated")
	end)
	case("offline cancel, collect, external credit and late receipt", function()
		local f = fixture(); f.claim("Double"); f.market.PromptProductPurchaseFinished:Fire(123, products.DoubleOfflineMiles.ProductId, false)
		check(not f.attrs.OfflineDoubleBusy and not f.data.OfflineDouble.Amount, "Offline cancellation locked funds")
		f.claim("Collect"); check(f.attrs.Miles == 1000, "Normal offline claim failed")
		f.receipt("DoubleOfflineMiles", "external"); check(f.data.OfflineDoubleCredits == 1, "Untargeted payment lost")
		f.data.OfflineMiles = 700; f.claim("Collect"); check(f.attrs.Miles == 2400 and f.data.OfflineDoubleCredits == 0, "Saved double credit not consumed")
		local g = fixture(); g.claim("Double"); local rejoined = fixture(g.profile.LastSavedData)
		rejoined.claim("Collect"); rejoined.receipt("DoubleOfflineMiles", "late")
		check(rejoined.attrs.Miles == 2000, "Collect before late receipt lost double benefit")
	end)
	case("each pass applies and respects its toggle", function()
		for _, pass in config.Monetization.Passes do
			local f = fixture(); f.attrs[`Pass_{pass.Id}`] = true
			for effect, value in pass.Effects do
				check(if type(value) == "boolean" then f.perks.Has(f.player, effect) else f.perks.Get(f.player, effect) == value, "Missing effect " .. pass.Id .. "/" .. effect)
				f.attrs[`PassOff_{pass.Id}`] = true
				check(if type(value) == "boolean" then not f.perks.Has(f.player, effect) else f.perks.Get(f.player, effect) ~= value, "Disabled effect active: " .. pass.Id)
				f.attrs[`PassOff_{pass.Id}`] = nil
			end
		end
	end)
	case("offline income honors the paid part of an expired boost", function()
		local f = fixture()
		f.data.LastSeen = 9000; f.data.OfflineMiles = 0; f.data.Boosts.DoubleMilesHour = 9500
		local cell = { GetAttribute = function() return 10 end, SetAttribute = function() end }
		f.offline.Accrue(f.player, f.data, cell, 10000)
		check(f.data.OfflineMiles == 15000, "Expired paid boost lost its offline earnings")
	end)
	case("offline boost is capped, stacks with the pass, and is not counted twice", function()
		local f = fixture(); f.attrs.Pass_DoubleMiles = true
		f.data.LastSeen = 9000; f.data.OfflineMiles = 0; f.data.Boosts.DoubleMilesHour = 11000
		f.attrs.Boost_DoubleMilesHour = 11000
		local cell = { GetAttribute = function() return 10 end, SetAttribute = function() end }
		f.offline.Accrue(f.player, f.data, cell, 10000)
		check(f.data.OfflineMiles == 40000, "Active boost multiplied twice or lost pass bonus")
		f.data.OfflineMiles = 0; f.data.LastSeen = 1000; f.data.Boosts.DoubleMilesHour = 4600
		f.offline.Accrue(f.player, f.data, cell, 20000)
		check(f.data.OfflineMiles == 216000, "Offline cap discarded valid purchased boost time")
	end)
	case("rejoin preserves known cash pass and expired boost for offline accrual", function()
		local f = fixture()
		f.data.OwnedPasses = { DoubleMiles = true }
		f.data.Boosts.DoubleMilesHour = 90
		local rejoined = fixture(f.data)
		check(rejoined.attrs.Pass_DoubleMiles == true, "Known permanent pass unavailable at accrual")
		check(rejoined.data.Boosts.DoubleMilesHour == 90, "Boost deadline deleted before accrual")
	end)
	case("first cash-pass verification finishes before offline accrual", function()
		local f = fixture(); f.loadCashPass()
		check(f.attrs.Pass_DoubleMiles == true, "Offline income ran before ownership verification")
	end)
	case("Studio removal does not persist a phantom entitlement", function()
		local f = fixture(); f.studio(true)
		check(f.money.DebugGrant(f.player, "GuardianAngel", true) and f.data.OwnedPasses.GuardianAngel, "Grant cache missing")
		f.money.DebugGrant(f.player, "GuardianAngel", false)
		check(not f.data.OwnedPasses.GuardianAngel and not f.attrs.Pass_GuardianAngel, "Removed Studio grant returned on rejoin")
		f.money.DebugGrant(f.player, "NightVision", true); f.money.DebugResetPasses(f.player)
		check(next(f.data.OwnedPasses) == nil, "Reset retained cached Studio entitlements")
	end)
	return { Cases = cases, Checks = checks, Failures = failures }
end
