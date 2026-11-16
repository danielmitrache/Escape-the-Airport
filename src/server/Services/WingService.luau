--!strict
-- Dark wings: an optional detour behind a side door in some rooms. A wing stands far from the
-- route, below its run, so it can never collide with it, and a black screen hides the trip there
-- and back. The server tracks who is in which wing on the Player's InWing attribute (the room's
-- index within the player's run). Every run draws its own wings (run.data.Wings).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Progression = require(Shared.TerminalProgression)
local Revamp = require(Shared.RunRevamp)
local Config = (require(Shared:WaitForChild("Config") :: ModuleScript) :: any).Wing
local EndlessConfig = (require(Shared.Config) :: any).Endless
local Services = script.Parent
local RoomService = require(Services:WaitForChild("RoomService") :: ModuleScript) :: any
local RunService = require(Services:WaitForChild("RunService") :: ModuleScript) :: any
local ItemService = require(Services:WaitForChild("ItemService") :: ModuleScript) :: any
local CleanerService = require(Services:WaitForChild("CleanerService") :: ModuleScript) :: any
local KeycardService = require(Services:WaitForChild("KeycardService") :: ModuleScript) :: any
local SuitcaseService = require(Services:WaitForChild("SuitcaseService") :: ModuleScript) :: any
local MimicService = require(Services:WaitForChild("MimicService") :: ModuleScript) :: any
local MimicRoom = require(Services.Parent.Rooms.MimicWing)
local LabRoom = require(Services.Parent.Rooms.SealedLab)
local LabService = require(Services:WaitForChild("LabService") :: ModuleScript) :: any
local LabConfig = (require(Shared:WaitForChild("Config") :: ModuleScript) :: any).Lab
local Departures = (require(Shared:WaitForChild("Config") :: ModuleScript) :: any).Terminals.Departures
local Teleport = require(Services.Parent:WaitForChild("Util"):WaitForChild("Teleport") :: ModuleScript) :: any
local WardFixes = require(Services.Parent:WaitForChild("Util"):WaitForChild("WardFixes") :: ModuleScript) :: any
local DoorPlacement = require(Services.Parent.Util.DoorPlacement)

type Bounds = { center: CFrame, half: Vector3 }

type WingState = {
	bagRng: Random,
	variantRng: Random,
	redBalls: number,
	blackBalls: number,
	-- Rooms that could have had a wing and had none, since the last one.
	misses: number,
	bounds: { [number]: Bounds },
	-- The ward's wings (district 3), planned when the run reaches it: the gate from which each is due
	-- and whether it is a Sealed Lab (else a Cleaner wing), in order. Built ones are removed.
	wardPlan: { { gate: number, lab: boolean } }?,
	labs: number,
	cleaners: number,
}

local WingService = {}

local doorPrefab: Model
local variants: { Model } = {}
local inTransition: { [Player]: boolean } = {}
-- Studio QA: the same trips the door prompts make (DebugEnter / DebugLeave).
local debugTrips: { [Model]: { enter: (Player) -> (), leave: (Player) -> boolean } } = {}

-- The bag's odds, plus Config.Wing.PityPerMiss for every room that could have had a wing and had
-- none since the last one: the longer without, the likelier.
local function drawBall(state: WingState): boolean
	if state.redBalls + state.blackBalls == 0 then
		state.redBalls = Config.BagRedBalls
		state.blackBalls = Config.BagBlackBalls
	end
	local chance = state.redBalls / (state.redBalls + state.blackBalls) + state.misses * Config.PityPerMiss
	if state.bagRng:NextNumber() < chance then
		state.redBalls = math.max(0, state.redBalls - 1)
		state.misses = 0
		return true
	end
	if state.blackBalls > 0 then
		state.blackBalls -= 1
	else
		state.redBalls -= 1
	end
	state.misses += 1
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

local function isInReach(player: Player, part: BasePart): boolean
	local root = getAliveRoot(player)
	return root ~= nil and (root.Position - part.Position).Magnitude <= Config.MaxDistance
end

local function isBusy(player: Player): boolean
	return inTransition[player] == true or RunService.IsInTransition(player) or player:GetAttribute("CoopDowned") == true
end

local function travel(player: Player, run, destination: CFrame, wingIndex: number?)
	inTransition[player] = true
	player:SetAttribute("ExitBlackout", true)
	task.wait(Config.FadeSeconds)
	local character = player.Character
	-- The run may have ended meanwhile (fainting while the screen was black).
	if character and player.Parent and getAliveRoot(player) and RunService.GetRun(player) == run then
		local wing = if wingIndex then run.wings:FindFirstChild(`Wing_{wingIndex}`) else nil
		local mimic = wing and wing:GetAttribute("Mimic") == true
		-- Recheck after the fade: the hold can expire while its entry prompt is being held.
		if not mimic or MimicService.EnterWing(player, wing) then
			if not mimic then MimicService.LeaveWing(player) end
			Teleport.To(character, destination)
			player:SetAttribute("InWing", wingIndex)
			-- The Sealed Lab seals behind the first one in and starts its purge.
			if wing and wing:GetAttribute("Lab") == true then
				LabService.EnterWing(player, wing)
			end
		end
	end
	task.wait(Config.BlackSeconds)
	if player.Parent and not RunService.IsInTransition(player) then
		player:SetAttribute("ExitBlackout", false)
	end
	inTransition[player] = nil
end

-- A ceiling bay (CeilingVoid) sits above the ceiling with nothing round its sides, and the night
-- sky showed through the gap. Four walls close it, from the ceiling up to the bay's lid.
local function closeCeilingVoids(wing: Model)
	local ceilingTop = -math.huge
	for _, part in wing:GetDescendants() do
		if part:IsA("BasePart") and part.Name == "CeilingSegment" then
			ceilingTop = math.max(ceilingTop, part.Position.Y + part.Size.Y / 2)
		end
	end
	for _, void in wing:GetDescendants() do
		if void:IsA("BasePart") and void.Name == "CeilingVoid" and ceilingTop > -math.huge then
			local bottom, top = ceilingTop - 0.1, void.Position.Y - void.Size.Y / 2 + 0.1
			if top > bottom then
				local lo, hi = void.Position - void.Size / 2, void.Position + void.Size / 2
				local y = (top + bottom) / 2
				for _, wall in {
					{ Vector3.new(void.Size.X + 2, top - bottom, 1), Vector3.new(void.Position.X, y, lo.Z - 0.5) },
					{ Vector3.new(void.Size.X + 2, top - bottom, 1), Vector3.new(void.Position.X, y, hi.Z + 0.5) },
					{ Vector3.new(1, top - bottom, void.Size.Z), Vector3.new(lo.X - 0.5, y, void.Position.Z) },
					{ Vector3.new(1, top - bottom, void.Size.Z), Vector3.new(hi.X + 0.5, y, void.Position.Z) },
				} do
					local part = Instance.new("Part")
					part.Name = "CeilingVoidWall"
					part.Size, part.CFrame = wall[1], CFrame.new(wall[2])
					part.Anchored, part.CanCollide, part.CanTouch = true, false, false
					part.Color, part.Material = void.Color, void.Material
					part.TopSurface, part.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
					part.Parent = void.Parent
				end
			end
		end
	end
end

local function buildWing(room: Model, index: number, point: Attachment, run, wardLab: boolean?)
	local state: WingState = run.data.Wings
	-- In the baggage halls every other wing is the unclaimed hold (Wing_Mimic); elsewhere only the
	-- old dark wings, with The Cleaner.
	-- In the inspection ward, the Sealed Lab (Wing_Lab) or a Cleaner wing, as the ward plan says.
	local pool: { Model } = {}
	local mimics: { Model } = {}
	local labsPool: { Model } = {}
	for _, v in variants do
		if v:GetAttribute("Mimic") == true then
			table.insert(mimics, v)
		elseif v:GetAttribute("Lab") == true then
			table.insert(labsPool, v)
		else
			table.insert(pool, v)
		end
	end
	local source = if Revamp.DistrictIndex(index) == 5 then room:GetAttribute("SourceDistrict") else Revamp.DistrictIndex(index)
	if source == 2 and #mimics > 0 and state.variantRng:NextNumber() < 0.5 then
		pool = mimics
	end
	if Revamp.DistrictIndex(index) == 5 and source == 3 and #labsPool > 0 and state.variantRng:NextNumber() < 0.5 then
		pool = labsPool
	end
	if wardLab ~= nil then
		if wardLab and #labsPool > 0 then
			pool = labsPool
			state.labs += 1
		else
			state.cleaners += 1
		end
	end
	local template = pool[state.variantRng:NextInteger(1, #pool)]
	local isMimic = template:GetAttribute("Mimic") == true
	local isLab = template:GetAttribute("Lab") == true
	local wing = template:Clone()
	wing.Name = `Wing_{index}`
	wing:SetAttribute("Template", template.Name)
	wing:SetAttribute("WingIndex", index)
	-- Built only once a template has none of its own (a saved place may already have them).
	if not wing:FindFirstChild("CeilingVoidWall", true) then
		closeCeilingVoids(wing)
	end
	wing:PivotTo(run.origin * CFrame.new(Config.OriginX + index * Config.Spacing, Config.OriginY, Config.OriginZ))

	local center, size = wing:GetBoundingBox()
	wing:SetAttribute("BoundsCenter", center.Position)
	wing:SetAttribute("BoundsSize", size)
	state.bounds[index] = { center = center, half = size / 2 }

	local floor = (wing:FindFirstChild("Geometry") :: Folder):FindFirstChild("Floor") :: BasePart
	local drip = Instance.new("Sound")
	drip.Name = "Drip"
	drip.SoundId = Config.DripSoundId
	drip.Volume = Config.DripVolume
	drip.Looped = true
	drip.RollOffMaxDistance = Config.DripRollOffMax
	drip.Parent = floor
	drip:Play()

	ItemService.PlaceWingItems(wing, run)
	KeycardService.PlaceWingMasterKey(wing)
	if isMimic then
		-- No Cleaner here: the danger is the bags themselves.
		MimicService.SetupWing(wing, index, run)
	elseif isLab then
		-- No Cleaner either: the gas and the valves (LabService places its own prize).
		LabService.SetupWing(wing, index, run)
	else
		SuitcaseService.PlaceWingSuitcase(wing, index, run)
		CleanerService.SetupWing(wing, index, run)
	end

	local arrival = (wing:GetPivot() * CFrame.new(0, Config.ArrivalHeight, 0))
	local returnDoor = wing:FindFirstChild("ReturnDoor") :: Model
	local returnPanel = returnDoor.PrimaryPart :: BasePart
	local leavePrompt = returnPanel:FindFirstChildOfClass("ProximityPrompt") :: ProximityPrompt

	WardFixes.ClearDoorway(room, point.WorldCFrame)
	local door = doorPrefab:Clone()
	if isMimic then MimicRoom.StyleDoor(door) end
	if isLab then LabRoom.StyleDoor(door) end
	door:PivotTo(point.WorldCFrame)
	local panel = door.PrimaryPart :: BasePart
	local enterPrompt = panel:FindFirstChildOfClass("ProximityPrompt") :: ProximityPrompt
	door.Parent = room
	local buzz = (door:FindFirstChild("Lamp") :: BasePart):FindFirstChild("Buzz") :: Sound
	buzz:Play()
	if isMimic then
		buzz.Volume = 0
		wing:GetAttributeChangedSignal("EvacuationExpired"):Connect(function()
			if wing:GetAttribute("EvacuationExpired") == true then
				enterPrompt.Enabled = false
				enterPrompt.ObjectText = "Unclaimed hold · sealed"
			end
		end)
	end

	debugTrips[wing] = {
		enter = function(player: Player) travel(player, run, arrival, index) end,
		leave = function(player: Player): boolean
			if isLab and LabService.IsSealed(wing) then return false end
			local outside = point.WorldCFrame * CFrame.new(0, Config.ArrivalHeight, -Config.ReturnDistance)
			travel(player, run, CFrame.lookAt(outside.Position, outside.Position + outside.LookVector), nil)
			return true
		end,
	}
	enterPrompt.Triggered:Connect(function(player: Player)
		if isBusy(player) or run.ended or RunService.GetRun(player) ~= run or not isInReach(player, panel) then
			return
		end
		if isMimic and not MimicService.CanEnterWing(wing) then return end
		local humanoid = (player.Character :: Model):FindFirstChildOfClass("Humanoid") :: Humanoid
		if not humanoid.SeatPart then
			travel(player, run, arrival, index)
		end
	end)
	leavePrompt.Triggered:Connect(function(player: Player)
		local inThisWing = RunService.GetRun(player) == run and player:GetAttribute("InWing") == index
		if isBusy(player) or not inThisWing or not isInReach(player, returnPanel)
			or (isLab and LabService.IsSealed(wing)) then
			return
		end
		local outside = point.WorldCFrame * CFrame.new(0, Config.ArrivalHeight, -Config.ReturnDistance)
		travel(player, run, CFrame.lookAt(outside.Position, outside.Position + outside.LookVector), nil)
	end)

	wing.Parent = run.wings
	room.Destroying:Connect(function()
		state.bounds[index] = nil
		debugTrips[wing] = nil
		if not isMimic and not isLab then
			CleanerService.RemoveWing(wing)
		end
		wing:Destroy()
	end)
end

-- The ward's wings for this run: LabConfig.WardLabs Sealed Labs and LabConfig.WardCleaners Cleaner
-- wings, shuffled, one due in each equal stretch of the district (from LabConfig.WardFirstGate rooms
-- in to LabConfig.WardLastMargin before its end), so the first one comes early.
local function planWard(run, index: number): { { gate: number, lab: boolean } }
	local rng = Random.new(run.seed + 13)
	local start = Revamp.District(index).StartGate
	local nextDistrict = Departures[Revamp.DistrictIndex(index) + 1]
	local last = if nextDistrict then nextDistrict.StartGate - 1 else start + 24
	local kinds: { boolean } = {}
	for _ = 1, rng:NextInteger(LabConfig.WardLabs[1], LabConfig.WardLabs[2]) do
		table.insert(kinds, true)
	end
	for _ = 1, LabConfig.WardCleaners do
		table.insert(kinds, false)
	end
	for i = #kinds, 2, -1 do
		local j = rng:NextInteger(1, i)
		kinds[i], kinds[j] = kinds[j], kinds[i]
	end
	local first, final = start + LabConfig.WardFirstGate, last - LabConfig.WardLastMargin
	local stretch = (final - first + 1) / #kinds
	local plan = {}
	for i, lab in kinds do
		local from = first + (i - 1) * stretch
		table.insert(plan, { gate = math.floor(from + rng:NextNumber() * stretch * 0.5), lab = lab })
	end
	return plan
end

-- A room may have several wing-door spots (WingDoor, WingDoor2...): one is picked.
local function pickPoint(room: Model, state: WingState): Attachment?
	local points = DoorPlacement.Points(room, "WingDoor", true)
	if #points <= 1 then
		return points[1]
	end
	table.sort(points, function(a, b) return a.Name < b.Name end)
	return points[state.variantRng:NextInteger(1, #points)]
end

local function onRoomGenerated(room: Model, index: number, run)
	if Progression.IsArrival(run, index) or Revamp.ChallengeAt(index) then return end
	if run.tutorial or index < Config.MinRoomIndex then
		return
	end
	local state: WingState = run.data.Wings
	if Revamp.DistrictIndex(index) == 5 then
		local point = pickPoint(room, state)
		if point and not room:GetAttribute("RunChallenge") and state.bagRng:NextNumber() < EndlessConfig.WingChance then
			buildWing(room, index, point, run)
		end
		return
	end
	if Revamp.DistrictIndex(index) == 3 then
		-- The ward has only its planned wings: exactly WardCleaners Cleaner wings and WardLabs labs.
		-- One that is due waits for the next room with a spot.
		state.wardPlan = state.wardPlan or planWard(run, index)
		local plan = state.wardPlan :: { { gate: number, lab: boolean } }
		local due = plan[1]
		if due and index >= due.gate then
			local point = pickPoint(room, state)
			if point then
				table.remove(plan, 1)
				buildWing(room, index, point, run, due.lab)
			end
		end
		return
	end
	local point = pickPoint(room, state)
	if point and drawBall(state) then
		buildWing(room, index, point, run)
	end
end

-- Whoever was carried out of a wing by something else (fainting, respawning) is out of it.
local function clearStrayPlayers()
	for _, player in Players:GetPlayers() do
		local index = player:GetAttribute("InWing") :: number?
		if index and not isBusy(player) then
			local run = RunService.GetRun(player)
			local root = getAliveRoot(player)
			local bounds = run and (run.data.Wings :: WingState).bounds[index]
			local inside = false
			if root and bounds then
				local offset = bounds.center:PointToObjectSpace(root.Position)
				inside = math.abs(offset.X) <= bounds.half.X
					and math.abs(offset.Y) <= bounds.half.Y
					and math.abs(offset.Z) <= bounds.half.Z
			end
			if not inside then
				player:SetAttribute("InWing", nil)
				MimicService.LeaveWing(player)
			end
		end
	end
end

function WingService.Init()
	doorPrefab = ServerStorage:WaitForChild("WingDoor") :: Model
	assert(doorPrefab.PrimaryPart, "WingDoor: missing PrimaryPart")
	for _, child in (ServerStorage:WaitForChild("Wings") :: Folder):GetChildren() do
		table.insert(variants, child :: Model)
	end
	assert(#variants > 0, "ServerStorage/Wings has no wing models")
	-- GetChildren order is not guaranteed, and the seed must reproduce the same run.
	table.sort(variants, function(a: Model, b: Model)
		return a.Name < b.Name
	end)

	RunService.OnRunCreated(function(run)
		-- Own streams: wings must not change which rooms a seed generates.
		run.data.Wings = {
			bagRng = Random.new(run.seed + 11),
			variantRng = Random.new(run.seed + 12),
			redBalls = 0,
			blackBalls = 0,
			misses = 0,
			bounds = {},
			labs = 0,
			cleaners = 0,
		} :: WingState
	end)
	RunService.OnPlayerLeftRun(function(_run, player: Player)
		if player.Parent then
			player:SetAttribute("InWing", nil)
		end
	end)
	RoomService.OnRoomGenerated(onRoomGenerated)
	Players.PlayerRemoving:Connect(function(player: Player)
		inTransition[player] = nil
	end)
end

function WingService.DebugEnter(player: Player, wing: Model)
	assert(game:GetService("RunService"):IsStudio(), "Studio only")
	local trip = debugTrips[wing]
	if trip then trip.enter(player) end
end

function WingService.DebugLeave(player: Player, wing: Model): boolean
	assert(game:GetService("RunService"):IsStudio(), "Studio only")
	local trip = debugTrips[wing]
	return trip ~= nil and trip.leave(player)
end

function WingService.Start()
	task.spawn(function()
		while true do
			task.wait(Config.CheckInterval)
			clearStrayPlayers()
		end
	end)
end

return WingService
