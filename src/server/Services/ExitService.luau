--!strict
-- EXIT doors: the only way out. Taking one ends the run for that player, who keeps the score;
-- the run ends once everyone is out. This also sends players back to the oldest room when something
-- gets them (SendBack). Everything is decided on the server;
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

local function sendBack(player: Player, reason: string, fixedPenalty: number?)
	local character = player.Character
	if not character or not getAliveRoot(player) then
		return
	end
	placeInOldestRoom(character)
	RoomService.Sync()
	local penalty = fixedPenalty or penaltyRng:NextInteger(Config.PenaltyMin, Config.PenaltyMax)
	local nowServing = BoardService.ApplyPenalty(penalty)
	print(`[ExitService] {player.Name} {reason}: -{penalty}, NOW SERVING {nowServing}`)
end

local function runTransition(player: Player, reason: string, fixedPenalty: number?)
	inTransition[player] = true
	player:SetAttribute("ExitBlackout", true)
	task.wait(Config.FadeSeconds)
	if player.Parent and not BoardService.IsRunEnded() then
		sendBack(player, reason, fixedPenalty)
	end
	task.wait(Config.BlackSeconds)
	player:SetAttribute("ExitBlackout", false)
	inTransition[player] = nil
end

local function hasExited(player: Player): boolean
	return player:GetAttribute("Exited") == true
end

-- The run goes on while anyone is still inside.
local function endRunIfEveryoneLeft()
	for _, player in Players:GetPlayers() do
		if not hasExited(player) then
			return
		end
	end
	BoardService.EndRun("everyone left through EXIT")
end

-- Through the EXIT door and out of the run: the score is kept, the character is gone for good.
-- Exited goes up while the character still stands at the door, so whatever it carries drops there.
local function leaveRun(player: Player, roomIndex: number)
	inTransition[player] = true
	player:SetAttribute("ExitBlackout", true)
	task.wait(Config.FadeSeconds)
	if not player.Parent then
		return
	end
	player:SetAttribute("ExitScore", BoardService.GetNowServing())
	player:SetAttribute("Exited", true)
	print(`[ExitService] {player.Name} left through EXIT in room {roomIndex}: NOW SERVING {BoardService.GetNowServing()}`)
	local character = player.Character
	if character then
		player.Character = nil
		character:Destroy()
	end
	player:SetAttribute("ExitBlackout", false)
	inTransition[player] = nil
	endRunIfEveryoneLeft()
end

-- The way back for anything other than the door: black screen, oldest room, penalty (random unless given).
function ExitService.SendBack(player: Player, reason: string, penalty: number?)
	if not inTransition[player] and not BoardService.IsRunEnded() and getAliveRoot(player) then
		runTransition(player, reason, penalty)
	end
end

-- A new character would otherwise appear at the SpawnLocation, outside the rooms that are left.
-- Only a player's very first character may start there, and only while room 1 still exists.
local function watchRespawns(player: Player)
	local isFirstCharacter = player.Character == nil
	player.CharacterAdded:Connect(function(character: Model)
		-- Out of the run for good.
		if hasExited(player) then
			task.defer(function()
				character:Destroy()
			end)
			return
		end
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

	leaveRun(player, roomIndex)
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

	Players.PlayerRemoving:Connect(function()
		-- Whoever is left may all be out already.
		task.defer(endRunIfEveryoneLeft)
	end)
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
