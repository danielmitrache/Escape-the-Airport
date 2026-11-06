--!strict
-- EXIT doors: a side door that works, and sends you back. Everything is decided on the server;
-- the client only draws the black screen while the player's ExitBlackout attribute is true.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = (require(Shared:WaitForChild("Config") :: ModuleScript) :: any).ExitDoor
local Services = script.Parent
local RoomService = require(Services:WaitForChild("RoomService") :: ModuleScript) :: any
local BoardService = require(Services:WaitForChild("BoardService") :: ModuleScript) :: any
local Teleport = require(Services.Parent:WaitForChild("Util"):WaitForChild("Teleport") :: ModuleScript) :: any

local ExitService = {}

local prefab: Model
local placementRng: Random
local penaltyRng: Random
local inTransition: { [Player]: boolean } = {}
local tookExitCallbacks: { (player: Player) -> () } = {}

local function getAliveRoot(player: Player): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not humanoid or humanoid.Health <= 0 or not root then
		return nil
	end
	return root
end

local function placeInOldestRoom(character: Model)
	local oldest = RoomService.GetOldestRoom()
	if not oldest then
		return
	end
	local entrance = oldest.PrimaryPart :: BasePart
	local spread: number = Config.ArrivalSpread
	local height = Config.ArrivalHeight - entrance.Size.Y / 2
	local offset = CFrame.new(penaltyRng:NextNumber(-spread, spread), height, -Config.ArrivalDepth)
	Teleport.To(character, entrance.CFrame * offset)
end

local function sendBack(player: Player, reason: string)
	local character = player.Character
	if not character or not getAliveRoot(player) then
		return
	end
	placeInOldestRoom(character)
	RoomService.Sync()
	local penalty = penaltyRng:NextInteger(Config.PenaltyMin, Config.PenaltyMax)
	local nowServing = BoardService.ApplyPenalty(penalty)
	print(`[ExitService] {player.Name} {reason}: -{penalty}, NOW SERVING {nowServing}`)
end

local function runTransition(player: Player, reason: string)
	inTransition[player] = true
	player:SetAttribute("ExitBlackout", true)
	task.wait(Config.FadeSeconds)
	if player.Parent and not BoardService.IsRunEnded() then
		sendBack(player, reason)
	end
	task.wait(Config.BlackSeconds)
	player:SetAttribute("ExitBlackout", false)
	inTransition[player] = nil
end

function ExitService.OnTookExit(callback: (player: Player) -> ())
	table.insert(tookExitCallbacks, callback)
end

-- The way back for anything other than the door: black screen, oldest room, penalty.
function ExitService.SendBack(player: Player, reason: string)
	if not inTransition[player] and not BoardService.IsRunEnded() and getAliveRoot(player) then
		runTransition(player, reason)
	end
end

-- A new character would otherwise appear at the SpawnLocation, outside the rooms that are left.
-- Only a player's very first character may start there, and only while room 1 still exists.
local function watchRespawns(player: Player)
	local isFirstCharacter = player.Character == nil
	player.CharacterAdded:Connect(function(character: Model)
		local startsAtSpawn = isFirstCharacter and RoomService.GetRoom(1) ~= nil
		isFirstCharacter = false
		if not startsAtSpawn then
			character:WaitForChild("HumanoidRootPart")
			task.wait()
			placeInOldestRoom(character)
		end
	end)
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

	for _, callback in tookExitCallbacks do
		callback(player)
	end
	runTransition(player, `took EXIT in room {roomIndex}`)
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

	Players.PlayerAdded:Connect(watchRespawns)
	for _, player in Players:GetPlayers() do
		watchRespawns(player)
	end

	local runState = ReplicatedStorage:WaitForChild("RunState")
	runState:GetAttributeChangedSignal("RunEnded"):Connect(function()
		if runState:GetAttribute("RunEnded") == true then
			disableAllExitPrompts()
		end
	end)
end

function ExitService.Start() end

return ExitService
