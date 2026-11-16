--!strict
-- THE BLIND SPOT (CLOSED CIRCUIT, gates 51-80): a tall shape made of shadow that stands in the dark
-- of some rooms, only its eyes really showing. It moves over a graph of floor points, never in a
-- straight line: it waits where players must pass (the way to the exit, a keycard, a hidden spot),
-- wanders, and comes for a player it has watched for a while, zig-zagging and stopping now and
-- then. Held in a lit flashlight's beam it comes apart and is back a few seconds later elsewhere.
-- Close by, Malaise rises (MalaisePress, MalaiseService); right beside it, it surges past every
-- resistance (MalaiseSurge): about a second to get away before the player faints.
--
-- The HEARTBEAT SENSOR (shop "Sensor") is held instead of the flashlight: the server works out
-- what it shows (Sensor* attributes on the Player) and the client only draws the device.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AllConfig = require(Shared:WaitForChild("Config") :: ModuleScript) :: any
local Config = AllConfig.BlindSpot
local FlashConfig = AllConfig.Flashlight
local Revamp = require(Shared.RunRevamp)
local Progression = require(Shared.TerminalProgression)
local Perks = require(Shared:WaitForChild("Perks") :: ModuleScript) :: any
local Services = script.Parent
local RoomService = require(Services:WaitForChild("RoomService") :: ModuleScript) :: any
local RunService = require(Services:WaitForChild("RunService") :: ModuleScript) :: any
local FlashlightService = require(Services:WaitForChild("FlashlightService") :: ModuleScript) :: any
local PowerService = require(Services.PowerService)

local HEAD_HEIGHT = 1.5
local LOOK_STALE = 0.5
local SENSOR_PER_LEVEL = (function(): number
	for _, product in AllConfig.Shop.Products do
		if product.Id == "Sensor" then
			return product.PerLevel
		end
	end
	return 10
end)()

type Spot = {
	room: Model,
	index: number,
	-- Idle (door still shut), Roam, Gone (banished, back at returnAt), Done (nowhere to stand).
	phase: string,
	-- The floor graph: points, for each the points it can step to, and which connected part it is in.
	points: { Vector3 },
	links: { { number } },
	group: { number },
	prevNode: number?,
	-- Steps taken towards the current goal.
	steps: number,
	-- Where players must pass.
	ambushPlaces: { Vector3 },
	model: Model?,
	-- Its feet, the point it last stood on and the one it is walking to.
	position: Vector3,
	node: number,
	nextNode: number?,
	-- Lurk (waiting on an ambush point), Wander, Stalk.
	mode: string,
	goal: number,
	lurkUntil: number,
	pauseUntil: number,
	returnAt: number,
	exposure: { [Player]: number },
	stalking: Player?,
	watched: number,
	state: RunState,
}

type RunState = {
	bag: Revamp.Bag,
	spawnRng: Random,
	rng: Random,
	spots: { [number]: Spot },
}

type Look = { origin: Vector3, direction: Vector3, at: number }

local BlindSpotService = {}

local prefab: Model
local looks: { [Player]: Look } = {}
local lastSensorToggle: { [Player]: number } = {}
local sensorNext: { [Player]: number } = {}

local function getAliveRoot(player: Player): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not humanoid or humanoid.Health <= 0 or not root or player:GetAttribute("CoopDowned") == true then
		return nil
	end
	return root
end

local function setIfChanged(player: Player, name: string, value: any)
	if player:GetAttribute(name) ~= value then
		player:SetAttribute(name, value)
	end
end

-- Only the room's own solid parts block a line (furniture, walls); characters and the shape do not.
local function roomParams(room: Model): RaycastParams
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { room }
	params.RespectCanCollide = true
	return params
end

local function clearLine(from: Vector3, to: Vector3, params: RaycastParams): boolean
	return workspace:Raycast(from, to - from, params) == nil
end

local function eyesAt(feet: Vector3): Vector3
	return feet + Vector3.new(0, Config.EyeHeight, 0)
end

-- Floor points over the room (a grid of downward rays) and which of them see each other.
local function buildGraph(spot: Spot)
	local room = spot.room
	local entrance = room.PrimaryPart :: BasePart
	local width = (room:GetAttribute("CCWidth") :: number?) or 40
	local depth = (room:GetAttribute("CCDepth") :: number?) or 60
	local top = ((room:GetAttribute("CeilingHeight") :: number?) or 20) - 7
	local bottom = ((room:GetAttribute("CCBottom") :: number?) or 0) - 8
	local minX, maxX, minZ, maxZ = -width / 2, width / 2, -depth, 0
	if spot.index >= AllConfig.Terminals.Departures[5].StartGate and room:GetAttribute("ClosedCircuit") ~= true then
		-- Mixed endless rooms can turn, widen, or descend: scan their actual bounds.
		local cf, size = room:GetBoundingBox()
		local low, high = Vector3.new(math.huge, math.huge, math.huge), Vector3.new(-math.huge, -math.huge, -math.huge)
		for _, x in {-1, 1} do
			for _, y in {-1, 1} do
				for _, z in {-1, 1} do
					local point = entrance.CFrame:PointToObjectSpace(cf:PointToWorldSpace(size * Vector3.new(x, y, z) / 2))
					low, high = low:Min(point), high:Max(point)
				end
			end
		end
		minX, maxX, minZ, maxZ = low.X, high.X, low.Z, high.Z
		top, bottom = high.Y - 3, low.Y - 2
	end
	local params = roomParams(room)
	local points: { Vector3 } = {}
	local step = Config.GridStep
	for x = minX + step / 2, maxX - step / 2, step do
		for z = maxZ - step, minZ + step / 2, -step do
			local from = entrance.CFrame:PointToWorldSpace(Vector3.new(x, top, z))
			local hit = workspace:Raycast(from, Vector3.new(0, bottom - top, 0), params)
			if hit and hit.Normal.Y > 0.7 then
				table.insert(points, hit.Position)
			end
		end
	end
	local links: { { number } } = {}
	local lift = Vector3.new(0, 2.5, 0)
	for i, a in points do
		links[i] = links[i] or {}
		for j = i + 1, #points do
			local b = points[j]
			if (a - b).Magnitude <= Config.NeighbourRange and math.abs(a.Y - b.Y) < 5 and clearLine(a + lift, b + lift, params) then
				links[j] = links[j] or {}
				table.insert(links[i], j)
				table.insert(links[j], i)
			end
		end
	end
	-- Connected parts of the graph: it only ever heads for points it can actually reach.
	local group: { number } = {}
	local label = 0
	for start = 1, #points do
		if not group[start] then
			label += 1
			local queue = { start }
			group[start] = label
			local head = 1
			while head <= #queue do
				local current = queue[head]
				head += 1
				for _, nextIndex in links[current] or {} do
					if not group[nextIndex] then
						group[nextIndex] = label
						table.insert(queue, nextIndex)
					end
				end
			end
		end
	end
	spot.points, spot.links, spot.group = points, links, group
end

-- The closest point to a position; with sameGroupAs, only among points reachable from that one.
local function nearestNode(spot: Spot, position: Vector3, sameGroupAs: number?): number
	local wanted = if sameGroupAs then spot.group[sameGroupAs] else nil
	local best, bestDistance = sameGroupAs or 1, math.huge
	for i, point in spot.points do
		if not wanted or spot.group[i] == wanted then
			local distance = (point - position).Magnitude
			if distance < bestDistance then
				best, bestDistance = i, distance
			end
		end
	end
	return best
end

-- A random point reachable from where it stands.
local function randomReachable(spot: Spot): number
	local wanted = spot.group[spot.node]
	for _ = 1, 40 do
		local index = spot.state.rng:NextInteger(1, #spot.points)
		if spot.group[index] == wanted then
			return index
		end
	end
	return spot.node
end

-- Where players will have to pass: in front of the exit and the EXIT door, the hidden points
-- (a keycard may be there), a keycard lying in the room, halfway along the room.
local function findAmbush(spot: Spot)
	local room = spot.room
	local entrance = room.PrimaryPart :: BasePart
	local places: { Vector3 } = {}
	local exit = room:FindFirstChild("Exit") :: BasePart?
	if exit then
		table.insert(places, exit.Position - exit.CFrame.LookVector * 9)
		table.insert(places, (entrance.Position + exit.Position) / 2)
	end
	local spawns = room:FindFirstChild("Spawns")
	if spawns then
		for _, point in spawns:GetChildren() do
			if point:IsA("Attachment") and (point.Name == "ExitDoor" or point:GetAttribute("Hidden") == true) then
				table.insert(places, point.WorldCFrame.Position + point.WorldCFrame.LookVector * 5)
			end
		end
	end
	for _, item in room:GetDescendants() do
		if item:IsA("Model") and item.Name == "Keycard" then
			table.insert(places, item:GetPivot().Position)
		end
	end
	-- Kept as positions; each time it picks one, it goes to the nearest point it can reach.
	spot.ambushPlaces = places
end

local function place(spot: Spot, feet: Vector3, facing: Vector3?)
	spot.position = feet
	local model = spot.model
	if model then
		local look = facing or model:GetPivot().LookVector
		local flat = Vector3.new(look.X, 0, look.Z)
		if flat.Magnitude < 0.01 then
			flat = model:GetPivot().LookVector
		end
		model:PivotTo(CFrame.lookAlong(feet, flat.Unit))
	end
end

local function playAt(room: Model, position: Vector3, id: string, volume: number)
	local holder = Instance.new("Attachment")
	holder.Name = "BlindSpotSound"
	local sound = Instance.new("Sound")
	sound.SoundId = id
	sound.Volume = volume
	sound.RollOffMaxDistance = 80
	sound.Parent = holder
	holder.Parent = room.PrimaryPart
	holder.WorldPosition = position
	sound:Play()
	task.delay(4, function()
		holder:Destroy()
	end)
end

local function playersIn(spot: Spot, players: { Player }): { Player }
	local inside = {}
	for _, player in players do
		local root = getAliveRoot(player)
		local run = RunService.GetRun(player)
		if root and run and player:GetAttribute("InWing") == nil and not RunService.IsInTransition(player)
			and RoomService.GetRoomAt(run, root.Position) == spot.room then
			table.insert(inside, player)
		end
	end
	return inside
end

-- A point far from every player in the run (and from the entrance on the first appearance),
-- preferably one none of them can see. Never right beside anyone.
local function pickFarNode(spot: Spot, players: { Player }, fromEntrance: boolean): number
	local entrance = (spot.room.PrimaryPart :: BasePart).Position
	local params = roomParams(spot.room)
	local heads: { Vector3 } = {}
	for _, player in players do
		local root = getAliveRoot(player)
		if root then
			table.insert(heads, root.Position + Vector3.new(0, HEAD_HEIGHT, 0))
		end
	end
	local best, bestScore = 1, -math.huge
	for _ = 1, 40 do
		local index = spot.state.rng:NextInteger(1, #spot.points)
		local point = spot.points[index]
		local nearest = math.huge
		local seen = false
		for _, head in heads do
			nearest = math.min(nearest, (head - point).Magnitude)
			if not seen and clearLine(head, eyesAt(point), params) then
				seen = true
			end
		end
		if fromEntrance then
			nearest = math.min(nearest, (point - entrance).Magnitude * (Config.RespawnMinDistance / Config.SpawnMinFromEntrance))
		end
		if nearest >= Config.RespawnMinDistance and not seen then
			return index
		end
		-- Distance counts most; being out of sight is worth 15 studs.
		local score = math.min(nearest, Config.RespawnMinDistance * 2) + (if seen then 0 else 15)
		if score > bestScore then
			bestScore, best = score, index
		end
	end
	return best
end

-- What it does next: wait on a spot players must pass, or wander.
local function chooseMode(spot: Spot)
	local rng = spot.state.rng
	spot.steps = 0
	if #spot.ambushPlaces > 0 and rng:NextNumber() < Config.LurkChance then
		spot.mode = "Lurk"
		spot.goal = nearestNode(spot, spot.ambushPlaces[rng:NextInteger(1, #spot.ambushPlaces)], spot.node)
		spot.lurkUntil = math.huge
	else
		spot.mode = "Wander"
		spot.goal = randomReachable(spot)
	end
end

local function appear(spot: Spot, players: { Player }, first: boolean)
	if #spot.points == 0 then
		spot.phase = "Done"
		return
	end
	local node = pickFarNode(spot, players, first)
	if not spot.model then
		local model = prefab:Clone()
		model.Name = "BlindSpot"
		spot.model = model
	end
	;(spot.model :: Model).Parent = spot.room
	spot.node, spot.nextNode = node, nil
	place(spot, spot.points[node], (spot.room.PrimaryPart :: BasePart).Position - spot.points[node])
	spot.phase = "Roam"
	spot.watched = 0
	chooseMode(spot)
	spot.room:SetAttribute("BlindSpotActive", true)
end

local function banish(spot: Spot)
	spot.phase = "Gone"
	local lo, hi = Config.RespawnSeconds[1], Config.RespawnSeconds[2]
	spot.returnAt = os.clock() + spot.state.rng:NextNumber(lo, hi)
	table.clear(spot.exposure)
	spot.stalking = nil
	spot.watched = 0
	playAt(spot.room, eyesAt(spot.position), Config.BanishSoundId, Config.BanishVolume)
	-- Clients let it come apart into static rather than blink out (BlindSpotController).
	spot.room:SetAttribute("BlindSpotBanishedAt", workspace:GetServerTimeNow())
	local model = spot.model
	if model then
		task.delay(0.35, function()
			if spot.phase == "Gone" then
				model.Parent = nil
			end
		end)
	end
	spot.room:SetAttribute("BlindSpotActive", false)
end

-- Its door opened: it is already there, somewhere at the back.
local function onDoorOpened(index: number, _player: Player, run: any)
	local state = run.data.BlindSpot :: RunState?
	local spot = state and state.spots[index + 1]
	if spot and spot.phase == "Idle" then
		buildGraph(spot)
		findAmbush(spot)
		appear(spot, run.players, true)
	end
end

-- Is the player's lit flashlight on it (the beam follows the camera)?
local function isLit(player: Player, spot: Spot, params: RaycastParams): boolean
	if player:GetAttribute("FlashlightOn") ~= true then
		return false
	end
	local look = looks[player]
	local root = getAliveRoot(player)
	if not look or not root or os.clock() - look.at > LOOK_STALE then
		return false
	end
	local head = root.Position + Vector3.new(0, HEAD_HEIGHT, 0)
	local origin = if (look.origin - head).Magnitude <= 40 then look.origin else head
	local reachMult = Perks.Get(player, "FlashlightRange")
	local reach = math.min(60, FlashConfig.Range * reachMult)
	local half = math.rad(math.min(90, FlashConfig.Angle * (1 + (reachMult - 1) / 2)) / 2)
	for _, height in { Config.EyeHeight, Config.EyeHeight * 0.6, Config.EyeHeight * 0.3 } do
		local point = spot.position + Vector3.new(0, height, 0)
		local offset = point - origin
		local distance = offset.Magnitude
		if distance <= reach and distance > 0.01 and (offset / distance):Dot(look.direction) >= math.cos(half)
			and clearLine(origin, point, params) then
			return true
		end
	end
	return false
end

-- One step on the graph: closer to the goal, plus noise, avoiding going straight back.
local function pickNext(spot: Spot): number?
	local links = spot.links[spot.node]
	if not links or #links == 0 then
		return nil
	end
	local goal = spot.points[spot.goal]
	local best, bestScore = nil, math.huge
	for _, index in links do
		local score = (spot.points[index] - goal).Magnitude + spot.state.rng:NextNumber(0, Config.StepNoise)
		-- Not straight back where it just came from.
		if index == spot.prevNode then
			score += Config.StepNoise * 2
		end
		if score < bestScore then
			best, bestScore = index, score
		end
	end
	return best
end

local function step(spot: Spot, players: { Player }, seconds: number)
	local now = os.clock()
	if spot.phase == "Gone" then
		if now >= spot.returnAt then
			appear(spot, players, false)
		end
		return
	end
	if spot.phase ~= "Roam" or not spot.model then
		return
	end
	local params = roomParams(spot.room)
	local inside = playersIn(spot, players)

	-- Light: any player holding it in the beam long enough banishes it.
	for _, player in inside do
		if isLit(player, spot, params) then
			local exposure = (spot.exposure[player] or 0) + seconds
			spot.exposure[player] = exposure
			if exposure >= Config.BanishSeconds then
				banish(spot)
				return
			end
		else
			spot.exposure[player] = 0
		end
	end

	-- Right beside someone, Malaise surges (updatePlayers). Once they are down, it goes for a
	-- while, so a revived player gets a chance.
	for _, player in inside do
		local root = getAliveRoot(player) :: BasePart
		local feet = root.Position - Vector3.new(0, 3, 0)
		if (feet - spot.position).Magnitude <= Config.ContactRange and player:GetAttribute("Downed") == true then
			banish(spot)
			return
		end
	end

	-- Whom it can see, nearest first. Lying in wait it only reacts to someone close.
	local eyes = eyesAt(spot.position)
	local range = if spot.mode == "Lurk" then Config.LurkStrikeRange else Config.StalkRange
	local prey: Player? = nil
	local preyDistance = math.huge
	for _, player in inside do
		local root = getAliveRoot(player) :: BasePart
		local head = root.Position + Vector3.new(0, HEAD_HEIGHT, 0)
		local distance = (head - eyes).Magnitude
		if distance < preyDistance and distance <= range and clearLine(eyes, head, params) then
			prey, preyDistance = player, distance
		end
	end
	if prey and preyDistance <= Config.ContactRange * 2 then
		-- Someone walked right up to it: no more waiting.
		spot.watched = Config.NoticeSeconds
	elseif prey then
		spot.watched = math.min(spot.watched + seconds, Config.NoticeSeconds)
	else
		spot.watched = math.max(0, spot.watched - seconds)
	end
	if spot.watched >= Config.NoticeSeconds and prey then
		spot.mode = "Stalk"
		spot.stalking = prey
	elseif spot.mode == "Stalk" and spot.watched <= 0 then
		spot.stalking = nil
		chooseMode(spot)
	end

	-- Moving: towards the next graph point, unless it has stopped for a moment.
	if now < spot.pauseUntil then
		return
	end
	if spot.mode == "Stalk" and spot.stalking then
		local root = getAliveRoot(spot.stalking)
		if root then
			spot.goal = nearestNode(spot, root.Position, spot.node)
		end
	end
	if not spot.nextNode then
		if spot.node == spot.goal then
			if spot.mode == "Lurk" then
				-- Arrived: wait here, facing the way players come.
				if spot.lurkUntil == math.huge then
					spot.lurkUntil = now + spot.state.rng:NextNumber(Config.LurkSeconds[1], Config.LurkSeconds[2])
					place(spot, spot.position, (spot.room.PrimaryPart :: BasePart).Position - spot.position)
				end
				if now >= spot.lurkUntil then
					chooseMode(spot)
				end
				return
			elseif spot.mode == "Wander" then
				chooseMode(spot)
			end
			if spot.node == spot.goal then
				return
			end
		end
		spot.nextNode = pickNext(spot)
		if not spot.nextNode then
			spot.goal = spot.node
			return
		end
	end
	local target = spot.points[spot.nextNode :: number]
	local speed = if spot.mode == "Stalk" then Config.StalkSpeed else Config.WanderSpeed
	local offset = target - spot.position
	local move = speed * seconds
	if offset.Magnitude <= move then
		spot.prevNode = spot.node
		spot.node = spot.nextNode :: number
		spot.nextNode = nil
		-- Caught going round something it cannot get past: a new plan.
		spot.steps += 1
		if spot.steps > 40 and spot.mode ~= "Stalk" then
			chooseMode(spot)
		end
		place(spot, target, offset)
		if spot.state.rng:NextNumber() < Config.PauseChance then
			spot.pauseUntil = now + spot.state.rng:NextNumber(Config.PauseSeconds[1], Config.PauseSeconds[2])
		end
	else
		place(spot, spot.position + offset.Unit * move, offset)
	end
end

-- What each player feels and what their sensor shows this tick, across every run.
local function updatePlayers(byPlayer: { [Player]: { spot: Spot, distance: number } }, rng: Random)
	local now = os.clock()
	for _, player in Players:GetPlayers() do
		local entry = byPlayer[player]
		local near = 0
		local contact = false
		if entry and entry.spot.phase == "Roam" then
			near = math.clamp((Config.NearRange - entry.distance) / (Config.NearRange - Config.ContactRange), 0, 1)
			contact = entry.distance <= Config.ContactRange
		end
		near = math.floor(near * 20 + 0.5) / 20
		setIfChanged(player, "BlindSpotNear", near)
		setIfChanged(player, "MalaisePress", near * Config.PressPerSecond)
		setIfChanged(player, "MalaiseSurge", if contact then Config.SurgePerSecond else 0)

		-- HEARTBEAT SENSOR: where it is, from above, relative to the holder (world X/Z offset).
		local level = math.clamp((player:GetAttribute("Upgrade_Sensor") :: number?) or 0, 0, #Config.SensorLevels)
		if player:GetAttribute("SensorOn") == true and level > 0 then
			if now >= (sensorNext[player] or 0) then
				local tier = Config.SensorLevels[level]
				sensorNext[player] = now + Config.SensorInterval
				local range = Config.SensorBaseRange + SENSOR_PER_LEVEL * level
				local root = getAliveRoot(player)
				if root and entry and entry.spot.phase == "Roam" and entry.distance <= range then
					local angle = rng:NextNumber(0, math.pi * 2)
					local wobble = rng:NextNumber(0, tier.Jitter)
					local offset = entry.spot.position - root.Position
					local shown = Vector3.new(offset.X + math.cos(angle) * wobble, 0, offset.Z + math.sin(angle) * wobble)
					setIfChanged(player, "SensorBlip", Vector3.new(math.floor(shown.X * 2 + 0.5) / 2, 0, math.floor(shown.Z * 2 + 0.5) / 2))
					setIfChanged(player, "SensorHas", true)
					setIfChanged(player, "SensorWarn", level >= Config.SensorWarnLevel and entry.spot.stalking == player)
				else
					setIfChanged(player, "SensorHas", false)
					setIfChanged(player, "SensorWarn", false)
				end
				setIfChanged(player, "SensorRange", range)
			end
		else
			setIfChanged(player, "SensorHas", false)
			setIfChanged(player, "SensorWarn", false)
		end
	end
end

local sensorRng = Random.new()

local function tick(seconds: number)
	local byPlayer: { [Player]: { spot: Spot, distance: number } } = {}
	for _, run in RunService.GetRuns() do
		local state = run.data.BlindSpot :: RunState?
		if state and next(state.spots) ~= nil and #run.players > 0 then
			for _, spot in table.clone(state.spots) do
				step(spot, run.players, seconds)
				if spot.phase == "Roam" then
					for _, player in run.players do
						local root = getAliveRoot(player)
						if root and player:GetAttribute("InWing") == nil then
							local distance = ((root.Position - Vector3.new(0, 3, 0)) - spot.position).Magnitude
							local current = byPlayer[player]
							if not current or distance < current.distance then
								byPlayer[player] = { spot = spot, distance = distance }
							end
						end
					end
				end
			end
		end
	end
	updatePlayers(byPlayer, sensorRng)
end

local function onRoomGenerated(room: Model, index: number, run: any)
	local state = run.data.BlindSpot :: RunState?
	local endless = Revamp.DistrictIndex(index) == 5
	if not state or run.tutorial or (not endless and (Revamp.DistrictIndex(index) ~= 4 or Config.SkipGates[index]
		or room:GetAttribute("Unrecorded") == true or room:GetAttribute("Queue") == true
		or room:GetAttribute("ClosedCircuit") ~= true))
		or (endless and (Progression.IsArrival(run, index) or room:GetAttribute("RunChallenge") ~= nil)) then
		return
	end
	if endless then
		local dark = room:GetAttribute("Dark") == true or room:GetAttribute("PurgeVents") == true
			or PowerService.WillLoseLights(run, index)
		local chance = if dark then AllConfig.Endless.BlindSpotDarkChance else AllConfig.Endless.BlindSpotLightChance
		if state.spawnRng:NextNumber() >= chance then return end
	elseif not Revamp.Draw(state.bag, Config.Odds) then
		return
	end
	local spot: Spot = {
		room = room,
		index = index,
		phase = "Idle",
		points = {},
		links = {},
		group = {},
		prevNode = nil,
		steps = 0,
		ambushPlaces = {},
		model = nil,
		position = (room.PrimaryPart :: BasePart).Position,
		node = 1,
		nextNode = nil,
		mode = "Wander",
		goal = 1,
		lurkUntil = 0,
		pauseUntil = 0,
		returnAt = 0,
		exposure = {},
		stalking = nil,
		watched = 0,
		state = state,
	}
	state.spots[index] = spot
	room:SetAttribute("BlindSpot", true)
	room.Destroying:Connect(function()
		if state.spots[index] == spot then
			state.spots[index] = nil
			if spot.model then
				spot.model:Destroy()
			end
		end
	end)
	print(`[BlindSpotService] run {run.id}: room {index} has The Blind Spot`)
end

local function onToggleSensor(player: Player)
	local now = os.clock()
	if now - (lastSensorToggle[player] or 0) < Config.SensorToggleCooldown then
		return
	end
	lastSensorToggle[player] = now
	local on = player:GetAttribute("SensorOn") == true
	if not on and (not RunService.GetRun(player) or ((player:GetAttribute("Upgrade_Sensor") :: number?) or 0) <= 0
		or not getAliveRoot(player)) then
		return
	end
	player:SetAttribute("SensorOn", not on)
	sensorNext[player] = 0
	if not on then
		-- The flashlight and the sensor take the same hand.
		FlashlightService.TurnOff(player)
	end
end

local function onCameraLook(player: Player, origin: unknown, direction: unknown)
	if typeof(origin) ~= "Vector3" or typeof(direction) ~= "Vector3" then
		return
	end
	local length = direction.Magnitude
	if not (length > 0.5 and length < 1.5) or not (origin.Magnitude < math.huge) then
		return
	end
	looks[player] = { origin = origin, direction = direction / length, at = os.clock() }
end

function BlindSpotService.Init()
	prefab = (ServerStorage:WaitForChild("Entities") :: Folder):WaitForChild("BlindSpot") :: Model
	assert(prefab.PrimaryPart, "Entities/BlindSpot: missing PrimaryPart")
	local remotes = ReplicatedStorage:WaitForChild("Remotes") :: Folder
	;(remotes:WaitForChild("CameraLook") :: UnreliableRemoteEvent).OnServerEvent:Connect(onCameraLook)
	;(remotes:WaitForChild("ToggleSensor") :: RemoteEvent).OnServerEvent:Connect(onToggleSensor)
	-- Own streams: it must not change which rooms a seed generates.
	RunService.OnRunCreated(function(run)
		run.data.BlindSpot = { bag = Revamp.Bag(run.seed + 51), rng = Random.new(run.seed + 52),
			spawnRng = Random.new(run.seed + 53), spots = {} } :: RunState
	end)
	RunService.OnPlayerLeftRun(function(_run, player: Player)
		if player.Parent then
			player:SetAttribute("SensorOn", false)
			player:SetAttribute("BlindSpotNear", 0)
			player:SetAttribute("MalaisePress", 0)
			player:SetAttribute("MalaiseSurge", 0)
		end
	end)
	local function onPlayerAdded(player: Player)
		player:SetAttribute("SensorOn", false)
		player:GetAttributeChangedSignal("FlashlightOn"):Connect(function()
			if player:GetAttribute("FlashlightOn") == true and player:GetAttribute("SensorOn") == true then
				player:SetAttribute("SensorOn", false)
			end
		end)
	end
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end
	Players.PlayerRemoving:Connect(function(player: Player)
		looks[player] = nil
		lastSensorToggle[player] = nil
		sensorNext[player] = nil
	end)
	RoomService.OnRoomGenerated(onRoomGenerated)
	RoomService.OnDoorOpened(onDoorOpened)
end

function BlindSpotService.Start()
	task.spawn(function()
		while true do
			tick(task.wait(Config.Tick))
		end
	end)
end

function BlindSpotService.DebugGraph(room: Model, index: number): number
	assert(game:GetService("RunService"):IsStudio(), "Studio only")
	local spot = { room = room, index = index } :: any
	buildGraph(spot)
	return #spot.points
end

return BlindSpotService
