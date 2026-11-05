--!strict
-- EXIT doors: a side door that works, and sends you back. Everything is decided on the server;
-- the client only draws the black screen while the player's ExitBlackout attribute is true.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = (require(Shared:WaitForChild("Config") :: ModuleScript) :: any).ExitDoor
local Services = script.Parent
local RoomService = require(Services:WaitForChild("RoomService") :: ModuleScript) :: any
local BoardService = require(Services:WaitForChild("BoardService") :: ModuleScript) :: any

local ExitService = {}

local prefab: Model
local placementRng: Random
local penaltyRng: Random
local inTransition: { [Player]: boolean } = {}

local function getAliveRoot(player: Player): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not humanoid or humanoid.Health <= 0 or not root then
		return nil
	end
	return root
end

local function sendBack(player: Player, roomIndex: number)
	local character = player.Character
	if not character or not getAliveRoot(player) then
		return
	end
	local entrance = RoomService.GetOldestRoom().PrimaryPart :: BasePart
	local spread: number = Config.ArrivalSpread
	local height = Config.ArrivalHeight - entrance.Size.Y / 2
	local offset = CFrame.new(penaltyRng:NextNumber(-spread, spread), height, -Config.ArrivalDepth)
	character:PivotTo(entrance.CFrame * offset)
	RoomService.Sync()
	local penalty = penaltyRng:NextInteger(Config.PenaltyMin, Config.PenaltyMax)
	local nowServing = BoardService.ApplyPenalty(penalty)
	print(`[ExitService] {player.Name} took EXIT in room {roomIndex}: -{penalty}, NOW SERVING {nowServing}`)
end

local function onExitTriggered(player: Player, panel: BasePart, roomIndex: number)
	local root = getAliveRoot(player)
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if
		inTransition[player]
		or BoardService.IsRunEnded()
		or not root
		or not humanoid
		or humanoid.SeatPart
		or roomIndex > RoomService.GetCurrentDoor()
		or (root.Position - panel.Position).Magnitude > Config.MaxDistance
	then
		return
	end

	inTransition[player] = true
	player:SetAttribute("ExitBlackout", true)
	task.wait(Config.FadeSeconds)
	if player.Parent and not BoardService.IsRunEnded() then
		sendBack(player, roomIndex)
	end
	task.wait(Config.BlackSeconds)
	player:SetAttribute("ExitBlackout", false)
	inTransition[player] = nil
end

local function placeExitDoor(room: Model, index: number)
	if room:GetAttribute("HasExitDoor") ~= true or index < Config.MinRoomIndex then
		return
	end
	if placementRng:NextNumber() > Config.Chance then
		return
	end
	local point = (room:FindFirstChild("Spawns") :: Folder):FindFirstChild("ExitDoor") :: Attachment
	local door = prefab:Clone()
	door:PivotTo(point.WorldCFrame)
	local panel = door.PrimaryPart :: BasePart
	local prompt = panel:FindFirstChildOfClass("ProximityPrompt") :: ProximityPrompt
	prompt.Triggered:Connect(function(player: Player)
		onExitTriggered(player, panel, index)
	end)
	door.Parent = room
end

local function disableAllExitPrompts()
	for _, room in (workspace:WaitForChild("Rooms") :: Folder):GetChildren() do
		local door = room:FindFirstChild("ExitDoor") :: Model?
		local panel = door and door.PrimaryPart
		local prompt = panel and panel:FindFirstChildOfClass("ProximityPrompt")
		if prompt then
			prompt.Enabled = false
		end
	end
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
	-- Own streams: using EXIT must not change which rooms a seed generates.
	placementRng = Random.new(RoomService.GetSeed() + 2)
	penaltyRng = Random.new(RoomService.GetSeed() + 3)
	RoomService.OnRoomGenerated(placeExitDoor)

	local runState = ReplicatedStorage:WaitForChild("RunState")
	runState:GetAttributeChangedSignal("RunEnded"):Connect(function()
		if runState:GetAttribute("RunEnded") == true then
			disableAllExitPrompts()
		end
	end)
end

function ExitService.Start() end

return ExitService
