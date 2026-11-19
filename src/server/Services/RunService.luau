--!strict
-- Run instances. Every trip from the hangar into the terminal is a run of its own: its own seed,
-- its own layer of the world, its own folder (Workspace/Runs/Run_<id>) and its own state. A run
-- holds the group that boarded together (one to Config.Coop.MaxGroup players).
--
-- Services that keep state per run set it up in OnRunCreated and drop it in OnRunEnding; the state
-- lives on the run object (run.data.<Service>). This module also owns the trips themselves: into a
-- run from the hangar, and back to the hangar through EXIT or after fainting.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AllConfig = require(Shared:WaitForChild("Config") :: ModuleScript) :: any
local Config = AllConfig.Runs
local RoomConfig = AllConfig.Rooms
local Services = script.Parent
local RoomService = require(Services:WaitForChild("RoomService") :: ModuleScript) :: any
local Teleport = require(Services.Parent:WaitForChild("Util"):WaitForChild("Teleport") :: ModuleScript) :: any
local Feedback = require(Services.Parent:WaitForChild("Util"):WaitForChild("Feedback") :: ModuleScript) :: any
local Perks = require(Shared:WaitForChild("Perks") :: ModuleScript) :: any
local Progression = require(Shared.TerminalProgression)

export type Run = {
	id: number,
	slot: number,
	seed: number,
	-- Everything of the run is placed relative to this.
	origin: CFrame,
	folder: Folder,
	rooms: Folder,
	wings: Folder,
	exterior: Folder,
	-- Attributes clients read: Gate, AnnouncementPhase.
	state: Configuration,
	players: { Player },
	ended: boolean,
	-- The first-time tutorial (Config.Tutorial): fixed rooms, nothing random in them.
	tutorial: boolean,
	startGate: number,
	-- Per-service state, keyed by service name.
	data: { [string]: any },
}

-- How a player's run ended, for the message back in the hangar.
export type EndKind = "Extracted" | "Fainted" | "Left"

local RunService = {}

local runsFolder: Folder
local nextId = 1
local slots: { [number]: Run } = {}
local runs: { [number]: Run } = {}
local playerRuns: { [Player]: Run } = {}
local inTransition: { [Player]: boolean } = {}
local createdCallbacks: { (run: Run) -> () } = {}
local endingCallbacks: { (run: Run) -> () } = {}
local playerLeftCallbacks: { (run: Run, player: Player, kind: EndKind) -> () } = {}
local playerEnteredCallbacks: { (run: Run, player: Player) -> () } = {}
local arrivalProvider: ((player: Player) -> CFrame?)? = nil
local tutorialProvider: ((player: Player) -> boolean)? = nil

local function getAliveRoot(player: Player): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not humanoid or humanoid.Health <= 0 or not root then
		return nil
	end
	return root
end

local function freeSlot(): number?
	for slot = 1, Config.MaxRuns do
		if not slots[slot] then
			return slot
		end
	end
	return nil
end

local function newFolder(name: string, parent: Instance): Folder
	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = parent
	return folder
end

local function create(tutorial: boolean?, startGate: number?, testSeed: number?): Run?
	local slot = freeSlot()
	if not slot then
		return nil
	end
	local id = nextId
	nextId += 1
	local folder = Instance.new("Folder")
	folder.Name = `Run_{id}`
	folder:SetAttribute("RunId", id)
	local state = Instance.new("Configuration")
	state.Name = "State"
	state.Parent = folder
	local run: Run = {
		id = id,
		slot = slot,
		seed = if tutorial then AllConfig.Tutorial.Seed else testSeed or RoomConfig.Seed or Random.new():NextInteger(1, 2 ^ 31 - 1),
		origin = CFrame.new(0, slot * Config.SpacingY, 0),
		folder = folder,
		rooms = newFolder("Rooms", folder),
		wings = newFolder("Wings", folder),
		exterior = newFolder("Exterior", folder),
		state = state,
		players = {},
		ended = false,
		tutorial = tutorial == true,
		startGate = if tutorial then 1 else startGate or 1,
		data = {},
	}
	state:SetAttribute("StartGate", run.startGate)
	slots[slot] = run
	runs[id] = run
	folder.Parent = runsFolder
	for _, callback in createdCallbacks do
		callback(run)
	end
	print(`[RunService] run {id} created in slot {slot}, seed {run.seed}`)
	return run
end

local function destroy(run: Run)
	if run.ended then
		return
	end
	run.ended = true
	for _, callback in endingCallbacks do
		callback(run)
	end
	run.folder:Destroy()
	slots[run.slot] = nil
	runs[run.id] = nil
	print(`[RunService] run {run.id} ended`)
end

-- Into the room from its Entrance, above its floor, facing the room's door (the way on), level.
local function getRoomArrival(room: Model): CFrame
	local entrance = room.PrimaryPart :: BasePart
	local arrival = entrance.CFrame * CFrame.new(0, Config.ArrivalHeight - entrance.Size.Y / 2, -Config.ArrivalDepth)
	local door = room:FindFirstChild("Door")
	local panel = door and door:IsA("Model") and door.PrimaryPart
	if panel then
		local target = Vector3.new(panel.Position.X, arrival.Position.Y, panel.Position.Z)
		if (target - arrival.Position).Magnitude > 1 then
			return CFrame.lookAt(arrival.Position, target)
		end
	end
	return arrival
end

local function getHangarArrival(player: Player): CFrame?
	local cframe = arrivalProvider and arrivalProvider(player)
	if cframe then
		return cframe
	end
	local spawnLocation = workspace:FindFirstChildWhichIsA("SpawnLocation", true)
	return if spawnLocation then spawnLocation.CFrame * CFrame.new(0, 3, 0) else nil
end

-- Takes the player out of the run's bookkeeping; the run goes once nobody is left in it.
local function detach(player: Player, kind: EndKind)
	local run = playerRuns[player]
	if not run then
		return
	end
	playerRuns[player] = nil
	local index = table.find(run.players, player)
	if index then
		table.remove(run.players, index)
	end
	-- The callbacks first: what they write about the run (suitcases brought back) must reach the
	-- client before the RunId change that tells it the run is over.
	for _, callback in playerLeftCallbacks do
		callback(run, player, kind)
	end
	if player.Parent then
		player:SetAttribute("RunId", nil)
	end
	if #run.players == 0 then
		destroy(run)
	end
end

local function withBlackout(player: Player, during: () -> ())
	inTransition[player] = true
	player:SetAttribute("ExitBlackout", true)
	task.wait(Config.FadeSeconds)
	if player.Parent then
		during()
	end
	task.wait(Config.BlackSeconds)
	if player.Parent then
		player:SetAttribute("ExitBlackout", false)
	end
	inTransition[player] = nil
end

-- Whether the player's next run would be the first-time tutorial. The tutorial is always solo.
function RunService.IsTutorialNext(player: Player): boolean
	return tutorialProvider ~= nil and tutorialProvider(player)
end

local function canEnter(player: Player, startGate: number): boolean
	return player.Parent ~= nil and player:GetAttribute("DataLoaded") == true and not playerRuns[player]
		and not inTransition[player] and getAliveRoot(player) ~= nil
		and Progression.IsUnlocked((player:GetAttribute("BestGate") :: number?) or 0, startGate)
end

-- Side by side in room 1: a pair across the room, the next pair a step further in.
local function arrivalOffset(index: number): CFrame
	local spacing = AllConfig.Coop.ArrivalSpacing
	local across = if index % 2 == 1 then -0.5 else 0.5
	local row = math.floor((index - 1) / 2)
	return CFrame.new(across * spacing, 0, -row * spacing)
end

-- From the hangar into one fresh run, together. Whoever cannot go right now (or is due the tutorial
-- in a group) is left out; returns the players who went. The tutorial is only ever a solo run.
function RunService.EnterGroup(group: { Player }, requestedGate: number?): { Player }
	local startGate = requestedGate or 1
	local going: { Player } = {}
	for _, player in group do
		if #going < AllConfig.Coop.MaxGroup and not table.find(going, player) and canEnter(player, startGate) then
			table.insert(going, player)
		end
	end
	local tutorial = false
	if #going == 1 then
		tutorial = RunService.IsTutorialNext(going[1])
		if tutorial and startGate ~= 1 then return {} end
	else
		for i = #going, 1, -1 do
			if RunService.IsTutorialNext(going[i]) then table.remove(going, i) end
		end
	end
	if #going == 0 then
		return {}
	end
	local run = create(tutorial, startGate)
	if not run then
		warn(`[RunService] no free run slot for {#going} player(s)`)
		return {}
	end
	run.data.CoopGroupSize = #going
	-- Everyone is in the run before its first rooms exist: supplies there scale with the group.
	for _, player in going do
		table.insert(run.players, player)
		playerRuns[player] = run
	end
	RoomService.GenerateInitial(run)
	for index, player in going do
		task.spawn(withBlackout, player, function()
			local character = player.Character
			local first = RoomService.GetRoom(run, run.startGate)
			if not character or not first or run.ended or playerRuns[player] ~= run then
				return
			end
			Teleport.To(character, getRoomArrival(first) * arrivalOffset(index))
			player:SetAttribute("ReachedGate", run.startGate)
			player:SetAttribute("RunId", run.id)
			for _, callback in playerEnteredCallbacks do
				callback(run, player)
			end
			print(`[RunService] {player.Name} entered run {run.id}`)
		end)
	end
	return going
end

-- From the hangar into a fresh run of one. Returns false when the player cannot go right now.
function RunService.Enter(player: Player, requestedGate: number?): boolean
	return #RunService.EnterGroup({ player }, requestedGate) > 0
end

-- Shared payout for extraction, fainting and character death.
local function payRun(player: Player, run: Run, kind: EndKind, gate: number): number
	local share = if kind == "Extracted" then 1 elseif kind == "Fainted" then Config.FaintMilesShare else 0
	local earned = math.floor(Progression.RewardCash(run.startGate, gate) * share * Perks.Get(player, "MilesMult"))
	if earned > 0 then
		player:SetAttribute("Miles", ((player:GetAttribute("Miles") :: number?) or 0) + earned)
	end
	return earned
end

-- Out of the run and back to the hangar: through EXIT ("Extracted") or after fainting ("Fainted").
-- The gate reached goes on the player for the message in the hangar.
function RunService.End(player: Player, kind: EndKind, reason: string)
	local run = playerRuns[player]
	if not run or inTransition[player] then
		return
	end
	-- What this player reached, not the group's front: someone left behind is paid for where they got.
	local gate = RoomService.GetReachedGate(run, player)
	if kind == "Extracted" and not run.tutorial then
		local room = RoomService.GetRoom(run, gate)
		local pendingChallenge = room and room:GetAttribute("RunChallenge") and room:GetAttribute("ChallengeCleared") ~= true
		local clearedGate = if pendingChallenge then gate - 1 else gate
		player:SetAttribute("BestExtractionGate", math.max((player:GetAttribute("BestExtractionGate") :: number?) or 0, clearedGate))
	end
	print(`[RunService] {player.Name} {reason} at gate {gate} ({kind})`)
	-- Why it ended, for analytics when the player leaves the run (FunnelService's RunEnded).
	run.data.EndReasons = run.data.EndReasons or {}
	run.data.EndReasons[player] = reason
	-- Every run pays: Miles for each gate reached, all of them through EXIT, a share after fainting.
	-- Nothing for leaving the game.
	local earned = payRun(player, run, kind, gate)
	Feedback.Send(player, "RunEnd", { kind = kind, gate = gate, miles = earned })
	withBlackout(player, function()
		local character = player.Character
		local arrival = getHangarArrival(player)
		if character and arrival and getAliveRoot(player) then
			Teleport.To(character, arrival)
		end
		player:SetAttribute("LastRunMiles", earned)
		player:SetAttribute("LastRunResult", kind)
		player:SetAttribute("LastRunGate", gate)
		detach(player, kind)
	end)
end

-- Studio testing only (Debug/RunTester): a run with nobody in it, to check that runs do not
-- interfere with each other. It stays until DestroyDetached.
function RunService.CreateDetached(startGate: number?, seed: number?): Run?
	assert(game:GetService("RunService"):IsStudio(), "Studio only")
	assert(Progression.Find(startGate or 1), "Invalid starting terminal")
	local run = create(false, startGate, seed)
	if run then
		RoomService.GenerateInitial(run)
	end
	return run
end

function RunService.DestroyDetached(run: Run)
	if #run.players == 0 then
		destroy(run)
	end
end

function RunService.IsInTransition(player: Player): boolean
	return inTransition[player] == true
end

function RunService.GetRun(player: Player): Run?
	return playerRuns[player]
end

function RunService.GetRunById(id: number): Run?
	return runs[id]
end

function RunService.GetRuns(): { [number]: Run }
	return runs
end

-- The run an instance belongs to, if it sits inside one.
function RunService.GetRunOf(instance: Instance): Run?
	local current: Instance? = instance
	while current and current.Parent ~= runsFolder do
		current = current.Parent
	end
	local id = current and current:GetAttribute("RunId") :: number?
	return if id then runs[id] else nil
end

function RunService.GetGate(run: Run): number
	return (run.state:GetAttribute("Gate") :: number?) or 1
end

function RunService.OnRunCreated(callback: (run: Run) -> ())
	table.insert(createdCallbacks, callback)
end

-- Runs before the run's folder is destroyed.
function RunService.OnRunEnding(callback: (run: Run) -> ())
	table.insert(endingCallbacks, callback)
end

-- A player left a run: back in the hangar, or gone from the game.
function RunService.OnPlayerLeftRun(callback: (run: Run, player: Player, kind: EndKind) -> ())
	table.insert(playerLeftCallbacks, callback)
end

-- A player arrived in room 1 of a run (what they start with goes on here).
function RunService.OnPlayerEnteredRun(callback: (run: Run, player: Player) -> ())
	table.insert(playerEnteredCallbacks, callback)
end

-- Whether a player's next run is the tutorial's (TutorialService).
function RunService.SetTutorialProvider(provider: (player: Player) -> boolean)
	tutorialProvider = provider
end

-- Where a player arrives back in the hangar; the hangar's SpawnLocation when this gives nothing.
function RunService.SetArrivalProvider(provider: (player: Player) -> CFrame?)
	arrivalProvider = provider
end

function RunService.Init()
	runsFolder = Instance.new("Folder")
	runsFolder.Name = "Runs"
	runsFolder.Parent = workspace

	local function watchCharacter(player: Player, character: Model)
		local humanoid = character:WaitForChild("Humanoid") :: Humanoid
		-- Dying in a run (a reset, a fall) ends it like fainting; the new character starts in the hangar.
		humanoid.Died:Connect(function()
			if playerRuns[player] and not inTransition[player] then
				local run = playerRuns[player]
				local gate = RoomService.GetReachedGate(run, player)
				local earned = payRun(player, run, "Fainted", gate)
				print(`[RunService] {player.Name} died at gate {gate} (Fainted)`)
				Feedback.Send(player, "RunEnd", { kind = "Fainted", gate = gate, miles = earned })
				player:SetAttribute("LastRunMiles", earned)
				player:SetAttribute("LastRunResult", "Fainted")
				player:SetAttribute("LastRunGate", gate)
				detach(player, "Fainted")
			end
		end)
	end
	local function onPlayerAdded(player: Player)
		player.CharacterAdded:Connect(function(character: Model)
			watchCharacter(player, character)
		end)
		if player.Character then
			task.spawn(watchCharacter, player, player.Character)
		end
	end
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end
	Players.PlayerRemoving:Connect(function(player: Player)
		detach(player, "Left")
		inTransition[player] = nil
	end)
end

function RunService.Start() end

return RunService
