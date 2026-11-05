--!strict
-- STAFF ONLY doors: some rooms lock their main door and hide a keycard inside. The server decides
-- which rooms and where, validates every pickup and door, and the client only displays the result.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = (require(Shared:WaitForChild("Config") :: ModuleScript) :: any).Keycard
local Services = script.Parent
local RoomService = require(Services:WaitForChild("RoomService") :: ModuleScript) :: any
local PowerService = require(Services:WaitForChild("PowerService") :: ModuleScript) :: any

local LED_OPEN = Color3.fromRGB(70, 220, 90)

type Lock = {
	index: number,
	room: Model,
	point: Attachment,
	kit: Model,
	card: Model?,
	locked: boolean,
}

local KeycardService = {}

local cardPrefab: Model
local kitPrefab: Model
local pointRng: Random
local bagRng: Random
local redBalls = 0
local blackBalls = 0
local locks: { [number]: Lock } = {}
local heldLock: { [Player]: Lock } = {}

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

local function byName(a: Instance, b: Instance): boolean
	return a.Name < b.Name
end

local function getHiddenPoints(room: Model): { Attachment }
	local points: { Attachment } = {}
	for _, child in (room:FindFirstChild("Spawns") :: Folder):GetChildren() do
		if child:IsA("Attachment") and string.match(child.Name, "^Item_") and child:GetAttribute("Hidden") == true then
			table.insert(points, child)
		end
	end
	-- GetChildren order is not guaranteed; sorted so a seed reproduces the same run.
	table.sort(points, byName)
	return points
end

local function isInReach(player: Player, part: BasePart): boolean
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not humanoid or humanoid.Health <= 0 or not root then
		return false
	end
	return (root.Position - part.Position).Magnitude <= Config.MaxDistance
end

local spawnCard: (lock: Lock, cframe: CFrame, parent: Instance, actionText: string, holdSeconds: number) -> ()

local function spawnHiddenCard(lock: Lock)
	-- A point sits where a battery could stand; these move the card to where it is really hidden.
	local drop = (lock.point:GetAttribute("CardDrop") :: number?) or 0
	local shift = (lock.point:GetAttribute("CardShift") :: Vector3?) or Vector3.zero
	local cframe = lock.point.WorldCFrame * CFrame.new(shift.X, -drop, shift.Z)
	spawnCard(lock, cframe, lock.room, "Search", Config.SearchSeconds)
end

local function takeCard(lock: Lock, player: Player)
	local card = lock.card
	if not lock.locked or not card or heldLock[player] then
		return
	end
	local part = card.PrimaryPart
	if not part or not isInReach(player, part) then
		return
	end
	lock.card = nil
	card:Destroy()
	heldLock[player] = lock
	player:SetAttribute("HasKeycard", true)
	print(`[KeycardService] {player.Name} took the keycard of room {lock.index}`)
end

spawnCard = function(lock: Lock, cframe: CFrame, parent: Instance, actionText: string, holdSeconds: number)
	local card = cardPrefab:Clone()
	card:PivotTo(cframe)
	local part = card.PrimaryPart :: BasePart
	local prompt = part:FindFirstChildOfClass("ProximityPrompt") :: ProximityPrompt
	prompt.ActionText = actionText
	prompt.HoldDuration = holdSeconds
	prompt.Triggered:Connect(function(player: Player)
		takeCard(lock, player)
	end)
	-- A dropped card can be deleted with an old room; losing it would block the run for good.
	card.Destroying:Connect(function()
		if lock.card == card then
			lock.card = nil
			task.defer(function()
				if lock.locked and lock.room.Parent then
					spawnHiddenCard(lock)
				end
			end)
		end
	end)
	card.Parent = parent
	lock.card = card
end

local function dropCard(player: Player, root: BasePart?)
	local lock = heldLock[player]
	if not lock then
		return
	end
	heldLock[player] = nil
	player:SetAttribute("HasKeycard", false)
	if not lock.locked then
		return
	end

	local room = root and RoomService.GetRoomAt(root.Position)
	if not root or not room then
		spawnHiddenCard(lock)
		return
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { room }
	local hit = workspace:Raycast(root.Position, Vector3.new(0, -Config.DropRayLength, 0), params)
	local floor = if hit then hit.Position else root.Position
	spawnCard(lock, CFrame.new(floor + Vector3.new(0, Config.DropHeight, 0)), room, "Pick up", 0)
	print(`[KeycardService] {player.Name} dropped the keycard of room {lock.index}`)
end

local function watchPlayer(player: Player)
	player:SetAttribute("HasKeycard", false)
	local function watchCharacter(character: Model)
		local humanoid = character:WaitForChild("Humanoid") :: Humanoid
		humanoid.Died:Connect(function()
			dropCard(player, character:FindFirstChild("HumanoidRootPart") :: BasePart?)
		end)
	end
	player.CharacterAdded:Connect(watchCharacter)
	if player.Character then
		task.spawn(watchCharacter, player.Character)
	end
end

local function lockRoom(room: Model, index: number)
	local points = getHiddenPoints(room)
	local door = room:FindFirstChild("Door") :: Model
	local panel = door.PrimaryPart :: BasePart
	local prompt = panel:FindFirstChildOfClass("ProximityPrompt") :: ProximityPrompt
	prompt.ObjectText = "STAFF ONLY"
	prompt.ActionText = "Locked"

	-- The kit's pivot goes on the door's surface on the room's side, facing into the room.
	local inward = -(room:FindFirstChild("Exit") :: BasePart).CFrame.LookVector
	local surface = panel.Position + inward * (panel.Size.Z / 2)
	local kit = kitPrefab:Clone()
	kit:PivotTo(CFrame.lookAt(surface, surface + inward))
	kit.Parent = room

	local point = points[pointRng:NextInteger(1, #points)]
	room:SetAttribute("Locked", true)
	room:SetAttribute("KeycardPoint", point.Name)
	local lock: Lock = { index = index, room = room, point = point, kit = kit, card = nil, locked = true }
	locks[index] = lock
	spawnHiddenCard(lock)
end

-- Every room draws, in order, so a seed always gives the same sequence.
local function onRoomGenerated(room: Model, index: number)
	if index < Config.MinRoomIndex or not drawBall() then
		return
	end
	if index < Config.MinDarkLockedRoom and PowerService.WillLoseLights(index) then
		return
	end
	lockRoom(room, index)
end

local function canOpenDoor(index: number, player: Player): boolean
	local lock = locks[index]
	return not lock or not lock.locked or heldLock[player] == lock
end

local function onDoorOpened(index: number, player: Player)
	local lock = locks[index]
	if not lock then
		return
	end
	lock.locked = false
	lock.room:SetAttribute("Locked", false)
	local led = lock.kit:FindFirstChild("LED") :: BasePart
	led.Color = LED_OPEN
	if heldLock[player] == lock then
		heldLock[player] = nil
		player:SetAttribute("HasKeycard", false)
	end
	print(`[KeycardService] {player.Name} used the keycard on door {index}`)
end

function KeycardService.Init()
	cardPrefab = (ServerStorage:WaitForChild("Items") :: Folder):WaitForChild("Keycard") :: Model
	kitPrefab = ServerStorage:WaitForChild("LockedDoorKit") :: Model
	assert(cardPrefab.PrimaryPart, "Items/Keycard: missing PrimaryPart")
	assert(kitPrefab.PrimaryPart and kitPrefab:FindFirstChild("LED"), "LockedDoorKit: needs a PrimaryPart and an LED")
	for _, template in (ServerStorage:WaitForChild("Rooms") :: Folder):GetChildren() do
		assert(#getHiddenPoints(template :: Model) > 0, `{template.Name}: needs a Hidden Item_* point for the keycard`)
	end

	-- Own streams: locks and cards must not change which rooms a seed generates.
	local seed = RoomService.GetSeed()
	bagRng = Random.new(seed + 8)
	pointRng = Random.new(seed + 9)
	RoomService.OnRoomGenerated(onRoomGenerated)
	RoomService.SetDoorGuard(canOpenDoor)
	RoomService.OnDoorOpened(onDoorOpened)

	Players.PlayerAdded:Connect(watchPlayer)
	Players.PlayerRemoving:Connect(function(player: Player)
		local character = player.Character
		dropCard(player, character and character:FindFirstChild("HumanoidRootPart") :: BasePart?)
	end)
	for _, player in Players:GetPlayers() do
		watchPlayer(player)
	end
end

function KeycardService.Start() end

return KeycardService
