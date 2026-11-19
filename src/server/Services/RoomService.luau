--!strict
-- Generates, numbers and deletes rooms, separately for every run. Server-authoritative: the client
-- only triggers door prompts. A run's room state lives on the run (run.data.Rooms); RunService
-- creates runs and asks for their first rooms.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = (require(Shared:WaitForChild("Config") :: ModuleScript) :: any).Rooms
local TutorialConfig = (require(Shared:WaitForChild("Config") :: ModuleScript) :: any).Tutorial
local Progression = require(Shared.TerminalProgression)
local Revamp = require(Shared.RunRevamp)
local EndlessRules = require(Shared.EndlessRules)
local WardConfig = (require(Shared:WaitForChild("Config") :: ModuleScript) :: any).Ward
local RoomArt = require(script.Parent.Parent.Util.RunRoomArt)
local RoomTemplates = require(script.Parent.Parent.Util.RunRoomTemplates)
local SpawnCheck = require(script.Parent.Parent.Util.SpawnCheck)
local SeatAvailability = require(script.Parent.Parent.Util.SeatAvailability)
local RoomLayout = require(script.Parent.Parent.Util.RoomLayout)
local PropPlacement = require(script.Parent.Parent.Util.PropPlacement)
local SeatConfig = (require(Shared.Config) :: any).Seat
local Assist = require(script.Parent.Parent.Util.NewPlayerAssist)
local MainTerminalDressing = require(script.Parent.Parent.Util.MainTerminalDressing)

-- RunService's Run; kept loose here, as RunService requires this module.
type Run = any

type RoomState = {
	rooms: { [number]: Model },
	roomBounds: { [number]: { center: CFrame, half: Vector3 } },
	doorOpen: { [number]: boolean },
	lastKnownRoom: { [Player]: number },
	rng: Random,
	overlapParams: OverlapParams,
	startCFrame: CFrame,
	tarmacCells: { [string]: boolean },
	-- Big set-piece rooms (Unique attribute) already used in this run: each appears at most once.
	usedUnique: { [string]: boolean },
	-- The last room placed was one of them: the next is a plain room, so they never come in a row.
	lastWasUnique: boolean,
	-- Recording gaps are spaced by 5–6 gates, even when variety falls back after a collision.
	nextUnrecorded: number,
	lastUnrecorded: number,
	-- Rooms with a clearance mechanism (EscapeGimmick): the last one's index and how many each district
	-- got. Spaced out (Config.Ward), so the ward asks for some exploring without becoming an escape room.
	lastGimmick: number,
	gimmicks: { [number]: number },
	-- How often each template has been used in this run: an unused one is strongly preferred, so every
	-- room of a district shows up once before any repeats.
	usedCount: { [string]: number },
	-- Rare rooms (RareChance attribute): whether this run drew each one, decided the first time it
	-- could come up. The odds grow with the player's runs without it (CarouselService keeps count).
	rareDrawn: { [string]: boolean },
	lastGenerated: number,
	-- The only door that can be opened.
	currentDoor: number,
	-- -1 left, 1 right, 0 no turn yet.
	lastTurn: number,
	-- Newest first, at most Config.RepeatWindow names.
	recentModels: { string },
	lastRoomType: string?,
	doorsLocked: boolean,
}

local RoomService = {}

local templates: { Model } = {}
local templatesByName: { [string]: Model } = {}
local propsRoot: Folder
-- Relative to a run's origin.
local startOffset: CFrame
local activeRuns: { [Run]: boolean } = {}

local doorGuard: ((index: number, player: Player, run: Run) -> boolean)? = nil
local doorOpenedCallbacks: { (index: number, player: Player, run: Run) -> () } = {}
local roomGeneratedCallbacks: { (room: Model, index: number, run: Run) -> () } = {}

local function getState(run: Run): RoomState
	return run.data.Rooms
end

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
	for _, spawnPoint in (template:FindFirstChild("Spawns") :: Folder):GetChildren() do
		local category = string.match(spawnPoint.Name, "^Prop_(%a+)")
		if category then
			assert(propsRoot:FindFirstChild(category), `{name}: no Props/{category} for {spawnPoint.Name}`)
		end
	end
end

-- A rare room is in this run only if its draw came up: RareChance, plus RarePity for every run the
-- player has had without it (the CarouselMisses attribute), up to certain.
local function isRareDrawn(run: Run, state: RoomState, template: Model): boolean
	local base = template:GetAttribute("RareChance") :: number?
	if not base then
		return true
	end
	local drawn = state.rareDrawn[template.Name]
	if drawn == nil then
		-- Each member contributes equally to the common draw.
		local misses = 0
		for _, p in run.players do
			misses += (p:GetAttribute("CarouselMisses") :: number?) or 0
		end
		misses /= math.max(1, #run.players)
		local chance = math.min(1, base + misses * ((template:GetAttribute("RarePity") :: number?) or 0))
		drawn = Random.new(run.seed + 4242):NextNumber() < chance
		state.rareDrawn[template.Name] = drawn
		-- Missed: likelier next run, for everyone in this one. (Found resets it: CarouselService.)
		if not drawn then
			for _, p in run.players do
				p:SetAttribute("CarouselMisses", ((p:GetAttribute("CarouselMisses") :: number?) or 0) + 1)
			end
		end
	end
	return drawn
end

-- With variety on, also rejects the previous room type and recently used models.
local function getCandidates(run: Run, state: RoomState, index: number, variety: boolean, needsExit: boolean, ordinaryFallback: boolean): { Model }
	local candidates = {}
	local approach = Revamp.IsApproach(index)
	local endless = Revamp.DistrictIndex(index) == 5
	local closedCircuit = Revamp.DistrictIndex(index) == 4
	local recordingGap = closedCircuit and index >= state.nextUnrecorded and index - state.lastUnrecorded > 1
	for _, template in templates do
		local maxIndex = template:GetAttribute("MaxIndex") :: number?
		-- Each rebuilt sector uses its own pool; old terminal models remain in sectors 1 and 5.
		local districts = (template:GetAttribute("Districts") :: string?) or "1,5"
		local inDistrict = table.find(string.split(districts, ","), tostring(Revamp.DistrictIndex(index))) ~= nil
		local allowedHere = (endless and EndlessRules.SourceDistrict(template) ~= nil or not endless
			and index >= (template:GetAttribute("MinIndex") :: number)
			and (not maxIndex or index <= maxIndex)
			and inDistrict)
			and (not closedCircuit or template:GetAttribute("ClosedCircuit") == true)
			and (not closedCircuit
				or (template:GetAttribute("Unrecorded") == true) == recordingGap
				or (ordinaryFallback and template:GetAttribute("Unrecorded") ~= true))
			and not (template:GetAttribute("Unrecorded") == true and index - state.lastUnrecorded <= 1)
			and not (not endless and template:GetAttribute("Unique") == true and state.usedUnique[template.Name])
			and (template:GetAttribute("EscapeGimmick") == nil
				or (index - state.lastGimmick > WardConfig.MinGap
					and (endless or (state.gimmicks[Revamp.DistrictIndex(index)] or 0) < WardConfig.MaxPerDistrict)))
			and isRareDrawn(run, state, template)
			and not (variety and state.lastWasUnique and template:GetAttribute("Unique") == true)
			and (template:GetAttribute("RunChallenge") == nil or (endless and not Progression.IsArrival(run, index)))
			-- Before a set piece: a straight plain room (a corridor, or a hand-built straight one that is
			-- not a big room itself), so the set piece gets a clear run.
			and (not approach or template:GetAttribute("RoomType") == "Corridor"
				or (template:GetAttribute("Districts") ~= nil and template:GetAttribute("Unique") ~= true
					and template:GetAttribute("RunChallenge") == nil and getTurn(template) == 0))
		local turn = getTurn(template)
		local repeatsTurn = turn ~= 0 and turn == state.lastTurn
		local repeatsLook = variety
			and (
				template:GetAttribute("RoomType") == state.lastRoomType
				or table.find(state.recentModels, template.Name) ~= nil
			)
		-- Immediate repeats stay forbidden even when the wider variety rules are relaxed.
		local repeatsPrevious = template.Name == state.recentModels[1]
		if allowedHere and not repeatsTurn and not repeatsLook and (not needsExit or template:GetAttribute("HasExitDoor") == true)
			and not repeatsPrevious and (template:GetAttribute("Weight") :: number) > 0 then
			table.insert(candidates, template)
		end
	end
	return candidates
end

local function byName(a: Instance, b: Instance): boolean
	return a.Name < b.Name
end

-- GetChildren order is not guaranteed; props are sorted so a seed reproduces the same run.
local function spawnProps(state: RoomState, room: Model)
	local spawnPoints = (room:FindFirstChild("Spawns") :: Folder):GetChildren()
	table.sort(spawnPoints, byName)
	local folder = Instance.new("Folder")
	folder.Name = "Props"
	for _, spawnPoint in spawnPoints do
		local category = string.match(spawnPoint.Name, "^Prop_(%a+)")
		if category and spawnPoint:IsA("Attachment") and state.rng:NextNumber() <= Config.PropChance then
			local variants = (propsRoot:FindFirstChild(category) :: Folder):GetChildren()
			table.sort(variants, byName)
			local prop = variants[state.rng:NextInteger(1, #variants)]:Clone() :: Model
			prop:PivotTo(spawnPoint.WorldCFrame * CFrame.Angles(0, state.rng:NextNumber() * 2 * math.pi, 0))
			if PropPlacement.Fits(room, prop) then
				prop.Parent = folder
			else
				prop:Destroy()
			end
		end
	end
	folder.Parent = room
end

-- Whether furniture stands over this patch of floor (the room must already be in the workspace).
local function isFloorClear(room: Model, area: CFrame, size: Vector3): boolean
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { room }
	local box = area * CFrame.new(0, 1.6, 0)
	for _, part in workspace:GetPartBoundsInBox(box, Vector3.new(size.X, 3, size.Z), params) do
		if part.CanCollide and part.Transparency < 0.9 then
			return false
		end
	end
	return true
end

-- Some rooms get worn rugs on the floor, where no furniture stands. Their own random stream (seed
-- and room index), so a seed still generates the same rooms as before. Flat and non-colliding.
local function spawnRugs(run: Run, room: Model, index: number)
	local floor = room:FindFirstChild("Floor", true)
	local template = tostring(room:GetAttribute("Template"))
	if run.tutorial or room:GetAttribute("NoRugs") == true or not floor or not floor:IsA("BasePart") or string.match(template, "^Restrooms") then
		return
	end
	local rng = Random.new(run.seed * 31 + index)
	if rng:NextNumber() > Config.RugChance then
		return
	end
	local top = floor.CFrame * CFrame.new(0, floor.Size.Y / 2, 0)
	-- Rugs are not queryable, so isFloorClear cannot see the one already laid: kept apart by hand
	-- (two on top of each other flickered).
	local laid: { Part } = {}
	local function apart(cframe: CFrame, size: Vector3): boolean
		for _, other in laid do
			local gap = Vector3.new(other.Position.X - cframe.Position.X, 0, other.Position.Z - cframe.Position.Z).Magnitude
			if gap < (size.Magnitude + other.Size.Magnitude) / 2 + 1 then return false end
		end
		return true
	end
	for _ = 1, rng:NextInteger(1, Config.RugMaxPerRoom) do
		local rug = Instance.new("Part")
		rug.Name = "Rug"
		rug.Anchored = true
		rug.CanCollide = false
		rug.CanQuery = false
		rug.CanTouch = false
		rug.CastShadow = false
		rug.Material = Enum.Material.Carpet
		rug.MaterialVariant = Config.RugVariant
		local shade = rng:NextNumber(0.62, 0.95)
		rug.Color = Color3.new(shade, shade * rng:NextNumber(0.9, 1), shade * rng:NextNumber(0.85, 1))
		local size = Vector3.new(rng:NextNumber(6, 14), 0.06, rng:NextNumber(5, 11))
		rug.Size = size
		-- Inside the middle of the floor, so it never runs under a wall.
		local reachX = math.max(0, floor.Size.X / 2 - size.Magnitude / 2 - 2)
		local reachZ = math.max(0, floor.Size.Z / 2 - size.Magnitude / 2 - 2)
		for _ = 1, 8 do
			local yaw = math.rad(rng:NextInteger(0, 3) * 90 + rng:NextNumber(-8, 8))
			local area = top
				* CFrame.new(rng:NextNumber(-reachX, reachX), 0.035, rng:NextNumber(-reachZ, reachZ))
				* CFrame.Angles(0, yaw, 0)
			if apart(area, size) and isFloorClear(room, area, size) then
				rug.CFrame = area
				rug.Parent = room
				table.insert(laid, rug)
				break
			end
		end
		if not rug.Parent then
			rug:Destroy()
		end
	end
end

-- The view through the windows: tiles appear around the path, outside the room models.
local function ensureTarmac(run: Run, position: Vector3)
	local state = getState(run)
	local tile: number = Config.TarmacTileSize
	local cellX = math.floor(position.X / tile + 0.5)
	local cellZ = math.floor(position.Z / tile + 0.5)
	for x = cellX - 1, cellX + 1 do
		for z = cellZ - 1, cellZ + 1 do
			local key = `{x},{z}`
			if not state.tarmacCells[key] then
				state.tarmacCells[key] = true
				local part = Instance.new("Part")
				part.Name = "Tarmac"
				part.Anchored = true
				-- Only the view through the windows: nobody walks on it, and the baggage halls go down
				-- through its level, so it must never be a floor (clients hide it below district 1).
				part.CanCollide = false
				part.CanQuery = false
				part.CanTouch = false
				part.CastShadow = false
				part.Material = Enum.Material.Asphalt
				part.Color = Color3.fromRGB(58, 60, 62)
				part.Size = Vector3.new(tile, 2, tile)
				part.Position = Vector3.new(x * tile, run.origin.Y + Config.TarmacTopY - 1, z * tile)
				part.Parent = run.exterior
			end
		end
	end
end

local function weightOf(state: RoomState, template: Model): number
	local weight = template:GetAttribute("Weight") :: number
	if state.usedCount[template.Name] then
		return weight
	end
	-- Unused big rooms first (they cannot come back to back, so they need the early slots), then
	-- unused plain ones, then repeats.
	return weight * (if template:GetAttribute("Unique") == true then 10000 else 1000)
end

local function takeWeighted(state: RoomState, candidates: { Model }): Model
	-- Balance appearances by name among currently eligible rooms. Authored weights only
	-- break ties; a frequently used model cannot crowd out a less-used eligible model.
	local leastUsed = math.huge
	for _, template in candidates do
		leastUsed = math.min(leastUsed, state.usedCount[template.Name] or 0)
	end
	local total = 0
	for _, template in candidates do
		if (state.usedCount[template.Name] or 0) == leastUsed then total += weightOf(state, template) end
	end
	local roll = state.rng:NextNumber() * total
	for i, template in candidates do
		if (state.usedCount[template.Name] or 0) ~= leastUsed then continue end
		roll -= weightOf(state, template)
		if roll <= 0 then
			return table.remove(candidates, i) :: Model
		end
	end
	return table.remove(candidates) :: Model
end

local function intersectsBox(box: CFrame, size: Vector3, cf: CFrame, partSize: Vector3): boolean
	local relative = box:ToObjectSpace(cf)
	local p, right, up, back = relative.Position, relative.RightVector, relative.UpVector, relative.LookVector
	local x = (math.abs(right.X) * partSize.X + math.abs(up.X) * partSize.Y + math.abs(back.X) * partSize.Z + size.X) / 2
	local y = (math.abs(right.Y) * partSize.X + math.abs(up.Y) * partSize.Y + math.abs(back.Y) * partSize.Z + size.Y) / 2
	local z = (math.abs(right.Z) * partSize.X + math.abs(up.Z) * partSize.Y + math.abs(back.Z) * partSize.Z + size.Z) / 2
	return math.abs(p.X) < x and math.abs(p.Y) < y and math.abs(p.Z) < z
end

local function overlapsExistingRooms(state: RoomState, room: Model): boolean
	local center, size = room:GetBoundingBox()
	local shrunk = size - Vector3.one * (Config.OverlapMargin * 2)
	if #workspace:GetPartBoundsInBox(center, shrunk, state.overlapParams) > 0 then return true end
	-- A room can fit while its exit points into an older room, especially after stairs.
	-- Keep the outgoing doorway clear before committing this selection.
	local exit = getExit(room)
	-- Reserve the footprint of the narrow service corridor, including its side recess.
	-- A clear door plane alone is insufficient after a descending or folded room.
	local clearance = Vector3.new(20, 14, 45)
	local doorway = exit.CFrame * CFrame.new(-2.5, 0.5, -23)
	-- Newly parented geometry may not have reached the spatial index during a generation batch.
	-- Read transforms directly so the next exit is checked against those rooms immediately.
	local keepOuts: { BasePart } = {}
	for _, other in state.rooms do
		for _, part in other:GetDescendants() do
			if part:IsA("BasePart") and part.CanCollide and part.CanQuery
				and (part.Position - doorway.Position).Magnitude < (part.Size.Magnitude + clearance.Magnitude) / 2
				and intersectsBox(doorway, clearance, part.CFrame, part.Size) then return true end
			if part:IsA("BasePart") and part:GetAttribute("KeepOut") == true then
				-- An exit pointing into it would leave the next room nowhere to go.
				if (part.Position - doorway.Position).Magnitude < (part.Size.Magnitude + clearance.Magnitude) / 2
					and intersectsBox(doorway, clearance, part.CFrame, part.Size) then return true end
				table.insert(keepOuts, part)
			end
		end
	end
	-- Space an older room keeps without colliding (KeepOut: BaggageDescent's hall seen through its
	-- window). The query above cannot see it, so the new room's visible parts are tested against it.
	if #keepOuts > 0 then
		for _, part in room:GetDescendants() do
			if part:IsA("BasePart") and part.Transparency < 1 then
				for _, keep in keepOuts do
					local reach = (keep.Size.Magnitude + part.Size.Magnitude) / 2
					if (part.Position - keep.Position).Magnitude < reach
						and intersectsBox(keep.CFrame, keep.Size - Vector3.one * 0.2, part.CFrame, part.Size) then
						return true
					end
				end
			end
		end
	end
	return false
end

-- The server only lets players through and says the door is open (the Door model's Open
-- attribute); each client swings its two leaves open (DoorController).
local function setDoorOpen(room: Model, open: boolean)
	local panel = getPanel(room)
	panel.CanCollide = not open
	;(room:FindFirstChild("Door") :: Model):SetAttribute("Open", open)
	getPrompt(room).Enabled = false
end

-- Nothing lies beyond this doorway: the first room of a run, or the oldest one left.
local function sealEntrance(room: Model)
	if room:FindFirstChild("EntrancePlug") then
		return
	end
	local entrance = room.PrimaryPart :: BasePart
	local panel = getPanel(room)
	local plug = Instance.new("Part")
	plug.Name = "EntrancePlug"
	plug.Anchored = true
	plug.Material = panel.Material
	plug.Color = panel.Color
	plug.Size = Vector3.new(entrance.Size.X, entrance.Size.Y, 1)
	plug.CFrame = entrance.CFrame * CFrame.new(0, 0, -0.5)
	plug.Parent = room
end

local onDoorTriggered: (run: Run, index: number, player: Player) -> ()
local isDeadEnd: (run: Run, index: number) -> boolean

-- Returns false when no room type fits; the caller retries on the next door press.
local function generateNext(run: Run): boolean
	local state = getState(run)
	local index = state.lastGenerated + 1
	local previous = state.rooms[state.lastGenerated]
	local target: CFrame = if previous then getExit(previous).CFrame else state.startCFrame

	-- The tutorial's run has its rooms written down.
	local fixedName = if run.tutorial then TutorialConfig.Rooms[index] else Revamp.FeatureAt(index)
	local fixed = if fixedName then templatesByName[fixedName] else nil
	-- If none of the due recording gaps fit, use an ordinary room and keep the gap due.
	for pass = 1, 3 do
		-- A new player's first runs prefer rooms that can hold an EXIT (dropped on the last pass).
		local needsExit = Progression.RequiresExit(run, index) or (pass < 3 and Assist.DenseExits(run, index))
		local candidates = if fixed then { fixed } else getCandidates(run, state, index, pass == 1, needsExit, pass == 3)
		-- Balanced selection may try several less-used large rooms before a smaller one fits.
		-- Exhaust the eligible alternatives once before relaxing variety or failing generation.
		for _ = 1, math.max(Config.MaxPlacementAttempts, #candidates) do
			if #candidates == 0 then
				break
			end
			local template = takeWeighted(state, candidates)
			local room = template:Clone()
			room:PivotTo(target)

			if overlapsExistingRooms(state, room) then
				room:Destroy()
			else
				room.Name = `Room_{index}`
				room:SetAttribute("RoomIndex", index)
				room:SetAttribute("Template", template.Name)
				room:SetAttribute("SourceDistrict", EndlessRules.SourceDistrict(template))
				if template:GetAttribute("Unique") == true then
					state.usedUnique[template.Name] = true
				end
				state.lastWasUnique = template:GetAttribute("Unique") == true
				if template:GetAttribute("Unrecorded") == true then
					state.lastUnrecorded = index
					state.nextUnrecorded = index + state.rng:NextInteger(5, 6)
				end
				if template:GetAttribute("EscapeGimmick") ~= nil then
					state.lastGimmick = index
					local district = Revamp.DistrictIndex(index)
					state.gimmicks[district] = (state.gimmicks[district] or 0) + 1
				end
				state.usedCount[template.Name] = (state.usedCount[template.Name] or 0) + 1
				if not run.tutorial then
					RoomArt.Apply(room, index, run.seed)
					MainTerminalDressing.Strip(room)
				end
				if previous and not run.tutorial then RoomArt.SetDestination(previous, room) end
				-- Belts carry players along their own axis, which turned with the room.
				for _, belt in room:GetDescendants() do
					local dir = belt:GetAttribute("BeltDirection")
					if belt:IsA("BasePart") and typeof(dir) == "Vector3" then
						belt.AssemblyLinearVelocity = belt.CFrame:VectorToWorldSpace(dir) * ((belt:GetAttribute("BeltSpeed") :: number?) or 0)
					end
				end
				local prompt = getPrompt(room)
				-- No line of sight: on phones the camera sits behind the player, and its ray to the door's
				-- centre hits the frame, so the prompt never showed. Only the current door's is on anyway.
				prompt.RequiresLineOfSight = false
				-- Doors open on their own as players come up to them (Start); the prompt stays (others
				-- read it as "the current door") but is not drawn.
				prompt.Style = Enum.ProximityPromptStyle.Custom
				prompt.Enabled = index == state.currentDoor and not isDeadEnd(run, index)
				local openSound = Instance.new("Sound")
				openSound.Name = "OpenSound"
				openSound.SoundId = Config.DoorOpenSoundId
				openSound.Volume = Config.DoorOpenVolume
				openSound.RollOffMaxDistance = Config.DoorOpenRollOffMax
				openSound.Parent = getPanel(room)
				prompt.Triggered:Connect(function(player: Player)
					onDoorTriggered(run, index, player)
				end)
				-- A tap or click anywhere on the door does the same (on phones the prompt's button
				-- is small); it is live only while the prompt is, and checked the same way.
				local click = Instance.new("ClickDetector")
				click.MaxActivationDistance = if prompt.Enabled then Config.DoorMaxDistance else 0
				prompt:GetPropertyChangedSignal("Enabled"):Connect(function()
					click.MaxActivationDistance = if prompt.Enabled then Config.DoorMaxDistance else 0
				end)
				click.MouseClick:Connect(function(player: Player)
					onDoorTriggered(run, index, player)
				end)
				click.Parent = room:FindFirstChild("Door")
				spawnProps(state, room)
				if index == run.startGate then
					sealEntrance(room)
				end
				for _, callback in roomGeneratedCallbacks do
					callback(room, index, run)
				end
				room:SetAttribute("UsableSeatCount", SeatAvailability.Count(room))
				room.Parent = run.rooms
				-- Now that everything added on generation is there and the room stands in the world.
				MainTerminalDressing.ResolveOverlaps(room)
				spawnRugs(run, room, index)
				-- Only the terminal above ground has windows onto the tarmac. Below it (the baggage halls
				-- and on) the rooms go down through the tarmac's level: a run that starts there would
				-- show it as a black floor floating across the room (players saw it at gate 11).
				if Revamp.DistrictIndex(index) == 1 then
					ensureTarmac(run, target.Position)
				end

				state.rooms[index] = room
				local center, size = room:GetBoundingBox()
				room:SetAttribute("RoomBoundsCFrame", center)
				room:SetAttribute("RoomBoundsSize", size)
				state.roomBounds[index] = { center = center, half = size / 2 }
				state.lastGenerated = index
				local turn = getTurn(template)
				if turn ~= 0 then
					state.lastTurn = turn
				end
				state.lastRoomType = template:GetAttribute("RoomType") :: string
				table.insert(state.recentModels, 1, template.Name)
				state.recentModels[Config.RepeatWindow + 1] = nil
				return true
			end
		end
	end

	warn(`[RoomService] run {run.id}: no room type fits at index {index}`)
	return false
end

-- The tutorial's last room: its door stays shut, and nothing is generated past it.
isDeadEnd = function(run: Run, index: number): boolean
	return run.tutorial and index >= #TutorialConfig.Rooms
end

local function generateUpTo(run: Run, index: number)
	if run.tutorial then
		index = math.min(index, #TutorialConfig.Rooms)
	end
	while getState(run).lastGenerated < index do
		if not generateNext(run) then
			return
		end
	end
end

local function deleteBefore(state: RoomState, index: number)
	for roomIndex, room in state.rooms do
		if roomIndex < index then
			room:Destroy()
			state.rooms[roomIndex] = nil
			state.roomBounds[roomIndex] = nil
			state.doorOpen[roomIndex] = nil
		end
	end
end

-- Bounding boxes of neighbours overlap slightly; the older room wins, so nobody counts as past a door too early.
local function findRoomAt(state: RoomState, position: Vector3): number?
	local found: number? = nil
	for index, bounds in state.roomBounds do
		local localPosition = bounds.center:PointToObjectSpace(position)
		local inside = math.abs(localPosition.X) <= bounds.half.X
			and math.abs(localPosition.Y) <= bounds.half.Y
			and math.abs(localPosition.Z) <= bounds.half.Z
		if inside and (not found or index < found) then
			found = index
		end
	end
	return found
end

-- The room furthest back that holds one of the run's players. Between rooms a player keeps the last
-- known one, and a player who has not been seen in a room yet counts as being at the start.
local function getLowestOccupiedRoom(run: Run): number
	local state = getState(run)
	local lowest = state.currentDoor
	for player in state.lastKnownRoom do
		if not table.find(run.players, player) then
			state.lastKnownRoom[player] = nil
		end
	end
	for _, player in run.players do
		-- The rescue body pins its room for at most one minute. Afterwards spectating pins nothing.
		if player:GetAttribute("Spectating") == true and player:GetAttribute("CoopReviveOpen") ~= true then
			state.lastKnownRoom[player] = nil
			continue
		end
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local index = if root then findRoomAt(state, root.Position) else nil
		if index then
			state.lastKnownRoom[player] = index
		elseif not state.lastKnownRoom[player] and state.rooms[run.startGate] then
			state.lastKnownRoom[player] = run.startGate
		end
		local known = state.lastKnownRoom[player]
		if known and state.rooms[known] and known < lowest then
			lowest = known
		end
		-- How deep this player has got (ReachedGate, for their Miles and records): the room they
		-- are in counts as passed once its door is open, as the run's Gate does for whoever opens it.
		if known and table.find(run.players, player) and player:GetAttribute("Downed") ~= true then
			local reach = math.min(state.currentDoor, known + 1)
			if reach > ((player:GetAttribute("ReachedGate") :: number?) or 0) then
				player:SetAttribute("ReachedGate", reach)
			end
		end
	end
	return lowest
end

-- Doors behind the group close only once nobody is left behind them, and occupied rooms are never deleted.
local function syncRooms(run: Run)
	local state = getState(run)
	local lastOpened = state.currentDoor - 1
	local lowest = getLowestOccupiedRoom(run)
	deleteBefore(state, math.min(lastOpened - Config.KeepBehind, lowest))

	local oldest = math.huge
	for index, room in state.rooms do
		oldest = math.min(oldest, index)
		if index < state.currentDoor then
			local open = index == lastOpened or index >= lowest
			if state.doorOpen[index] ~= open then
				state.doorOpen[index] = open
				setDoorOpen(room, open)
			end
		end
	end
	if state.rooms[oldest] then
		sealEntrance(state.rooms[oldest])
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

onDoorTriggered = function(run: Run, index: number, player: Player)
	local state = getState(run)
	local room = state.rooms[index]
	if
		run.ended
		or state.doorsLocked
		or not table.find(run.players, player)
		or player:GetAttribute("CoopDowned") == true
		or index ~= state.currentDoor
		or not room
		or not isPlayerNearDoor(player, room)
	then
		return
	end
	if doorGuard and not doorGuard(index, player, run) then
		return
	end
	if room:GetAttribute("RunChallenge") and room:GetAttribute("ChallengeCleared") ~= true then
		return
	end
	if room:GetAttribute("EscapeGimmick") and room:GetAttribute("GimmickCleared") ~= true then
		return
	end

	generateUpTo(run, index + Config.Lookahead)
	-- Never open onto nothing: the door stays closed until the next room exists.
	if not state.rooms[index + 1] then
		return
	end

	state.currentDoor = index + 1
	getPrompt(state.rooms[state.currentDoor]).Enabled = not isDeadEnd(run, state.currentDoor)
	local openSound = getPanel(room):FindFirstChild("OpenSound") :: Sound?
	if openSound then
		openSound:Play()
	end
	syncRooms(run)

	print(`[RoomService] run {run.id}: {player.Name} opened door {index}; generated up to {state.lastGenerated}`)

	for _, callback in doorOpenedCallbacks do
		callback(index, player, run)
	end
end

-- A run's first rooms. Called by RunService once every service has set up its state for the run.
function RoomService.GenerateInitial(run: Run)
	local overlapParams = OverlapParams.new()
	overlapParams.FilterType = Enum.RaycastFilterType.Include
	overlapParams.FilterDescendantsInstances = { run.rooms }
	run.data.Rooms = {
		rooms = {},
		roomBounds = {},
		doorOpen = {},
		lastKnownRoom = {},
		rng = Random.new(run.seed),
		overlapParams = overlapParams,
		startCFrame = run.origin * startOffset,
		tarmacCells = {},
		usedUnique = {},
		lastWasUnique = false,
		nextUnrecorded = 51 + Random.new(run.seed + 9412):NextInteger(4, 5),
		lastUnrecorded = -math.huge,
		lastGimmick = -math.huge,
		gimmicks = {},
		usedCount = {},
		rareDrawn = {},
		lastGenerated = run.startGate - 1,
		currentDoor = run.startGate,
		lastTurn = 0,
		recentModels = {},
		lastRoomType = nil,
		doorsLocked = false,
	} :: RoomState
	activeRuns[run] = true
	generateUpTo(run, run.startGate + Config.InitialCount - 1)
	assert(getState(run).rooms[run.startGate], `RoomService could not place first room of run {run.id}`)
	print(`[RoomService] run {run.id}: generated rooms {run.startGate}..{getState(run).lastGenerated}`)
end

-- Studio testing only (Debug/RunTester): rooms ahead without anyone opening doors.
function RoomService.GenerateUpTo(run: Run, index: number)
	generateUpTo(run, index)
end

function RoomService.DebugOpenDoor(run: Run, player: Player): boolean
	assert(game:GetService("RunService"):IsStudio(), "Studio only")
	local index = getState(run).currentDoor
	onDoorTriggered(run, index, player)
	return getState(run).currentDoor > index
end

function RoomService.DebugAdvanceDetached(run: Run, index: number): boolean
	assert(game:GetService("RunService"):IsStudio() and #run.players == 0, "Detached Studio runs only")
	local state = getState(run)
	generateUpTo(run, index + Config.Lookahead)
	if not state.rooms[index] or state.lastGenerated < index + Config.Lookahead then return false end
	state.currentDoor = index
	syncRooms(run)
	return true
end

-- The deepest gate this player has reached in their run, brought up to date now.
function RoomService.GetReachedGate(run: Run, player: Player): number
	if run.data.Rooms then
		getLowestOccupiedRoom(run)
	end
	return (player:GetAttribute("ReachedGate") :: number?) or run.startGate
end

function RoomService.GetCurrentDoor(run: Run): number
	return getState(run).currentDoor
end

function RoomService.GetRoom(run: Run, index: number): Model?
	local state = run.data.Rooms :: RoomState?
	return state and state.rooms[index]
end

function RoomService.GetRoomAt(run: Run, position: Vector3): Model?
	local state = getState(run)
	local index = findRoomAt(state, position)
	return if index then state.rooms[index] else nil
end

-- Current physical depth, including a wing's entrance; never use BEST/ReachedGate for ordering.
function RoomService.GetPlayerRoomIndex(run: Run, player: Player): number?
	local state = getState(run)
	local wing = player:GetAttribute("InWing") :: number?
	if wing then return wing end
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	return (if root then findRoomAt(state, root.Position) else nil) or state.lastKnownRoom[player]
end

-- Asked before a door opens; returning false keeps it shut.
function RoomService.SetDoorGuard(guard: (index: number, player: Player, run: Run) -> boolean)
	doorGuard = guard
end

function RoomService.OnDoorOpened(callback: (index: number, player: Player, run: Run) -> ())
	table.insert(doorOpenedCallbacks, callback)
end

-- Runs before the room is parented to Workspace.
function RoomService.OnRoomGenerated(callback: (room: Model, index: number, run: Run) -> ())
	table.insert(roomGeneratedCallbacks, callback)
end

function RoomService.Sync(run: Run)
	syncRooms(run)
end

-- The current door can no longer be opened.
function RoomService.LockDoors(run: Run)
	local state = getState(run)
	state.doorsLocked = true
	local room = state.rooms[state.currentDoor]
	if room then
		getPrompt(room).Enabled = false
	end
end

function RoomService.Init()
	propsRoot = ServerStorage:WaitForChild("Props") :: Folder
	RoomLayout.FixProps(propsRoot)
	local folder = ServerStorage:WaitForChild("Rooms") :: Folder
	RoomTemplates.Build(folder)
	-- Hand-built rooms (Server/Rooms): every module there except the kit and palette is one room.
	for _, module in (script.Parent.Parent:WaitForChild("Rooms") :: Folder):GetChildren() do
		if module:IsA("ModuleScript") and module.Name ~= "RoomKit" and module.Name ~= "Palette" then
			-- One broken room must not take the server down with it.
			local ok, err = pcall(function()
				(require(module) :: any).Build()
			end)
			if not ok then
				warn(`[RoomService] room {module.Name} failed to build: {err}`)
			end
		end
	end
	for _, child in folder:GetChildren() do
		-- Duplicate instances with the same name must not multiply a room's selection chance.
		if child:IsA("Model") and not templatesByName[child.Name] then
			-- Live model sync may recreate marker parts after reference properties are applied.
			-- Bind the authored ward's markers explicitly; its geometry stays in the model asset.
			if child:GetAttribute("Districts") == "3" or child:GetAttribute("Districts") == "4" then
				child.PrimaryPart = child:FindFirstChild("Entrance") :: BasePart?
				local door = child:FindFirstChild("Door") :: Model?
				if door then door.PrimaryPart = door:FindFirstChild("Panel") :: BasePart? end
				for _, rotor in child:GetDescendants() do
					if rotor:IsA("Model") and rotor.Name == "FanRotor" then
						rotor.PrimaryPart = rotor:FindFirstChild("Spindle") :: BasePart?
					end
				end
			end
			validateTemplate(child)
			RoomLayout.Apply(child)
			-- Supply seats independently of room selection, preserving room variety.
			SeatAvailability.EnsureMinimum(child, math.ceil(SeatConfig.MinimumPerThreeRooms / 3))
			child:SetAttribute("UsableSeatCount", SeatAvailability.Count(child))
			table.insert(templates, child)
			templatesByName[child.Name] = child
		end
	end
	assert(#templates > 0, "ServerStorage/Rooms has no room models")
	if game:GetService("RunService"):IsStudio() then
		for _, template in templates do
			local floating = SpawnCheck.Check(template)
			if #floating > 0 then
				warn(`[SpawnCheck] {template.Name}: points rest on nothing: {table.concat(floating, ", ")}`)
			end
			-- Only the hand-built rooms are held to it; the old ones were made around their doors.
			if template:GetAttribute("Districts") ~= nil then
				local inSwing = SpawnCheck.CheckDoorway(template)
				if #inSwing > 0 then
					warn(`[SpawnCheck] {template.Name}: in the door's swing: {table.concat(inSwing, ", ")}`)
				end
				local blocking = SpawnCheck.CheckExit(template)
				if #blocking > 0 then
					warn(`[SpawnCheck] {template.Name}: blocks the way to the exit: {table.concat(blocking, ", ")}`)
				end
				local stretched = SpawnCheck.CheckSigns(template)
				if #stretched > 0 then
					warn(`[SpawnCheck] {template.Name}: {#stretched} stretched signs, e.g. {table.concat(stretched, ", ", 1, math.min(#stretched, 4))}`)
				end
			end
		end
	end
	-- GetChildren order is not guaranteed, and the seed must reproduce the same run.
	table.sort(templates, byName)
	-- The Entrance sits at mid-door height, so its size puts the first floor at the configured level.
	startOffset = Config.StartCFrame * CFrame.new(0, (templates[1].PrimaryPart :: BasePart).Size.Y / 2, 0)
end

-- The current door of a run opens by itself for a player who comes up to it (onDoorTriggered does
-- every check, as for its prompt).
local function autoOpenDoors()
	for run in activeRuns do
		if run.ended or not run.data.Rooms then continue end
		local state = getState(run)
		local index = state.currentDoor
		local room = state.rooms[index]
		if not room or state.doorsLocked or isDeadEnd(run, index) then continue end
		local panel = getPanel(room)
		for _, player in table.clone(run.players) do
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if root and player:GetAttribute("Spectating") ~= true and player:GetAttribute("Hidden") ~= true
				and (root.Position - panel.Position).Magnitude <= Config.DoorAutoOpenDistance then
				onDoorTriggered(run, index, player)
				if state.currentDoor ~= index then break end
			end
		end
	end
end

function RoomService.Start()
	Players.PlayerRemoving:Connect(function(player: Player)
		for run in activeRuns do
			getState(run).lastKnownRoom[player] = nil
		end
	end)
	task.spawn(function()
		while true do
			task.wait(Config.DoorAutoOpenInterval)
			local ok, failure = pcall(autoOpenDoors)
			if not ok then warn(`[RoomService] auto-open: {failure}`) end
		end
	end)
	task.spawn(function()
		while true do
			task.wait(Config.SyncInterval)
			for run in activeRuns do
				if run.ended then
					activeRuns[run] = nil
				else
					syncRooms(run)
				end
			end
		end
	end)
end

return RoomService

