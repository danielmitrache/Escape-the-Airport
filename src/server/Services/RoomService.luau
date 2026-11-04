--!strict
-- Generates, numbers and deletes rooms. Server-authoritative: the client only triggers door prompts.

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
end

local function getCandidates(index: number): { Model }
	local candidates = {}
	for _, template in templates do
		local allowedHere = index >= (template:GetAttribute("MinIndex") :: number)
		local turn = getTurn(template)
		local repeatsTurn = turn ~= 0 and turn == lastTurn
		if allowedHere and not repeatsTurn then
			table.insert(candidates, template)
		end
	end
	return candidates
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
	local target: CFrame = if previous then getExit(previous).CFrame else Config.StartCFrame
	local candidates = getCandidates(index)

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
			local prompt = getPrompt(room)
			prompt.Enabled = index == currentDoor
			prompt.Triggered:Connect(function(player: Player)
				onDoorTriggered(index, player)
			end)
			room.Parent = roomsFolder

			rooms[index] = room
			lastGenerated = index
			local turn = getTurn(template)
			if turn ~= 0 then
				lastTurn = turn
			end
			return true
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
		end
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
	if index ~= currentDoor or not room or not isPlayerNearDoor(player, room) then
		return
	end

	generateUpTo(index + Config.Lookahead)
	-- Never open onto nothing: the door stays closed until the next room exists.
	if not rooms[index + 1] then
		return
	end

	currentDoor = index + 1
	setDoorOpen(room, true)
	getPrompt(rooms[currentDoor]).Enabled = true

	local behind = rooms[index - 1]
	if behind then
		setDoorOpen(behind, false)
	end
	deleteBefore(index - Config.KeepBehind)

	print(`[RoomService] {player.Name} opened door {index}; generated up to {lastGenerated}`)
end

function RoomService.Init()
	local folder = ServerStorage:WaitForChild("Rooms")
	for _, child in folder:GetChildren() do
		if child:IsA("Model") then
			validateTemplate(child)
			table.insert(templates, child)
		end
	end
	assert(#templates > 0, "ServerStorage/Rooms has no room models")
	-- GetChildren order is not guaranteed, and the seed must reproduce the same run.
	table.sort(templates, function(a: Model, b: Model)
		return a.Name < b.Name
	end)

	roomsFolder = Instance.new("Folder")
	roomsFolder.Name = "Rooms"
	roomsFolder.Parent = workspace

	overlapParams = OverlapParams.new()
	overlapParams.FilterType = Enum.RaycastFilterType.Include
	overlapParams.FilterDescendantsInstances = { roomsFolder }

	local seed: number = Config.Seed or Random.new():NextInteger(1, 2 ^ 31 - 1)
	rng = Random.new(seed)
	print(`[RoomService] seed {seed}`)
end

function RoomService.Start()
	generateUpTo(Config.InitialCount)
	assert(rooms[1], "RoomService could not place room 1")
	print(`[RoomService] generated rooms 1..{lastGenerated}`)
end

return RoomService
