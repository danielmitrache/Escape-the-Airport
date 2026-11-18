--!strict
-- What a player has going for them, from every source at once: game passes they own (Pass_<Id>),
-- minus the ones they turned off (PassOff_<Id>), and boosts still running (Boost_<Id> = server time
-- it ends). MonetizationService and PassToggleService set those attributes; the server decides with
-- these numbers, clients show them.
--
--   Perks.Get(player, "MilesMult") -> 2      Perks.Has(player, "NightVision") -> true

local Config = require(script.Parent:WaitForChild("Config") :: ModuleScript) :: any

local Perks = {}

-- How each effect combines: multiplied, added, or on/off.
local KIND: { [string]: string } = {
	MilesMult = "mult",
	SpeedMult = "mult",
	HatchMult = "mult",
	MalaiseMult = "mult",
	GazeMult = "mult",
	SlowMult = "mult",
	FlashlightRange = "mult",
	Luck = "add",
	Revives = "add",
	CarryBonus = "add",
	PadBonus = "add",
	MachineBonus = "add",
	RackBonus = "add",
	StartPizza = "add",
	NightVision = "flag",
	CleanerRepel = "flag",
	KeycardXray = "flag",
	PizzaXray = "flag",
}

local passes: { [string]: any } = {}
for _, pass in Config.Monetization.Passes do
	passes[pass.Id] = pass
end

local function now(): number
	return workspace:GetServerTimeNow()
end

-- Every effects table that applies to the player right now.
local function sources(player: Player, includeBoosts: boolean?): { any }
	local list = {}
	for id, pass in passes do
		-- A pass the player turned off in the inventory (PassOff_<Id>) does nothing.
		if player:GetAttribute(`Pass_{id}`) == true and player:GetAttribute(`PassOff_{id}`) ~= true then
			table.insert(list, pass.Effects)
		end
	end
	if includeBoosts == false then return list end
	local time = now()
	for id, boost in Config.Monetization.Boosts do
		local ends = player:GetAttribute(`Boost_{id}`) :: number?
		if ends and ends > time then
			table.insert(list, boost.Effects)
		end
	end
	return list
end

function Perks.Get(player: Player, key: string, includeBoosts: boolean?): number
	local kind = KIND[key]
	assert(kind and kind ~= "flag", `Perks.Get: unknown or on/off effect {key}`)
	local value = if kind == "mult" then 1 else 0
	for _, effects in sources(player, includeBoosts) do
		local add = effects[key]
		if type(add) == "number" then
			value = if kind == "mult" then value * add else value + add
		end
	end
	return value
end

function Perks.Has(player: Player, key: string): boolean
	assert(KIND[key] == "flag", `Perks.Has: {key} is not an on/off effect`)
	for _, effects in sources(player) do
		if effects[key] == true then
			return true
		end
	end
	return false
end

-- Seconds left on a boost (0 when it is not running).
function Perks.BoostLeft(player: Player, id: string): number
	local ends = player:GetAttribute(`Boost_{id}`) :: number?
	return if ends then math.max(0, ends - now()) else 0
end

-- How many pads, machines and rack spots the player's cell has open.
function Perks.CellCapacity(player: Player): (number, number, number)
	local cell = Config.Cell
	return cell.Pads + 2 * math.clamp((player:GetAttribute("Upgrade_GhostSpace") :: number?) or 0, 0, #cell.Upgrades[1].Prices),
		cell.Machines + math.clamp((player:GetAttribute("Upgrade_Incubators") :: number?) or 0, 0, #cell.Upgrades[2].Prices),
		cell.RackSpots + 2 * math.clamp((player:GetAttribute("Upgrade_RackSpace") :: number?) or 0, 0, #cell.Upgrades[3].Prices) + Perks.Get(player, "RackBonus")
end

function Perks.MaxSuitcases(player: Player): number
	return Config.Suitcases.MaxCarried + Perks.Get(player, "CarryBonus")
end

return Perks
