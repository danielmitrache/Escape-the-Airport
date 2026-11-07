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

local ExitService = {}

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

-- Something got the player: the run ends, back to the hangar without what was carried.
function ExitService.Faint(player: Player, reason: string)
	if RunService.GetRun(player) and not RunService.IsInTransition(player) and getAliveRoot(player) then
		RunService.End(player, "Fainted", reason)
	end
end

local function onExitTriggered(player: Player, panel: BasePart, run, roomIndex: number)
	local root = getAliveRoot(player)
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if
		RunService.GetRun(player) ~= run
		or RunService.IsInTransition(player)
		or not root
		or not humanoid
		or humanoid.SeatPart
		or roomIndex > RoomService.GetCurrentDoor(run)
		or (root.Position - panel.Position).Magnitude > Config.MaxDistance
	then
		return
	end
	RunService.End(player, "Extracted", `took EXIT in room {roomIndex}`)
end

local function placeExitDoor(room: Model, index: number, run, forced: boolean?)
	if room:GetAttribute("HasExitDoor") ~= true or (run.tutorial and not forced) then
		return
	end
	if not forced and (index < Config.MinRoomIndex or run.data.Exit.placementRng:NextNumber() > Config.Chance) then
		return
	end
	local point = (room:FindFirstChild("Spawns") :: Folder):FindFirstChild("ExitDoor") :: Attachment
	local door = prefab:Clone()
	door:PivotTo(point.WorldCFrame)
	local panel = door.PrimaryPart :: BasePart
	local prompt = panel:FindFirstChildOfClass("ProximityPrompt") :: ProximityPrompt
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
		run.data.Exit = { placementRng = Random.new(run.seed + 2) }
	end)
	RoomService.OnRoomGenerated(placeExitDoor)
end

function ExitService.Start() end

return ExitService
