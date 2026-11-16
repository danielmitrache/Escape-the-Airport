--!strict
-- The Cleaner and the lockers in the dark wings. It patrols a wing while someone is inside, chases
-- what it sees or the flashlight it is drawn to, and ignores anyone hidden. All of it runs here;
-- clients just see the model move and hear its cart, and play each phase's sound.
--
-- It comes in visits: a warning sound, a few seconds to hide, then it roams for a while and leaves,
-- and later it may come back. The wing's CleanerPhase attribute tells clients which phase it is.
--
-- It moves in straight lines. Where the wing's geometry blocks the way to its target, it follows the
-- wing's Path_* points instead, which are laid out so each one can see the next.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = (require(Shared:WaitForChild("Config") :: ModuleScript) :: any).Cleaner
local Services = script.Parent
local RunService = require(Services:WaitForChild("RunService") :: ModuleScript) :: any
local ExitService = require(Services:WaitForChild("ExitService") :: ModuleScript) :: any
local FlashlightService = require(Services:WaitForChild("FlashlightService") :: ModuleScript) :: any
local Perks = require(Shared:WaitForChild("Perks") :: ModuleScript) :: any
local Feedback = require(Services.Parent:WaitForChild("Util"):WaitForChild("Feedback") :: ModuleScript) :: any

type WingState = {
	-- The run the wing belongs to, and its index there (the room it opens from).
	run: any,
	index: number,
	-- The run's own stream for the Cleaner's timing.
	rng: Random,
	wing: Model,
	sightParams: RaycastParams,
	path: { Vector3 },
	pathIndex: number,
	pathStep: number,
	-- False after a straight chase: it first walks back to a path point it can see.
	onPath: boolean,
	cleaner: Model?,
	position: Vector3,
	target: Player?,
	-- Waiting (nothing yet), Warning (heard, not here), Roaming (here), Gone (left, may come back).
	phase: string?,
	phaseEndsAt: number?,
	emptySince: number?,
	pausedUntil: number,
}

type Hiding = {
	locker: BasePart,
	prompt: ProximityPrompt,
}

local CleanerService = {}

local prefab: Model
local wings: { [Model]: WingState } = {}
local hiding: { [Player]: Hiding } = {}
local lockerExits: { [BasePart]: CFrame } = {}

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

-- Positions on the path and the Cleaner's own are at floor level; sight starts at eye height.
local function canSee(state: WingState, from: Vector3, to: Vector3): boolean
	local eye = from + Vector3.new(0, Config.EyeHeight, 0)
	return workspace:Raycast(eye, to - eye, state.sightParams) == nil
end

local function eyeLevel(position: Vector3): Vector3
	return position + Vector3.new(0, Config.EyeHeight, 0)
end

local function nearestPathIndex(state: WingState, position: Vector3, mustSee: boolean): number
	local best = 1
	local bestDistance = math.huge
	for i, point in state.path do
		local distance = (flat(point) - flat(position)).Magnitude
		if distance < bestDistance and (not mustSee or canSee(state, position, eyeLevel(point))) then
			best = i
			bestDistance = distance
		end
	end
	if mustSee and bestDistance == math.huge then
		return nearestPathIndex(state, position, false)
	end
	return best
end

local function leaveLocker(player: Player, placeOutside: boolean)
	local spot = hiding[player]
	if not spot then
		return
	end
	hiding[player] = nil
	spot.prompt.ActionText = "Hide"
	player:SetAttribute("Hidden", nil)
	player:SetAttribute("HiddenFacing", nil)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		root.Anchored = false
		local exit = lockerExits[spot.locker]
		if placeOutside and exit then
			(player.Character :: Model):PivotTo(exit)
		end
	end
end

local function onLockerTriggered(player: Player, locker: BasePart, prompt: ProximityPrompt)
	if player:GetAttribute("CoopDowned") == true then return end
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
	-- Facing the locker's door (the way out), which the client's view inside looks through.
	local exit = lockerExits[locker]
	local facing = if exit then exit.LookVector else Vector3.new(0, 0, -1)
	player:SetAttribute("HiddenFacing", facing)
	root.Anchored = true
	;(player.Character :: Model):PivotTo(CFrame.lookAt(locker.Position, locker.Position + facing))
	player:SetAttribute("Hidden", true)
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

local function playersIn(state: WingState): { Player }
	local list: { Player } = {}
	for _, player in Players:GetPlayers() do
		local inThisWing = RunService.GetRun(player) == state.run and player:GetAttribute("InWing") == state.index
		if inThisWing and player:GetAttribute("ExitBlackout") ~= true and player:GetAttribute("CoopDowned") ~= true and getAliveRoot(player) then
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
	state.emptySince = nil
end

-- The wing's CleanerPhase attribute lets clients play each phase's sound.
local function setPhase(state: WingState, phase: string?, seconds: number?)
	state.phase = phase
	state.phaseEndsAt = if seconds then os.clock() + seconds else nil
	state.wing:SetAttribute("CleanerPhase", phase)
end

local function spawnCleaner(state: WingState)
	local cleaner = prefab:Clone()
	state.position = state.path[1]
	state.pathIndex = 2
	state.pathStep = 1
	state.onPath = true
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

-- A lit flashlight draws it from far away, around corners too; otherwise it has to see you close by.
-- Once after someone, it keeps after them a little further, even out of sight. Hidden players are safe.
local function findTarget(state: WingState, inWing: { Player }): Player?
	local best: Player? = nil
	local bestDistance = math.huge
	for _, player in inWing do
		if player:GetAttribute("Hidden") ~= true then
			local root = getAliveRoot(player) :: BasePart
			local distance = (flat(root.Position) - flat(state.position)).Magnitude
			local noticed = false
			if player:GetAttribute("FlashlightOn") == true and distance <= Config.FlashlightRange then
				noticed = true
			elseif player == state.target and distance <= Config.LoseRange then
				noticed = true
			elseif distance <= Config.SightRange then
				noticed = canSee(state, state.position, root.Position)
			end
			if noticed and distance < bestDistance then
				best = player
				bestDistance = distance
			end
		end
	end
	return best
end

-- Back and forth along the path.
local function nextPatrolPoint(state: WingState): Vector3
	local destination = state.path[state.pathIndex]
	if (flat(destination) - flat(state.position)).Magnitude < Config.PathReach then
		local nextIndex = state.pathIndex + state.pathStep
		if nextIndex < 1 or nextIndex > #state.path then
			state.pathStep = -state.pathStep
			nextIndex = state.pathIndex + state.pathStep
		end
		state.pathIndex = nextIndex
		destination = state.path[nextIndex]
	end
	return destination
end

-- Along the path, one point at a time, towards the point nearest the target.
local function nextChasePoint(state: WingState, targetPosition: Vector3): Vector3
	local destination = state.path[state.pathIndex]
	if (flat(destination) - flat(state.position)).Magnitude < Config.PathReach then
		local goal = nearestPathIndex(state, targetPosition, false)
		if goal ~= state.pathIndex then
			state.pathStep = if goal > state.pathIndex then 1 else -1
			state.pathIndex += state.pathStep
			destination = state.path[state.pathIndex]
		end
	end
	return destination
end

local function stepCleaner(state: WingState, inWing: { Player }, seconds: number)
	local cleaner = state.cleaner :: Model
	if os.clock() < state.pausedUntil then
		return
	end
	state.target = findTarget(state, inWing)

	local target = state.target
	local targetRoot = target and getAliveRoot(target)
	local destination: Vector3
	local speed: number
	if targetRoot and canSee(state, state.position, targetRoot.Position) then
		destination = flat(targetRoot.Position)
		speed = Config.ChaseSpeed
		state.onPath = false
	else
		if not state.onPath then
			state.pathIndex = nearestPathIndex(state, state.position, true)
			state.onPath = true
		end
		if targetRoot then
			destination = nextChasePoint(state, targetRoot.Position)
			speed = Config.ChaseSpeed
		else
			destination = nextPatrolPoint(state)
			speed = Config.PatrolSpeed
		end
	end

	local floorY = state.position.Y
	local offset = flat(destination) - flat(state.position)
	local distance = offset.Magnitude
	local direction = if distance > 0.01 then offset.Unit else (cleaner:GetPivot().LookVector * Vector3.new(1, 0, 1))
	if direction.Magnitude < 0.01 then
		direction = Vector3.new(0, 0, -1)
	end
	local moved = flat(state.position) + direction.Unit * math.min(speed * seconds, distance)
	state.position = Vector3.new(moved.X, floorY, moved.Z)
	cleaner:PivotTo(CFrame.lookAt(state.position, state.position + direction.Unit))

	if target and targetRoot then
		if (flat(targetRoot.Position) - flat(state.position)).Magnitude <= Config.CatchRange then
			state.target = nil
			state.pausedUntil = os.clock() + Config.PauseAfterCatch
			if Perks.Has(target, "CleanerRepel") then
				-- CLEANER REPELLENT (Robux): it backs off instead.
				Feedback.Send(target, "Repelled", {})
			else
				task.spawn(ExitService.Faint, target, "was caught by The Cleaner")
			end
		end
	end
end

local function step(seconds: number)
	releaseStrayHiders()
	local now = os.clock()
	for _, state in wings do
		local inWing = playersIn(state)
		local rng = state.rng
		if #inWing > 0 then
			state.emptySince = nil
			local phase = state.phase
			if phase == nil then
				setPhase(state, "Waiting", rng:NextNumber(Config.ArrivalDelayMin, Config.ArrivalDelayMax))
			elseif phase == "Roaming" then
				stepCleaner(state, inWing, seconds)
				-- It leaves only once it is after nobody, never in the middle of a chase.
				if now >= (state.phaseEndsAt :: number) and state.target == nil and now >= state.pausedUntil then
					despawn(state)
					setPhase(state, "Gone", rng:NextNumber(Config.ReturnDelayMin, Config.ReturnDelayMax))
					print(`[CleanerService] The Cleaner left {state.wing.Name}`)
				end
			elseif now >= (state.phaseEndsAt :: number) then
				if phase == "Warning" then
					spawnCleaner(state)
					setPhase(state, "Roaming", rng:NextNumber(Config.RoamSecondsMin, Config.RoamSecondsMax))
				else
					setPhase(state, "Warning", Config.WarningSeconds)
				end
			end
		elseif state.phase ~= nil then
			state.emptySince = state.emptySince or now
			if now - (state.emptySince :: number) >= Config.DespawnAfterEmpty then
				despawn(state)
				setPhase(state, nil, nil)
			end
		end
	end
end

-- Out of a locker means towards the open floor: the side facing the nearest path point.
local function computeLockerExit(locker: BasePart, path: { Vector3 }): CFrame
	local nearest = path[1]
	for _, point in path do
		if (flat(point) - flat(locker.Position)).Magnitude < (flat(nearest) - flat(locker.Position)).Magnitude then
			nearest = point
		end
	end
	local toward = flat(nearest) - flat(locker.Position)
	local direction = if toward.Magnitude > 0.01 then toward.Unit else Vector3.new(0, 0, -1)
	local position = locker.Position + direction * Config.LockerExitDistance + Vector3.new(0, Config.LockerExitHeight, 0)
	return CFrame.lookAt(position, position + direction)
end

function CleanerService.SetupWing(wing: Model, index: number, run)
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

	-- Walls, racks and crates block its sight; players, items and lockers do not.
	local sightParams = RaycastParams.new()
	sightParams.FilterType = Enum.RaycastFilterType.Include
	sightParams.FilterDescendantsInstances = { wing:FindFirstChild("Geometry") :: Folder }

	wings[wing] = {
		run = run,
		index = index,
		rng = run.data.Cleaner.rng,
		wing = wing,
		sightParams = sightParams,
		path = path,
		pathIndex = 2,
		pathStep = 1,
		onPath = true,
		cleaner = nil,
		position = path[1],
		target = nil,
		phase = nil,
		phaseEndsAt = nil,
		emptySince = nil,
		pausedUntil = 0,
	}

	for _, locker in (wing:FindFirstChild("HidingSpots") :: Folder):GetChildren() do
		local part = locker :: BasePart
		lockerExits[part] = computeLockerExit(part, path)
		part.Destroying:Connect(function()
			lockerExits[part] = nil
		end)
		local prompt = part:FindFirstChildOfClass("ProximityPrompt") :: ProximityPrompt
		prompt.Triggered:Connect(function(player: Player)
			onLockerTriggered(player, part, prompt)
		end)
	end
end

function CleanerService.RemoveWing(wing: Model)
	local state = wings[wing]
	if state then
		despawn(state)
		wings[wing] = nil
	end
end

function CleanerService.Init()
	prefab = (ServerStorage:WaitForChild("Entities") :: Folder):WaitForChild("Cleaner") :: Model
	assert(prefab.PrimaryPart, "Entities/Cleaner: missing PrimaryPart")
	RunService.OnRunCreated(function(run)
		-- Own stream: the Cleaner must not change which rooms a seed generates.
		run.data.Cleaner = { rng = Random.new(run.seed + 13) }
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		hiding[player] = nil
	end)
	-- The LEAVE button inside a locker (CleanerController): only ever lets a hiding player out.
	local leave = (ReplicatedStorage:WaitForChild("Remotes") :: Folder):WaitForChild("LeaveLocker") :: RemoteEvent
	leave.OnServerEvent:Connect(function(player: Player)
		if hiding[player] and player:GetAttribute("CoopDowned") ~= true then
			leaveLocker(player, true)
		end
	end)
end

-- Reviving a spectator beside a hidden teammate uses the locker exit, not its solid interior.
function CleanerService.GetReviveCFrame(player: Player): CFrame?
	local spot = hiding[player]
	return if spot then lockerExits[spot.locker] else nil
end

function CleanerService.ReleaseForSpectate(player: Player)
	leaveLocker(player, false)
end

function CleanerService.Start()
	task.spawn(function()
		while true do
			step(task.wait(Config.Tick))
		end
	end)
end

return CleanerService
