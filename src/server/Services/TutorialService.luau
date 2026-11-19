--!strict
-- The first-time tutorial. A new player starts straight in a fixed run (Config.Tutorial), without
-- seeing the hangar first (the client's LoadingScreen stays up until then): an empty corridor, a
-- waiting room whose lights go out (the flashlight), a STAFF ONLY room with its keycard and a rare
-- suitcase, and a corridor with EXIT. Back in the hangar: hatch and release a ghost, then one
-- "ready for your next run?" whose CONTINUE puts the player in front of the first terminal.
-- Upgrades are left to the "you can afford" nudge after the tutorial (LobbyNudgesController).
--
-- The server owns the step (TutorialStep on the Player, saved by DataService) and where it points
-- (TutorialTarget, a position, or nil). Clients only draw the arrows. A step moves on when what it
-- asks for is true, checked often, so doing things out of order (the suitcase before the keycard)
-- is fine. Leaving mid-run starts the tutorial's run again.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunServiceRoblox = game:GetService("RunService")
local TextChatService = game:GetService("TextChatService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = (require(Shared:WaitForChild("Config") :: ModuleScript) :: any).Tutorial
local Services = script.Parent
local RunService = require(Services:WaitForChild("RunService") :: ModuleScript) :: any
local RoomService = require(Services:WaitForChild("RoomService") :: ModuleScript) :: any
local HangarService = require(Services:WaitForChild("HangarService") :: ModuleScript) :: any
local HatchService = require(Services:WaitForChild("HatchService") :: ModuleScript) :: any
local KeycardService = require(Services:WaitForChild("KeycardService") :: ModuleScript) :: any
local SuitcaseService = require(Services:WaitForChild("SuitcaseService") :: ModuleScript) :: any
local ExitService = require(Services:WaitForChild("ExitService") :: ModuleScript) :: any
local ItemService = require(Services:WaitForChild("ItemService") :: ModuleScript) :: any
local MalaiseService = require(Services:WaitForChild("MalaiseService") :: ModuleScript) :: any
local DataService = require(Services:WaitForChild("DataService") :: ModuleScript) :: any
local Funnels = require(Services.Parent.Util.AnalyticsFunnels)
local Teleport = require(Services.Parent.Util.Teleport)

local TutorialService = {}

-- In order. The run's steps (Door1 to Exit) only make sense inside the tutorial's run.
local RUN_STEPS = { Door1 = true, Flashlight = true, PizzaPickup = true, PizzaEat = true, Door2 = true, Keycard = true, Suitcase = true, Door3 = true, Exit = true }
-- Saves from the older, longer tutorial: its upgrade lessons and hangar explanations.
local LEGACY_STEPS = { UpgradeBattery = "Hatch", UpgradeMalaise = "Hatch", FirstDoor = "NextRun", Income = "NextRun",
	UpgradeShop = "NextRun", OtherDoors = "NextRun", Collection = "NextRun" }
local stepStarted: { [Player]: number } = {}
-- A start of the tutorial's run under way (RunService.Enter yields while the rooms are built).
local entering: { [Player]: boolean } = {}

local function getStep(player: Player): string?
	return player:GetAttribute("TutorialStep") :: string?
end

local function setStep(player: Player, step: string, record: boolean?)
	if getStep(player) ~= step then
		player:SetAttribute("TutorialStep", step)
		stepStarted[player] = os.clock()
		if record ~= false then Funnels.Onboarding(player, step) end
		print(`[TutorialService] {player.Name}: {step}`)
	end
end

local function getGate(first: boolean): Model?
	local hangar = workspace:FindFirstChild("Hangar")
	for _, child in if hangar then hangar:GetChildren() else {} do
		local start = child:GetAttribute("TerminalStartGate")
		if child:IsA("Model") and start and (if first then start == 1 else start > 1) then return child end
	end
	return hangar and hangar:FindFirstChild("TerminalGate") :: Model?
end

-- In front of the first terminal, facing it: on the side towards the hangar's red carpet (where
-- players walk up to the gates), or along the gate's own front when there is no carpet.
local function frontOfFirstGate(): CFrame?
	local gate = getGate(true)
	local root = gate and gate.PrimaryPart
	if not root then return nil end
	local hangar = workspace:FindFirstChild("Hangar")
	local decor = hangar and hangar:FindFirstChild("Decor")
	local carpet = decor and decor:FindFirstChild("Carpet")
	local away = root.CFrame.LookVector
	if carpet and carpet:IsA("BasePart") then
		local flat = Vector3.new(carpet.Position.X - root.Position.X, 0, carpet.Position.Z - root.Position.Z)
		if flat.Magnitude > 0.1 then away = flat.Unit end
	end
	away = Vector3.new(away.X, 0, away.Z)
	away = if away.Magnitude > 0.1 then away.Unit else Vector3.new(0, 0, 1)
	local spot = Vector3.new(root.Position.X, root.Position.Y - root.Size.Y / 2 + 3, root.Position.Z) + away * Config.NextRunDistance
	return CFrame.lookAt(spot, Vector3.new(root.Position.X, spot.Y, root.Position.Z))
end

local function awardExtractionCash(player: Player)
	local profile = DataService.GetProfile(player)
	if not profile then return end
	local data = profile.Data
	data.TutorialRewards = data.TutorialRewards or {}
	if data.TutorialRewards.ExtractionCash then return end
	data.TutorialRewards.ExtractionCash = true
	player:SetAttribute("Miles", math.max((player:GetAttribute("Miles") :: number?) or 0, Config.ExtractionCash))
end

local function isActive(player: Player): boolean
	local step = getStep(player)
	return step ~= nil and step ~= "Done"
end

local function getCell(player: Player): Model?
	local index = player:GetAttribute("CellIndex") :: number?
	return index and HangarService.GetCell(index)
end

local function getDoorPosition(run, index: number): Vector3?
	local room = RoomService.GetRoom(run, index)
	local door = room and room:FindFirstChild("Door") :: Model?
	return door and door.PrimaryPart and door.PrimaryPart.Position
end

-- The one the tutorial brought back (its rarity) if it is there, or any other.
local function getRackSuitcase(cell: Model): BasePart?
	local rack = cell:FindFirstChild("LuggageRack")
	local any: BasePart? = nil
	for _, child in if rack then rack:GetChildren() else {} do
		if child:IsA("Model") and child.Name == "Suitcase" and child.PrimaryPart then
			local spots = rack and rack:FindFirstChild("SpotHolder")
			local spot = spots and spots:FindFirstChild(child:GetAttribute("Spot") :: string? or "")
			if spot and spot:GetAttribute("Suitcase") == Config.SuitcaseRarity then
				return child.PrimaryPart
			end
			any = any or child.PrimaryPart
		end
	end
	return any
end

local function getBusyMachine(cell: Model): BasePart?
	for _, machine in (cell:FindFirstChild("HatchSlots") :: Instance):GetChildren() do
		local state = machine:GetAttribute("State")
		if state == "Running" or state == "Ready" then
			return machine :: BasePart
		end
	end
	return nil
end

-- Whether the step's ask is met, and where the arrows point meanwhile.
local function check(player: Player, step: string): (boolean, Vector3?)
	local run = RunService.GetRun(player)
	local tutorialRun = run and run.tutorial
	if step == "Terminal" then
		-- Normally entered at once (refresh); the arrows to the gate only if that could not happen.
		local gate = getGate(true)
		return tutorialRun == true, if run then nil else gate and gate.PrimaryPart and gate.PrimaryPart.Position
	end
	if RUN_STEPS[step] then
		if not tutorialRun then
			return false, nil
		end
		local door = RoomService.GetCurrentDoor(run)
		if step == "Door1" then
			return door > 1, getDoorPosition(run, 1)
		elseif step == "Flashlight" then
			return player:GetAttribute("FlashlightOn") == true, nil
		elseif step == "PizzaPickup" or step == "PizzaEat" then
			local state = run.data.Tutorial
			if not state then
				state = { Spiked = false, Eaten = false }
				run.data.Tutorial = state
			end
			if step == "PizzaEat" then
				if not state.Eaten and (player:GetAttribute("Malaise") or 0) <= 0 then
					MalaiseService.Set(player, Config.PizzaMalaise)
				end
				return state.Eaten == true, nil
			end
			local room = RoomService.GetRoom(run, Config.PizzaRoom)
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if not room or not root then return false, nil end
			if RoomService.GetRoomAt(run, root.Position) ~= room then
				return false, room.PrimaryPart and (room.PrimaryPart.CFrame * CFrame.new(0, 0, -6)).Position
			end
			if not state.Spiked then
				state.Spiked = true
				MalaiseService.Set(player, Config.PizzaMalaise)
			end
			if (player:GetAttribute("PizzaCount") or 0) > 0 then return true, nil end
			if not state.Pizza or not state.Pizza.Parent then state.Pizza = ItemService.PlaceTutorialPizza(room, player, run) end
			local slice = state.Pizza
			return false, slice and slice.PrimaryPart and slice.PrimaryPart.Position
		elseif step == "Door2" then
			return door > 2, getDoorPosition(run, 2)
		elseif step == "Keycard" then
			local card = KeycardService.GetCardPart(run, Config.LockedRoom)
			return player:GetAttribute("HasKeycard") == true or door > Config.LockedRoom, card and card.Position
		elseif step == "Suitcase" then
			local room = RoomService.GetRoom(run, Config.SuitcaseRoom)
			local suitcase = room and room:FindFirstChild("Suitcase") :: Model?
			return ((player:GetAttribute("SuitcaseCount") :: number?) or 0) > 0,
				suitcase and suitcase.PrimaryPart and suitcase.PrimaryPart.Position
		elseif step == "Door3" then
			return door > Config.LockedRoom, getDoorPosition(run, Config.LockedRoom)
		elseif step == "Exit" then
			-- Moves on when the player is back through EXIT (OnPlayerLeftRun).
			local room = RoomService.GetRoom(run, Config.ExitRoom)
			local exit = room and room:FindFirstChild("ExitDoor") :: Model?
			return false, exit and exit.PrimaryPart and exit.PrimaryPart.Position
		end
	end
	local cell = getCell(player)
	if not cell or run then
		return false, nil
	end
	if step == "Hatch" then
		local rack = getRackSuitcase(cell)
		return getBusyMachine(cell) ~= nil, rack and rack.Position
	elseif step == "Release" then
		-- Moves on when the ghost is out (OnGhostReleased).
		local machine = getBusyMachine(cell)
		return false, machine and machine.Position
	end
	-- NextRun moves on with its CONTINUE (TutorialContinue).
	return false, nil
end

local NEXT = {
	Terminal = "Door1",
	Door1 = "Flashlight",
	Flashlight = "PizzaPickup",
	PizzaPickup = "PizzaEat",
	PizzaEat = "Door2",
	Door2 = "Keycard",
	Keycard = "Suitcase",
	Suitcase = "Door3",
	Door3 = "Exit",
	Hatch = "Release",
}

-- The tutorial's run, straight away: a new player never waits in the hangar first.
local function enterTutorialRun(player: Player)
	if entering[player] or RunService.GetRun(player) or RunService.IsInTransition(player) then return end
	entering[player] = true
	task.spawn(function()
		local ok, failure = pcall(RunService.Enter, player)
		if not ok then warn(`[TutorialService] {player.Name}: could not start the tutorial run: {failure}`) end
		entering[player] = nil
	end)
end

local function refresh(player: Player)
	if player:GetAttribute("DataLoaded") ~= true or player:GetAttribute("ExitBlackout") == true then return end
	local step = getStep(player)
	if step and step ~= "Done" then
		Funnels.Onboarding(player, step)
		stepStarted[player] = stepStarted[player] or os.clock()
	end
	if step == "Terminal" then
		enterTutorialRun(player)
	end
	-- A few at once when several asks are already met (the suitcase was taken first).
	for _ = 1, 10 do
		if not step or step == "Done" then
			player:SetAttribute("TutorialTarget", nil)
			return
		end
		local done, target = check(player, step)
		if done and NEXT[step] then
			step = NEXT[step]
			setStep(player, step)
		else
			player:SetAttribute("TutorialTarget", target)
			return
		end
	end
end

-- Back in the hangar with nothing to hatch (the suitcase was sold, the save is odd): start over.
local function repair(player: Player)
	local step = getStep(player)
	if not step or step == "Done" then
		return
	end
	if LEGACY_STEPS[step] then
		step = LEGACY_STEPS[step]
		setStep(player, step, false)
	end
	if RUN_STEPS[step] and not RunService.GetRun(player) then
		setStep(player, "Terminal")
		return
	end
	local cell = getCell(player)
	-- Older saves that had already extracted before the extraction cash existed still get it.
	if cell and (step == "Hatch" or step == "Release") and (getRackSuitcase(cell) or getBusyMachine(cell)) then
		local profile = DataService.GetProfile(player)
		local rewards = profile and profile.Data.TutorialRewards
		if profile and (not rewards or not rewards.ExtractionCash) then
			awardExtractionCash(player)
			profile:Save()
		end
	end
	if cell and (step == "Hatch" or step == "Release") and not getRackSuitcase(cell) and not getBusyMachine(cell) then
		setStep(player, if (cell:GetAttribute("MilesRate") or 0) > 0 then "NextRun" else "Terminal")
	end
end

function TutorialService.Finish(player: Player, reason: string)
	if isActive(player) then
		local oldStep = getStep(player) or "Unknown"
		if reason == "skipped" then Funnels.Skipped(player, oldStep) end
		-- Kept in the profile: the first real run is reported differently after a skip (FunnelService).
		player:SetAttribute("TutorialOutcome", if reason == "skipped" then "skipped" else "completed")
		setStep(player, "Done", reason ~= "skipped")
		player:SetAttribute("TutorialTarget", nil)
		print(`[TutorialService] {player.Name}: tutorial over ({reason})`)
	end
end

-- The tutorial's run: lights out in room 2 as its door opens, the lock, the suitcase and EXIT.
local function onRoomGenerated(room: Model, index: number, run)
	if not run.tutorial then
		return
	end
	if index == Config.LockedRoom then
		KeycardService.LockRoom(room, index, run)
	end
	if index == Config.SuitcaseRoom then
		SuitcaseService.PlaceInRoom(room, index, run, Config.SuitcaseRarity)
	end
	if index == Config.ExitRoom then
		ExitService.PlaceDoor(room, index, run)
	end
end

local function onDoorOpened(index: number, _player: Player, run)
	if run.tutorial and index + 1 == Config.DarkRoom then
		local room = RoomService.GetRoom(run, Config.DarkRoom)
		if room then
			room:SetAttribute("Dark", true)
		end
	end
end

local function setupDebugCommand()
	if not RunServiceRoblox:IsStudio() then
		return
	end
	local command = Instance.new("TextChatCommand")
	command.Name = "TutorialCommand"
	command.PrimaryAlias = Config.DebugCommand
	command.Triggered:Connect(function(source: TextSource)
		local player = Players:GetPlayerByUserId(source.UserId)
		if player and not RunService.GetRun(player) then
			setStep(player, "Terminal")
		end
	end)
	command.Parent = TextChatService
end

function TutorialService.Init()
	RunService.SetTutorialProvider(function(player: Player): boolean
		return getStep(player) == "Terminal"
	end)
	RoomService.OnRoomGenerated(onRoomGenerated)
	RoomService.OnDoorOpened(onDoorOpened)
	RunService.OnPlayerLeftRun(function(run, player: Player, kind: string)
		if not run.tutorial or not player.Parent or not isActive(player) then
			return
		end
		local delivered = (player:GetAttribute("LastRunSuitcases") :: number?) or 0
		if kind == "Extracted" and delivered > 0 then
			awardExtractionCash(player)
			setStep(player, "Hatch")
			local profile = DataService.GetProfile(player)
			if profile then profile:Save() end
		else
			setStep(player, "Terminal")
		end
	end)
	HatchService.OnGhostReleased(function(player: Player)
		if getStep(player) == "Release" then
			setStep(player, "NextRun")
		end
	end)
	ItemService.OnPizzaTaken(function(player: Player, slice: Model)
		if slice:GetAttribute("TutorialPizza") == true and getStep(player) == "PizzaPickup" then
			setStep(player, "PizzaEat")
		end
	end)
	ItemService.OnPizzaEaten(function(player: Player)
		local run = RunService.GetRun(player)
		if run and run.tutorial and getStep(player) == "PizzaEat" then
			local state = run.data.Tutorial
			if state then state.Eaten = true end
			setStep(player, "Door2")
		end
	end)
	local continueRemote = (ReplicatedStorage:WaitForChild("Remotes") :: Folder):WaitForChild("TutorialContinue") :: RemoteEvent
	-- "Ready for your next run?" CONTINUE: in front of the first terminal, and the tutorial is over.
	continueRemote.OnServerEvent:Connect(function(player: Player, requested: unknown)
		if typeof(requested) ~= "string" or requested ~= "NextRun" or getStep(player) ~= "NextRun"
			or RunService.GetRun(player) or RunService.IsInTransition(player) or player:GetAttribute("ExitBlackout") == true
			or os.clock() - (stepStarted[player] or os.clock()) < Config.InfoReadSeconds then return end
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local front = frontOfFirstGate()
		if character and humanoid and humanoid.Health > 0 and front then
			task.spawn(Teleport.To, character, front)
		end
		TutorialService.Finish(player, "completed")
	end)
	Players.PlayerRemoving:Connect(function(player) stepStarted[player] = nil; entering[player] = nil end)
	local skip = (ReplicatedStorage:WaitForChild("Remotes") :: Folder):WaitForChild("TutorialSkip") :: RemoteEvent
	skip.OnServerEvent:Connect(function(player: Player)
		if not isActive(player) then
			return
		end
		TutorialService.Finish(player, "skipped")
		local run = RunService.GetRun(player)
		if run and run.tutorial then
			task.spawn(RunService.End, player, "Extracted", "skipped the tutorial")
		end
	end)
	setupDebugCommand()
end

function TutorialService.Start()
	task.spawn(function()
		while true do
			task.wait(Config.CheckInterval)
			for _, player in Players:GetPlayers() do
				if isActive(player) then
					repair(player)
					refresh(player)
				end
			end
		end
	end)
end

return TutorialService
