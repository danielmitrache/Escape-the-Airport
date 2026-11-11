--!strict
-- Studio only: "/cutscene" in chat plays the release cut scene for the player who typed it, with
-- any combination, and changes nothing (no ghost is made, nothing is saved). Every part is optional
-- and what is left out is rolled as a real release would roll it, except the type: without one, each
-- rarity goes through its types in turn. Spaces in a value are written _:
--   /cutscene rarity=Mythic mutation=Red-Eye dest=THE_MOON era=1980s year=1984 type=Pilot gate=40 new stored
--   /cutscene help     lists the values
-- "new" shows it as a first find; "stored" plays the no-room ending (SENT TO STORAGE).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunServiceRoblox = game:GetService("RunService")
local TextChatService = game:GetService("TextChatService")

local Config = (require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config") :: ModuleScript) :: any).Ghosts
local AllConfig = require(ReplicatedStorage.Shared.Config) :: any
local Server = script.Parent.Parent
local GhostService = require(Server:WaitForChild("Services"):WaitForChild("GhostService") :: ModuleScript) :: any
local Feedback = require(Server:WaitForChild("Util"):WaitForChild("Feedback") :: ModuleScript) :: any

local CutsceneCommand = {}
-- Without a type, each rarity goes through its types in order, so every one gets seen.
local nextType: { [Player]: { [string]: number } } = {}

-- The entry of a list whose name matches, ignoring case.
local function match(list: { any }, value: string?, nameOf: ((any) -> string)?): any
	if not value then
		return nil
	end
	for _, entry in list do
		local name = if nameOf then nameOf(entry) else entry
		if string.lower(name) == string.lower(value) then
			return entry
		end
	end
	return nil
end

local function byName(entry: any): string
	return entry.Name
end

local function help(): string
	local types, rarities = {}, {}
	for _, rarity in AllConfig.Suitcases.Rarities do
		table.insert(rarities, rarity.Name)
		for _, ghost in Config.Types[rarity.Name] or {} do
			table.insert(types, (string.gsub(ghost.Name, " ", "_")))
		end
	end
	local eras, mutations = {}, {}
	for _, era in Config.Eras do table.insert(eras, era.Name) end
	for _, mutation in Config.Mutations do table.insert(mutations, mutation.Name) end
	local cities = {}
	for _, list in { Config.Destinations, Config.RareDestinations } do
		for _, city in list do table.insert(cities, (string.gsub(city, " ", "_"))) end
	end
	return `rarity: {table.concat(rarities, ", ")}\ntype: {table.concat(types, ", ")}\nera: {table.concat(eras, ", ")} (year=YYYY)\n`
		.. `mutation: {table.concat(mutations, ", ")}\ndest: {table.concat(cities, ", ")}\nflags: new, stored`
end

local function play(player: Player, message: string)
	if string.find(message, "help") then
		Feedback.Send(player, "Toast", { text = "/cutscene: the values are in the Output window" })
		print("[CutsceneCommand]\n" .. help())
		return
	end
	local args: { [string]: string } = {}
	for key, value in string.gmatch(message, "(%a+)=(%S+)") do
		args[string.lower(key)] = (string.gsub(value, "_", " "))
	end
	-- A type decides the rarity unless one is given.
	local ghostType: string? = nil
	local typeRarity: string? = nil
	if args.type then
		for rarityName, list in Config.Types do
			local found = match(list, args.type, byName)
			if found then
				ghostType, typeRarity = found.Name, rarityName
			end
		end
	end
	local rarityEntry = match(AllConfig.Suitcases.Rarities, args.rarity, byName)
	local rarity = if rarityEntry then rarityEntry.Name elseif typeRarity then typeRarity
		else AllConfig.Suitcases.Rarities[math.random(#AllConfig.Suitcases.Rarities)].Name
	-- The gate the suitcase came from sets the odds shown (deeper is likelier for mutations and rare cities).
	local data = GhostService.Roll(rarity, tonumber(args.gate) or 1)
	if ghostType then
		data.type = ghostType
	else
		local list = Config.Types[rarity] or {}
		local turns = nextType[player] or {}
		nextType[player] = turns
		local index = (turns[rarity] or 0) % math.max(1, #list) + 1
		turns[rarity] = index
		if list[index] then
			data.type = list[index].Name
		end
	end
	local era = match(Config.Eras, args.era, byName)
	local year = tonumber(args.year)
	if year and not era then
		for _, candidate in Config.Eras do
			if year >= candidate.Years[1] and year <= candidate.Years[2] then
				era = candidate
			end
		end
	end
	if era then
		data.era = era.Name
		data.year = year or math.random(era.Years[1], era.Years[2])
	elseif year then
		data.year = year
	end
	local mutation = match(Config.Mutations, args.mutation, byName)
	if mutation then
		data.mutation = mutation.Name
	end
	if args.dest then
		data.destination = string.upper(args.dest)
	end
	data.rate = GhostService.GetRate(data)
	local cell = workspace:FindFirstChild("Hangar") and workspace.Hangar.Cells:FindFirstChild(`Cell_{player:GetAttribute("CellIndex")}`)
	if not cell then
		return
	end
	local stored = string.find(message, "stored") ~= nil
	local pad = (cell:FindFirstChild("GhostSlots") :: Instance):FindFirstChild("Slot_1")
	local machine = (cell:FindFirstChild("HatchSlots") :: Instance):FindFirstChild("Slot_1")
	Feedback.Send(player, "Ghost", {
		data = data,
		isNew = string.find(message, "%f[%a]new%f[%A]") ~= nil,
		count = 1,
		pad = if stored then nil else pad,
		machine = if stored then machine else nil,
		owner = player,
		preview = true,
	})
	print(`[CutsceneCommand] {player.Name}: {data.type} ({data.rarity}, {data.era} {data.year}, {data.mutation}, → {data.destination}){if stored then ", stored" else ""}`)
end

function CutsceneCommand.Init()
	if not RunServiceRoblox:IsStudio() then
		return
	end
	local command = Instance.new("TextChatCommand")
	command.Name = "CutsceneCommand"
	command.PrimaryAlias = "/cutscene"
	command.Triggered:Connect(function(source: TextSource, message: string)
		local player = Players:GetPlayerByUserId(source.UserId)
		if player then
			play(player, message)
		end
	end)
	command.Parent = TextChatService
	Players.PlayerRemoving:Connect(function(player: Player)
		nextType[player] = nil
	end)
end

return CutsceneCommand
