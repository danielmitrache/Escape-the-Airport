--!strict
-- The first-time tutorial. A new player's first trip into the terminal is a fixed run
-- (Config.Tutorial): an empty corridor, a waiting room whose lights go out (the flashlight), a
-- STAFF ONLY room with its keycard and a rare suitcase, and a corridor with EXIT. Back in the
-- hangar: hatch the suitcase (a quick timer) and release the first ghost; then it is done.
--
-- The server owns the step (TutorialStep on the Player, saved by DataService) and where it points
-- (TutorialTarget, a position, or nil). Clients only draw the arrows. A step moves on when what it
-- asks for is true, checked often, so doing things out of order (the suitcase before the keycard)
-- is fine. Fainting or leaving mid-run starts again from the terminal.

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

local TutorialService = {}

-- In order. The run's steps (Door1 to Exit) only make sense inside the tutorial's run.
local RUN_STEPS = { Door1 = true, Flashlight = true, Door2 = true, Keycard = true, Suitcase = true, Door3 = true, Exit = true }

local function getStep(player: Player): string?
	return player:GetAttribute("TutorialStep") :: string?
end

local function setStep(player: Player, step: string)
	if getStep(player) ~= step then
		player:SetAttribute("TutorialStep", step)
		print(`[TutorialService] {player.Name}: {step}`)
	end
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
		local hangar = workspace:FindFirstChild("Hangar")
		local gate = hangar and hangar:FindFirstChild("TerminalGate") :: Model?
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
	return false, nil
end

local NEXT = {
	Terminal = "Door1",
	Door1 = "Flashlight",
	Flashlight = "Door2",
	Door2 = "Keycard",
	Keycard = "Suitcase",
	Suitcase = "Door3",
	Door3 = "Exit",
	Hatch = "Release",
}

local function refresh(player: Player)
	local step = getStep(player)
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
	if RUN_STEPS[step] and not RunService.GetRun(player) then
		setStep(player, "Terminal")
		return
	end
	local cell = getCell(player)
	if cell and (step == "Hatch" or step == "Release") and not getRackSuitcase(cell) and not getBusyMachine(cell) then
		setStep(player, "Terminal")
	end
end

function TutorialService.Finish(player: Player, reason: string)
	if isActive(player) then
		setStep(player, "Done")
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
			setStep(player, "Hatch")
		else
			setStep(player, "Terminal")
		end
	end)
	HatchService.OnGhostReleased(function(player: Player)
		if getStep(player) == "Release" then
			TutorialService.Finish(player, "first ghost")
		end
	end)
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
