--!strict
-- Items lying around in rooms: flashlight batteries on the Spawns/Item_* points,
-- and cold pizza slices on the pizza boxes. Each run rolls with its own streams (run.data.Items).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = (require(Shared:WaitForChild("Config") :: ModuleScript) :: any).BatteryPickup
local PizzaConfig = (require(Shared:WaitForChild("Config") :: ModuleScript) :: any).Pizza
local RescueConfig = PizzaConfig.Rescue
local Services = script.Parent
local RoomService = require(Services:WaitForChild("RoomService") :: ModuleScript) :: any
local PowerService = require(Services:WaitForChild("PowerService") :: ModuleScript) :: any
local RunService = require(Services:WaitForChild("RunService") :: ModuleScript) :: any
local FlashlightService = require(Services:WaitForChild("FlashlightService") :: ModuleScript) :: any
local MalaiseService = require(Services:WaitForChild("MalaiseService") :: ModuleScript) :: any
local Feedback = require(Services.Parent:WaitForChild("Util"):WaitForChild("Feedback") :: ModuleScript) :: any
local MalaiseConfig = (require(Shared:WaitForChild("Config") :: ModuleScript) :: any).Malaise
local PizzaSchedule = require(Shared.PizzaSchedule)

local TAKE_PROMPT_NAME = "TakePrompt"

local ItemService = {}

local prefab: Model
local batteryTakers: { [Model]: (Player) -> () } = {}
local slicePrefab: Model
-- An open pizza box, set down when a supply stop has no pizza-box prop to use.
local pizzaBoxPrefab: Model
local sliceEaters: { [Model]: (Player) -> () } = {}
local sliceTakers: { [Model]: (Player) -> () } = {}
local pizzaTakenCallbacks: { (Player, Model) -> () } = {}
local pizzaEatenCallbacks: { (Player) -> () } = {}
-- Per player, across runs in this server session. Ordinary pizza does not use this cooldown.
local rescueReadyAt: { [Player]: number } = {}

local function isInReach(player: Player, part: BasePart): boolean
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not humanoid or humanoid.Health <= 0 or not root or player:GetAttribute("Downed") == true
		or player:GetAttribute("Spectating") == true or player:GetAttribute("ExitBlackout") == true then
		return false
	end
	return (root.Position - part.Position).Magnitude <= Config.MaxDistance
end

-- A battery stays on its own point and each player in the run can take it once (in a group, that is
-- one battery each, without placing more of them anywhere). Taken, it is gone for that player only
-- (Taken_<UserId>, hidden by PersonalPickupController); it goes once everyone in the run has it.
local function spawnBattery(room: Model, point: Attachment, run)
	local battery = prefab:Clone()
	battery:PivotTo(point.WorldCFrame)
	CollectionService:AddTag(battery, "PersonalPickup")
	local part = battery.PrimaryPart :: BasePart
	local prompt = part:FindFirstChildOfClass("ProximityPrompt") :: ProximityPrompt
	local function take(player: Player)
		local key = `Taken_{player.UserId}`
		if not battery.Parent or battery:GetAttribute(key) or RunService.GetRun(player) ~= run
			or not isInReach(player, part) or not FlashlightService.AddBattery(player, Config.Amount) then
			return
		end
		Feedback.Send(player, "Pickup", { item = "Battery", position = part.Position })
		battery:SetAttribute(key, true)
		for _, other in run.players do
			if not battery:GetAttribute(`Taken_{other.UserId}`) then
				return
			end
		end
		battery:Destroy()
	end
	prompt.Triggered:Connect(take)
	batteryTakers[battery] = take
	battery.Destroying:Connect(function() batteryTakers[battery] = nil end)
	battery.Parent = room
end

-- Studio QA: take a battery as its prompt would (same checks).
function ItemService.DebugTakeBattery(player: Player, battery: Model)
	assert(game:GetService("RunService"):IsStudio(), "Studio only")
	local take = batteryTakers[battery]
	if take then take(player) end
end

local function byName(a: Instance, b: Instance): boolean
	return a.Name < b.Name
end

local function getCarriedPizza(player: Player): number
	return (player:GetAttribute("PizzaCount") :: number?) or 0
end

-- A slice is eaten on the spot (E) or taken for later (R), which the player eats with their own key.
local function spawnSlice(room: Model, position: Vector3, pizzaRng: Random, owner: Player?, run: any?): Model
	local slice = slicePrefab:Clone()
	slice:PivotTo(CFrame.new(position) * CFrame.Angles(0, pizzaRng:NextNumber() * 2 * math.pi, 0))
	if owner then
		slice:SetAttribute("PickupOwner", owner.UserId)
		slice:SetAttribute("RescuePizza", true)
	end
	local part = slice.PrimaryPart :: BasePart
	local eatPrompt = part:FindFirstChildOfClass("ProximityPrompt") :: ProximityPrompt
	local function canUse(player: Player): boolean
		return owner == nil or (player == owner and RunService.GetRun(player) == run and not RunService.IsInTransition(player))
	end
	local function eat(player: Player)
		if slice:GetAttribute("TutorialPizza") == true then return end
		if slice.Parent and canUse(player) and isInReach(player, part) and MalaiseService.Relieve(player, PizzaConfig.Relief) then
			Feedback.Send(player, "Pickup", { item = "PizzaEaten", position = part.Position })
			slice:Destroy()
		end
	end
	eatPrompt.Triggered:Connect(eat)

	local takePrompt = eatPrompt:Clone()
	takePrompt.Name = TAKE_PROMPT_NAME
	takePrompt.ActionText = "Take"
	takePrompt.KeyboardKeyCode = Enum.KeyCode.R
	takePrompt.GamepadKeyCode = Enum.KeyCode.ButtonY
	takePrompt.HoldDuration = 0.3
	-- Below the Eat prompt rather than on top of it.
	takePrompt.UIOffset = Vector2.new(0, 80)
	takePrompt.Parent = part
	local function take(player: Player)
		local count = getCarriedPizza(player)
		if slice.Parent and canUse(player) and isInReach(player, part) and count < PizzaConfig.MaxCarried then
			Feedback.Send(player, "Pickup", { item = "Pizza", position = part.Position })
			slice:Destroy()
			player:SetAttribute("PizzaCount", count + 1)
			for _, callback in pizzaTakenCallbacks do callback(player, slice) end
		end
	end
	takePrompt.Triggered:Connect(take)
	sliceEaters[slice], sliceTakers[slice] = eat, take
	slice.Destroying:Connect(function()
		sliceEaters[slice], sliceTakers[slice] = nil, nil
	end)
	if owner then CollectionService:AddTag(slice, "PersonalPickup") end
	slice.Parent = room
	return slice
end

-- Studio QA uses the exact prompt callbacks, including ownership and distance checks.
function ItemService.DebugEatSlice(player: Player, slice: Model)
	assert(game:GetService("RunService"):IsStudio(), "Studio only")
	local eat = sliceEaters[slice]
	if eat then eat(player) end
end

function ItemService.DebugTakeSlice(player: Player, slice: Model)
	assert(game:GetService("RunService"):IsStudio(), "Studio only")
	local take = sliceTakers[slice]
	if take then take(player) end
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
		or player:GetAttribute("CoopDowned") == true
	if count <= 0 or not humanoid or humanoid.Health <= 0 or blocked then
		return
	end
	if MalaiseService.Relieve(player, PizzaConfig.Relief) then
		player:SetAttribute("PizzaCount", count - 1)
		for _, callback in pizzaEatenCallbacks do callback(player) end
		Feedback.Send(player, "Pickup", { item = "PizzaEaten" })
	end
end

function ItemService.OnPizzaTaken(callback: (Player, Model) -> ())
	table.insert(pizzaTakenCallbacks, callback)
end

function ItemService.OnPizzaEaten(callback: (Player) -> ())
	table.insert(pizzaEatenCallbacks, callback)
end

-- Place a tutorial slice on clear floor near the middle of the room, using a box that contains every
-- possible yaw of the prefab. The query excludes only the player's character, so props and walls
-- in neighbouring models also block a candidate. No marker is added to the authored room.
function ItemService.PlaceTutorialPizza(room: Model, player: Player, run: any): Model?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not run.tutorial or RunService.GetRun(player) ~= run or not root then return nil end
	local entrance = room.PrimaryPart
	if not entrance then return nil end
	local exit = room:FindFirstChild("Exit") :: BasePart?
	local roomBounds = room:GetBoundingBox()
	local middle = if exit then entrance.Position:Lerp(exit.Position, 0.5) else roomBounds.Position
	local floorY = entrance.Position.Y - entrance.Size.Y / 2
	local cf, size = slicePrefab:GetBoundingBox()
	local pivot = slicePrefab:GetPivot()
	local localCenter = pivot:PointToObjectSpace(cf.Position)
	local radius = Vector2.new(localCenter.X, localCenter.Z).Magnitude + Vector2.new(size.X, size.Z).Magnitude / 2
	local bottom = cf.Y - size.Y / 2
	local rays = RaycastParams.new()
	rays.FilterType = Enum.RaycastFilterType.Include
	rays.FilterDescendantsInstances = { room }
	rays.RespectCanCollide = true
	local overlap = OverlapParams.new()
	overlap.FilterType = Enum.RaycastFilterType.Exclude
	overlap.FilterDescendantsInstances = { character :: Model }
	overlap.MaxParts = 1
	local forward = entrance.CFrame.LookVector * Vector3.new(1, 0, 1)
	if forward.Magnitude < 0.01 then forward = Vector3.new(0, 0, -1) end
	forward = forward.Unit
	local side = Vector3.new(-forward.Z, 0, forward.X)
	for _, distance in { 0, 3, -3, 6, -6 } do
		for _, across in { 0, 3, -3, 6, -6 } do
			local point = middle + forward * distance + side * across
			local from = Vector3.new(point.X, floorY + 5, point.Z)
			local hit = workspace:Raycast(from, Vector3.new(0, -12, 0), rays)
			if not hit or hit.Normal.Y < 0.98 or math.abs(hit.Position.Y - floorY) > 0.5 then continue end
			local position = hit.Position + Vector3.new(0, pivot.Y - bottom + 0.12, 0)
			local center = position + Vector3.new(0, cf.Y - pivot.Y, 0)
			if #workspace:GetPartBoundsInBox(CFrame.new(center), Vector3.new(radius * 2 + 0.2, size.Y + 0.1, radius * 2 + 0.2), overlap) > 0 then continue end
			local slice = spawnSlice(room, position, run.data.Items.pizzaRng, player, run)
			slice:SetAttribute("TutorialPizza", true)
			local prompt = (slice.PrimaryPart :: BasePart):FindFirstChildOfClass("ProximityPrompt")
			if prompt then prompt.Enabled = false end
			return slice
		end
	end
	return nil
end

-- Malaise is per player, so slices scale with the run's players when the room is made.
local function getPlayerCount(run): number
	return math.max(#run.players, 1)
end

-- Several slices on one spot lie side by side around it.
local function spawnSlices(room: Model, position: Vector3, count: number, pizzaRng: Random, spread: number?)
	for i = 1, count do
		local offset = Vector3.zero
		if count > 1 then
			local angle = (i - 1) / count * 2 * math.pi
			offset = Vector3.new(math.cos(angle), 0, math.sin(angle)) * (spread or PizzaConfig.Spread)
		end
		spawnSlice(room, position + offset, pizzaRng)
	end
end

-- Each block of rooms (PizzaSchedule.Block) has its own, exact supply quota.
local function placeSlices(room: Model, run, index: number)
	local items = run.data.Items
	local first, last, quota = PizzaSchedule.Block(index)
	local supply = items.pizzaSections[first]
	if not supply then
		supply = {
			players = getPlayerCount(run),
			stops = PizzaSchedule.Build(first, last, quota, quota, items.scheduleRng),
		}
		items.pizzaSections[first] = supply
	end
	if not supply.stops[index] then return end
	local props = room:FindFirstChild("Props")
	local boxesByProp: { { BasePart } } = {}
	local children = if props then props:GetChildren() else {}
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
	local pizzaRng: Random = run.data.Items.pizzaRng
	local position: Vector3
	if #boxesByProp > 0 then
		local boxes = boxesByProp[items.scheduleRng:NextInteger(1, #boxesByProp)]
		local top = boxes[1]
		for _, box in boxes do
			if box.Position.Y > top.Position.Y then top = box end
		end
		position = top.Position + Vector3.new(0, top.Size.Y / 2, 0)
	else
		-- Props are random: a missing pizza box must never cancel a scheduled supply. An open box
		-- is set down on one of the room's pizza spots (RoomDetailFixes.PizzaSpots: in view, on
		-- furniture or the floor along the way, away from the doors), clear of this run's props.
		local spots: { Attachment } = {}
		local spawns = room:FindFirstChild("Spawns")
		for _, point in (if spawns then spawns:GetChildren() else {}) do
			-- Computed pizza spots, and the authored pizza-box points that drew no prop this time.
			if point:IsA("Attachment") and (point:GetAttribute("PizzaSpot") == true or string.match(point.Name, "^Prop_Pizza") ~= nil) then
				local at = point.WorldPosition
				local blocked = false
				for _, prop in children do
					if prop:IsA("Model") then
						local frame, size = prop:GetBoundingBox()
						local d = frame:PointToObjectSpace(at)
						if math.abs(d.X) < size.X / 2 + 2 and math.abs(d.Z) < size.Z / 2 + 2 and math.abs(d.Y) < size.Y / 2 + 3 then
							blocked = true
							break
						end
					end
				end
				if not blocked then table.insert(spots, point) end
			end
		end
		table.sort(spots, byName)
		if #spots > 0 then
			local spot = spots[items.scheduleRng:NextInteger(1, #spots)]
			local box = pizzaBoxPrefab:Clone()
			-- On furniture the box lines up with it; on the floor it lies any way round.
			local turn = if spot:GetAttribute("OnFurniture") then CFrame.identity
				else CFrame.Angles(0, pizzaRng:NextNumber() * 2 * math.pi, 0)
			box:PivotTo(spot.WorldCFrame * turn)
			local folder = props
			if not folder then
				folder = Instance.new("Folder")
				folder.Name = "Props"
				folder.Parent = room
			end
			box.Parent = folder
			local base = box:FindFirstChild("PizzaBox") :: BasePart
			position = base.Position + Vector3.new(0, base.Size.Y / 2, 0)
		else
			-- Last resort, for a room without any pizza spot: just inside the doorway.
			local entrance = assert(room.PrimaryPart)
			position = entrance.CFrame:PointToWorldSpace(Vector3.new(0, -entrance.Size.Y / 2, -4))
		end
	end
	spawnSlices(room, position, supply.players, pizzaRng)
	room:SetAttribute("PizzaSupplyCount", supply.players)
end

-- A dark wing's reward: each of its points always holds what the point's Kind says,
-- a slice per player on a pizza point.
function ItemService.PlaceWingItems(wing: Model, run)
	local players = getPlayerCount(run)
	for _, point in (wing:FindFirstChild("Spawns") :: Folder):GetChildren() do
		if point:IsA("Attachment") then
			local kind = point:GetAttribute("Kind")
			if kind == "Battery" then
				spawnBattery(wing, point, run)
			elseif kind == "Pizza" then
				local position = point.WorldCFrame.Position - Vector3.new(0, PizzaConfig.PointHeight, 0)
				spawnSlices(wing, position, players, run.data.Items.pizzaRng)
			end
		end
	end
end

-- The rescue slice: as soon as a player's own Malaise reaches the red part of the bar, a slice only
-- they can see waits just inside the room after the one they are in (past their next door). It is
-- checked on every Malaise change, so it no longer depends on someone opening a door at the right
-- moment, and in co-op it follows each player's own position rather than the door opener's.
local function tryRescue(player: Player)
	if ((player:GetAttribute("Malaise") :: number?) or 0) < MalaiseConfig.HighValue then return end
	local now = os.clock()
	if now < (rescueReadyAt[player] or -math.huge) then return end
	local run = RunService.GetRun(player)
	if not run or run.tutorial or run.ended or not run.data.Items or RunService.IsInTransition(player) then return end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 or not (character :: Model):FindFirstChild("HumanoidRootPart")
		or player:GetAttribute("Downed") == true or player:GetAttribute("CoopDowned") == true
		or player:GetAttribute("Spectating") == true or player:GetAttribute("ExitBlackout") == true
		or player:GetAttribute("InWing") ~= nil then return end
	local index = RoomService.GetPlayerRoomIndex(run, player)
	local room = index and RoomService.GetRoom(run, index + 1)
	local entrance = room and room.PrimaryPart
	-- The next room may not be generated yet: try again on the next Malaise tick.
	if not room or not entrance then return end
	-- Co-op players each get their own place across the doorway.
	local slot = (table.find(run.players, player) or 1) - 1
	local across = (slot - (#run.players - 1) / 2) * PizzaConfig.Spread
	local position = entrance.CFrame:PointToWorldSpace(Vector3.new(across, -entrance.Size.Y / 2, -RescueConfig.DoorOffset))
	spawnSlice(room, position, run.data.Items.rescueRng, player, run)
	rescueReadyAt[player] = now + RescueConfig.Cooldown
end

-- Authored supplies are guaranteed; ordinary rooms may roll one battery on a free point.
local function onRoomGenerated(room: Model, index: number, run)
	if run.tutorial then
		return
	end
	placeSlices(room, run, index)
	local guaranteedBattery = false
	-- Dedicated supplies do not depend on the random battery roll or section pizza schedule.
	for _, child in (room:FindFirstChild("Spawns") :: Folder):GetChildren() do
		if child:IsA("Attachment") and string.match(child.Name, "^Battery_") then
			spawnBattery(room, child, run)
			guaranteedBattery = true
		elseif child:IsA("Attachment") and child:GetAttribute("Kind") == "Pizza" and child:GetAttribute("Guaranteed") == true then
			local position = child.WorldPosition - Vector3.new(0, PizzaConfig.PointHeight, 0)
			spawnSlices(room, position, getPlayerCount(run), run.data.Items.pizzaRng, child:GetAttribute("Spread") :: number?)
		end
	end
	local rng: Random = run.data.Items.rng
	local chance: number = if PowerService.WillLoseLights(run, index + 1) then Config.ChanceBeforeDark else Config.Chance
	local roll = rng:NextNumber()
	if guaranteedBattery or roll >= chance then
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
		spawnBattery(room, points[rng:NextInteger(1, #points)], run)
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
	pizzaBoxPrefab = ((ServerStorage:WaitForChild("Props") :: Folder):WaitForChild("Pizza") :: Folder):WaitForChild("OpenEmpty") :: Model
	assert(pizzaBoxPrefab:FindFirstChild("PizzaBox"), "Props/Pizza/OpenEmpty: missing PizzaBox")
	-- Own streams: pickups must not change which rooms a seed generates.
	RunService.OnRunCreated(function(run)
		run.data.Items = {
			rng = Random.new(run.seed + 5), pizzaRng = Random.new(run.seed + 10),
			scheduleRng = Random.new(run.seed + 19), pizzaSections = {},
			rescueRng = Random.new(run.seed + 20),
		}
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
		player:GetAttributeChangedSignal("Malaise"):Connect(function()
			tryRescue(player)
		end)
	end
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end
	Players.PlayerRemoving:Connect(function(player: Player)
		lastEaten[player] = nil
		rescueReadyAt[player] = nil
	end)
end

function ItemService.Start() end

return ItemService
