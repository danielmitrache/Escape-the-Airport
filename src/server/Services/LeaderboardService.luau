--!strict
-- Four global leaderboards, across every server: the deepest gate reached (BestGate), Miles per
-- second (the cell's IncomePerSecond, passes and boosts included), the rarest ghost ever found
-- (RarestGhost, GhostOdds) and how many ghost types were found (GhostTypesFound). Each player's value goes into an
-- OrderedDataStore when it changes (checked every Refresh seconds, and once more on leaving); the
-- top Size of each are read back on the same beat, with names, and published as JSON on
-- ReplicatedStorage (Leaderboard_<Id>) for the boards in the hangar (LeaderboardController).
-- Studio writes to its own stores.

local Players = game:GetService("Players")
local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunServiceRoblox = game:GetService("RunService")
local UserService = game:GetService("UserService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = (require(Shared:WaitForChild("Config") :: ModuleScript) :: any).Leaderboards

local LeaderboardService = {}

type Board = { Id: string, Store: OrderedDataStore, Read: (player: Player) -> number }

local boards: { Board } = {}
-- What each player last wrote to each board, to write only on change.
local written: { [Player]: { [string]: number } } = {}
local names: { [number]: string } = {}

local function cellOf(player: Player): Instance?
	local index = player:GetAttribute("CellIndex")
	local hangar = workspace:FindFirstChild("Hangar")
	local cells = hangar and hangar:FindFirstChild("Cells")
	return cells and index and cells:FindFirstChild(`Cell_{index}`)
end

local function write(player: Player)
	if player:GetAttribute("DataLoaded") ~= true then
		return
	end
	local last = written[player] or {}
	written[player] = last
	for _, board in boards do
		local value = math.floor(board.Read(player))
		if value > 0 and value ~= last[board.Id] then
			local ok, err = pcall(board.Store.SetAsync, board.Store, tostring(player.UserId), value)
			if ok then
				last[board.Id] = value
			else
				warn(`[LeaderboardService] {board.Id}: could not save {player.Name}: {err}`)
			end
		end
	end
end

-- Display names for ids not seen yet, in one request.
local function fillNames(ids: { number })
	local missing = {}
	for _, id in ids do
		if not names[id] then
			table.insert(missing, id)
		end
	end
	if #missing == 0 then
		return
	end
	local ok, infos = pcall(UserService.GetUserInfosByUserIdsAsync, UserService, missing)
	if ok then
		for _, info in infos do
			names[info.Id] = info.DisplayName
		end
	end
end

local function read(board: Board)
	local ok, pages = pcall(board.Store.GetSortedAsync, board.Store, false, Config.Size)
	if not ok then
		warn(`[LeaderboardService] {board.Id}: could not read: {pages}`)
		return
	end
	local page = pages:GetCurrentPage()
	local ids = {}
	for _, entry in page do
		table.insert(ids, tonumber(entry.key) :: number)
	end
	fillNames(ids)
	local entries = {}
	for _, entry in page do
		local id = tonumber(entry.key) :: number
		table.insert(entries, { Id = id, Name = names[id] or `#{id}`, Value = entry.value })
	end
	ReplicatedStorage:SetAttribute(`Leaderboard_{board.Id}`, HttpService:JSONEncode(entries))
end

function LeaderboardService.Init()
	local suffix = if RunServiceRoblox:IsStudio() then Config.StudioSuffix else ""
	table.insert(boards, {
		Id = "Gate",
		Store = DataStoreService:GetOrderedDataStore(Config.GateStore .. suffix),
		Read = function(player: Player): number
			return (player:GetAttribute("BestGate") :: number?) or 0
		end,
	})
	table.insert(boards, {
		Id = "Earners",
		Store = DataStoreService:GetOrderedDataStore(Config.EarnersStore .. suffix),
		Read = function(player: Player): number
			local cell = cellOf(player)
			return if cell then (cell:GetAttribute("IncomePerSecond") :: number?) or 0 else 0
		end,
	})
	-- The rarest ghost, packed with its odds first (GhostOdds.Encode), so the rarest sorts on top.
	table.insert(boards, {
		Id = "Rarest",
		Store = DataStoreService:GetOrderedDataStore(Config.RarestStore .. suffix),
		Read = function(player: Player): number
			return (player:GetAttribute("RarestGhost") :: number?) or 0
		end,
	})
	table.insert(boards, {
		Id = "Collectors",
		Store = DataStoreService:GetOrderedDataStore(Config.CollectorsStore .. suffix),
		Read = function(player: Player): number
			return (player:GetAttribute("GhostTypesFound") :: number?) or 0
		end,
	})
end

function LeaderboardService.Start()
	-- A player who just loaded shows up without waiting for the next beat.
	local function onPlayerAdded(player: Player)
		player:GetAttributeChangedSignal("DataLoaded"):Connect(function()
			task.wait(5)
			write(player)
			for _, board in boards do
				read(board)
			end
		end)
	end
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end
	Players.PlayerRemoving:Connect(function(player: Player)
		write(player)
		written[player] = nil
	end)
	task.spawn(function()
		while true do
			for _, player in Players:GetPlayers() do
				write(player)
			end
			for _, board in boards do
				read(board)
			end
			task.wait(Config.Refresh)
		end
	end)
end

return LeaderboardService
