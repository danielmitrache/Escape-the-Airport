--!strict
return function(source: string): any
	local checks, now, calls, prompts, fail, owned = 0, 100, 0, 0, false, false
	local function check(ok, message) checks += 1; assert(ok, message) end
	local attrs = {DataLoaded = true}
	local player: any = {Parent = true, UserId = 123}
	function player:GetAttribute(id) return attrs[id] end
	function player:SetAttribute(id, value) attrs[id] = value end
	local market = {}
	function market:UserOwnsGamePassAsync(_, id)
		calls += 1; check(id == 2088290673, "Incorrect pass ID")
		if fail then error("API unavailable") end
		return owned
	end
	function market:PromptGamePassPurchase(who, id)
		check(who == player and id == 2088290673, "Wrong purchase prompt")
		prompts += 1
	end
	local removing
	local environment = setmetatable({game = {GetService = function(_, name)
		return if name == "MarketplaceService" then market else {PlayerRemoving = {Connect = function(_, fn) removing = fn end}}
	end}, os = {clock = function() return now end}, task = {spawn = function(fn, ...) fn(...) end}}, {__index = getfenv()})
	local chunk = assert(loadstring(source)); setfenv(chunk, environment)
	local service = chunk().New({{Id = "KeycardXray", GamePassId = 2088290673}}, function(who, pass, value)
		who:SetAttribute(`Pass_{pass.Id}`, value)
	end)
	owned = true
	service.Refresh(player)
	check(attrs.Pass_KeycardXray == true and attrs.PassChecked_KeycardXray == true, "Owned pass not published")
	check(attrs.PassChecking_KeycardXray == nil, "Checking state stuck")
	service.RequestPurchase(player, "KeycardXray")
	check(prompts == 0, "Already-owned pass opened purchase")
	attrs.Pass_KeycardXray = nil; owned = false; now += 2
	service.RequestPurchase(player, "KeycardXray")
	check(prompts == 1 and attrs.PassChecked_KeycardXray == true, "Unowned pass cannot be purchased")
	now += 2; service.RequestPurchase(player, "KeycardXray")
	check(prompts == 1, "Concurrent purchase prompt")
	owned = true; service.PromptFinished(player, 2088290673)
	check(attrs.Pass_KeycardXray == true, "Already-owned/cancelled dialog failed to reconcile ownership")
	owned = false; service.Check(player, "KeycardXray")
	check(attrs.Pass_KeycardXray == true, "Legacy/debug entitlement revoked")
	attrs.Pass_KeycardXray = nil; fail = true; now += 2
	service.RequestPurchase(player, "KeycardXray")
	check(prompts == 1 and attrs.PassChecked_KeycardXray == nil, "Failed API check offered purchase")
	fail = false; now += 2; service.RequestPurchase(player, "KeycardXray")
	check(prompts == 2, "API error was not retryable")
	service.PromptFinished(player, 2088290673)
	attrs.DataLoaded = false; now += 2; local before = calls
	service.RequestPurchase(player, "KeycardXray"); service.RequestPurchase(player, 2088290673)
	service.RequestPurchase(player, "Invalid")
	check(calls == before and prompts == 2, "Invalid/unloaded request accepted")
	now += 6; service.Refresh(player); before = calls; service.Refresh(player)
	check(calls == before, "Refresh spam not throttled")
	removing(player); player.Parent = nil
	check(service.Check(player, "KeycardXray") == nil, "Departed player checked")
	return {checks = checks}
end
