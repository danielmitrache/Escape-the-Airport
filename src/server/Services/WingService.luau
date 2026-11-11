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
local Services = script.Parent
local RoomService = require(Services:WaitForChild("RoomService") :: ModuleScript) :: any
local RunService = require(Services:WaitForChild("RunService") :: ModuleScript) :: any
local ItemService = require(Services:WaitForChild("ItemService") :: ModuleScript) :: any
local CleanerService = require(Services:WaitForChild("CleanerService") :: ModuleScript) :: any
local KeycardService = require(Services:WaitForChild("KeycardService") :: ModuleScript) :: any
local SuitcaseService = require(Services:WaitForChild("SuitcaseService") :: ModuleScript) :: any
local MimicService = require(Services:WaitForChild("MimicService") :: ModuleScript) :: any
local Teleport = require(Services.Parent:WaitForChild("Util"):WaitForChild("Teleport") :: ModuleScript) :: any

type Bounds = { center: CFrame, half: Vector3 }

type WingState = {
	bagRng: Random,
	variantRng: Random,
	redBalls: number,
	blackBalls: number,
	-- Rooms that could have had a wing and had none, since the last one.
	misses: number,
	bounds: { [number]: Bounds },
}

local WingService = {}

local doorPrefab: Model
local variants: { Model } = {}
local inTransition: { [Player]: boolean } = {}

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
	return inTransition[player] == true or RunService.IsInTransition(player)
end

local function travel(player: Player, run, destination: CFrame, wingIndex: number?)
	inTransition[player] = true
	player:SetAttribute("ExitBlackout", true)
	task.wait(Config.FadeSeconds)
	local character = player.Character
	-- The run may have ended meanwhile (fainting while the screen was black).
	if character and player.Parent and getAliveRoot(player) and RunService.GetRun(player) == run then
		Teleport.To(character, destination)
		player:SetAttribute("InWing", wingIndex)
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

local function buildWing(room: Model, index: number, point: Attachment, run)
	local state: WingState = run.data.Wings
	-- In the baggage halls every other wing is the unclaimed hold (Wing_Mimic); elsewhere only the
	-- old dark wings, with The Cleaner.
	local pool: { Model } = {}
	local mimics: { Model } = {}
	for _, v in variants do
		table.insert(if v:GetAttribute("Mimic") == true then mimics else pool, v)
	end
	if Revamp.DistrictIndex(index) == 2 and #mimics > 0 and state.variantRng:NextNumber() < 0.5 then
		pool = mimics
	end
	local template = pool[state.variantRng:NextInteger(1, #pool)]
	local isMimic = template:GetAttribute("Mimic") == true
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
	else
		SuitcaseService.PlaceWingSuitcase(wing, index, run)
		CleanerService.SetupWing(wing, index, run)
	end

	local arrival = (wing:GetPivot() * CFrame.new(0, Config.ArrivalHeight, 0))
	local returnDoor = wing:FindFirstChild("ReturnDoor") :: Model
	local returnPanel = returnDoor.PrimaryPart :: BasePart
	local leavePrompt = returnPanel:FindFirstChildOfClass("ProximityPrompt") :: ProximityPrompt

	local door = doorPrefab:Clone()
	door:PivotTo(point.WorldCFrame)
	local panel = door.PrimaryPart :: BasePart
	local enterPrompt = panel:FindFirstChildOfClass("ProximityPrompt") :: ProximityPrompt
	door.Parent = room
	local buzz = (door:FindFirstChild("Lamp") :: BasePart):FindFirstChild("Buzz") :: Sound
	buzz:Play()

	enterPrompt.Triggered:Connect(function(player: Player)
		if isBusy(player) or run.ended or RunService.GetRun(player) ~= run or not isInReach(player, panel) then
			return
		end
		local humanoid = (player.Character :: Model):FindFirstChildOfClass("Humanoid") :: Humanoid
		if not humanoid.SeatPart then
			travel(player, run, arrival, index)
		end
	end)
	leavePrompt.Triggered:Connect(function(player: Player)
		local inThisWing = RunService.GetRun(player) == run and player:GetAttribute("InWing") == index
		if isBusy(player) or not inThisWing or not isInReach(player, returnPanel) then
			return
		end
		local outside = point.WorldCFrame * CFrame.new(0, Config.ArrivalHeight, -Config.ReturnDistance)
		travel(player, run, CFrame.lookAt(outside.Position, outside.Position + outside.LookVector), nil)
	end)

	wing.Parent = run.wings
	room.Destroying:Connect(function()
		state.bounds[index] = nil
		if not isMimic then
			CleanerService.RemoveWing(wing)
		end
		wing:Destroy()
	end)
end

local function onRoomGenerated(room: Model, index: number, run)
	if Progression.IsArrival(run, index) or Revamp.ChallengeAt(index) then return end
	local point = (room:FindFirstChild("Spawns") :: Folder):FindFirstChild("WingDoor") :: Attachment?
	if point and not run.tutorial and index >= Config.MinRoomIndex and drawBall(run.data.Wings) then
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

function WingService.Start()
	task.spawn(function()
		while true do
			task.wait(Config.CheckInterval)
			clearStrayPlayers()
		end
	end)
end

return WingService
