--!strict
-- The Cleaner and the lockers in the dark wings. It patrols a wing while someone is inside, chases
-- what it sees or the flashlight it is drawn to, and ignores anyone hidden. All of it runs here;
-- clients just see the model move and hear its cart.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = (require(Shared:WaitForChild("Config") :: ModuleScript) :: any).Cleaner
local Services = script.Parent
local RoomService = require(Services:WaitForChild("RoomService") :: ModuleScript) :: any
local BoardService = require(Services:WaitForChild("BoardService") :: ModuleScript) :: any
local ExitService = require(Services:WaitForChild("ExitService") :: ModuleScript) :: any
local FlashlightService = require(Services:WaitForChild("FlashlightService") :: ModuleScript) :: any

type WingState = {
	wing: Model,
	path: { Vector3 },
	pathIndex: number,
	pathStep: number,
	cleaner: Model?,
	position: Vector3,
	target: Player?,
	spawnAt: number?,
	emptySince: number?,
	pausedUntil: number,
}

type Hiding = {
	locker: BasePart,
	prompt: ProximityPrompt,
}

local CleanerService = {}

local prefab: Model
local rng: Random
local wings: { [number]: WingState } = {}
local hiding: { [Player]: Hiding } = {}

local function flat(vector: Vector3): Vector3
	return Vector3.new(vector.X, 0, vector.Z)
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

local function leaveLocker(player: Player, placeOutside: boolean)
	local spot = hiding[player]
	if not spot then
		return
	end
	hiding[player] = nil
	spot.prompt.ActionText = "Hide"
	player:SetAttribute("Hidden", nil)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		root.Anchored = false
		if placeOutside then
			-- Lockers stand against the side walls, so out means towards the middle of the wing.
			local wall = spot.locker.Position
			local wingModel = spot.locker:FindFirstAncestorOfClass("Model") :: Model
			local sideways = if wall.X > wingModel:GetPivot().Position.X then -1 else 1
			local character = player.Character :: Model
			character:PivotTo(CFrame.new(wall + Vector3.new(sideways * Config.LockerExitDistance, Config.LockerExitHeight, 0)))
		end
	end
end

local function onLockerTriggered(player: Player, locker: BasePart, prompt: ProximityPrompt)
	if hiding[player] then
		if hiding[player].locker == locker then
			leaveLocker(player, true)
		end
		return
	end
	local root = getAliveRoot(player)
	if not root or player:GetAttribute("InWing") == nil or player:GetAttribute("ExitBlackout") == true then
		return
	end
	if (root.Position - locker.Position).Magnitude > Config.LockerMaxDistance then
		return
	end
	for _, other in hiding do
		if other.locker == locker then
			return
		end
	end
	local humanoid = (player.Character :: Model):FindFirstChildOfClass("Humanoid") :: Humanoid
	if humanoid.SeatPart then
		return
	end
	FlashlightService.TurnOff(player)
	hiding[player] = { locker = locker, prompt = prompt }
	prompt.ActionText = "Leave"
	player:SetAttribute("Hidden", true)
	root.Anchored = true
	;(player.Character :: Model):PivotTo(CFrame.new(locker.Position))
end

-- A hidden player can still be carried off (fainting, dying); the locker must not stay taken.
local function releaseStrayHiders()
	for player, spot in hiding do
		local root = getAliveRoot(player)
		if not root or not player.Parent or (root.Position - spot.locker.Position).Magnitude > Config.LockerStrayDistance then
			leaveLocker(player, false)
		end
	end
end

local function playersIn(index: number): { Player }
	local list: { Player } = {}
	for _, player in Players:GetPlayers() do
		if player:GetAttribute("InWing") == index and player:GetAttribute("ExitBlackout") ~= true and getAliveRoot(player) then
			table.insert(list, player)
		end
	end
	return list
end

local function despawn(state: WingState)
	if state.cleaner then
		state.cleaner:Destroy()
		state.cleaner = nil
	end
	state.target = nil
	state.spawnAt = nil
	state.emptySince = nil
end

local function spawnCleaner(state: WingState)
	local cleaner = prefab:Clone()
	state.position = state.path[1]
	state.pathIndex = 2
	state.pathStep = 1
	state.target = nil
	cleaner:PivotTo(CFrame.new(state.position))
	cleaner.Parent = state.wing
	state.cleaner = cleaner
	local squeak = (cleaner.PrimaryPart :: BasePart):FindFirstChild("Squeak") :: Sound?
	if squeak then
		squeak:Play()
	end
	print(`[CleanerService] The Cleaner entered {state.wing.Name}`)
end

-- A lit flashlight draws it from far away; otherwise it needs you close by. Hidden players are safe.
local function findTarget(state: WingState, inWing: { Player }): Player?
	local best: Player? = nil
	local bestDistance = math.huge
	for _, player in inWing do
		if player:GetAttribute("Hidden") ~= true then
			local root = getAliveRoot(player) :: BasePart
			local distance = (flat(root.Position) - flat(state.position)).Magnitude
			local range = Config.SightRange
			if player:GetAttribute("FlashlightOn") == true then
				range = Config.FlashlightRange
			elseif player == state.target then
				range = Config.LoseRange
			end
			if distance <= range and distance < bestDistance then
				best = player
				bestDistance = distance
			end
		end
	end
	return best
end

local function stepCleaner(state: WingState, inWing: { Player }, seconds: number)
	local cleaner = state.cleaner :: Model
	if os.clock() < state.pausedUntil then
		return
	end
	state.target = findTarget(state, inWing)

	local destination: Vector3
	local speed: number
	if state.target then
		destination = flat((getAliveRoot(state.target) :: BasePart).Position)
		speed = Config.ChaseSpeed
	else
		destination = state.path[state.pathIndex]
		speed = Config.PatrolSpeed
		if (flat(destination) - flat(state.position)).Magnitude < 1 then
			local nextIndex = state.pathIndex + state.pathStep
			if nextIndex < 1 or nextIndex > #state.path then
				state.pathStep = -state.pathStep
				nextIndex = state.pathIndex + state.pathStep
			end
			state.pathIndex = nextIndex
			destination = state.path[nextIndex]
		end
	end

	local floorY = state.position.Y
	local offset = flat(destination) - flat(state.position)
	local distance = offset.Magnitude
	local direction = if distance > 0.01 then offset.Unit else Vector3.new(0, 0, -1)
	local moved = flat(state.position) + direction * math.min(speed * seconds, distance)
	state.position = Vector3.new(moved.X, floorY, moved.Z)
	cleaner:PivotTo(CFrame.lookAt(state.position, state.position + direction))

	local target = state.target
	if target then
		local root = getAliveRoot(target) :: BasePart
		if (flat(root.Position) - flat(state.position)).Magnitude <= Config.CatchRange then
			state.target = nil
			state.pausedUntil = os.clock() + Config.PauseAfterCatch
			task.spawn(ExitService.SendBack, target, "was caught by The Cleaner")
		end
	end
end

local function step(seconds: number)
	releaseStrayHiders()
	local now = os.clock()
	for index, state in wings do
		local inWing = playersIn(index)
		if #inWing > 0 then
			state.emptySince = nil
			if state.cleaner then
				stepCleaner(state, inWing, seconds)
			elseif not state.spawnAt then
				state.spawnAt = now + rng:NextNumber(Config.ArrivalDelayMin, Config.ArrivalDelayMax)
			elseif now >= state.spawnAt then
				state.spawnAt = nil
				spawnCleaner(state)
			end
		elseif state.cleaner or state.spawnAt then
			state.emptySince = state.emptySince or now
			if now - (state.emptySince :: number) >= Config.DespawnAfterEmpty then
				despawn(state)
			end
		end
	end
end

function CleanerService.SetupWing(wing: Model, index: number)
	local path: { Vector3 } = {}
	local spawns = wing:FindFirstChild("Spawns") :: Folder
	for i = 1, #spawns:GetChildren() do
		local point = spawns:FindFirstChild(`Path_{i}`) :: Attachment?
		if not point then
			break
		end
		path[i] = point.WorldCFrame.Position
	end
	assert(#path >= 2, `{wing.Name}: needs Path_1, Path_2... points`)

	wings[index] = {
		wing = wing,
		path = path,
		pathIndex = 2,
		pathStep = 1,
		cleaner = nil,
		position = path[1],
		target = nil,
		spawnAt = nil,
		emptySince = nil,
		pausedUntil = 0,
	}

	for _, locker in (wing:FindFirstChild("HidingSpots") :: Folder):GetChildren() do
		local part = locker :: BasePart
		local prompt = part:FindFirstChildOfClass("ProximityPrompt") :: ProximityPrompt
		prompt.Triggered:Connect(function(player: Player)
			onLockerTriggered(player, part, prompt)
		end)
	end
end

function CleanerService.RemoveWing(index: number)
	local state = wings[index]
	if state then
		despawn(state)
		wings[index] = nil
	end
end

function CleanerService.Init()
	prefab = (ServerStorage:WaitForChild("Entities") :: Folder):WaitForChild("Cleaner") :: Model
	assert(prefab.PrimaryPart, "Entities/Cleaner: missing PrimaryPart")
	-- Own stream: the Cleaner must not change which rooms a seed generates.
	rng = Random.new(RoomService.GetSeed() + 13)
	Players.PlayerRemoving:Connect(function(player: Player)
		hiding[player] = nil
	end)
end

function CleanerService.Start()
	task.spawn(function()
		while not BoardService.IsRunEnded() do
			step(task.wait(Config.Tick))
		end
	end)
end

return CleanerService
