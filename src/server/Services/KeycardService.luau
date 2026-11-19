--!strict
-- STAFF ONLY doors: some rooms lock their main door and hide a keycard inside. The server decides
-- which rooms and where, validates every pickup and door, and the client only displays the result.
-- A rarer master key opens any locked door once; some rooms and every wing hide one.
-- Every run has its own bags and locks (run.data.Keycards); what a player holds is theirs alone.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Progression = require(Shared.TerminalProgression)
local Revamp = require(Shared.RunRevamp)
local GodMode = require(Shared.GodMode)
local Config = (require(Shared:WaitForChild("Config") :: ModuleScript) :: any).Keycard
local MasterConfig = (require(Shared:WaitForChild("Config") :: ModuleScript) :: any).MasterKey
local Services = script.Parent
local RoomService = require(Services:WaitForChild("RoomService") :: ModuleScript) :: any
local PowerService = require(Services:WaitForChild("PowerService") :: ModuleScript) :: any
local RunService = require(Services:WaitForChild("RunService") :: ModuleScript) :: any
local Feedback = require(Services.Parent:WaitForChild("Util"):WaitForChild("Feedback") :: ModuleScript) :: any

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
local circuitKitPrefab: Model
local heldLock: { [Player]: Lock } = {}
local heldMaster: { [Player]: boolean } = {}

-- God mode supplies a reusable key without changing the player's real inventory.
local function hasMasterKey(player: Player): boolean
	return heldMaster[player] == true or GodMode.IsActive(player)
end

local function refreshMasterKey(player: Player)
	player:SetAttribute("HasMasterKey", hasMasterKey(player))
end

KeycardService.RefreshMasterKey = refreshMasterKey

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
	local spawns = room:FindFirstChild("Spawns")
	if not spawns then return points end
	for _, child in spawns:GetChildren() do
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
	if not humanoid or humanoid.Health <= 0 or not root or player:GetAttribute("CoopDowned") == true then
		return false
	end
	return (root.Position - part.Position).Magnitude <= Config.MaxDistance
end

local function setupPrompt(card: Model, actionText: string, holdSeconds: number): ProximityPrompt
	local part = card.PrimaryPart :: BasePart
	local prompt = part:FindFirstChildOfClass("ProximityPrompt") :: ProximityPrompt
	prompt.ActionText = actionText
	prompt.HoldDuration = holdSeconds
	-- A hidden card sits low, inside furniture: a little more reach than the prefab's. One prompt per
	-- key, the one looked at: with AlwaysShow, a card next to another prompt (the carousel's button, a
	-- battery) was taken by the same key press as the other.
	prompt.MaxActivationDistance = Config.PromptDistance
	prompt.Exclusivity = Enum.ProximityPromptExclusivity.OnePerButton
	prompt.RequiresLineOfSight = false
	return prompt
end

-- Where a dropped card lands: on the floor below, in the room or wing of the run that floor belongs to.
local function findDropSpot(root: BasePart, run): (CFrame?, Instance?)
	local containers: { Instance } = { run.rooms, run.wings }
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

-- In the first rooms (Config.EasyThroughGate) a STAFF ONLY room's keycard lies in plain sight: on
-- the floor on the way from the entrance to the locked door, beside the line, clear of everything,
-- with a small glow. Found once the room stands in the world (raycasts); nil when nowhere fits.
local function findOpenSpot(lock: Lock): CFrame?
	local room = lock.room
	local entrance = room:FindFirstChild("Entrance") :: BasePart?
	local door = room:FindFirstChild("Door") :: Model?
	local panel = door and door.PrimaryPart
	if not entrance or not panel or not room:IsDescendantOf(workspace) then return nil end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { room }
	local overlap = OverlapParams.new()
	overlap.FilterType = Enum.RaycastFilterType.Include
	overlap.FilterDescendantsInstances = { room }
	local from = Vector3.new(entrance.Position.X, panel.Position.Y, entrance.Position.Z)
	local way = Vector3.new(panel.Position.X - from.X, 0, panel.Position.Z - from.Z)
	if way.Magnitude < 4 then return nil end
	local side = way.Unit:Cross(Vector3.yAxis)
	for _, along in Config.EasyAlong do
		for _, lateral in Config.EasyLateral do
			local above = from + way * along + side * lateral
			local hit = workspace:Raycast(above + Vector3.new(0, 6, 0), Vector3.new(0, -16, 0), params)
			if hit and hit.Normal.Y > 0.9 then
				local spot = hit.Position + Vector3.new(0, 0.07, 0)
				local clear = workspace:GetPartBoundsInBox(CFrame.new(spot + Vector3.new(0, 1.2, 0)), Vector3.new(2.4, 2.2, 2.4), overlap)
				if #clear == 0 then
					return CFrame.lookAt(spot, spot + way.Unit) * CFrame.Angles(0, math.rad(25), 0)
				end
			end
		end
	end
	return nil
end

local function spawnHiddenCard(lock: Lock)
	spawnCard(lock, getHiddenCFrame(lock.point), lock.room, "Search", Config.SearchSeconds)
	if lock.index > Config.EasyThroughGate then return end
	-- Moved into the open once the room is in the world (it is placed right after generation).
	task.defer(function()
		local card = lock.card
		local spot = card and findOpenSpot(lock)
		if not card or not spot or lock.card ~= card then return end
		card:PivotTo(spot)
		local part = card.PrimaryPart :: BasePart
		local prompt = part:FindFirstChildOfClass("ProximityPrompt")
		if prompt then
			prompt.ActionText = "Pick up"
			prompt.HoldDuration = 0
		end
	end)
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
	Feedback.Send(player, "Pickup", { item = "Keycard", position = part.Position })
	lock.card = nil
	card:Destroy()
	heldLock[player] = lock
	player:SetAttribute("HasKeycard", true)
	print(`[KeycardService] {player.Name} took the keycard of room {lock.index}`)
end

-- Every keycard looks a little enchanted: a very small glow and a few sparkles drifting up.
local function enchant(card: Model)
	local part = card.PrimaryPart :: BasePart
	local glow = Instance.new("PointLight")
	glow.Name = "CardGlow"
	glow.Color, glow.Range, glow.Brightness, glow.Shadows = Config.GlowColor, Config.GlowRange, Config.GlowBrightness, false
	glow.Parent = part
	local sparkles = Instance.new("ParticleEmitter")
	sparkles.Name = "CardSparkles"
	sparkles.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	sparkles.Color = ColorSequence.new(Config.GlowColor, Color3.new(1, 1, 1))
	sparkles.LightEmission = 1
	sparkles.LightInfluence = 0
	sparkles.Rate = Config.SparkleRate
	sparkles.Lifetime = NumberRange.new(1.2, 2)
	sparkles.Speed = NumberRange.new(0.3, 0.7)
	sparkles.SpreadAngle = Vector2.new(25, 25)
	sparkles.EmissionDirection = Enum.NormalId.Top
	sparkles.Acceleration = Vector3.new(0, 0.35, 0)
	sparkles.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.3, 0.18), NumberSequenceKeypoint.new(1, 0) })
	sparkles.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
	sparkles.Parent = part
end

spawnCard = function(lock: Lock, cframe: CFrame, parent: Instance, actionText: string, holdSeconds: number)
	local card = cardPrefab:Clone()
	card:SetAttribute("KeycardDoorIndex", lock.index)
	card:PivotTo(cframe)
	enchant(card)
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

local function dropCard(player: Player, root: BasePart?, run)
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
	if root and run then
		cframe, container = findDropSpot(root, run)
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
	if hasMasterKey(player) or not key.Parent then
		return
	end
	local part = key.PrimaryPart
	if not part or not isInReach(player, part) then
		return
	end
	Feedback.Send(player, "Pickup", { item = "MasterKey", position = part.Position })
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
local function dropMasterKey(player: Player, root: BasePart?, run)
	if not heldMaster[player] then
		return
	end
	heldMaster[player] = nil
	refreshMasterKey(player)
	if not root or not run then
		return
	end
	local cframe, container = findDropSpot(root, run)
	if cframe and container then
		spawnMasterKey(cframe, container, "Pick up", 0)
		print(`[KeycardService] {player.Name} dropped a master key`)
	end
end

-- Bought in the shop: a run that starts with a master key in hand.
function KeycardService.GiveMasterKey(player: Player)
	if heldMaster[player] then
		return
	end
	heldMaster[player] = true
	player:SetAttribute("HasMasterKey", true)
end

-- Every wing hides one, and searching for it takes a while.
function KeycardService.PlaceWingMasterKey(wing: Model)
	local point = (wing:FindFirstChild("Spawns") :: Folder):FindFirstChild("MasterKey") :: Attachment
	spawnMasterKey(getHiddenCFrame(point), wing, "Search", MasterConfig.WingSearchSeconds)
end

-- Players and rooms ------------------------------------------------------------------------------

-- Without a place to drop them (no root, no run), a keycard goes back to its hiding place and a
-- master key is gone.
local function dropEverything(player: Player, root: BasePart?, run)
	dropCard(player, root, run)
	dropMasterKey(player, root, run)
end

local function watchPlayer(player: Player)
	player:SetAttribute("HasKeycard", false)
	refreshMasterKey(player)
	player:GetAttributeChangedSignal("DebugGodMode"):Connect(function()
		refreshMasterKey(player)
	end)
	local function watchCharacter(character: Model)
		local humanoid = character:WaitForChild("Humanoid") :: Humanoid
		humanoid.Died:Connect(function()
			dropEverything(player, character:FindFirstChild("HumanoidRootPart") :: BasePart?, RunService.GetRun(player))
		end)
	end
	player.CharacterAdded:Connect(watchCharacter)
	if player.Character then
		task.spawn(watchCharacter, player.Character)
	end
end

local function lockRoom(room: Model, index: number, run)
	-- PurgeService marks gas rooms before keycards are placed. Their exit stays unlocked.
	if room:GetAttribute("PurgeVents") == true or room:GetAttribute("Purging") == true then
		return
	end
	local state = run.data.Keycards
	if state.locks[index] then return state.locks[index].locked end
	local points = getHiddenPoints(room)
	local door = room:FindFirstChild("Door") :: Model?
	local panel = door and door.PrimaryPart
	local prompt = panel and panel:FindFirstChildOfClass("ProximityPrompt")
	local exit = room:FindFirstChild("Exit") :: BasePart?
	-- Never turn a door into STAFF ONLY unless this room can supply its own usable key.
	if #points == 0 or not panel or not prompt or not exit then
		warn(`[KeycardService] skipped lock in {room.Name}: missing key hiding point or door setup`)
		return false
	end
	local point = points[state.pointRng:NextInteger(1, #points)]

	-- The kit's pivot goes on the door's surface on the room's side, facing into the room.
	local inward = -exit.CFrame.LookVector
	local surface = panel.Position + inward * (panel.Size.Z / 2)
	local recording = room:GetAttribute("ClosedCircuit") == true
	local kit = (if recording then circuitKitPrefab else kitPrefab):Clone()
	kit:PivotTo(CFrame.lookAt(surface, surface + inward))
	local lock: Lock = { index = index, room = room, point = point, kit = kit, card = nil, locked = true }
	spawnHiddenCard(lock)
	kit.Parent = room
	prompt.ObjectText = "STAFF ONLY"
	prompt.ActionText = "Locked"
	-- Older sectors replace the gate number. CLOSED CIRCUIT's authored lower sign keeps both
	-- the number and the UNRECORDED destination visible above the door.
	local trim = room:FindFirstChild("GateTrim")
	local header = trim and trim:FindFirstChild("GateHeader")
	if header and not recording then
		header:Destroy()
	end

	room:SetAttribute("Locked", true)
	room:SetAttribute("KeycardPoint", point.Name)
	state.locks[index] = lock
	return true
end

-- The tutorial locks its own room (TutorialService).
KeycardService.LockRoom = function(room: Model, index: number, run)
	return lockRoom(room, index, run)
end

-- Where a locked room's keycard is now, if it is lying somewhere (not held, not used).
function KeycardService.GetCardPart(run, index: number): BasePart?
	local lock = run.data.Keycards.locks[index]
	return lock and lock.card and lock.card.PrimaryPart
end

function KeycardService.DebugTakeCard(player: Player, run, index: number)
	assert(game:GetService("RunService"):IsStudio(), "Studio only")
	local lock = run.data.Keycards.locks[index]
	if lock then takeCard(lock, player) end
end

-- On a hidden point the room's keycard does not use; a room without one free gets none.
local function hideMasterKey(room: Model, run)
	local free: { Attachment } = {}
	for _, point in getHiddenPoints(room) do
		if point.Name ~= room:GetAttribute("KeycardPoint") then
			table.insert(free, point)
		end
	end
	if #free == 0 then
		return
	end
	local point = free[run.data.Keycards.masterPointRng:NextInteger(1, #free)]
	room:SetAttribute("MasterKeyPoint", point.Name)
	spawnMasterKey(getHiddenCFrame(point), room, "Search", Config.SearchSeconds)
end

-- Every room draws from both bags, in order, so a seed always gives the same sequence.
local function onRoomGenerated(room: Model, index: number, run)
	if run.tutorial then return end
	local spawns = room:FindFirstChild("Spawns")
	local guaranteed = spawns and spawns:FindFirstChild("MasterKey")
	local hasGuaranteedKey = guaranteed ~= nil and guaranteed:IsA("Attachment") and guaranteed:GetAttribute("Guaranteed") == true
	if hasGuaranteedKey then
		local point = guaranteed :: Attachment
		room:SetAttribute("MasterKeyPoint", point.Name)
		spawnMasterKey(getHiddenCFrame(point), room, "Pick up", 0)
	end
	if Progression.IsArrival(run, index) or Revamp.ChallengeAt(index) or room:GetAttribute("EscapeGimmick") then
		return
	end
	local state = run.data.Keycards
	if index >= Config.MinRoomIndex and (index >= Config.MinDarkLockedRoom or not PowerService.WillLoseLights(run, index))
		and Revamp.Draw(state.lockBag, Revamp.Difficulty(index).Lock) then
		lockRoom(room, index, run)
	end
	if index >= MasterConfig.MinRoomIndex and drawBall(state.masterBag) then
		if not hasGuaranteedKey then hideMasterKey(room, run) end
	end
end

-- Someone in the run (the party) carries this lock's keycard: anyone of them can open the door.
local function partyHolds(run, lock: Lock): boolean
	for _, member in run.players do
		if heldLock[member] == lock then return true end
	end
	return false
end

-- Said once in a while to whoever stands at a STAFF ONLY door nobody can open yet.
local lastLockedNotice: { [Player]: number } = {}
local function noticeLocked(player: Player)
	local now = os.clock()
	if now - (lastLockedNotice[player] or -math.huge) < Config.LockedNoticeSeconds then return end
	lastLockedNotice[player] = now
	Feedback.Send(player, "PurchaseFailed", { reason = "FIND THE KEYCARD FIRST" })
end

local function canOpenDoor(index: number, player: Player, run): boolean
	if run.tutorial and index >= 2 then
		local step = player:GetAttribute("TutorialStep")
		if step == "Door1" or step == "Flashlight" or step == "PizzaPickup" or step == "PizzaEat" then return false end
	end
	local lock = run.data.Keycards.locks[index]
	if not lock or not lock.locked or partyHolds(run, lock) or hasMasterKey(player) then
		return true
	end
	noticeLocked(player)
	return false
end

local function onDoorOpened(index: number, player: Player, run)
	local lock = run.data.Keycards.locks[index]
	if not lock or not lock.locked then
		return
	end
	lock.locked = false
	lock.room:SetAttribute("Locked", false)
	local led = lock.kit:FindFirstChild("LED") :: BasePart
	led.Color = LED_OPEN

	-- The room's own keycard goes first (whoever in the party carries it); the master key only when
	-- it was the one that opened the door.
	local how = "the keycard"
	if not partyHolds(run, lock) and hasMasterKey(player) then
		if not GodMode.IsActive(player) then
			heldMaster[player] = nil
		end
		refreshMasterKey(player)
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
	circuitKitPrefab = ServerStorage:WaitForChild("ClosedCircuitLockedDoorKit") :: Model
	-- Synced from an .rbxm by Rojo, which can drop the PrimaryPart reference: Root, as in LockedDoorKit.
	if not circuitKitPrefab.PrimaryPart then
		circuitKitPrefab.PrimaryPart = circuitKitPrefab:FindFirstChild("Root") :: BasePart?
	end
	assert(cardPrefab.PrimaryPart, "Items/Keycard: missing PrimaryPart")
	assert((cardPrefab.PrimaryPart :: BasePart):FindFirstChildOfClass("ProximityPrompt"), "Items/Keycard: missing ProximityPrompt")
	assert(masterPrefab.PrimaryPart, "Items/MasterKey: missing PrimaryPart")
	assert(
		(masterPrefab.PrimaryPart :: BasePart):FindFirstChildOfClass("ProximityPrompt"),
		"Items/MasterKey: PrimaryPart has no ProximityPrompt"
	)
	assert(kitPrefab.PrimaryPart and kitPrefab:FindFirstChild("LED"), "LockedDoorKit: needs a PrimaryPart and an LED")
	assert(circuitKitPrefab.PrimaryPart and circuitKitPrefab:FindFirstChild("LED"), "ClosedCircuitLockedDoorKit: needs a PrimaryPart and an LED")
	for _, template in (ServerStorage:WaitForChild("Rooms") :: Folder):GetChildren() do
		assert(#getHiddenPoints(template :: Model) > 0, `{template.Name}: needs a Hidden Item_* point for the keycard`)
	end
	for _, wing in (ServerStorage:WaitForChild("Wings") :: Folder):GetChildren() do
		local point = (wing:FindFirstChild("Spawns") :: Folder):FindFirstChild("MasterKey")
		assert(point and point:IsA("Attachment"), `{wing.Name}: needs a Spawns/MasterKey attachment`)
	end

	-- Own streams: locks and keys must not change which rooms a seed generates.
	RunService.OnRunCreated(function(run)
		local seed = run.seed
		run.data.Keycards = {
			lockBag = Revamp.Bag(seed + 8),
			pointRng = Random.new(seed + 9),
			masterBag = newBag(Random.new(seed + 14), MasterConfig.BagRedBalls, MasterConfig.BagBlackBalls),
			masterPointRng = Random.new(seed + 15),
			locks = {} :: { [number]: Lock },
		}
	end)
	RoomService.OnRoomGenerated(onRoomGenerated)
	RoomService.SetDoorGuard(canOpenDoor)
	RoomService.OnDoorOpened(onDoorOpened)

	-- Whatever was held belongs to the run: a keycard goes back to its hiding place, so the run is
	-- never blocked for anyone still in it, and a master key is gone.
	RunService.OnPlayerLeftRun(function(_run, player: Player)
		dropEverything(player, nil, nil)
	end)
	Players.PlayerAdded:Connect(watchPlayer)
	for _, player in Players:GetPlayers() do
		watchPlayer(player)
	end
end

function KeycardService.Start() end

return KeycardService
