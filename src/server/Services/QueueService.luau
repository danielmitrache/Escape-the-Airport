--!strict
-- The Queue: in some rooms, a figure is standing at the queue in front of the door the moment the
-- door into the room opens. It stands still. Players may move as they like but must not look at
-- it: continuous gaze builds up, looking away resets it, and a lunge can be dodged by turning away.
-- It stays until it has been substantially visible to a player, then for a while; after that, or after taking
-- someone, it is gone. Being taken ends the run like fainting. Clients report where their
-- camera looks; the server decides. State is per run (run.data.Queue).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Progression = require(Shared.TerminalProgression)
local Revamp = require(Shared.RunRevamp)
local GodMode = require(Shared.GodMode)
local Config = (require(Shared:WaitForChild("Config") :: ModuleScript) :: any).Queue
local Services = script.Parent
local RoomService = require(Services:WaitForChild("RoomService") :: ModuleScript) :: any
local ExitService = require(Services:WaitForChild("ExitService") :: ModuleScript) :: any
local RunService = require(Services:WaitForChild("RunService") :: ModuleScript) :: any
local Perks = require(Shared:WaitForChild("Perks") :: ModuleScript) :: any

-- Sample the figure across its silhouette: the eye (centre RootHeight + EyeHeight above the floor
-- point, 4.7), its lower edge, the rings around it and the wing tips. Sideways offsets are turned to
-- face the looking player (the figure has no fixed front: it turns to whoever looks).
local WATCH_UP = { 4.7, 3.5, 7.4, 2.2 }
local WATCH_SIDE = { { 4.7, 2.6 }, { 4.7, -2.6 }, { 6.6, 4.2 }, { 6.6, -4.2 } }
local HEAD_HEIGHT = 1.5
-- A part this see-through (glass, invisible blockers, hitboxes) does not hide it.
local SEE_THROUGH = 0.3
local MAX_PASSES = 6

type Queue = {
	room: Model,
	points: { Attachment },
	-- Idle (its door is still shut), Shown, Done (it will not come back).
	phase: string,
	vanishAt: number,
	figure: Model?,
	-- Floor-level points looked at: head and chest are above this.
	position: Vector3,
	gaze: { [Player]: number },
	gazeAt: { [Player]: number },
	state: RunState,
}

type Look = {
	origin: Vector3,
	direction: Vector3,
	at: number,
	sentAt: number,
}

local QueueService = {}

type RunState = {
	bag: Revamp.Bag,
	rng: Random,
	quotaRng: Random,
	quotaBand: number,
	quotaRemaining: number,
	quotaSkip: number,
	lastQueueIndex: number,
	queues: { [number]: Queue },
}

local prefab: Model
local looks: { [Player]: Look } = {}
local sightParams: RaycastParams
local minDot: number
local takenRemote: RemoteEvent

local function getAliveRoot(player: Player): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not humanoid or humanoid.Health <= 0 or not root then
		return nil
	end
	return root
end

-- Out of a black screen, out of a wing: someone who can actually see the rooms right now.
local function isPresent(player: Player): boolean
	return player:GetAttribute("ExitBlackout") ~= true and player:GetAttribute("InWing") == nil
		and player:GetAttribute("Downed") ~= true and player:GetAttribute("Spectating") ~= true
end

-- What the view goes through: characters, the figures themselves (their own wings must not hide
-- their eye), the run's doors (clients swing the leaves open; on the server they stay where they
-- were) and the tarmac outside (hidden on clients below the terminal). Everything else that is
-- opaque blocks the view, whether it collides or not: a poster, a shelf or a hanging sign hides
-- the figure on screen, so it must hide it here too (they did not, and players were taken by an
-- eye they could not see).
local function refreshSightFilter(run: any?)
	local ignore: { Instance } = {}
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(ignore, player.Character)
		end
	end
	if run then
		local state = run.data.Queue :: RunState?
		for _, queue in if state then state.queues else {} do
			if queue.figure then table.insert(ignore, queue.figure) end
		end
		for _, room in run.rooms:GetChildren() do
			local door = room:FindFirstChild("Door")
			if door then table.insert(ignore, door) end
			-- Also a figure on its way out (taking someone: it is no longer the queue's).
			for _, child in room:GetChildren() do
				if child.Name == prefab.Name then table.insert(ignore, child) end
			end
		end
		if run.exterior then table.insert(ignore, run.exterior) end
	end
	sightParams.FilterDescendantsInstances = ignore
end

-- Nothing that hides it between origin and origin + offset: what blocks has to be solid and
-- opaque enough to hide it. Glass, invisible collision boxes and the like are looked through.
local function clearLine(origin: Vector3, offset: Vector3, params: RaycastParams): boolean
	local filter = params.FilterDescendantsInstances
	local added = false
	for _ = 1, MAX_PASSES do
		local hit = workspace:Raycast(origin, offset, params)
		if not hit then
			if added then
				params.FilterDescendantsInstances = filter
			end
			return true
		end
		local part = hit.Instance
		if part.Transparency < SEE_THROUGH then
			if added then
				params.FilterDescendantsInstances = filter
			end
			return false
		end
		local extended = params.FilterDescendantsInstances
		table.insert(extended, part)
		params.FilterDescendantsInstances = extended
		added = true
	end
	params.FilterDescendantsInstances = filter
	return false
end

local function isLookingAt(player: Player, point: Vector3): boolean
	local look = looks[player]
	local root = getAliveRoot(player)
	if not look or not root or not isPresent(player) or os.clock() - look.at > Config.LookStaleSeconds then
		return false
	end
	local head = root.Position + Vector3.new(0, HEAD_HEIGHT, 0)
	local origin = if (look.origin - head).Magnitude <= Config.MaxCameraDistance then look.origin else head
	local offset = point - origin
	local distance = offset.Magnitude
	if distance > Config.WatchRange or distance < 0.01 then
		return false
	end
	-- No exception for dark rooms: the eye and its halo glow, so it is seen in any dark.
	if (offset / distance):Dot(look.direction) < minDot then
		return false
	end
	return clearLine(origin, offset, sightParams)
end

-- requireEye: the eye itself (the first sample, its centre) must be among what is seen; a wing tip
-- or a ring showing round the edge of something is not looking at it.
local function hasVisibleFigure(queue: Queue, origin: Vector3, canSee: (Vector3) -> boolean, requireEye: boolean?): boolean
	local base = queue.position
	if requireEye and not canSee(base + Vector3.new(0, WATCH_UP[1], 0)) then
		return false
	end
	local visible = 0
	for _, up in WATCH_UP do
		if canSee(base + Vector3.new(0, up, 0)) then
			visible += 1
			if visible >= Config.MinVisiblePoints then return true end
		end
	end
	local toward = (origin - base) * Vector3.new(1, 0, 1)
	local side = if toward.Magnitude >= 0.01 then Vector3.new(-toward.Z, 0, toward.X).Unit else Vector3.xAxis
	for _, spec in WATCH_SIDE do
		if canSee(base + Vector3.new(0, spec[1], 0) + side * spec[2]) then
			visible += 1
			if visible >= Config.MinVisiblePoints then return true end
		end
	end
	return false
end

local function isLookingAtFigure(player: Player, queue: Queue): boolean
	local root = getAliveRoot(player)
	if not root then return false end
	return hasVisibleFigure(queue, root.Position, function(point: Vector3): boolean
		return isLookingAt(player, point)
	end, true)
end

local function setGaze(player: Player, share: number)
	local value = math.clamp(math.floor(share * 20 + 0.5) / 20, 0, 1)
	if player:GetAttribute("QueueGaze") ~= value then
		player:SetAttribute("QueueGaze", value)
	end
end

local function refreshGaze(player: Player)
	local run = RunService.GetRun(player)
	local state = run and run.data.Queue :: RunState?
	local highest = 0
	if state then
		for _, queue in state.queues do
			if queue.phase == "Shown" then
				highest = math.max(highest, (queue.gaze[player] or 0) / Config.GazeLimit)
			end
		end
	end
	setGaze(player, highest)
end

local function vanish(queue: Queue)
	if queue.figure then
		queue.figure:Destroy()
		queue.figure = nil
	end
	queue.phase = "Done"
	queue.room:SetAttribute("QueueShown", false)
	for player in queue.gaze do
		if player.Parent then
			refreshGaze(player)
		end
	end
	table.clear(queue.gaze)
	table.clear(queue.gazeAt)
end

local function appear(queue: Queue)
	local point = queue.points[queue.state.rng:NextInteger(1, #queue.points)]
	local figure = prefab:Clone()
	local root = point.WorldCFrame.Position + Vector3.new(0, Config.RootHeight, 0)
	figure:PivotTo(CFrame.lookAt(root, root + point.WorldCFrame.LookVector))
	figure.Parent = queue.room
	queue.figure = figure
	queue.position = point.WorldCFrame.Position
	queue.phase = "Shown"
	-- Its timer starts once a player has a substantial view of the figure.
	queue.vanishAt = math.huge
	queue.room:SetAttribute("QueueShown", true)
	print(`[QueueService] the figure appeared in {queue.room.Name}`)
end

-- The figure rushes at the player's screen on their client, then the run ends as if they fainted.
local function take(queue: Queue, player: Player)
	if GodMode.IsActive(player) then
		queue.gaze[player] = 0
		queue.gazeAt[player] = nil
		refreshGaze(player)
		return
	end
	local run = RunService.GetRun(player)
	local character = player.Character
	local figure = queue.figure :: Model
	queue.figure = nil
	takenRemote:FireClient(player, figure)
	vanish(queue)
	task.delay(Config.LungeSeconds, function()
		figure:Destroy()
		-- Do not kill after a dodge, missing camera reports, respawn or leaving this run.
		if run then refreshSightFilter(run) end
		if run and RunService.GetRun(player) == run and player.Character == character
			and not RunService.IsInTransition(player) and not GodMode.IsActive(player)
			and isLookingAtFigure(player, queue) then
			ExitService.Faint(player, "was taken by The Eye")
		end
	end)
end

local function onCameraLook(player: Player, origin: unknown, direction: unknown, sentAt: unknown)
	if typeof(origin) ~= "Vector3" or typeof(direction) ~= "Vector3" or typeof(sentAt) ~= "number" then return end
	local length = direction.Magnitude
	local age = workspace:GetServerTimeNow() - sentAt
	-- Reject NaN, infinities and packets queued before the player turned away.
	if not (length > 0.5 and length < 1.5) or not (origin.Magnitude < math.huge)
		or not (age >= -0.1 and age <= Config.LookStaleSeconds) then return end
	local previous = looks[player]
	if previous and sentAt <= previous.sentAt then return end
	local now = os.clock()
	looks[player] = { origin = origin, direction = direction / length, at = now - math.max(0, age), sentAt = sentAt }
	local run = RunService.GetRun(player)
	local state = run and run.data.Queue :: RunState?
	if not state then return end
	refreshSightFilter(run)
	for _, queue in state.queues do
		if queue.phase ~= "Shown" or now >= queue.vanishAt then continue end
		if not RunService.IsInTransition(player) and isLookingAtFigure(player, queue) then
			local last = queue.gazeAt[player]
			local elapsed = if last then now - last else 0
			-- Only fresh camera samples can add time; never charge a server stall as a stare.
			if elapsed > Config.LookStaleSeconds then queue.gaze[player] = 0; elapsed = 0 end
			queue.gazeAt[player] = now
			local gaze = (queue.gaze[player] or 0) + math.min(elapsed, Config.LookSendInterval * 2) * Perks.Get(player, "GazeMult")
			queue.gaze[player] = gaze
			if gaze >= Config.GazeLimit then
				take(queue, player)
				break
			end
		else
			queue.gaze[player] = nil
			queue.gazeAt[player] = nil
		end
	end
	refreshGaze(player)
end

-- It is already standing there when the door into its room opens.
local function onDoorOpened(index: number, _player: Player, run: any)
	local state = run.data.Queue :: RunState?
	local queue = state and state.queues[index + 1]
	if queue and queue.phase == "Idle" then
		appear(queue)
	end
end

-- A substantial part of the figure must be unobstructed from a player's head.
-- The figure itself and characters are ignored. Where the player looks does not matter.
local function hasEyeContact(queue: Queue, players: { Player }): boolean
	local figure = queue.figure
	if not figure then
		return false
	end
	local filter = table.clone(sightParams.FilterDescendantsInstances)
	table.insert(filter, figure)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = filter
	for _, player in players do
		local root = getAliveRoot(player)
		if root and isPresent(player) and not RunService.IsInTransition(player) then
			local target = root.Position + Vector3.new(0, HEAD_HEIGHT, 0)
			if hasVisibleFigure(queue, target, function(point: Vector3): boolean
				local offset = point - target
				return offset.Magnitude <= Config.WatchRange and clearLine(target, offset, params)
			end) then
				return true
			end
		end
	end
	return false
end

local function stepQueue(queue: Queue, players: { Player })
	local now = os.clock()
	if queue.phase == "Shown" then
		if queue.vanishAt == math.huge and hasEyeContact(queue, players) then
			queue.vanishAt = now + Config.ShowSeconds
			print(`[QueueService] eye contact in {queue.room.Name}; it leaves in {Config.ShowSeconds}s`)
		end
		if now >= queue.vanishAt then
			vanish(queue)
			print(`[QueueService] the figure left {queue.room.Name}`)
			return
		end
		for _, player in players do
			if RunService.IsInTransition(player) or not isLookingAtFigure(player, queue) then
				queue.gaze[player] = nil
				queue.gazeAt[player] = nil
			end
		end
	end
end

local function step()
	for _, run in RunService.GetRuns() do
		local state = run.data.Queue :: RunState?
		if state and next(state.queues) ~= nil and #run.players > 0 then
			-- Per run: its own doors and figures are what the view goes through.
			refreshSightFilter(run)
			for _, queue in table.clone(state.queues) do
				stepQueue(queue, run.players)
			end
			for _, player in run.players do refreshGaze(player) end
		end
	end
end

local function getQueuePoints(room: Model): { Attachment }
	local points: { Attachment } = {}
	local spawns = room:FindFirstChild("Spawns")
	if not spawns then
		return points
	end
	for i = 1, #spawns:GetChildren() do
		local point = spawns:FindFirstChild(`Queue_{i}`) :: Attachment?
		if not point then
			break
		end
		points[i] = point
	end
	return points
end

local function onRoomGenerated(room: Model, index: number, run: any)
	local state = run.data.Queue :: RunState?
	if not state or run.tutorial or index < Config.MinRoomIndex or Progression.IsArrival(run, index)
		or Revamp.ChallengeAt(index) or room:GetAttribute("EscapeGimmick")
		or room:GetAttribute("BlindSpot") then
		return
	end
	-- PurgeService marks the room before this callback, even while its gas is still inactive.
	if index >= 26 and index <= 80 and room:GetAttribute("PurgeVents") == true then
		return
	end
	local points = getQueuePoints(room)
	if #points == 0 then
		return
	end
	local bandIndex, quota = nil, nil
	for i, band in Config.RoomQuotas do
		if index <= band.LastRoom then
			bandIndex, quota = i, band
			break
		end
	end
	if quota then
		if state.quotaBand ~= bandIndex then
			state.quotaBand = bandIndex :: number
			state.quotaRemaining = quota.Count
			state.quotaSkip = state.quotaRng:NextInteger(0, 2)
		end
		-- Each band has its own fixed quota; leave at least one room between encounters.
		-- Excluded rooms consume neither encounters nor random skips.
		if state.quotaRemaining == 0 then return end
		if state.quotaSkip > 0 then
			state.quotaSkip -= 1
			return
		end
		if state.lastQueueIndex == index - 1 then return end
		state.quotaRemaining -= 1
		state.quotaSkip = state.quotaRng:NextInteger(0, 2)
	elseif not Revamp.DrawSpaced(state.bag, Revamp.Difficulty(index).Queue, state.lastQueueIndex == index - 1) then
		return
	end
	state.lastQueueIndex = index
	local queue: Queue = {
		room = room,
		points = points,
		phase = "Idle",
		vanishAt = 0,
		figure = nil,
		position = points[1].WorldCFrame.Position,
		gaze = {},
		gazeAt = {},
		state = state,
	}
	state.queues[index] = queue
	room:SetAttribute("Queue", true)
	room.Destroying:Connect(function()
		if state.queues[index] == queue then
			state.queues[index] = nil
			for player in queue.gaze do
				if player.Parent then
					refreshGaze(player)
				end
			end
		end
	end)
	print(`[QueueService] run {run.id}: room {index} has a queue`)
end

-- Studio test hook (RunTester "queueHere"): it appears in the given room at once, on a floor point
-- this far ahead of the player, facing them.
function QueueService.DebugAppear(run: any, room: Model, player: Player, ahead: number): boolean
	local state = run.data.Queue :: RunState?
	local root = getAliveRoot(player)
	if not state or not root then
		return false
	end
	local forward = root.CFrame.LookVector * Vector3.new(1, 0, 1)
	local point = Instance.new("Attachment")
	point.Name = "Queue_Debug"
	point.Parent = room.PrimaryPart or room:FindFirstChildWhichIsA("BasePart", true)
	point.WorldCFrame = CFrame.lookAt(root.Position + forward.Unit * ahead - Vector3.new(0, 3, 0), root.Position - Vector3.new(0, 3, 0))
	local queue: Queue = {
		room = room, points = { point }, phase = "Idle", vanishAt = 0, figure = nil,
		position = point.WorldCFrame.Position, gaze = {}, gazeAt = {}, state = state,
	}
	state.queues[-1] = queue
	appear(queue)
	return true
end

function QueueService.Init()
	prefab = (ServerStorage:WaitForChild("Entities") :: Folder):WaitForChild("QueueFigure") :: Model
	assert(prefab.PrimaryPart, "Entities/QueueFigure: missing PrimaryPart")
	minDot = math.cos(math.rad(Config.ViewAngle))
	sightParams = RaycastParams.new()
	sightParams.FilterType = Enum.RaycastFilterType.Exclude
	-- Not RespectCanCollide: decor that does not collide still hides the figure on screen. Doors
	-- and the like are left out by name instead (refreshSightFilter).

	local remotes = ReplicatedStorage:WaitForChild("Remotes") :: Folder
	takenRemote = remotes:WaitForChild("QueueTaken") :: RemoteEvent
	local lookRemote = remotes:WaitForChild("QueueLook") :: RemoteEvent
	lookRemote.OnServerEvent:Connect(onCameraLook)
	-- Own streams: queues must not change which rooms a seed generates.
	RunService.OnRunCreated(function(run)
		run.data.Queue = {
			bag = Revamp.Bag(run.seed + 16),
			rng = Random.new(run.seed + 17),
			quotaRng = Random.new(run.seed + 18),
			quotaBand = 0,
			quotaRemaining = 0,
			quotaSkip = 0,
			lastQueueIndex = -math.huge,
			queues = {},
		} :: RunState
	end)
	RunService.OnPlayerLeftRun(function(run, player: Player)
		local state = run.data.Queue :: RunState?
		if state then
			for _, queue in state.queues do
				queue.gaze[player] = nil
				queue.gazeAt[player] = nil
			end
		end
		if player.Parent then
			setGaze(player, 0)
		end
		looks[player] = nil
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		looks[player] = nil
	end)
	RoomService.OnRoomGenerated(onRoomGenerated)
	RoomService.OnDoorOpened(onDoorOpened)
end

function QueueService.Start()
	task.spawn(function()
		while true do
			task.wait(Config.Tick)
			step()
		end
	end)
end

return QueueService
