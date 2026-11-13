--!strict
-- The Queue: in some rooms, a figure is standing at the queue in front of the door the moment the
-- door into the room opens. It stands still. Players may move as they like but must not look at
-- it: each player's gaze adds up, and whoever reaches the limit is taken. It stays until its eyes
-- have met a player's (a clear line between them), then for a while; after that, or after taking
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
local PowerService = require(Services.PowerService)
local Perks = require(Shared:WaitForChild("Perks") :: ModuleScript) :: any

-- Seeing any of it counts as looking at it: the eye (centre RootHeight + EyeHeight above the floor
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
	state: RunState,
}

type Look = {
	origin: Vector3,
	direction: Vector3,
	at: number,
}

local QueueService = {}

type RunState = {
	bag: Revamp.Bag,
	rng: Random,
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
end

local function onCameraLook(player: Player, origin: unknown, direction: unknown)
	if typeof(origin) ~= "Vector3" or typeof(direction) ~= "Vector3" then
		return
	end
	local length = direction.Magnitude
	-- NaN fails every comparison, so it is rejected here too.
	if not (length > 0.5 and length < 1.5) or not (origin.Magnitude < math.huge) then
		return
	end
	looks[player] = { origin = origin, direction = direction / length, at = os.clock() }
end

local function refreshSightFilter()
	local characters = {}
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(characters, player.Character)
		end
	end
	sightParams.FilterDescendantsInstances = characters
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

local function isLookingAtFigure(player: Player, queue: Queue): boolean
	local base = queue.position
	for _, up in WATCH_UP do
		if isLookingAt(player, base + Vector3.new(0, up, 0)) then
			return true
		end
	end
	local root = getAliveRoot(player)
	if not root then
		return false
	end
	local toward = (root.Position - base) * Vector3.new(1, 0, 1)
	if toward.Magnitude < 0.01 then
		return false
	end
	local side = Vector3.new(-toward.Z, 0, toward.X).Unit
	for _, spec in WATCH_SIDE do
		if isLookingAt(player, base + Vector3.new(0, spec[1], 0) + side * spec[2]) then
			return true
		end
	end
	return false
end

local function setGaze(player: Player, share: number)
	local value = math.clamp(math.floor(share * 20 + 0.5) / 20, 0, 1)
	if player:GetAttribute("QueueGaze") ~= value then
		player:SetAttribute("QueueGaze", value)
	end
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
			setGaze(player, 0)
		end
	end
	table.clear(queue.gaze)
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
	-- Its time only starts running once its eyes and a player's eyes have met (eyeContact).
	queue.vanishAt = math.huge
	queue.room:SetAttribute("QueueShown", true)
	print(`[QueueService] the figure appeared in {queue.room.Name}`)
end

-- The figure rushes at the player's screen on their client, then the run ends as if they fainted.
local function take(queue: Queue, player: Player)
	if GodMode.IsActive(player) then
		queue.gaze[player] = 0
		setGaze(player, 0)
		return
	end
	local figure = queue.figure :: Model
	queue.figure = nil
	takenRemote:FireClient(player, figure)
	vanish(queue)
	task.delay(Config.LungeSeconds, function()
		figure:Destroy()
		ExitService.Faint(player, "was taken by The Queue")
	end)
end

-- It is already standing there when the door into its room opens.
local function onDoorOpened(index: number, _player: Player, run: any)
	local state = run.data.Queue :: RunState?
	local queue = state and state.queues[index + 1]
	if queue and queue.phase == "Idle" then
		appear(queue)
	end
end

-- A clear straight line from the figure's eyes to a player's eyes: nothing solid in between, the
-- figure itself and characters aside. Where the player looks does not matter.
local function hasEyeContact(queue: Queue, players: { Player }): boolean
	local figure = queue.figure
	if not figure then
		return false
	end
	local eyes = queue.position + Vector3.new(0, Config.RootHeight + Config.EyeHeight, 0)
	local filter = table.clone(sightParams.FilterDescendantsInstances)
	table.insert(filter, figure)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.RespectCanCollide = true
	params.FilterDescendantsInstances = filter
	for _, player in players do
		local root = getAliveRoot(player)
		if root and isPresent(player) and not RunService.IsInTransition(player) then
			local target = root.Position + Vector3.new(0, HEAD_HEIGHT, 0)
			local offset = target - eyes
			if offset.Magnitude <= Config.WatchRange and clearLine(eyes, offset, params) then
				return true
			end
		end
	end
	return false
end

local function stepQueue(queue: Queue, players: { Player }, seconds: number)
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
			if not RunService.IsInTransition(player) and isLookingAtFigure(player, queue) then
				-- QUEUE MASK (Robux) and gear make it build up slower.
				local gaze = (queue.gaze[player] or 0) + seconds * Perks.Get(player, "GazeMult")
				queue.gaze[player] = gaze
				if gaze >= Config.GazeLimit then
					take(queue, player)
					return
				end
				setGaze(player, gaze / Config.GazeLimit)
			end
		end
	end
end

local function step(seconds: number)
	local refreshed = false
	for _, run in RunService.GetRuns() do
		local state = run.data.Queue :: RunState?
		if state and next(state.queues) ~= nil and #run.players > 0 then
			if not refreshed then
				refreshSightFilter()
				refreshed = true
			end
			for _, queue in table.clone(state.queues) do
				stepQueue(queue, run.players, seconds)
			end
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
		or Revamp.ChallengeAt(index) or room:GetAttribute("EscapeGimmick") or room:GetAttribute("PurgeVents")
		or room:GetAttribute("BlindSpot") then
		return
	end
	if PowerService.WillLoseLights(run, index) and (index < 26 or room:GetAttribute("Locked") == true) then return end
	local points = getQueuePoints(room)
	if #points == 0 then
		return
	end
	if not Revamp.Draw(state.bag, Revamp.Difficulty(index).Queue) then
		return
	end
	local queue: Queue = {
		room = room,
		points = points,
		phase = "Idle",
		vanishAt = 0,
		figure = nil,
		position = points[1].WorldCFrame.Position,
		gaze = {},
		state = state,
	}
	state.queues[index] = queue
	room:SetAttribute("Queue", true)
	room.Destroying:Connect(function()
		if state.queues[index] == queue then
			state.queues[index] = nil
			for player in queue.gaze do
				if player.Parent then
					setGaze(player, 0)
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
		position = point.WorldCFrame.Position, gaze = {}, state = state,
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
	-- Open doors, doorways and other walk-through parts do not block the view.
	sightParams.RespectCanCollide = true

	local remotes = ReplicatedStorage:WaitForChild("Remotes") :: Folder
	takenRemote = remotes:WaitForChild("QueueTaken") :: RemoteEvent
	local lookRemote = remotes:WaitForChild("CameraLook") :: UnreliableRemoteEvent
	lookRemote.OnServerEvent:Connect(onCameraLook)
	-- Own streams: queues must not change which rooms a seed generates.
	RunService.OnRunCreated(function(run)
		run.data.Queue = {
			bag = Revamp.Bag(run.seed + 16),
			rng = Random.new(run.seed + 17),
			queues = {},
		} :: RunState
	end)
	RunService.OnPlayerLeftRun(function(run, player: Player)
		local state = run.data.Queue :: RunState?
		if state then
			for _, queue in state.queues do
				queue.gaze[player] = nil
			end
		end
		if player.Parent then
			setGaze(player, 0)
		end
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
			step(task.wait(Config.Tick))
		end
	end)
end

return QueueService
