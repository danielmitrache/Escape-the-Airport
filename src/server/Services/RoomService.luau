--!strict
-- Generates, numbers and deletes rooms. Server-authoritative: the client only triggers door prompts.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = (require(Shared:WaitForChild("Config") :: ModuleScript) :: any).Rooms

local RoomService = {}

local templates: { Model } = {}
local rooms: { [number]: Model } = {}
local roomsFolder: Folder
local rng: Random
local overlapParams: OverlapParams

local lastGenerated = 0
local currentDoor = 1 -- the only door that can be opened
local lastTurn = 0 -- -1 left, 1 right, 0 no turn yet
local recentModels: { string } = {} -- newest first, at most Config.RepeatWindow names
local lastRoomType: string? = nil

local seed = 0
local doorsLocked = false
local doorOpen: { [number]: boolean } = {}
local roomBounds: { [number]: { center: CFrame, half: Vector3 } } = {}
local lastKnownRoom: { [Player]: number } = {}

local doorGuard: ((index: number, player: Player) -> boolean)? = nil
local doorOpenedCallbacks: { (index: number, player: Player) -> () } = {}
local roomGeneratedCallbacks: { (room: Model, index: number) -> () } = {}

local propsRoot: Folder
local exteriorFolder: Folder
local startCFrame: CFrame
local tarmacCells: { [string]: boolean } = {}

local function getExit(room: Model): BasePart
	return room:FindFirstChild("Exit") :: BasePart
end

local function getPanel(room: Model): BasePart
	return (room:FindFirstChild("Door") :: Model).PrimaryPart :: BasePart
end

local function getPrompt(room: Model): ProximityPrompt
	return getPanel(room):FindFirstChildOfClass("ProximityPrompt") :: ProximityPrompt
end

-- Turn direction comes from geometry: -1 left, 1 right, 0 straight.
local function getTurn(template: Model): number
	local entrance = template.PrimaryPart :: BasePart
	local x = entrance.CFrame:ToObjectSpace(getExit(template).CFrame).LookVector.X
	if x > 0.5 then
		return 1
	elseif x < -0.5 then
		return -1
	end
	return 0
end

local function validateTemplate(template: Model)
	local name = template.Name
	assert(template.PrimaryPart and template.PrimaryPart.Name == "Entrance", `{name}: PrimaryPart must be Entrance`)
	assert(template:FindFirstChild("Exit"), `{name}: missing Exit`)
	local door = template:FindFirstChild("Door")
	assert(door and door:IsA("Model") and door.PrimaryPart, `{name}: Door must be a Model with a PrimaryPart`)
	assert(getPrompt(template), `{name}: Door is missing a ProximityPrompt`)
	assert(template:FindFirstChild("Spawns"), `{name}: missing Spawns`)
	assert(template:FindFirstChild("Seats"), `{name}: missing Seats`)
	assert(typeof(template:GetAttribute("RoomType")) == "string", `{name}: missing RoomType`)
	assert(typeof(template:GetAttribute("Weight")) == "number", `{name}: missing Weight`)
	assert(typeof(template:GetAttribute("MinIndex")) == "number", `{name}: missing MinIndex`)
	assert(typeof(template:GetAttribute("Dark")) == "boolean", `{name}: missing Dark`)
	for _, spawnPoint in (template:FindFirstChild("Spawns") :: Folder):GetChildren() do
		local category = string.match(spawnPoint.Name, "^Prop_(%a+)")
		if category then
			assert(propsRoot:FindFirstChild(category), `{name}: no Props/{category} for {spawnPoint.Name}`)
		end
	end
end

-- With variety on, also rejects the previous room type and recently used models.
local function getCandidates(index: number, variety: boolean): { Model }
	local candidates = {}
	for _, template in templates do
		local allowedHere = index >= (template:GetAttribute("MinIndex") :: number)
		local turn = getTurn(template)
		local repeatsTurn = turn ~= 0 and turn == lastTurn
		local repeatsLook = variety
			and (template:GetAttribute("RoomType") == lastRoomType or table.find(recentModels, template.Name) ~= nil)
		if allowedHere and not repeatsTurn and not repeatsLook then
			table.insert(candidates, template)
		end
	end
	return candidates
end

local function byName(a: Instance, b: Instance): boolean
	return a.Name < b.Name
end

-- GetChildren order is not guaranteed; props are sorted so a seed reproduces the same run.
local function spawnProps(room: Model)
	local spawnPoints = (room:FindFirstChild("Spawns") :: Folder):GetChildren()
	table.sort(spawnPoints, byName)
	local folder = Instance.new("Folder")
	folder.Name = "Props"
	for _, spawnPoint in spawnPoints do
		local category = string.match(spawnPoint.Name, "^Prop_(%a+)")
		if category and spawnPoint:IsA("Attachment") and rng:NextNumber() <= Config.PropChance then
			local variants = (propsRoot:FindFirstChild(category) :: Folder):GetChildren()
			table.sort(variants, byName)
			local prop = variants[rng:NextInteger(1, #variants)]:Clone() :: Model
			prop:PivotTo(spawnPoint.WorldCFrame * CFrame.Angles(0, rng:NextNumber() * 2 * math.pi, 0))
			prop.Parent = folder
		end
	end
	folder.Parent = room
end

-- The view through the windows: tiles appear around the path, outside the room models.
local function ensureTarmac(position: Vector3)
	local tile: number = Config.TarmacTileSize
	local cellX = math.floor(position.X / tile + 0.5)
	local cellZ = math.floor(position.Z / tile + 0.5)
	for x = cellX - 1, cellX + 1 do
		for z = cellZ - 1, cellZ + 1 do
			local key = `{x},{z}`
			if not tarmacCells[key] then
				tarmacCells[key] = true
				local part = Instance.new("Part")
				part.Name = "Tarmac"
				part.Anchored = true
				part.CanQuery = false
				part.CanTouch = false
				part.CastShadow = false
				part.Material = Enum.Material.Asphalt
				part.Color = Color3.fromRGB(58, 60, 62)
				part.Size = Vector3.new(tile, 2, tile)
				part.Position = Vector3.new(x * tile, Config.TarmacTopY - 1, z * tile)
				part.Parent = exteriorFolder
			end
		end
	end
end

local function takeWeighted(candidates: { Model }): Model
	local total = 0
	for _, template in candidates do
		total += template:GetAttribute("Weight") :: number
	end
	local roll = rng:NextNumber() * total
	for i, template in candidates do
		roll -= template:GetAttribute("Weight") :: number
		if roll <= 0 then
			return table.remove(candidates, i) :: Model
		end
	end
	return table.remove(candidates) :: Model
end

local function overlapsExistingRooms(room: Model): boolean
	local center, size = room:GetBoundingBox()
	local shrunk = size - Vector3.one * (Config.OverlapMargin * 2)
	return #workspace:GetPartBoundsInBox(center, shrunk, overlapParams) > 0
end

local function setDoorOpen(room: Model, open: boolean)
	local panel = getPanel(room)
	panel.CanCollide = not open
	panel.Transparency = if open then 1 else 0
	getPrompt(room).Enabled = false
end

local onDoorTriggered: (index: number, player: Player) -> ()

-- Returns false when no room type fits; the caller retries on the next door press.
local function generateNext(): boolean
	local index = lastGenerated + 1
	local previous = rooms[lastGenerated]
	local target: CFrame = if previous then getExit(previous).CFrame else startCFrame

	for _, variety in { true, false } do
		local candidates = getCandidates(index, variety)
		for _ = 1, Config.MaxPlacementAttempts do
			if #candidates == 0 then
				break
			end
			local template = takeWeighted(candidates)
			local room = template:Clone()
			room:PivotTo(target)

			if overlapsExistingRooms(room) then
				room:Destroy()
			else
				room.Name = `Room_{index}`
				room:SetAttribute("RoomIndex", index)
				room:SetAttribute("Template", template.Name)
				local prompt = getPrompt(room)
				prompt.Enabled = index == currentDoor
				local openSound = Instance.new("Sound")
				openSound.Name = "OpenSound"
				openSound.SoundId = Config.DoorOpenSoundId
				openSound.Volume = Config.DoorOpenVolume
				openSound.RollOffMaxDistance = Config.DoorOpenRollOffMax
				openSound.Parent = getPanel(room)
				prompt.Triggered:Connect(function(player: Player)
					onDoorTriggered(index, player)
				end)
				spawnProps(room)
				for _, callback in roomGeneratedCallbacks do
					callback(room, index)
				end
				room.Parent = roomsFolder
				ensureTarmac(target.Position)

				rooms[index] = room
				local center, size = room:GetBoundingBox()
				roomBounds[index] = { center = center, half = size / 2 }
				lastGenerated = index
				local turn = getTurn(template)
				if turn ~= 0 then
					lastTurn = turn
				end
				lastRoomType = template:GetAttribute("RoomType") :: string
				table.insert(recentModels, 1, template.Name)
				recentModels[Config.RepeatWindow + 1] = nil
				return true
			end
		end
	end

	warn(`[RoomService] no room type fits at index {index}`)
	return false
end

local function generateUpTo(index: number)
	while lastGenerated < index do
		if not generateNext() then
			return
		end
	end
end

local function deleteBefore(index: number)
	for roomIndex, room in rooms do
		if roomIndex < index then
			room:Destroy()
			rooms[roomIndex] = nil
			roomBounds[roomIndex] = nil
			doorOpen[roomIndex] = nil
		end
	end
end

-- Bounding boxes of neighbours overlap slightly; the older room wins, so nobody counts as past a door too early.
local function findRoomAt(position: Vector3): number?
	local found: number? = nil
	for index, bounds in roomBounds do
		local localPosition = bounds.center:PointToObjectSpace(position)
		local inside = math.abs(localPosition.X) <= bounds.half.X
			and math.abs(localPosition.Y) <= bounds.half.Y
			and math.abs(localPosition.Z) <= bounds.half.Z
		if inside and (not found or index < found) then
			found = index
		end
	end
	return found
end

-- The room furthest back that holds a player. Between rooms a player keeps the last known one,
-- and a player who has not been seen in a room yet counts as being at the start.
local function getLowestOccupiedRoom(): number
	local lowest = currentDoor
	for _, player in Players:GetPlayers() do
		-- Out through EXIT: no longer anywhere in the terminal.
		if player:GetAttribute("Exited") == true then
			lastKnownRoom[player] = nil
			continue
		end
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local index = if root then findRoomAt(root.Position) else nil
		if index then
			lastKnownRoom[player] = index
		elseif not lastKnownRoom[player] and rooms[1] then
			lastKnownRoom[player] = 1
		end
		local known = lastKnownRoom[player]
		if known and rooms[known] and known < lowest then
			lowest = known
		end
	end
	return lowest
end

-- The previous room is gone, so this doorway would open onto nothing.
local function sealEntrance(room: Model)
	if room:FindFirstChild("EntrancePlug") then
		return
	end
	local entrance = room.PrimaryPart :: BasePart
	local panel = getPanel(room)
	local plug = Instance.new("Part")
	plug.Name = "EntrancePlug"
	plug.Anchored = true
	plug.Material = panel.Material
	plug.Color = panel.Color
	plug.Size = Vector3.new(entrance.Size.X, entrance.Size.Y, 1)
	plug.CFrame = entrance.CFrame * CFrame.new(0, 0, -0.5)
	plug.Parent = room
end

-- Doors behind the group close only once nobody is left behind them, and occupied rooms are never deleted.
local function syncRooms()
	local lastOpened = currentDoor - 1
	local lowest = getLowestOccupiedRoom()
	deleteBefore(math.min(lastOpened - Config.KeepBehind, lowest))

	local oldest = math.huge
	for index, room in rooms do
		oldest = math.min(oldest, index)
		if index < currentDoor then
			local open = index == lastOpened or index >= lowest
			if doorOpen[index] ~= open then
				doorOpen[index] = open
				setDoorOpen(room, open)
			end
		end
	end
	if oldest > 1 and rooms[oldest] then
		sealEntrance(rooms[oldest])
	end
end

local function isPlayerNearDoor(player: Player, room: Model): boolean
	local character = player.Character
	if not character then
		return false
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not humanoid or humanoid.Health <= 0 or not root then
		return false
	end
	return (root.Position - getPanel(room).Position).Magnitude <= Config.DoorMaxDistance
end

onDoorTriggered = function(index: number, player: Player)
	local room = rooms[index]
	if doorsLocked or index ~= currentDoor or not room or not isPlayerNearDoor(player, room) then
		return
	end
	if doorGuard and not doorGuard(index, player) then
		return
	end

	generateUpTo(index + Config.Lookahead)
	-- Never open onto nothing: the door stays closed until the next room exists.
	if not rooms[index + 1] then
		return
	end

	currentDoor = index + 1
	getPrompt(rooms[currentDoor]).Enabled = true
	local openSound = getPanel(room):FindFirstChild("OpenSound") :: Sound?
	if openSound then
		openSound:Play()
	end
	syncRooms()

	print(`[RoomService] {player.Name} opened door {index}; generated up to {lastGenerated}`)

	for _, callback in doorOpenedCallbacks do
		callback(index, player)
	end
end

function RoomService.GetSeed(): number
	return seed
end

function RoomService.GetCurrentDoor(): number
	return currentDoor
end

function RoomService.GetRoom(index: number): Model?
	return rooms[index]
end

function RoomService.GetRoomAt(position: Vector3): Model?
	local index = findRoomAt(position)
	return if index then rooms[index] else nil
end

-- Asked before a door opens; returning false keeps it shut.
function RoomService.SetDoorGuard(guard: (index: number, player: Player) -> boolean)
	doorGuard = guard
end

function RoomService.GetOldestRoom(): Model
	local oldest = math.huge
	for index in rooms do
		oldest = math.min(oldest, index)
	end
	return rooms[oldest]
end

function RoomService.OnDoorOpened(callback: (index: number, player: Player) -> ())
	table.insert(doorOpenedCallbacks, callback)
end

-- Runs before the room is parented to Workspace.
function RoomService.OnRoomGenerated(callback: (room: Model, index: number) -> ())
	table.insert(roomGeneratedCallbacks, callback)
end

function RoomService.Sync()
	syncRooms()
end

-- The run is over: the current door can no longer be opened.
function RoomService.LockDoors()
	doorsLocked = true
	local room = rooms[currentDoor]
	if room then
		getPrompt(room).Enabled = false
	end
end

function RoomService.Init()
	propsRoot = ServerStorage:WaitForChild("Props") :: Folder
	local folder = ServerStorage:WaitForChild("Rooms")
	for _, child in folder:GetChildren() do
		if child:IsA("Model") then
			validateTemplate(child)
			table.insert(templates, child)
		end
	end
	assert(#templates > 0, "ServerStorage/Rooms has no room models")
	-- GetChildren order is not guaranteed, and the seed must reproduce the same run.
	table.sort(templates, byName)
	-- The Entrance sits at mid-door height, so its size puts the first floor at the configured level.
	startCFrame = Config.StartCFrame * CFrame.new(0, (templates[1].PrimaryPart :: BasePart).Size.Y / 2, 0)

	roomsFolder = Instance.new("Folder")
	roomsFolder.Name = "Rooms"
	roomsFolder.Parent = workspace

	exteriorFolder = Instance.new("Folder")
	exteriorFolder.Name = "Exterior"
	exteriorFolder.Parent = workspace

	overlapParams = OverlapParams.new()
	overlapParams.FilterType = Enum.RaycastFilterType.Include
	overlapParams.FilterDescendantsInstances = { roomsFolder }

	seed = Config.Seed or Random.new():NextInteger(1, 2 ^ 31 - 1)
	rng = Random.new(seed)
	print(`[RoomService] seed {seed}`)
end

function RoomService.Start()
	generateUpTo(Config.InitialCount)
	assert(rooms[1], "RoomService could not place room 1")
	print(`[RoomService] generated rooms 1..{lastGenerated}`)

	Players.PlayerRemoving:Connect(function(player: Player)
		lastKnownRoom[player] = nil
	end)
	task.spawn(function()
		while true do
			task.wait(Config.SyncInterval)
			syncRooms()
		end
	end)
end

return RoomService
