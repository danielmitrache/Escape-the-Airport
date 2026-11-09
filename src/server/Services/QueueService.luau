--!strict
-- The Queue: in some rooms, a figure is standing at the queue in front of the door the moment the
-- door into the room opens. It stands still. Players may move as they like but must not look at
-- it: each player's gaze adds up, and whoever reaches the limit is taken. After a while, or after
-- taking someone, it is gone. Being taken ends the run like fainting. Clients report where their
-- camera looks; the server decides. State is per run (run.data.Queue).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = (require(Shared:WaitForChild("Config") :: ModuleScript) :: any).Queue
local Services = script.Parent
local RoomService = require(Services:WaitForChild("RoomService") :: ModuleScript) :: any
local ExitService = require(Services:WaitForChild("ExitService") :: ModuleScript) :: any
local RunService = require(Services:WaitForChild("RunService") :: ModuleScript) :: any
local Perks = require(Shared:WaitForChild("Perks") :: ModuleScript) :: any

-- Seeing its head or its chest counts as looking at it.
local WATCH_OFFSETS = { Vector3.new(0, 3, 0), Vector3.new(0, 1, 0) }
local HEAD_HEIGHT = 1.5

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
	bagRng: Random,
	rng: Random,
	redBalls: number,
	blackBalls: number,
	lateBag: boolean,
	queues: { [number]: Queue },
}

local prefab: Model
local looks: { [Player]: Look } = {}
local sightParams: RaycastParams
local minDot: number
local takenRemote: RemoteEvent

-- Later in the run the bag holds more red balls. The switch starts a fresh bag, so the new rate
-- holds from that room on.
local function drawBall(state: RunState, late: boolean): boolean
	if late and not state.lateBag then
		state.lateBag = true
		state.redBalls, state.blackBalls = 0, 0
	end
	if state.redBalls + state.blackBalls == 0 then
		state.redBalls = if state.lateBag then Config.LateBagRedBalls else Config.BagRedBalls
		state.blackBalls = if state.lateBag then Config.LateBagBlackBalls else Config.BagBlackBalls
	end
	if state.bagRng:NextInteger(1, state.redBalls + state.blackBalls) <= state.redBalls then
		state.redBalls -= 1
		return true
	end
	state.blackBalls -= 1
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

local function isLookingAt(player: Player, point: Vector3, dark: boolean): boolean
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
	-- In the dark it cannot be seen, unless the flashlight is on or it is right there.
	-- NIGHT VISION GOGGLES see it in the dark like any light would.
	if dark and player:GetAttribute("FlashlightOn") ~= true and not Perks.Has(player, "NightVision") and (point - head).Magnitude > Config.DarkWatchRange then
		return false
	end
	if (offset / distance):Dot(look.direction) < minDot then
		return false
	end
	return workspace:Raycast(origin, offset, sightParams) == nil
end

local function isLookingAtFigure(player: Player, queue: Queue, dark: boolean): boolean
	for _, offset in WATCH_OFFSETS do
		if isLookingAt(player, queue.position + offset, dark) then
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
	queue.vanishAt = os.clock() + Config.ShowSeconds
	queue.room:SetAttribute("QueueShown", true)
	print(`[QueueService] the figure appeared in {queue.room.Name}`)
end

-- The figure rushes at the player's screen on their client, then the run ends as if they fainted.
local function take(queue: Queue, player: Player)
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

local function stepQueue(queue: Queue, players: { Player }, seconds: number)
	local now = os.clock()
	if queue.phase == "Shown" then
		if now >= queue.vanishAt then
			vanish(queue)
			print(`[QueueService] the figure left {queue.room.Name}`)
			return
		end
		local dark = queue.room:GetAttribute("Dark") == true
		for _, player in players do
			if not RunService.IsInTransition(player) and isLookingAtFigure(player, queue, dark) then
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
	if not state or run.tutorial or index < Config.MinRoomIndex then
		return
	end
	local points = getQueuePoints(room)
	if #points == 0 then
		return
	end
	if not drawBall(state, index >= Config.LateRoomIndex) then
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
			bagRng = Random.new(run.seed + 16),
			rng = Random.new(run.seed + 17),
			redBalls = 0,
			blackBalls = 0,
			lateBag = false,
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
