--!strict
-- EXIT doors and fainting: the two ways a run ends. EXIT is the extraction, back to the hangar with
-- everything carried; fainting (Malaise, The Announcement, The Cleaner) also ends the run, but what
-- was carried stays behind. RunService does the trip; this decides when.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = (require(Shared:WaitForChild("Config") :: ModuleScript) :: any).ExitDoor
local Services = script.Parent
local RoomService = require(Services:WaitForChild("RoomService") :: ModuleScript) :: any
local RunService = require(Services:WaitForChild("RunService") :: ModuleScript) :: any
local Progression = require(Shared.TerminalProgression)
local GodMode = require(Shared.GodMode)
local WardFixes = require(Services.Parent:WaitForChild("Util"):WaitForChild("WardFixes") :: ModuleScript) :: any

local ExitService = {}
local DoorPlacement = require(script.Parent.Parent.Util.DoorPlacement)
local Assist = require(script.Parent.Parent.Util.NewPlayerAssist)

local prefab: Model

local function getAliveRoot(player: Player): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not humanoid or humanoid.Health <= 0 or not root then
		return nil
	end
	return root
end

-- Something that may save a fainting player first (ReviveService). It returns true when it has
-- taken over: the player gets back up, or is down waiting and calls ExitService.EndFaint later.
local interceptor: ((player: Player, reason: string) -> boolean)? = nil

function ExitService.SetFaintInterceptor(callback: (player: Player, reason: string) -> boolean)
	interceptor = callback
end

local function canFaint(player: Player): boolean
	return RunService.GetRun(player) ~= nil and not RunService.IsInTransition(player) and getAliveRoot(player) ~= nil
		and not GodMode.IsActive(player)
end

-- The run ends for real: back to the hangar without what was carried.
function ExitService.EndFaint(player: Player, reason: string)
	if canFaint(player) then
		RunService.End(player, "Fainted", reason)
	end
end

-- Something got the player: the run ends, unless a revive saves them. While down, or for a moment
-- after getting back up (ReviveShieldUntil, server time), nothing else can make them faint.
function ExitService.Faint(player: Player, reason: string)
	if not canFaint(player) or player:GetAttribute("Downed") == true then
		return
	end
	local shield = player:GetAttribute("ReviveShieldUntil") :: number?
	if shield and workspace:GetServerTimeNow() < shield then
		return
	end
	if interceptor and interceptor(player, reason) then
		return
	end
	ExitService.EndFaint(player, reason)
end

local function onExitTriggered(player: Player, panel: BasePart, run, roomIndex: number)
	local root = getAliveRoot(player)
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	local room = RoomService.GetRoom(run, roomIndex)
	if
		RunService.GetRun(player) ~= run
		or RunService.IsInTransition(player)
		or not root
		or not humanoid
		or humanoid.SeatPart
		or player:GetAttribute("Downed") == true
		or (not run.tutorial and not Progression.CanExit(run, roomIndex))
		or not room
		or (room:GetAttribute("RunChallenge") ~= nil and room:GetAttribute("ChallengeCleared") ~= true)
		or (room:GetAttribute("EscapeGimmick") ~= nil and room:GetAttribute("GimmickCleared") ~= true)
		or roomIndex > RoomService.GetCurrentDoor(run)
		or (root.Position - panel.Position).Magnitude > Config.MaxDistance
	then
		return
	end
	RunService.End(player, "Extracted", `took EXIT in room {roomIndex}`)
end

local function placeExitDoor(room: Model, index: number, run, forced: boolean?)
	if not run.tutorial and not Progression.CanExit(run, index) then return end
	forced = forced or Progression.RequiresExit(run, index)
	if run.tutorial and not forced then
		return
	end
	-- Pacing: every room from MinRoomIndex adds Config.Share of an EXIT; one is placed in the first
	-- room that can hold it once the credit passes a slightly random threshold. Whatever share of a
	-- district's models have an exit point, about Config.Share of its rooms get one, without long gaps.
	local state = run.data.Exit
	if not forced and Assist.DenseExits(run, index) then
		-- A new player's first runs: every room of the first section that can hold one.
		if room:GetAttribute("HasExitDoor") ~= true then return end
	elseif not forced then
		-- The first rooms count towards the share too; they just never hold the door themselves.
		state.credit = math.min(state.credit + Config.Share, Config.MaxCredit)
		-- Overdue after MaxGap rooms without one (counted from where exits became possible).
		state.lastExit = state.lastExit or (index - 1)
		local overdue = index - state.lastExit >= Config.MaxGap
		if index < Config.MinRoomIndex or room:GetAttribute("HasExitDoor") ~= true or (state.credit < state.threshold and not overdue) then
			return
		end
	elseif room:GetAttribute("HasExitDoor") ~= true then
		return
	end
	-- A later forced extraction may run after a wing has already been built.
	local point = DoorPlacement.Points(room, "ExitDoor")[1]
	if not point then
		point = DoorPlacement.Points(room, "WingDoor")[1]
	end
	if not point then return end
	state.lastExit = index
	state.credit = math.max(state.credit - 1, -Config.Share)
	state.threshold = 1 + (state.placementRng:NextNumber() * 2 - 1) * Config.Jitter
	WardFixes.ClearDoorway(room, point.WorldCFrame)
	local door = prefab:Clone()
	door:PivotTo(point.WorldCFrame)
	local panel = door.PrimaryPart :: BasePart
	local prompt = panel:FindFirstChildOfClass("ProximityPrompt") :: ProximityPrompt
	prompt.HoldDuration = Config.HoldSeconds
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.ClickablePrompt = true
	if room:GetAttribute("RunChallenge") or room:GetAttribute("EscapeGimmick") then
		local cleared = if room:GetAttribute("RunChallenge") then "ChallengeCleared" else "GimmickCleared"
		prompt.Enabled = room:GetAttribute(cleared) == true
		room:GetAttributeChangedSignal(cleared):Connect(function()
			prompt.Enabled = room:GetAttribute(cleared) == true
		end)
	end
	prompt.Triggered:Connect(function(player: Player)
		onExitTriggered(player, panel, run, index)
	end)
	door.Parent = room
end

-- The tutorial's EXIT is always there (TutorialService).
function ExitService.PlaceDoor(room: Model, index: number, run)
	placeExitDoor(room, index, run, true)
end

function ExitService.Init()
	prefab = ServerStorage:WaitForChild("ExitDoor") :: Model
	local prefabPanel = prefab.PrimaryPart
	assert(prefabPanel, "ExitDoor: missing PrimaryPart")
	assert(prefabPanel:FindFirstChildOfClass("ProximityPrompt"), "ExitDoor: PrimaryPart has no ProximityPrompt")
	for _, template in (ServerStorage:WaitForChild("Rooms") :: Folder):GetChildren() do
		if template:GetAttribute("HasExitDoor") == true then
			local point = (template:FindFirstChild("Spawns") :: Folder):FindFirstChild("ExitDoor")
			assert(point and point:IsA("Attachment"), `{template.Name}: HasExitDoor needs a Spawns/ExitDoor attachment`)
		end
	end
	RunService.OnRunCreated(function(run)
		-- Own stream: EXIT doors must not change which rooms a seed generates.
		local rng = Random.new(run.seed + 2)
		run.data.Exit = { placementRng = rng, credit = 0, threshold = 1 + (rng:NextNumber() * 2 - 1) * Config.Jitter }
	end)
	RoomService.OnRoomGenerated(placeExitDoor)
end

function ExitService.Start() end

return ExitService
