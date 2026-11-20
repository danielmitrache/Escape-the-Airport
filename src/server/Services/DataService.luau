--!strict
-- Saving, with ProfileStore (session-locked: a profile is open on one server at a time, so a quick
-- rejoin or a second server cannot lose or duplicate anything). What is saved, per player: Miles
-- and upgrade levels (ShopService), the cell (HatchService: rack, machines with their server-time
-- deadlines, ghosts, pending automatic income) and the Lost & Found Registry. Ghosts keep making
-- Miles while the player is away, up to Config.Data.OfflineProductionHours.
--
-- In Studio, profiles go to their own store; without "Enable Studio Access to API Services",
-- ProfileStore keeps them in memory only (lost when the test stops).

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunServiceRoblox = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AllConfig = require(Shared:WaitForChild("Config") :: ModuleScript) :: any
local Config = AllConfig.Data
local Services = script.Parent
local ShopService = require(Services:WaitForChild("ShopService") :: ModuleScript) :: any
local HatchService = require(Services:WaitForChild("HatchService") :: ModuleScript) :: any
local GhostService = require(Services:WaitForChild("GhostService") :: ModuleScript) :: any
local ProfileStore = require(Services.Parent:WaitForChild("Vendor"):WaitForChild("ProfileStore") :: ModuleScript) :: any
local Feedback = require(Services.Parent:WaitForChild("Util"):WaitForChild("Feedback") :: ModuleScript) :: any
local OfflineMiles = require(Services.Parent.Util.OfflineMiles)
local GhostOdds = require(Shared:WaitForChild("GhostOdds") :: ModuleScript) :: any

local TEMPLATE = {
	Version = 1,
	Miles = 0,
	Upgrades = {},
	Cell = { Rack = {}, Machines = {}, Ghosts = {}, Unclaimed = 0 },
	-- [ghost type] = { Count, Eras = {[era] = true}, Mutations = {...}, Destinations = {...} }
	Registry = {},
	-- The rarest ghost ever let out of a suitcase, packed by GhostOdds.Encode (0: none yet). Given
	-- ghosts (the STARTER PACK's) do not count. For the RAREST GHOST board.
	RarestGhost = 0,
	-- The deepest gate ever reached (RecordService).
	BestGate = 0,
	-- Only successful non-tutorial extractions unlock advanced terminal departures.
	BestExtractionGate = 0,
	-- Runs through the baggage halls without the claim carousel since it last came up (its odds rise).
	CarouselMisses = 0,
	-- The first-time tutorial's step (TutorialService); "" until decided, "Done" once over.
	Tutorial = "",
	TutorialRewards = { ExtractionCash = false },
	-- How the tutorial ended ("completed" / "skipped"; "" for profiles from before this was kept), and
	-- whether the first run after it has been logged for analytics (FunnelService).
	TutorialOutcome = "",
	FirstRealRun = false,
	-- Retention (RetentionService): the daily reward's streak and last claim (os.time), whether the
	-- favorite prompt has been shown, and total seconds played (for that prompt's fallback).
	Daily = { Streak = 0, LastClaim = 0 },
	FavoritePrompted = false,
	PlaySeconds = 0,
	LastSeen = 0,
	OfflineMiles = 0,
	OfflineDouble = {},
	OfflineDoubleCredits = 0,
	-- Robux (MonetizationService): receipt ids already granted (newest last), boosts as the server
	-- time they end, revive tokens bought ahead, products bought once, and passes granted in Studio.
	Purchases = {},
	-- Full deduplication history; Purchases above is only the most recent receipts.
	ReceiptLedger = {},
	OwnedPasses = {},
	Boosts = {},
	Credits = { Revive = 0, FinishHatch = 0 },
	PendingFinishHatch = {},
	-- Cash offered before opening a Robux prompt, retained for delayed receipts and rejoins.
	CashPackQuotes = {},
	Bought = {},
	StudioPasses = {},
	-- Passes bought as a one-time developer product (before they existed as game passes), and the
	-- passes the player turned off in the inventory.
	Unlocks = {},
	PassesOff = {},
	-- Suitcases taken, and how many since the last of each rarity with a drought limit
	-- (SuitcaseService, Config.Suitcases.LuckyBreak).
	Luck = { Taken = 0, Epic = 0, Legendary = 0 },
	-- Releases since the last rare destination, and since the last of each mutation (GhostService).
	Pity = { RareDestination = 0, Mutations = {} },
}

local DataService = {}

local store: any
local profiles: { [Player]: any } = {}
local leaving: { [Player]: boolean } = {}
local loadedCallbacks: { (player: Player, profile: any) -> () } = {}

-- The live game state into the profile, right before every save.
local function snapshot(player: Player)
	local profile = profiles[player]
	if not profile or leaving[player] then
		return
	end
	local shop = ShopService.Export(player)
	profile.Data.Miles = shop.Miles
	profile.Data.Upgrades = shop.Upgrades
	profile.Data.Cell = HatchService.Export(player)
	profile.Data.BestGate = math.max(profile.Data.BestGate or 0, (player:GetAttribute("BestGate") :: number?) or 0)
	profile.Data.BestExtractionGate = math.max(profile.Data.BestExtractionGate or 0, (player:GetAttribute("BestExtractionGate") :: number?) or 0)
	profile.Data.CarouselMisses = (player:GetAttribute("CarouselMisses") :: number?) or 0
	local step = player:GetAttribute("TutorialStep") :: string?
	if step then
		profile.Data.Tutorial = step
	end
	profile.Data.TutorialOutcome = (player:GetAttribute("TutorialOutcome") :: string?) or profile.Data.TutorialOutcome or ""
	profile.Data.FirstRealRun = profile.Data.FirstRealRun == true or player:GetAttribute("FirstRealRun") == true
	profile.Data.AnnouncementTaught = profile.Data.AnnouncementTaught == true or player:GetAttribute("AnnouncementTaught") == true
	profile.Data.GroupRewardClaimed = profile.Data.GroupRewardClaimed == true or player:GetAttribute("GroupRewardClaimed") == true
	local realRuns = player:GetAttribute("RealRuns") :: number?
	if realRuns then
		profile.Data.RealRuns = math.max(profile.Data.RealRuns or 0, realRuns)
	end
	profile.Data.LastSeen = os.time()
end

local function publishRegistry(player: Player)
	local profile = profiles[player]
	if profile then
		local registry = profile.Data.Registry
		player:SetAttribute("Registry", HttpService:JSONEncode(registry))
		-- Every ghost ever let out of a suitcase, for the tag over the player's head.
		local saved = 0
		for _, entry in registry do
			saved += entry.Count or 0
		end
		player:SetAttribute("GhostsSaved", saved)
		-- Ghost types found, for the COLLECTORS board.
		local types = 0
		for _ in registry do
			types += 1
		end
		player:SetAttribute("GhostTypesFound", types)
		player:SetAttribute("RarestGhost", profile.Data.RarestGhost or 0)
	end
end

-- Ghost types that were renamed: old saves get the new name.
local RENAMED: { [string]: string } = {
	["Grandma"] = "The Surfer",
}

-- Destinations that were dropped (only big cities stay): old saves get the replacement.
local RENAMED_DESTINATIONS: { [string]: string } = {
	["CRAIOVA"] = "NEW YORK",
	["BUCHAREST"] = "DUBAI",
}

-- The Registry's card for one ghost, newest first, at most Ghosts.RegistrySpecimens per type.
local function addSpecimen(entry: any, ghost: any)
	entry.Specimens = entry.Specimens or {}
	for _, specimen in entry.Specimens do
		if specimen.Id == ghost.id then
			return
		end
	end
	table.insert(entry.Specimens, 1, {
		Id = ghost.id,
		Height = ghost.height,
		Weight = ghost.weight,
		Year = ghost.year,
		Era = ghost.era,
		Mutation = ghost.mutation,
		Destination = ghost.destination,
		Gate = ghost.gate,
		Rate = GhostService.GetRate(ghost),
		At = os.time(),
	})
	while #entry.Specimens > AllConfig.Ghosts.RegistrySpecimens do
		table.remove(entry.Specimens)
	end
end

local function migrate(data: any)
	for _, ghost in data.Cell.Ghosts do
		ghost.Type = RENAMED[ghost.Type] or ghost.Type
		ghost.Destination = RENAMED_DESTINATIONS[ghost.Destination] or ghost.Destination
		-- Ghosts saved before they were one of a kind get an ID, a height, a weight and a year, and a
		-- card in the Registry.
		if ghost.Id == nil then
			local filled = GhostService.FillSpecimen({
				type = ghost.Type,
				rarity = ghost.Rarity,
				era = ghost.Era,
				mutation = ghost.Mutation,
				destination = ghost.Destination,
				gate = ghost.Gate or 1,
			})
			ghost.Id, ghost.Height, ghost.Weight, ghost.Year = filled.id, filled.height, filled.weight, filled.year
			local entry = data.Registry[ghost.Type]
			if entry then
				addSpecimen(entry, filled)
			end
		end
	end
	for _, ghost in data.Cell.GhostInventory or {} do
		ghost.type = RENAMED[ghost.type] or ghost.type
		ghost.destination = RENAMED_DESTINATIONS[ghost.destination] or ghost.destination
	end
	for _, entry in data.Registry do
		local found = entry.Destinations
		if found then
			for old, new in RENAMED_DESTINATIONS do
				if found[old] then
					found[old] = nil
					found[new] = true
				end
			end
		end
	end
	for old, new in RENAMED do
		local entry = data.Registry[old]
		if entry then
			data.Registry[old] = nil
			local into = data.Registry[new]
			if not into then
				data.Registry[new] = entry
			else
				into.Count = (into.Count or 0) + (entry.Count or 0)
				for _, key in { "Eras", "Mutations", "Destinations" } do
					into[key] = into[key] or {}
					for name in entry[key] or {} do
						into[key][name] = true
					end
				end
			end
		end
	end
end

local function recordDiscovery(player: Player, ghost: any, pad: BasePart?, machine: BasePart?, source: string?)
	local profile = profiles[player]
	if not profile then
		return
	end
	local registry = profile.Data.Registry
	local entry = registry[ghost.type]
	local isNew = entry == nil
	if not entry then
		entry = { Count = 0, Eras = {}, Mutations = {}, Destinations = {} }
		registry[ghost.type] = entry
	end
	entry.Count += 1
	entry.Eras[ghost.era] = true
	entry.Mutations[ghost.mutation] = true
	entry.Destinations[ghost.destination] = true
	addSpecimen(entry, ghost)
	GhostService.RecordPity(profile.Data.Pity, ghost)
	-- The rarest ghost so far, by the odds of that very ghost (not for a given one).
	if source == nil then
		local oneIn = GhostOdds.OneIn(GhostOdds.Chance(ghost))
		if oneIn > GhostOdds.Decode(profile.Data.RarestGhost or 0).oneIn then
			profile.Data.RarestGhost = GhostOdds.Encode(ghost, oneIn)
		end
	end
	publishRegistry(player)
	local payload = table.clone(ghost)
	payload.rate = GhostService.GetRate(ghost)
	Feedback.Broadcast("Ghost", { data = payload, isNew = isNew, count = entry.Count, pad = pad, machine = machine, owner = player, source = source })
	if AllConfig.Feedback.Tiers[ghost.rarity] and AllConfig.Feedback.Tiers[ghost.rarity].Server then
		Feedback.Broadcast("Announce", {
			text = `{player.DisplayName} hatched {if isNew then "a NEW " else ""}{string.upper(ghost.rarity)} ghost: {string.upper(ghost.type)}`,
			rarity = ghost.rarity,
			owner = player,
		})
	end
end

local function waitForCell(player: Player): boolean
	local deadline = os.clock() + 10
	while player.Parent and player:GetAttribute("CellIndex") == nil and os.clock() < deadline do
		task.wait(0.1)
	end
	return player.Parent ~= nil and player:GetAttribute("CellIndex") ~= nil
end

local function onPlayerAdded(player: Player)
	local joinedAt = os.time()
	local profile = store:StartSessionAsync(`Player_{player.UserId}`, {
		Cancel = function()
			return player.Parent ~= Players
		end,
	})
	if not profile then
		if player.Parent then
			player:Kick("Your data could not be loaded. Please rejoin.")
		end
		return
	end
	profile:AddUserId(player.UserId)
	profile:Reconcile()
	migrate(profile.Data)
	profile.OnSessionEnd:Connect(function()
		profiles[player] = nil
		-- Closed on purpose (leaving, or ReplaceAndKick with its own message): not "opened elsewhere".
		if player.Parent == Players and not leaving[player] then
			player:Kick("Your data was opened somewhere else. Please rejoin.")
		end
	end)
	if player.Parent ~= Players or not waitForCell(player) then
		profile:EndSession()
		return
	end
	profiles[player] = profile
	profile.OnSave:Connect(function()
		snapshot(player)
	end)

	local data = profile.Data
	ShopService.Import(player, { Miles = data.Miles, Upgrades = data.Upgrades })
	HatchService.Import(player, data.Cell)
	player:SetAttribute("BestGate", math.max(data.BestGate or 0, (player:GetAttribute("BestGate") :: number?) or 0))
	-- Old BestGate records include failed runs, so they cannot prove an extraction.
	player:SetAttribute("BestExtractionGate", math.max(0, data.BestExtractionGate or 0))
	player:SetAttribute("CarouselMisses", data.CarouselMisses or 0)
	-- Profiles from before the tutorial, with progress in them, have nothing to learn.
	if data.Tutorial == "" then
		local played = (data.BestGate or 0) > 0 or next(data.Registry) ~= nil or (data.Miles or 0) > 0 or next(data.Cell.Ghosts) ~= nil
		data.Tutorial = if played then "Done" else "Terminal"
	end
	player:SetAttribute("TutorialStep", data.Tutorial)
	player:SetAttribute("TutorialOutcome", data.TutorialOutcome or "")
	player:SetAttribute("FirstRealRun", data.FirstRealRun == true)
	-- Real runs started (NewPlayerAssistService). Not in the template on purpose: a profile from before
	-- it was kept counts as past the assisted runs once it has had a real run.
	if typeof(data.RealRuns) ~= "number" then
		data.RealRuns = if data.FirstRealRun == true then AllConfig.NewPlayerAssist.Runs else 0
	end
	player:SetAttribute("RealRuns", data.RealRuns)
	-- Sat out an Announcement once already: no more help on screen for it.
	player:SetAttribute("AnnouncementTaught", data.AnnouncementTaught == true)
	-- The community group's free suitcase, once per player (GroupRewardService).
	player:SetAttribute("GroupRewardClaimed", data.GroupRewardClaimed == true)
	-- Restore passes, boosts and gear before offline income. Ownership verification may yield.
	for _, callback in loadedCallbacks do
		callback(player, profile)
	end
	if player.Parent ~= Players or not profile:IsActive() then return end
	local index = player:GetAttribute("CellIndex") :: number
	local cell = workspace.Hangar.Cells:FindFirstChild(`Cell_{index}`) :: Model
	OfflineMiles.Accrue(player, data, cell, joinedAt)
	-- Accrual needs expired boost deadlines to pay for the time before they ran out.
	for id, ends in data.Boosts do
		if ends <= workspace:GetServerTimeNow() then data.Boosts[id] = nil end
	end
	data.LastSeen = os.time()
	publishRegistry(player)
	player:SetAttribute("DataLoaded", true)
	print(`[DataService] {player.Name}: profile loaded ({ProfileStore.DataStoreState}), {data.Miles} Miles`)
end

local function onPlayerRemoving(player: Player)
	local profile = profiles[player]
	if profile then
		snapshot(player)
		leaving[player] = true
		profiles[player] = nil
		profile:EndSession()
		print(`[DataService] {player.Name}: profile saved and closed`)
	end
	HatchService.ClearCell(player)
	leaving[player] = nil
end

local function deepCopy(value: any): any
	if type(value) ~= "table" then return value end
	local copy = {}
	for key, item in value do copy[key] = deepCopy(item) end
	return copy
end

-- The live game state (cash, upgrades, cell, tutorial...) written into the profile now, as before a save.
function DataService.Snapshot(player: Player)
	snapshot(player)
end

-- A fresh profile (a copy of the template), as a player joining for the first time has.
function DataService.NewProfileData(): any
	return deepCopy(TEMPLATE)
end

-- Puts this data in the player's profile, saves it and closes the session, then kicks them with
-- the message: on their next join they start from it. Nothing of the current session is written
-- over it (no snapshot of the live attributes). For the /newplayer test command. Returns false
-- when the profile is not open.
function DataService.ReplaceAndKick(player: Player, data: any, message: string): boolean
	local profile = profiles[player]
	if not profile or player:GetAttribute("DataLoaded") ~= true then return false end
	leaving[player] = true
	profiles[player] = nil
	for key in profile.Data do profile.Data[key] = nil end
	for key, item in deepCopy(data) do profile.Data[key] = item end
	-- Kicked only once the new data is really written (EndSession only starts the save): a session
	-- stopped right after the kick must not leave an older save to land later and undo this.
	local saved = false
	local connection = profile.OnAfterSave:Connect(function() saved = true end)
	profile:EndSession()
	local deadline = os.clock() + 15
	while not saved and os.clock() < deadline do task.wait(0.1) end
	connection:Disconnect()
	print(`[DataService] {player.Name}: profile replaced ({if saved then "saved" else "save not confirmed"}): {message}`)
	player:Kick(message)
	return true
end

-- The player's open profile, nil while it loads or after they left.
function DataService.GetProfile(player: Player): any
	return profiles[player]
end

-- Receipts can arrive on rejoin before the offline reward has been restored.
function DataService.WaitForProfile(player: Player, timeout: number): any
	local deadline = os.clock() + timeout
	while player.Parent and os.clock() < deadline do
		local profile = profiles[player]
		if profile and player:GetAttribute("DataLoaded") == true then return profile end
		task.wait(0.2)
	end
	return nil
end

-- Called once a player's profile has loaded (and the cell is back), before offline income.
function DataService.OnLoaded(callback: (player: Player, profile: any) -> ())
	table.insert(loadedCallbacks, callback)
end

function DataService.Init()
	local name = if RunServiceRoblox:IsStudio() then Config.StudioStoreName else Config.StoreName
	store = ProfileStore.New(name, TEMPLATE)
	HatchService.OnGhostReleased(recordDiscovery)
	HatchService.SetPitySource(function(player: Player): any?
		local profile = profiles[player]
		return profile and profile.Data.Pity
	end)
end

function DataService.Start()
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
	Players.PlayerRemoving:Connect(onPlayerRemoving)
end

return DataService
