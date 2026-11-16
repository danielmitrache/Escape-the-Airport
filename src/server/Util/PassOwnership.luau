--!strict
-- The server checks Roblox ownership before showing a pass purchase prompt, including in Studio.
local Market = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local Ownership = {}

function Ownership.New(passes: {any}, publish: (Player, any, boolean) -> ())
	local byId, byGamePass = {}, {}
	for _, pass in passes do
		byId[pass.Id] = pass
		if (pass.GamePassId or 0) > 0 then byGamePass[pass.GamePassId] = pass end
	end
	local checking, lastRefresh, lastRequest, prompting = {}, {}, {}, {}
	local api = {}

	function api.Check(player: Player, id: string): boolean?
		local pass = byId[id]
		if not pass or (pass.GamePassId or 0) <= 0 or not player.Parent then return nil end
		local pending = checking[player] or {}
		checking[player] = pending
		if pending[id] then return nil end
		pending[id] = true
		player:SetAttribute(`PassChecking_{id}`, true)
		local ok, owned = pcall(Market.UserOwnsGamePassAsync, Market, player.UserId, pass.GamePassId)
		pending[id] = nil
		if not player.Parent then return nil end
		if ok then
			-- Legacy product unlocks and Studio test grants also remain valid entitlements.
			if owned then publish(player, pass, true) end
			player:SetAttribute(`PassChecked_{id}`, true)
		else
			player:SetAttribute(`PassChecked_{id}`, nil)
		end
		player:SetAttribute(`PassChecking_{id}`, nil)
		return if ok then owned else nil
	end

	function api.Refresh(player: Player)
		local now = os.clock()
		if now - (lastRefresh[player] or -math.huge) < 5 then return end
		lastRefresh[player] = now
		for id, pass in byId do
			if (pass.GamePassId or 0) > 0 then task.spawn(api.Check, player, id) end
		end
	end

	function api.RequestPurchase(player: Player, id: unknown)
		if typeof(id) ~= "string" or not byId[id] or prompting[player]
			or player:GetAttribute("DataLoaded") ~= true then return end
		local now = os.clock()
		if now - (lastRequest[player] or -math.huge) < 1 then return end
		lastRequest[player] = now
		local owned = api.Check(player, id)
		if owned == nil or owned or player:GetAttribute(`Pass_{id}`) == true or not player.Parent then return end
		local pass = byId[id]
		prompting[player] = pass.GamePassId
		local ok = pcall(Market.PromptGamePassPurchase, Market, player, pass.GamePassId)
		if not ok then prompting[player] = nil end
	end

	function api.PromptFinished(player: Player, gamePassId: number)
		local pass = byGamePass[gamePassId]
		if not pass then return end
		if prompting[player] == gamePassId then prompting[player] = nil end
		-- Roblox refreshes its ownership cache when this event fires, including an already-owned
		-- prompt that did not make a new purchase. A cancelled dialog must also be reconciled.
		task.spawn(api.Check, player, pass.Id)
	end

	Players.PlayerRemoving:Connect(function(player)
		checking[player], lastRefresh[player], lastRequest[player], prompting[player] = nil, nil, nil, nil
	end)
	return api
end

return Ownership
