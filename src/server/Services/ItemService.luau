--!strict
-- Items lying around in rooms, on the Spawns/Item_* points. For now only flashlight batteries.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = (require(Shared:WaitForChild("Config") :: ModuleScript) :: any).BatteryPickup
local Services = script.Parent
local RoomService = require(Services:WaitForChild("RoomService") :: ModuleScript) :: any
local PowerService = require(Services:WaitForChild("PowerService") :: ModuleScript) :: any
local FlashlightService = require(Services:WaitForChild("FlashlightService") :: ModuleScript) :: any

local ItemService = {}

local prefab: Model
local rng: Random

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

-- At most one battery per room, whatever the number of points. A keycard has priority on its point.
local function onRoomGenerated(room: Model, index: number)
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
	-- Own stream: pickups must not change which rooms a seed generates.
	rng = Random.new(RoomService.GetSeed() + 5)
	RoomService.OnRoomGenerated(onRoomGenerated)
end

function ItemService.Start() end

return ItemService
