--!strict
-- STAFF ONLY doors: some rooms lock their main door and hide a keycard inside. The server decides
-- which rooms and where, validates every pickup and door, and the client only displays the result.
-- A rarer master key opens any locked door once; some rooms and every wing hide one.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = (require(Shared:WaitForChild("Config") :: ModuleScript) :: any).Keycard
local MasterConfig = (require(Shared:WaitForChild("Config") :: ModuleScript) :: any).MasterKey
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

type Bag = {
	rng: Random,
	red: number,
	black: number,
	fullRed: number,
	fullBlack: number,
}

local KeycardService = {}

local cardPrefab: Model
local masterPrefab: Model
local kitPrefab: Model
local pointRng: Random
local masterPointRng: Random
local lockBag: Bag
local masterBag: Bag
local locks: { [number]: Lock } = {}
local heldLock: { [Player]: Lock } = {}
local heldMaster: { [Player]: boolean } = {}

local function newBag(rng: Random, red: number, black: number): Bag
	return { rng = rng, red = 0, black = 0, fullRed = red, fullBlack = black }
end

-- Drawing without replacement keeps the rate fair; the bag refills when empty.
local function drawBall(bag: Bag): boolean
	if bag.red + bag.black == 0 then
		bag.red = bag.fullRed
		bag.black = bag.fullBlack
	end
	if bag.rng:NextInteger(1, bag.red + bag.black) <= bag.red then
		bag.red -= 1
		return true
	end
	bag.black -= 1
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

-- A point sits where a battery could stand; these move a card to where it is really hidden.
local function getHiddenCFrame(point: Attachment): CFrame
	local drop = (point:GetAttribute("CardDrop") :: number?) or 0
	local shift = (point:GetAttribute("CardShift") :: Vector3?) or Vector3.zero
	return point.WorldCFrame * CFrame.new(shift.X, -drop, shift.Z)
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

local function setupPrompt(card: Model, actionText: string, holdSeconds: number): ProximityPrompt
	local part = card.PrimaryPart :: BasePart
	local prompt = part:FindFirstChildOfClass("ProximityPrompt") :: ProximityPrompt
	prompt.ActionText = actionText
	prompt.HoldDuration = holdSeconds
	return prompt
end

-- Where a dropped card lands: on the floor below, in the room or wing that floor belongs to.
local function findDropSpot(root: BasePart): (CFrame?, Instance?)
	local containers: { Instance } = {}
	for _, name in { "Rooms", "Wings" } do
		local folder = workspace:FindFirstChild(name)
		if folder then
			table.insert(containers, folder)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = containers
	local hit = workspace:Raycast(root.Position, Vector3.new(0, -Config.DropRayLength, 0), params)
	if not hit then
		return nil, nil
	end
	local owner: Instance? = hit.Instance
	while owner and owner.Parent and not table.find(containers, owner.Parent) do
		owner = owner.Parent
	end
	if not owner or not owner.Parent then
		return nil, nil
	end
	return CFrame.new(hit.Position + Vector3.new(0, Config.DropHeight, 0)), owner
end

-- Keycards ---------------------------------------------------------------------------------------

local spawnCard: (lock: Lock, cframe: CFrame, parent: Instance, actionText: string, holdSeconds: number) -> ()

local function spawnHiddenCard(lock: Lock)
	spawnCard(lock, getHiddenCFrame(lock.point), lock.room, "Search", Config.SearchSeconds)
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
	setupPrompt(card, actionText, holdSeconds).Triggered:Connect(function(player: Player)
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

	local cframe, container = nil, nil
	if root then
		cframe, container = findDropSpot(root)
	end
	if not cframe or not container then
		spawnHiddenCard(lock)
		return
	end
	spawnCard(lock, cframe, container, "Pick up", 0)
	print(`[KeycardService] {player.Name} dropped the keycard of room {lock.index}`)
end

-- Master keys ------------------------------------------------------------------------------------

local function takeMasterKey(key: Model, player: Player)
	-- One per player: the rest stay for the others.
	if heldMaster[player] or not key.Parent then
		return
	end
	local part = key.PrimaryPart
	if not part or not isInReach(player, part) then
		return
	end
	key:Destroy()
	heldMaster[player] = true
	player:SetAttribute("HasMasterKey", true)
	print(`[KeycardService] {player.Name} took a master key`)
end

local function spawnMasterKey(cframe: CFrame, parent: Instance, actionText: string, holdSeconds: number)
	local key = masterPrefab:Clone()
	key:PivotTo(cframe)
	setupPrompt(key, actionText, holdSeconds).Triggered:Connect(function(player: Player)
		takeMasterKey(key, player)
	end)
	key.Parent = parent
end

-- A master key is a bonus, not a way forward: one lost with its room is simply gone.
local function dropMasterKey(player: Player, root: BasePart?)
	if not heldMaster[player] then
		return
	end
	heldMaster[player] = nil
	player:SetAttribute("HasMasterKey", false)
	if not root then
		return
	end
	local cframe, container = findDropSpot(root)
	if cframe and container then
		spawnMasterKey(cframe, container, "Pick up", 0)
		print(`[KeycardService] {player.Name} dropped a master key`)
	end
end

-- Every wing hides one, and searching for it takes a while.
function KeycardService.PlaceWingMasterKey(wing: Model)
	local point = (wing:FindFirstChild("Spawns") :: Folder):FindFirstChild("MasterKey") :: Attachment
	spawnMasterKey(getHiddenCFrame(point), wing, "Search", MasterConfig.WingSearchSeconds)
end

-- Players and rooms ------------------------------------------------------------------------------

local function dropEverything(player: Player, root: BasePart?)
	dropCard(player, root)
	dropMasterKey(player, root)
end

local function watchPlayer(player: Player)
	player:SetAttribute("HasKeycard", false)
	player:SetAttribute("HasMasterKey", false)
	local function watchCharacter(character: Model)
		local humanoid = character:WaitForChild("Humanoid") :: Humanoid
		humanoid.Died:Connect(function()
			dropEverything(player, character:FindFirstChild("HumanoidRootPart") :: BasePart?)
		end)
	end
	player.CharacterAdded:Connect(watchCharacter)
	-- Out through EXIT: what they carried stays at the door for the others.
	player:GetAttributeChangedSignal("Exited"):Connect(function()
		if player:GetAttribute("Exited") == true then
			local character = player.Character
			dropEverything(player, character and character:FindFirstChild("HumanoidRootPart") :: BasePart?)
		end
	end)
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

-- On a hidden point the room's keycard does not use; a room without one free gets none.
local function hideMasterKey(room: Model)
	local free: { Attachment } = {}
	for _, point in getHiddenPoints(room) do
		if point.Name ~= room:GetAttribute("KeycardPoint") then
			table.insert(free, point)
		end
	end
	if #free == 0 then
		return
	end
	local point = free[masterPointRng:NextInteger(1, #free)]
	room:SetAttribute("MasterKeyPoint", point.Name)
	spawnMasterKey(getHiddenCFrame(point), room, "Search", Config.SearchSeconds)
end

-- Every room draws from both bags, in order, so a seed always gives the same sequence.
local function onRoomGenerated(room: Model, index: number)
	if index >= Config.MinRoomIndex and drawBall(lockBag) then
		if index >= Config.MinDarkLockedRoom or not PowerService.WillLoseLights(index) then
			lockRoom(room, index)
		end
	end
	if index >= MasterConfig.MinRoomIndex and drawBall(masterBag) then
		hideMasterKey(room)
	end
end

local function canOpenDoor(index: number, player: Player): boolean
	local lock = locks[index]
	return not lock or not lock.locked or heldLock[player] == lock or heldMaster[player] == true
end

local function onDoorOpened(index: number, player: Player)
	local lock = locks[index]
	if not lock or not lock.locked then
		return
	end
	lock.locked = false
	lock.room:SetAttribute("Locked", false)
	local led = lock.kit:FindFirstChild("LED") :: BasePart
	led.Color = LED_OPEN

	-- The room's own keycard goes first; the master key only when it was the one that opened the door.
	local how = "the keycard"
	if heldLock[player] ~= lock and heldMaster[player] then
		heldMaster[player] = nil
		player:SetAttribute("HasMasterKey", false)
		how = "a master key"
	end
	-- The room's keycard is no longer needed, wherever it is.
	local card = lock.card
	if card then
		lock.card = nil
		card:Destroy()
	end
	for holder, held in heldLock do
		if held == lock then
			heldLock[holder] = nil
			holder:SetAttribute("HasKeycard", false)
		end
	end
	print(`[KeycardService] {player.Name} used {how} on door {index}`)
end

function KeycardService.Init()
	local items = ServerStorage:WaitForChild("Items") :: Folder
	cardPrefab = items:WaitForChild("Keycard") :: Model
	masterPrefab = items:WaitForChild("MasterKey") :: Model
	kitPrefab = ServerStorage:WaitForChild("LockedDoorKit") :: Model
	assert(cardPrefab.PrimaryPart, "Items/Keycard: missing PrimaryPart")
	assert(masterPrefab.PrimaryPart, "Items/MasterKey: missing PrimaryPart")
	assert(
		(masterPrefab.PrimaryPart :: BasePart):FindFirstChildOfClass("ProximityPrompt"),
		"Items/MasterKey: PrimaryPart has no ProximityPrompt"
	)
	assert(kitPrefab.PrimaryPart and kitPrefab:FindFirstChild("LED"), "LockedDoorKit: needs a PrimaryPart and an LED")
	for _, template in (ServerStorage:WaitForChild("Rooms") :: Folder):GetChildren() do
		assert(#getHiddenPoints(template :: Model) > 0, `{template.Name}: needs a Hidden Item_* point for the keycard`)
	end
	for _, wing in (ServerStorage:WaitForChild("Wings") :: Folder):GetChildren() do
		local point = (wing:FindFirstChild("Spawns") :: Folder):FindFirstChild("MasterKey")
		assert(point and point:IsA("Attachment"), `{wing.Name}: needs a Spawns/MasterKey attachment`)
	end

	-- Own streams: locks and keys must not change which rooms a seed generates.
	local seed = RoomService.GetSeed()
	lockBag = newBag(Random.new(seed + 8), Config.BagRedBalls, Config.BagBlackBalls)
	pointRng = Random.new(seed + 9)
	masterBag = newBag(Random.new(seed + 14), MasterConfig.BagRedBalls, MasterConfig.BagBlackBalls)
	masterPointRng = Random.new(seed + 15)
	RoomService.OnRoomGenerated(onRoomGenerated)
	RoomService.SetDoorGuard(canOpenDoor)
	RoomService.OnDoorOpened(onDoorOpened)

	Players.PlayerAdded:Connect(watchPlayer)
	Players.PlayerRemoving:Connect(function(player: Player)
		local character = player.Character
		dropEverything(player, character and character:FindFirstChild("HumanoidRootPart") :: BasePart?)
	end)
	for _, player in Players:GetPlayers() do
		watchPlayer(player)
	end
end

function KeycardService.Start() end

return KeycardService
