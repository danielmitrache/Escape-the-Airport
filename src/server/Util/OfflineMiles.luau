--!strict
local Shared = game:GetService("ReplicatedStorage").Shared
local AllConfig = require(Shared.Config)
local Config = AllConfig.Data
local Perks = require(Shared.Perks)
local OfflineMiles = {}

function OfflineMiles.Amount(data: any): number
	local available = math.floor(data.OfflineMiles)
	local purchase = data.OfflineDouble
	-- A pending checkout keeps its original quote even if the player earns more on a later visit.
	if purchase.Amount and not purchase.Collected then
		return math.min(available, purchase.Amount)
	end
	return available
end

function OfflineMiles.Publish(player: Player, data: any)
	player:SetAttribute("OfflineDoubleCredit", data.OfflineDoubleCredits > 0)
	player:SetAttribute("OfflineMilesPending", OfflineMiles.Amount(data))
end

function OfflineMiles.Accrue(player: Player, data: any, cell: Model, joinedAt: number)
	local away = if data.LastSeen > 0 then math.max(0, joinedAt - data.LastSeen) else 0
	local showClaim = away > Config.OfflineClaimMinimumSeconds
	if away > 0 then
		local seconds = math.min(away, Config.OfflineProductionHours * 3600)
		local rate = (cell:GetAttribute("MilesRate") :: number?) or 0
		-- A paid boost earns its bonus only during the part of the absence before it expired.
		-- Use the first capped hours after departure, including boost time already paid for.
		local from, untilTime = data.LastSeen, data.LastSeen + seconds
		local cuts = { from, untilTime }
		for id, ends in data.Boosts or {} do
			local boost = AllConfig.Monetization.Boosts[id]
			if boost and boost.Effects.MilesMult and ends > from and ends < untilTime then table.insert(cuts, ends) end
		end
		table.sort(cuts)
		local earned = 0
		local passMultiplier = Perks.Get(player, "MilesMult", false)
		for i = 2, #cuts do
			local multiplier = passMultiplier
			for id, ends in data.Boosts or {} do
				local boost = AllConfig.Monetization.Boosts[id]
				if boost and boost.Effects.MilesMult and ends > cuts[i - 1] then multiplier *= boost.Effects.MilesMult end
			end
			earned += rate * (cuts[i] - cuts[i - 1]) * multiplier
		end
		if showClaim then
			data.OfflineMiles += earned
		else
			-- Short breaks pay through the cell's normal automatic payout.
			cell:SetAttribute("Unclaimed", ((cell:GetAttribute("Unclaimed") :: number?) or 0) + earned)
		end
	end
	player:SetAttribute("OfflineClaimEligible", showClaim)
	OfflineMiles.Publish(player, data)
end

local function pay(player: Player, data: any, amount: number)
	player:SetAttribute("Miles", ((player:GetAttribute("Miles") :: number?) or 0) + amount)
	OfflineMiles.Publish(player, data)
end

function OfflineMiles.Collect(player: Player, data: any): boolean
	local amount = OfflineMiles.Amount(data)
	if amount <= 0 then return false end
	data.OfflineMiles -= amount
	if data.OfflineDouble.Amount then data.OfflineDouble.Collected = true end
	if data.OfflineDoubleCredits > 0 then
		data.OfflineDoubleCredits -= 1
		amount *= 2
	end
	pay(player, data, amount)
	return true
end

function OfflineMiles.GrantDouble(player: Player, data: any)
	local purchase = data.OfflineDouble
	if not purchase.Amount then
		-- An untargeted receipt still gives the player a paid double on their next offline claim.
		data.OfflineDoubleCredits += 1
		OfflineMiles.Publish(player, data)
		return
	end
	data.OfflineDouble = {}
	local amount = purchase.Amount
	if not purchase.Collected then
		data.OfflineMiles -= amount
		amount *= 2
	end
	pay(player, data, amount)
end

return OfflineMiles
