--!strict
-- The locker: run gear bought once with Miles (Config.Locker.Items), weaker than what Robux buys.
-- Up to Perks.LoadoutSlots of it is equipped and goes into every run. Owned gear is the Items
-- attribute, equipped gear the Loadout attribute (comma lists), both saved in the profile; Perks
-- reads Loadout. Clients ask through Remotes/Locker: ("Buy", id), ("Equip", id), ("Unequip", id),
-- only in the hangar; and ("Toggle", passId) turns a pass the player owns (one marked Toggle) off
-- or back on (PassOff_<Id>, saved as PassesOff).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = (require(Shared:WaitForChild("Config") :: ModuleScript) :: any).Locker
local Perks = require(Shared:WaitForChild("Perks") :: ModuleScript) :: any
local Services = script.Parent
local DataService = require(Services:WaitForChild("DataService") :: ModuleScript) :: any
local Util = Services.Parent:WaitForChild("Util")
local Feedback = require(Util:WaitForChild("Feedback") :: ModuleScript) :: any
local PerkEvents = require(Util:WaitForChild("PerkEvents") :: ModuleScript) :: any

local LockerService = {}

local items: { [string]: any } = {}
local togglePasses: { [string]: boolean } = {}
local lastRequest: { [Player]: number } = {}

local function publishPassesOff(player: Player, data: any)
	for id in togglePasses do
		local off = data.PassesOff[id] == true
		if (player:GetAttribute(`PassOff_{id}`) == true) ~= off then
			player:SetAttribute(`PassOff_{id}`, if off then true else nil)
			PerkEvents.Fire(player)
		end
	end
end

local function publish(player: Player, data: any)
	local owned = {}
	for id in data.Items do
		if items[id] then
			table.insert(owned, id)
		end
	end
	table.sort(owned)
	player:SetAttribute("Items", table.concat(owned, ","))
	local before = player:GetAttribute("Loadout")
	local loadout = table.concat(data.Loadout, ",")
	player:SetAttribute("Loadout", loadout)
	if before ~= loadout then
		PerkEvents.Fire(player)
	end
end

-- Equipped gear that is no longer owned or no longer fits (fewer slots) comes off.
local function tidy(player: Player, data: any)
	local slots = Perks.LoadoutSlots(player)
	local kept = {}
	for _, id in data.Loadout do
		if items[id] and data.Items[id] and not table.find(kept, id) and #kept < slots then
			table.insert(kept, id)
		end
	end
	data.Loadout = kept
end

local function onRequest(player: Player, action: unknown, id: unknown)
	local time = os.clock()
	if time - (lastRequest[player] or 0) < Config.Cooldown then
		return
	end
	lastRequest[player] = time
	local profile = DataService.GetProfile(player)
	if not profile or typeof(action) ~= "string" or typeof(id) ~= "string" then
		return
	end
	if player:GetAttribute("RunId") ~= nil then
		return
	end
	local data = profile.Data
	if action == "Toggle" then
		if togglePasses[id] and player:GetAttribute(`Pass_{id}`) == true then
			data.PassesOff[id] = if data.PassesOff[id] then nil else true
			publishPassesOff(player, data)
		end
		return
	end
	if not items[id] then
		return
	end
	local item = items[id]
	if action == "Buy" then
		local miles = (player:GetAttribute("Miles") :: number?) or 0
		if data.Items[id] then
			return
		end
		if miles < item.Price then
			Feedback.Send(player, "PurchaseFailed", { id = id, reason = "Not enough Miles" })
			return
		end
		player:SetAttribute("Miles", miles - item.Price)
		data.Items[id] = true
		-- Straight into a free slot, if there is one.
		if #data.Loadout < Perks.LoadoutSlots(player) then
			table.insert(data.Loadout, id)
		end
		Feedback.Send(player, "GearBought", { id = id, name = item.Name })
		print(`[LockerService] {player.Name} bought {id} for {item.Price} Miles`)
	elseif action == "Equip" then
		if not data.Items[id] or table.find(data.Loadout, id) then
			return
		end
		if #data.Loadout >= Perks.LoadoutSlots(player) then
			Feedback.Send(player, "PurchaseFailed", { id = id, reason = "No free slot" })
			return
		end
		table.insert(data.Loadout, id)
	elseif action == "Unequip" then
		local index = table.find(data.Loadout, id)
		if index then
			table.remove(data.Loadout, index)
		end
	else
		return
	end
	tidy(player, data)
	publish(player, data)
end

function LockerService.Init()
	for _, item in Config.Items do
		items[item.Id] = item
	end
	for _, pass in (require(Shared:WaitForChild("Config") :: ModuleScript) :: any).Monetization.Passes do
		if pass.Toggle then
			togglePasses[pass.Id] = true
		end
	end
	local remote = (ReplicatedStorage:WaitForChild("Remotes") :: Folder):WaitForChild("Locker") :: RemoteEvent
	remote.OnServerEvent:Connect(onRequest)
	DataService.OnLoaded(function(player: Player, profile: any)
		tidy(player, profile.Data)
		publish(player, profile.Data)
		publishPassesOff(player, profile.Data)
	end)
	-- Losing VIP (Studio /ungrant) takes a slot away.
	PerkEvents.OnChanged(function(player: Player)
		local profile = DataService.GetProfile(player)
		if profile then
			local before = table.concat(profile.Data.Loadout, ",")
			tidy(player, profile.Data)
			if table.concat(profile.Data.Loadout, ",") ~= before then
				publish(player, profile.Data)
			end
		end
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		lastRequest[player] = nil
	end)
end

function LockerService.Start() end

return LockerService
