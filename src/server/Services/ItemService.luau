--!strict
-- Items lying around in rooms: flashlight batteries on the Spawns/Item_* points,
-- and cold pizza slices on the pizza boxes. Each run rolls with its own streams (run.data.Items).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = (require(Shared:WaitForChild("Config") :: ModuleScript) :: any).BatteryPickup
local PizzaConfig = (require(Shared:WaitForChild("Config") :: ModuleScript) :: any).Pizza
local Services = script.Parent
local RoomService = require(Services:WaitForChild("RoomService") :: ModuleScript) :: any
local PowerService = require(Services:WaitForChild("PowerService") :: ModuleScript) :: any
local RunService = require(Services:WaitForChild("RunService") :: ModuleScript) :: any
local FlashlightService = require(Services:WaitForChild("FlashlightService") :: ModuleScript) :: any
local MalaiseService = require(Services:WaitForChild("MalaiseService") :: ModuleScript) :: any
local Feedback = require(Services.Parent:WaitForChild("Util"):WaitForChild("Feedback") :: ModuleScript) :: any
local Revamp = require(Shared:WaitForChild("RunRevamp") :: ModuleScript) :: any
local Departures = (require(Shared:WaitForChild("Config") :: ModuleScript) :: any).Terminals.Departures

local TAKE_PROMPT_NAME = "TakePrompt"

local ItemService = {}

local prefab: Model
local slicePrefab: Model

local function isInReach(player: Player, part: BasePart): boolean
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not humanoid or humanoid.Health <= 0 or not root then
		return false
	end
	return (root.Position - part.Position).Magnitude <= Config.MaxDistance
end

local function spawnBattery(room: Model, point: Attachment)
	local battery = prefab:Clone()
	battery:PivotTo(point.WorldCFrame)
	local part = battery.PrimaryPart :: BasePart
	local prompt = part:FindFirstChildOfClass("ProximityPrompt") :: ProximityPrompt
	prompt.Triggered:Connect(function(player: Player)
		if battery.Parent and isInReach(player, part) and FlashlightService.AddBattery(player, Config.Amount) then
			Feedback.Send(player, "Pickup", { item = "Battery", position = part.Position })
			battery:Destroy()
		end
	end)
	battery.Parent = room
end

local function byName(a: Instance, b: Instance): boolean
	return a.Name < b.Name
end

local function getCarriedPizza(player: Player): number
	return (player:GetAttribute("PizzaCount") :: number?) or 0
end

-- A slice is eaten on the spot (E) or taken for later (R), which the player eats with their own key.
local function spawnSlice(room: Model, position: Vector3, pizzaRng: Random)
	local slice = slicePrefab:Clone()
	slice:PivotTo(CFrame.new(position) * CFrame.Angles(0, pizzaRng:NextNumber() * 2 * math.pi, 0))
	local part = slice.PrimaryPart :: BasePart
	local eatPrompt = part:FindFirstChildOfClass("ProximityPrompt") :: ProximityPrompt
	eatPrompt.Triggered:Connect(function(player: Player)
		if slice.Parent and isInReach(player, part) and MalaiseService.Relieve(player, PizzaConfig.Relief) then
			Feedback.Send(player, "Pickup", { item = "PizzaEaten", position = part.Position })
			slice:Destroy()
		end
	end)

	local takePrompt = eatPrompt:Clone()
	takePrompt.Name = TAKE_PROMPT_NAME
	takePrompt.ActionText = "Take"
	takePrompt.KeyboardKeyCode = Enum.KeyCode.R
	takePrompt.GamepadKeyCode = Enum.KeyCode.ButtonY
	takePrompt.HoldDuration = 0.3
	-- Below the Eat prompt rather than on top of it.
	takePrompt.UIOffset = Vector2.new(0, 80)
	takePrompt.Parent = part
	takePrompt.Triggered:Connect(function(player: Player)
		local count = getCarriedPizza(player)
		if slice.Parent and isInReach(player, part) and count < PizzaConfig.MaxCarried then
			Feedback.Send(player, "Pickup", { item = "Pizza", position = part.Position })
			slice:Destroy()
			player:SetAttribute("PizzaCount", count + 1)
		end
	end)
	slice.Parent = room
end

local lastEaten: { [Player]: number } = {}

local function onEatPizza(player: Player)
	local now = os.clock()
	if now - (lastEaten[player] or 0) < PizzaConfig.EatCooldown then
		return
	end
	lastEaten[player] = now
	local count = getCarriedPizza(player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local blocked = player:GetAttribute("ExitBlackout") == true or not RunService.GetRun(player)
	if count <= 0 or not humanoid or humanoid.Health <= 0 or blocked then
		return
	end
	if MalaiseService.Relieve(player, PizzaConfig.Relief) then
		player:SetAttribute("PizzaCount", count - 1)
		Feedback.Send(player, "Pickup", { item = "PizzaEaten" })
	end
end

-- Malaise is per player, so slices scale with the run's players when the room is made.
local function getPlayerCount(run): number
	return math.clamp(#run.players, 1, PizzaConfig.MaxPlayers)
end

-- Several slices on one spot lie side by side around it.
local function spawnSlices(room: Model, position: Vector3, count: number, pizzaRng: Random)
	for i = 1, count do
		local offset = Vector3.zero
		if count > 1 then
			local angle = (i - 1) / count * 2 * math.pi
			offset = Vector3.new(math.cos(angle), 0, math.sin(angle)) * PizzaConfig.Spread
		end
		spawnSlice(room, position + offset, pizzaRng)
	end
end

-- Slices go on the top box of some of the pizza props the room already got: each prop rolls
-- once per player, so the expected number grows with the group.
-- The floor under the luck: at least PizzaConfig.MinPerDistrict pizza finds per district. A pizza
-- prop is forced to hold slices when the district has fallen behind an even pace towards that
-- (looking a couple of rooms ahead, since not every room has a pizza prop).
local function isBehindPace(run, index: number): boolean
	local district = Revamp.DistrictIndex(index)
	local start = Departures[district].StartGate
	local nextDeparture = Departures[district + 1]
	local length = if nextDeparture then nextDeparture.StartGate - start else 30
	local found = run.data.Items.pizzaFound[district] or 0
	local due = PizzaConfig.MinPerDistrict * math.min(1, (index - start + 1 + PizzaConfig.PaceLookahead) / length)
	return found < math.floor(due)
end

local function placeSlices(room: Model, run, index: number)
	local props = room:FindFirstChild("Props")
	if not props then
		return
	end
	local boxesByProp: { { BasePart } } = {}
	local children = props:GetChildren()
	table.sort(children, byName)
	for _, prop in children do
		local boxes: { BasePart } = {}
		for _, part in prop:GetChildren() do
			if part:IsA("BasePart") and part.Name == "PizzaBox" then
				table.insert(boxes, part)
			end
		end
		if #boxes > 0 then
			table.insert(boxesByProp, boxes)
		end
	end
	local players = getPlayerCount(run)
	local pizzaRng: Random = run.data.Items.pizzaRng
	for _, boxes in boxesByProp do
		local count = 0
		for _ = 1, players do
			if pizzaRng:NextNumber() < PizzaConfig.Chance then
				count += 1
			end
		end
		if isBehindPace(run, index) then
			count = math.max(count, players)
		end
		if count > 0 then
			local district = Revamp.DistrictIndex(index)
			local found = run.data.Items.pizzaFound
			found[district] = (found[district] or 0) + 1
			local top = boxes[1]
			for _, box in boxes do
				if box.Position.Y > top.Position.Y then
					top = box
				end
			end
			spawnSlices(room, top.Position + Vector3.new(0, top.Size.Y / 2, 0), count, pizzaRng)
		end
	end
end

-- A dark wing's reward: each of its points always holds what the point's Kind says,
-- a slice per player on a pizza point.
function ItemService.PlaceWingItems(wing: Model, run)
	local players = getPlayerCount(run)
	for _, point in (wing:FindFirstChild("Spawns") :: Folder):GetChildren() do
		if point:IsA("Attachment") then
			local kind = point:GetAttribute("Kind")
			if kind == "Battery" then
				spawnBattery(wing, point)
			elseif kind == "Pizza" then
				local position = point.WorldCFrame.Position - Vector3.new(0, PizzaConfig.PointHeight, 0)
				spawnSlices(wing, position, players, run.data.Items.pizzaRng)
			end
		end
	end
end

-- At most one battery per room, whatever the number of points. A keycard has priority on its point.
local function onRoomGenerated(room: Model, index: number, run)
	if run.tutorial then
		return
	end
	placeSlices(room, run, index)
	-- Battery_* points always get one: rooms that need light to be played (the mimic hold).
	for _, child in (room:FindFirstChild("Spawns") :: Folder):GetChildren() do
		if child:IsA("Attachment") and string.match(child.Name, "^Battery_") then
			spawnBattery(room, child)
		end
	end
	local rng: Random = run.data.Items.rng
	local chance: number = if PowerService.WillLoseLights(run, index + 1) then Config.ChanceBeforeDark else Config.Chance
	if rng:NextNumber() >= chance then
		return
	end
	local keycardPoint = room:GetAttribute("KeycardPoint")
	local masterKeyPoint = room:GetAttribute("MasterKeyPoint")
	-- GetChildren order is not guaranteed; sorted so a seed reproduces the same run.
	local children = (room:FindFirstChild("Spawns") :: Folder):GetChildren()
	table.sort(children, byName)
	local points: { Attachment } = {}
	for _, child in children do
		if
			child:IsA("Attachment")
			and string.match(child.Name, "^Item_")
			and child.Name ~= keycardPoint
			and child.Name ~= masterKeyPoint
			and child.Name ~= room:GetAttribute("SuitcasePoint")
			and child:GetAttribute("AllowsBattery") ~= false
		then
			table.insert(points, child)
		end
	end
	if #points > 0 then
		spawnBattery(room, points[rng:NextInteger(1, #points)])
	end
end

function ItemService.Init()
	prefab = (ServerStorage:WaitForChild("Items") :: Folder):WaitForChild("Battery") :: Model
	local part = prefab.PrimaryPart
	assert(part, "Items/Battery: missing PrimaryPart")
	assert(part:FindFirstChildOfClass("ProximityPrompt"), "Items/Battery: PrimaryPart has no ProximityPrompt")
	slicePrefab = (ServerStorage:WaitForChild("Items") :: Folder):WaitForChild("PizzaSlice") :: Model
	local slicePart = slicePrefab.PrimaryPart
	assert(slicePart, "Items/PizzaSlice: missing PrimaryPart")
	assert(slicePart:FindFirstChildOfClass("ProximityPrompt"), "Items/PizzaSlice: PrimaryPart has no ProximityPrompt")
	-- Own streams: pickups must not change which rooms a seed generates.
	RunService.OnRunCreated(function(run)
		-- pizzaFound: per district, how many pizza props held slices (for the MinPerDistrict floor).
		run.data.Items = { rng = Random.new(run.seed + 5), pizzaRng = Random.new(run.seed + 10), pizzaFound = {} }
	end)
	-- Carried slices belong to the run.
	RunService.OnPlayerLeftRun(function(_run, player: Player)
		if player.Parent then
			player:SetAttribute("PizzaCount", 0)
		end
	end)
	RoomService.OnRoomGenerated(onRoomGenerated)

	local remote = (ReplicatedStorage:WaitForChild("Remotes") :: Folder):WaitForChild("EatPizza") :: RemoteEvent
	remote.OnServerEvent:Connect(onEatPizza)
	local function onPlayerAdded(player: Player)
		player:SetAttribute("PizzaCount", 0)
	end
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end
	Players.PlayerRemoving:Connect(function(player: Player)
		lastEaten[player] = nil
	end)
end

function ItemService.Start() end

return ItemService
