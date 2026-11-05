--!strict
-- Items lying around in rooms: flashlight batteries on the Spawns/Item_* points,
-- and cold pizza slices on the pizza boxes.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = (require(Shared:WaitForChild("Config") :: ModuleScript) :: any).BatteryPickup
local PizzaConfig = (require(Shared:WaitForChild("Config") :: ModuleScript) :: any).Pizza
local Services = script.Parent
local RoomService = require(Services:WaitForChild("RoomService") :: ModuleScript) :: any
local PowerService = require(Services:WaitForChild("PowerService") :: ModuleScript) :: any
local FlashlightService = require(Services:WaitForChild("FlashlightService") :: ModuleScript) :: any
local MalaiseService = require(Services:WaitForChild("MalaiseService") :: ModuleScript) :: any

local ItemService = {}

local prefab: Model
local slicePrefab: Model
local rng: Random
local pizzaRng: Random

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
			battery:Destroy()
		end
	end)
	battery.Parent = room
end

local function byName(a: Instance, b: Instance): boolean
	return a.Name < b.Name
end

local function spawnSlice(room: Model, position: Vector3)
	local slice = slicePrefab:Clone()
	slice:PivotTo(CFrame.new(position) * CFrame.Angles(0, pizzaRng:NextNumber() * 2 * math.pi, 0))
	local part = slice.PrimaryPart :: BasePart
	local prompt = part:FindFirstChildOfClass("ProximityPrompt") :: ProximityPrompt
	prompt.Triggered:Connect(function(player: Player)
		if slice.Parent and isInReach(player, part) and MalaiseService.Relieve(player, PizzaConfig.Relief) then
			slice:Destroy()
		end
	end)
	slice.Parent = room
end

-- A slice goes on the top box of some of the pizza props the room already got.
local function placeSlices(room: Model)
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
	for _, boxes in boxesByProp do
		if pizzaRng:NextNumber() < PizzaConfig.Chance then
			local top = boxes[1]
			for _, box in boxes do
				if box.Position.Y > top.Position.Y then
					top = box
				end
			end
			spawnSlice(room, top.Position + Vector3.new(0, top.Size.Y / 2, 0))
		end
	end
end

-- A dark wing's reward: each of its points always holds what the point's Kind says.
function ItemService.PlaceWingItems(wing: Model)
	for _, point in (wing:FindFirstChild("Spawns") :: Folder):GetChildren() do
		if point:IsA("Attachment") then
			local kind = point:GetAttribute("Kind")
			if kind == "Battery" then
				spawnBattery(wing, point)
			elseif kind == "Pizza" then
				spawnSlice(wing, point.WorldCFrame.Position - Vector3.new(0, PizzaConfig.PointHeight, 0))
			end
		end
	end
end

-- At most one battery per room, whatever the number of points. A keycard has priority on its point.
local function onRoomGenerated(room: Model, index: number)
	placeSlices(room)
	local chance: number = if PowerService.WillLoseLights(index + 1) then Config.ChanceBeforeDark else Config.Chance
	if rng:NextNumber() >= chance then
		return
	end
	local keycardPoint = room:GetAttribute("KeycardPoint")
	-- GetChildren order is not guaranteed; sorted so a seed reproduces the same run.
	local children = (room:FindFirstChild("Spawns") :: Folder):GetChildren()
	table.sort(children, byName)
	local points: { Attachment } = {}
	for _, child in children do
		if
			child:IsA("Attachment")
			and string.match(child.Name, "^Item_")
			and child.Name ~= keycardPoint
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
	rng = Random.new(RoomService.GetSeed() + 5)
	pizzaRng = Random.new(RoomService.GetSeed() + 10)
	RoomService.OnRoomGenerated(onRoomGenerated)
end

function ItemService.Start() end

return ItemService
