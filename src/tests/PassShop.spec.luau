--!strict
return function(source: string): any
	local start = assert(source:find("local function owns", 1, true))
	local finish = assert(source:find("local function ghost", start, true))
	local checks, activated = 0, nil
	local function check(ok, message) checks += 1; assert(ok, message) end
	local attrs, requests = {}, {}
	local player = {GetAttribute = function(_, key) return attrs[key] end}
	local cards = {}
	local buy = {Root = {Activated = {Connect = function(_, fn) activated = fn end}}, Price = {}, FontSize = 20}
	local remotes = setmetatable({}, {__index = function(_, key)
		return {FireServer = function(_, id) table.insert(requests, {key, id}) end}
	end})
	function remotes:WaitForChild(key) return self[key] end
	local args = {player = player, cards = cards, prices = {}, gui = {}, balance = {}, sections = {Passes = {Cards = {}}},
		V = {SetButton = function(button, label) button.Label = label end},
		Economy = {FormatCash = tostring}, CashPacks = {Rate = function() return 0 end},
		RS = {WaitForChild = function() return remotes end},
		Market = {GetProductInfo = function() return {} end, PromptGamePassPurchase = function() error("Client prompted pass purchase") end},
		task = {spawn = function(fn) fn() end}}
	local chunk = assert(loadstring(source:sub(start, finish - 1) .. "\nreturn {Refresh=refresh,Register=register}"))
	setfenv(chunk, setmetatable(args, {__index = getfenv()}))
	local shop = chunk()
	shop.Register({Pass = true, Section = "Passes", Data = {Id = "KeycardXray", GamePassId = 2088290673, Price = 99, Toggle = true}},
		{SetAttribute = function() end}, buy)
	shop.Refresh()
	check(buy.Label == "CHECK OWNERSHIP" and buy.Root.Active, "Unknown ownership shows price")
	activated(); check(requests[1][1] == "RequestGamePass" and requests[1][2] == "KeycardXray", "Purchase did not request server verification")
	attrs.PassChecking_KeycardXray = true; shop.Refresh()
	check(buy.Label == "CHECKING..." and not buy.Root.Active, "Pending verification can be clicked")
	attrs.PassChecking_KeycardXray = nil; attrs.PassChecked_KeycardXray = true; shop.Refresh()
	check(buy.Label == "99", "Verified unowned pass missing price")
	attrs.Pass_KeycardXray = true; shop.Refresh()
	check(buy.Label == "ON" and buy.Root.Active, "Owned pass not active")
	activated(); check(requests[2][1] == "PassToggle", "Owned pass offered purchase instead of toggle")
	attrs.PassOff_KeycardXray = true; shop.Refresh()
	check(buy.Label == "OFF" and buy.Root.Active, "Disabled pass cannot be activated")
	activated(); check(requests[3][1] == "PassToggle" and requests[3][2] == "KeycardXray", "OFF click did not toggle owned pass")
	return {checks = checks}
end
