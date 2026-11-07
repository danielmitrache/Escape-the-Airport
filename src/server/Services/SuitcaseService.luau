--!strict
-- Suitcases: unclaimed luggage lying in some rooms, and always one in a dark wing. Rarity rises with
-- depth (the room's gate). A player carries at most a few, on their back, and walks a little slower
-- for each. Through EXIT they go to the luggage rack of the player's cell (HatchService);
-- fainting loses them with the run.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AllConfig = require(Shared:WaitForChild("Config") :: ModuleScript) :: any
local Config = AllConfig.Suitcases
local PizzaConfig = AllConfig.Pizza
local Services = script.Parent
local RoomService = require(Services:WaitForChild("RoomService") :: ModuleScript) :: any
local RunService = require(Services:WaitForChild("RunService") :: ModuleScript) :: any
local HatchService = require(Services:WaitForChild("HatchService") :: ModuleScript) :: any
local Movement = require(Services.Parent:WaitForChild("Util"):WaitForChild("Movement") :: ModuleScript) :: any
local Feedback = require(Services.Parent:WaitForChild("Util"):WaitForChild("Feedback") :: ModuleScript) :: any

local PROMPT_NAME = "TakeSuitcase"
local CARRY_SCALE = 0.6
-- Where carried suitcases sit on the back, in order.
local CARRY_OFFSETS = { Vector3.new(0, 0.1, 0.95), Vector3.new(0, 1.35, 0.95), Vector3.new(0, -1.1, 0.95) }

type Carried = {
	rarity: string,
	gate: number,
	model: Model?,
}

local SuitcaseService = {}

local templates: { [string]: Model } = {}
local carried: { [Player]: { Carried } } = {}

local function getAliveRoot(player: Player): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not humanoid or humanoid.Health <= 0 or not root then
		return nil
	end
	return root
end

local function getRarity(name: string): any
	for _, rarity in Config.Rarities do
		if rarity.Name == name then
			return rarity
		end
	end
	return Config.Rarities[1]
end

-- The depth row for a gate, optionally a few rows deeper.
-- The Lucky Charm upgrade of the luckiest player in the run (0 when nobody has it): read from the
-- player's Upgrade_Luck level and Config.Shop, so this does not need ShopService.
local function runLuck(run): number
	local perLevel = 0
	for _, product in AllConfig.Shop.Products do
		if product.Id == "Luck" then
			perLevel = product.PerLevel
		end
	end
	local luck = 0
	for _, player in run.players or {} do
		luck = math.max(luck, ((player:GetAttribute("Upgrade_Luck") :: number?) or 0) * perLevel)
	end
	return luck
end

-- Luck makes every rarity from LuckFrom up that many times likelier (0.2 = 20% likelier).
local function rollRarity(rng: Random, gate: number, rowsDeeper: number, luck: number?): string
	local row = 1
	for i, entry in Config.Depth do
		if gate >= entry.MinGate then
			row = i
		end
	end
	local weights = table.clone(Config.Depth[math.min(row + rowsDeeper, #Config.Depth)].Weights)
	for i = Config.LuckFrom, #weights do
		weights[i] *= 1 + (luck or 0)
	end
	local total = 0
	for _, weight in weights do
		total += weight
	end
	local roll = rng:NextNumber() * total
	for i, weight in weights do
		roll -= weight
		if roll <= 0 and weight > 0 then
			return Config.Rarities[i].Name
		end
	end
	return Config.Rarities[1].Name
end

local function refreshAttributes(player: Player)
	local list = carried[player] or {}
	local names = {}
	for _, item in list do
		table.insert(names, item.rarity)
	end
	player:SetAttribute("SuitcaseCount", #list)
	player:SetAttribute("CarriedSuitcases", table.concat(names, ","))
	Movement.Refresh(player)
end

local function addGlow(model: Model, rarity: any)
	if rarity.Glow > 0 then
		local light = Instance.new("PointLight")
		light.Name = "Glow"
		light.Color = rarity.Color
		light.Range = rarity.Glow
		light.Brightness = Config.GlowBrightness
		light.Parent = model.PrimaryPart
	end
end

local function attachToBack(player: Player, item: Carried, slot: number)
	local character = player.Character
	local torso = character and (character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso")) :: BasePart?
	if not torso then
		return
	end
	local model = templates[item.rarity]:Clone()
	model:ScaleTo(CARRY_SCALE)
	local handle = model.PrimaryPart :: BasePart
	model:PivotTo(torso.CFrame * CFrame.new(CARRY_OFFSETS[slot] or CARRY_OFFSETS[1]))
	for _, part in model:GetDescendants() do
		-- Labels stay drawn in first person while the bag itself is hidden, so seated players saw
		-- floating text from the bags on their back.
		if part:IsA("SurfaceGui") then
			part.Enabled = false
		end
		if part:IsA("BasePart") then
			part.Anchored = false
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.Massless = true
			if part ~= handle then
				local weld = Instance.new("WeldConstraint")
				weld.Part0 = handle
				weld.Part1 = part
				weld.Parent = part
			end
		end
	end
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = torso
	weld.Part1 = handle
	weld.Parent = handle
	model.Name = "CarriedSuitcase"
	model.Parent = character
	item.model = model
end

local function take(player: Player, model: Model, rarity: string, gate: number, run)
	local root = getAliveRoot(player)
	local list = carried[player] or {}
	local handle = model.PrimaryPart
	if
		not model.Parent
		or not root
		or not handle
		or RunService.GetRun(player) ~= run
		or #list >= Config.MaxCarried
		or (root.Position - handle.Position).Magnitude > Config.MaxDistance
	then
		return
	end
	local position = handle.Position
	model:Destroy()
	local item: Carried = { rarity = rarity, gate = gate, model = nil }
	table.insert(list, item)
	carried[player] = list
	attachToBack(player, item, #list)
	Feedback.Send(player, "Suitcase", { rarity = rarity, position = position })
	local tier = AllConfig.Feedback.Tiers[rarity]
	if tier and tier.Server then
		Feedback.Broadcast("Announce", { text = `{player.DisplayName} found a {string.upper(rarity)} suitcase at GATE {gate}`, rarity = rarity, owner = player })
	end
	refreshAttributes(player)
	print(`[SuitcaseService] {player.Name} took a {rarity} suitcase at gate {gate}`)
end

local function spawnSuitcase(parent: Instance, cframe: CFrame, rarity: string, gate: number, run)
	local model = templates[rarity]:Clone()
	local height = model:GetExtentsSize().Y
	model:PivotTo(cframe * CFrame.new(0, height / 2, 0))
	model:SetAttribute("Rarity", rarity)
	model:SetAttribute("Gate", gate)
	addGlow(model, getRarity(rarity))
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = PROMPT_NAME
	prompt.ActionText = "Take"
	prompt.ObjectText = `{rarity} suitcase`
	prompt.HoldDuration = Config.TakeSeconds
	prompt.MaxActivationDistance = 8
	prompt.RequiresLineOfSight = false
	-- Never hidden behind another prompt on the same key (a slice of pizza, a battery) nearer the
	-- centre of the view.
	prompt.Exclusivity = Enum.ProximityPromptExclusivity.AlwaysShow
	prompt.Parent = model.PrimaryPart
	prompt.Triggered:Connect(function(player: Player)
		take(player, model, rarity, gate, run)
	end)
	model.Name = "Suitcase"
	model.Parent = parent
end

local function byName(a: Instance, b: Instance): boolean
	return a.Name < b.Name
end

-- A Prop_* point on the floor that no prop took (props are placed before this runs).
local function isFreeFloorPoint(room: Model, point: Attachment): boolean
	local props = room:FindFirstChild("Props")
	for _, prop in (if props then props:GetChildren() else {}) do
		if prop:IsA("Model") and (prop:GetPivot().Position - point.WorldPosition).Magnitude < 1 then
			return false
		end
	end
	return true
end

-- In plain sight: an Item_* point that is not hidden, nor taken by a keycard or a master key. When a
-- room has none left, a free floor spot where a prop could have stood. Returns whether one was placed.
-- The rarity is rolled by depth unless one is given.
local function placeInRoom(room: Model, index: number, run, rarity: string?): boolean
	local state = run.data.Suitcases
	local points: { Attachment } = {}
	local floorPoints: { Attachment } = {}
	local children = (room:FindFirstChild("Spawns") :: Folder):GetChildren()
	table.sort(children, byName)
	for _, child in children do
		if not child:IsA("Attachment") then
			continue
		end
		if
			string.match(child.Name, "^Item_")
			and child:GetAttribute("Hidden") ~= true
			and child:GetAttribute("AllowsBattery") ~= false
			and child.Name ~= room:GetAttribute("KeycardPoint")
			and child.Name ~= room:GetAttribute("MasterKeyPoint")
		then
			table.insert(points, child)
		elseif string.match(child.Name, "^Prop_") and isFreeFloorPoint(room, child) then
			table.insert(floorPoints, child)
		end
	end
	local spot: CFrame
	if #points > 0 then
		local point = points[state.pointRng:NextInteger(1, #points)]
		room:SetAttribute("SuitcasePoint", point.Name)
		-- Item points sit above the surface they belong to.
		spot = point.WorldCFrame * CFrame.new(0, -PizzaConfig.PointHeight, 0)
	elseif #floorPoints > 0 then
		local point = floorPoints[state.pointRng:NextInteger(1, #floorPoints)]
		room:SetAttribute("SuitcasePoint", point.Name)
		spot = point.WorldCFrame
	else
		return false
	end
	local yaw = CFrame.Angles(0, state.pointRng:NextNumber() * 2 * math.pi, 0)
	local rolled = rarity or rollRarity(state.rng, index, 0, runLuck(run))
	spawnSuitcase(room, CFrame.new(spot.Position) * yaw, rolled, index, run)
	return true
end

-- One suitcase in every RoomsPerSuitcase rooms, in a room of the stretch picked at random; if that
-- room has no place for it, it goes in the next one that does.
local function onRoomGenerated(room: Model, index: number, run)
	if run.tutorial or index < Config.MinRoomIndex then
		return
	end
	local state = run.data.Suitcases
	local offset = index - Config.MinRoomIndex
	local stretch = offset // Config.RoomsPerSuitcase
	if stretch ~= state.stretch then
		state.stretch = stretch
		state.pickedOffset = state.rng:NextInteger(0, Config.RoomsPerSuitcase - 1)
	end
	if offset % Config.RoomsPerSuitcase == state.pickedOffset then
		state.owed += 1
	end
	if state.owed > 0 and placeInRoom(room, index, run, nil) then
		state.owed -= 1
	end
end

-- The tutorial's suitcase, of a set rarity (TutorialService).
function SuitcaseService.PlaceInRoom(room: Model, index: number, run, rarity: string)
	placeInRoom(room, index, run, rarity)
end

-- Every dark wing hides one, and it tends to be rarer than the rooms around it.
function SuitcaseService.PlaceWingSuitcase(wing: Model, index: number, run)
	local point = (wing:FindFirstChild("Spawns") :: Folder):FindFirstChild("Suitcase") :: Attachment
	local state = run.data.Suitcases
	local yaw = CFrame.Angles(0, state.pointRng:NextNumber() * 2 * math.pi, 0)
	spawnSuitcase(wing, CFrame.new(point.WorldPosition) * yaw, rollRarity(state.rng, index, 1, runLuck(run)), index, run)
end

local function onPlayerLeftRun(_run, player: Player, kind: string)
	local list = carried[player] or {}
	carried[player] = nil
	for _, item in list do
		if item.model then
			item.model:Destroy()
		end
	end
	local suitcases: { { rarity: string, gate: number } } = {}
	for _, item in list do
		table.insert(suitcases, { rarity = item.rarity, gate = item.gate })
	end
	local delivered = if kind == "Extracted" and player.Parent then HatchService.Deliver(player, suitcases) else 0
	if player.Parent then
		player:SetAttribute("LastRunSuitcases", delivered)
		player:SetAttribute("LastRunSuitcasesLost", #list - delivered)
		refreshAttributes(player)
	end
	if #list > 0 then
		print(`[SuitcaseService] {player.Name}: {delivered} suitcase(s) to the cell, {#list - delivered} lost ({kind})`)
	end
end

function SuitcaseService.Init()
	local folder = ServerStorage:WaitForChild("Suitcases") :: Folder
	for _, rarity in Config.Rarities do
		local model = folder:FindFirstChild(rarity.Name) :: Model?
		assert(model and model.PrimaryPart, `Suitcases/{rarity.Name}: missing, or no PrimaryPart`)
		templates[rarity.Name] = model
	end
	for _, wing in (ServerStorage:WaitForChild("Wings") :: Folder):GetChildren() do
		local point = (wing:FindFirstChild("Spawns") :: Folder):FindFirstChild("Suitcase")
		assert(point and point:IsA("Attachment"), `{wing.Name}: needs a Spawns/Suitcase attachment`)
	end

	RunService.OnRunCreated(function(run)
		-- Own streams: suitcases must not change which rooms a seed generates.
		run.data.Suitcases = {
			rng = Random.new(run.seed + 18),
			pointRng = Random.new(run.seed + 19),
			-- Which stretch of rooms the pick is for, the room it picked, and suitcases still to place.
			stretch = -1,
			pickedOffset = 0,
			owed = 0,
		}
	end)
	RunService.OnPlayerLeftRun(onPlayerLeftRun)
	RoomService.OnRoomGenerated(onRoomGenerated)

	local function onPlayerAdded(player: Player)
		player:SetAttribute("SuitcaseCount", 0)
		player:SetAttribute("CarriedSuitcases", "")
		player.CharacterAdded:Connect(function()
			task.defer(Movement.Refresh, player)
		end)
	end
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end
	Players.PlayerRemoving:Connect(function(player: Player)
		carried[player] = nil
	end)
end

function SuitcaseService.Start() end

return SuitcaseService
