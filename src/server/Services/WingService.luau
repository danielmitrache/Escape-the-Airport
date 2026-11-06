--!strict
-- Dark wings: an optional detour behind a side door in some rooms. A wing stands far from the
-- route, so it can never collide with it, and a black screen hides the trip there and back.
-- The server tracks who is in which wing on the Player's InWing attribute (the room's index).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = (require(Shared:WaitForChild("Config") :: ModuleScript) :: any).Wing
local Services = script.Parent
local RoomService = require(Services:WaitForChild("RoomService") :: ModuleScript) :: any
local BoardService = require(Services:WaitForChild("BoardService") :: ModuleScript) :: any
local ItemService = require(Services:WaitForChild("ItemService") :: ModuleScript) :: any
local CleanerService = require(Services:WaitForChild("CleanerService") :: ModuleScript) :: any
local KeycardService = require(Services:WaitForChild("KeycardService") :: ModuleScript) :: any
local Teleport = require(Services.Parent:WaitForChild("Util"):WaitForChild("Teleport") :: ModuleScript) :: any

local WingService = {}

local doorPrefab: Model
local variants: { Model } = {}
local wingsFolder: Folder
local bagRng: Random
local variantRng: Random
local redBalls = 0
local blackBalls = 0
local inTransition: { [Player]: boolean } = {}
local wingBounds: { [number]: { center: CFrame, half: Vector3 } } = {}

local function drawBall(): boolean
	if redBalls + blackBalls == 0 then
		redBalls = Config.BagRedBalls
		blackBalls = Config.BagBlackBalls
	end
	if bagRng:NextInteger(1, redBalls + blackBalls) <= redBalls then
		redBalls -= 1
		return true
	end
	blackBalls -= 1
	return false
end

local function getAliveRoot(player: Player): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not humanoid or humanoid.Health <= 0 or not root then
		return nil
	end
	return root
end

local function isInReach(player: Player, part: BasePart): boolean
	local root = getAliveRoot(player)
	return root ~= nil and (root.Position - part.Position).Magnitude <= Config.MaxDistance
end

local function travel(player: Player, destination: CFrame, wingIndex: number?)
	inTransition[player] = true
	player:SetAttribute("ExitBlackout", true)
	task.wait(Config.FadeSeconds)
	local character = player.Character
	if character and player.Parent and getAliveRoot(player) then
		Teleport.To(character, destination)
		player:SetAttribute("InWing", wingIndex)
	end
	task.wait(Config.BlackSeconds)
	player:SetAttribute("ExitBlackout", false)
	inTransition[player] = nil
end

local function buildWing(room: Model, index: number, point: Attachment)
	local template = variants[variantRng:NextInteger(1, #variants)]
	local wing = template:Clone()
	wing.Name = `Wing_{index}`
	wing:SetAttribute("Template", template.Name)
	wing:SetAttribute("WingIndex", index)
	wing:PivotTo(CFrame.new(Config.OriginX + index * Config.Spacing, Config.OriginY, Config.OriginZ))

	local center, size = wing:GetBoundingBox()
	wing:SetAttribute("BoundsCenter", center.Position)
	wing:SetAttribute("BoundsSize", size)
	wingBounds[index] = { center = center, half = size / 2 }

	local floor = (wing:FindFirstChild("Geometry") :: Folder):FindFirstChild("Floor") :: BasePart
	local drip = Instance.new("Sound")
	drip.Name = "Drip"
	drip.SoundId = Config.DripSoundId
	drip.Volume = Config.DripVolume
	drip.Looped = true
	drip.RollOffMaxDistance = Config.DripRollOffMax
	drip.Parent = floor
	drip:Play()

	ItemService.PlaceWingItems(wing)
	KeycardService.PlaceWingMasterKey(wing)
	CleanerService.SetupWing(wing, index)

	local arrival = (wing:GetPivot() * CFrame.new(0, Config.ArrivalHeight, 0))
	local returnDoor = wing:FindFirstChild("ReturnDoor") :: Model
	local returnPanel = returnDoor.PrimaryPart :: BasePart
	local leavePrompt = returnPanel:FindFirstChildOfClass("ProximityPrompt") :: ProximityPrompt

	local door = doorPrefab:Clone()
	door:PivotTo(point.WorldCFrame)
	local panel = door.PrimaryPart :: BasePart
	local enterPrompt = panel:FindFirstChildOfClass("ProximityPrompt") :: ProximityPrompt
	door.Parent = room
	local buzz = (door:FindFirstChild("Lamp") :: BasePart):FindFirstChild("Buzz") :: Sound
	buzz:Play()

	enterPrompt.Triggered:Connect(function(player: Player)
		if inTransition[player] or BoardService.IsRunEnded() or not isInReach(player, panel) then
			return
		end
		local humanoid = (player.Character :: Model):FindFirstChildOfClass("Humanoid") :: Humanoid
		if not humanoid.SeatPart then
			travel(player, arrival, index)
		end
	end)
	leavePrompt.Triggered:Connect(function(player: Player)
		if inTransition[player] or player:GetAttribute("InWing") ~= index or not isInReach(player, returnPanel) then
			return
		end
		local outside = point.WorldCFrame * CFrame.new(0, Config.ArrivalHeight, -Config.ReturnDistance)
		travel(player, CFrame.lookAt(outside.Position, outside.Position + outside.LookVector), nil)
	end)

	wing.Parent = wingsFolder
	room.Destroying:Connect(function()
		wingBounds[index] = nil
		CleanerService.RemoveWing(index)
		wing:Destroy()
	end)
end

local function onRoomGenerated(room: Model, index: number)
	local point = (room:FindFirstChild("Spawns") :: Folder):FindFirstChild("WingDoor") :: Attachment?
	if point and index >= Config.MinRoomIndex and drawBall() then
		buildWing(room, index, point)
	end
end

-- Whoever was carried out of a wing by something else (fainting, respawning) is out of it.
local function clearStrayPlayers()
	for _, player in Players:GetPlayers() do
		local index = player:GetAttribute("InWing") :: number?
		if index and not inTransition[player] then
			local root = getAliveRoot(player)
			local bounds = wingBounds[index]
			local inside = false
			if root and bounds then
				local offset = bounds.center:PointToObjectSpace(root.Position)
				inside = math.abs(offset.X) <= bounds.half.X
					and math.abs(offset.Y) <= bounds.half.Y
					and math.abs(offset.Z) <= bounds.half.Z
			end
			if not inside then
				player:SetAttribute("InWing", nil)
			end
		end
	end
end

function WingService.Init()
	doorPrefab = ServerStorage:WaitForChild("WingDoor") :: Model
	assert(doorPrefab.PrimaryPart, "WingDoor: missing PrimaryPart")
	for _, child in (ServerStorage:WaitForChild("Wings") :: Folder):GetChildren() do
		table.insert(variants, child :: Model)
	end
	assert(#variants > 0, "ServerStorage/Wings has no wing models")
	-- GetChildren order is not guaranteed, and the seed must reproduce the same run.
	table.sort(variants, function(a: Model, b: Model)
		return a.Name < b.Name
	end)

	wingsFolder = Instance.new("Folder")
	wingsFolder.Name = "Wings"
	wingsFolder.Parent = workspace

	-- Own streams: wings must not change which rooms a seed generates.
	local seed = RoomService.GetSeed()
	bagRng = Random.new(seed + 11)
	variantRng = Random.new(seed + 12)
	RoomService.OnRoomGenerated(onRoomGenerated)
end

function WingService.Start()
	task.spawn(function()
		while true do
			task.wait(Config.CheckInterval)
			clearStrayPlayers()
		end
	end)
end

return WingService
