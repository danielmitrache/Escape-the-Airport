--!strict
-- Suitcases: unclaimed luggage lying in some rooms, and always one in a dark wing. Rarity rises with
-- depth (the room's gate), with a small chance of a rare one at any depth that grows the longer the
-- player goes without one (Config.Suitcases.LuckyBreak). A player carries at most a few, on their back, and walks a little slower
-- for each. Through EXIT they go to the luggage rack of the player's cell (HatchService);
-- fainting loses them with the run.

local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AllConfig = require(Shared:WaitForChild("Config") :: ModuleScript) :: any
local Config = AllConfig.Suitcases
local Progression = require(Shared.TerminalProgression)
local PizzaConfig = AllConfig.Pizza
local Services = script.Parent
local RoomService = require(Services:WaitForChild("RoomService") :: ModuleScript) :: any
local RunService = require(Services:WaitForChild("RunService") :: ModuleScript) :: any
local HatchService = require(Services:WaitForChild("HatchService") :: ModuleScript) :: any
local DataService = require(Services:WaitForChild("DataService") :: ModuleScript) :: any
local Movement = require(Services.Parent:WaitForChild("Util"):WaitForChild("Movement") :: ModuleScript) :: any
local Feedback = require(Services.Parent:WaitForChild("Util"):WaitForChild("Feedback") :: ModuleScript) :: any
local Perks = require(Shared:WaitForChild("Perks") :: ModuleScript) :: any
local PerkEvents = require(Services.Parent:WaitForChild("Util"):WaitForChild("PerkEvents") :: ModuleScript) :: any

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

-- Average the group's luck bonuses (equivalent to averaging their multipliers).
local function runLuck(run): number
	local perLevel = 0
	for _, product in AllConfig.Shop.Products do
		if product.Id == "Luck" then
			perLevel = product.PerLevel
		end
	end
	-- Include upgrades, boosts and gear, just as in solo.
	local luck, count = 0, 0
	for _, player in run.players or {} do
		luck += ((player:GetAttribute("Upgrade_Luck") :: number?) or 0) * perLevel + Perks.Get(player, "Luck")
		count += 1
	end
	return if count > 0 then luck / count else 0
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

local function rankOf(name: string): number
	for i, rarity in Config.Rarities do
		if rarity.Name == name then
			return i
		end
	end
	return 1
end

local function luckOf(player: Player?): any
	local profile = player and DataService.GetProfile(player)
	return profile and profile.Data.Luck
end

-- A tier's chance after `drought` suitcases without one: flat, then a cubic climb to certain.
local function luckyChance(tier: any, drought: number, thresholdScale: number): number
	local soft, hard = tier.SoftAfter, tier.HardAt
	if not soft or not hard then
		return tier.Chance
	end
	if tier.NewPlayerHalf then
		soft, hard = soft * thresholdScale, hard * thresholdScale
	end
	if drought >= hard then
		return 1
	elseif drought <= soft then
		return tier.Chance
	end
	return tier.Chance + (1 - tier.Chance) * ((drought - soft) / (hard - soft)) ^ 3
end

-- The depth table's roll, or the lucky break's if that one is rarer. Without a profile (a test run
-- with no players) only the table counts.
local function rollFor(run, gate: number, rowsDeeper: number): string
	local state = run.data.Suitcases
	local rolled = rollRarity(state.rng, gate, rowsDeeper, runLuck(run))
	local count, thresholdScale = 0, 0
	local droughts: { [string]: number } = {}
	local first = Config.LuckyBreak.FirstEpic
	local allFirst = first ~= nil
	for _, player in run.players or {} do
		local luck = luckOf(player)
		count += 1
		-- Missing profiles contribute ordinary odds and cannot qualify for FirstEpic.
		local taken = if luck then luck.Taken else 0
		thresholdScale += if luck and taken < Config.LuckyBreak.NewPlayerSuitcases then 0.5 else 1
		if not luck or not first or taken < first.AfterSuitcases or (luck.Epic or 0) < taken then
			allFirst = false
		end
		for _, tier in Config.LuckyBreak.Tiers do
			droughts[tier.Rarity] = (droughts[tier.Rarity] or 0) + (if luck then luck[tier.Rarity] or 0 else 0)
		end
	end
	if count == 0 then return rolled end
	if not state.firstEpicChecked then
		state.firstEpicChecked = true
		if allFirst and rankOf(rolled) < rankOf("Epic") then return "Epic" end
	end
	for _, tier in Config.LuckyBreak.Tiers do
		if state.rng:NextNumber() < luckyChance(tier, droughts[tier.Rarity] / count + 1, thresholdScale / count) then
			return if rankOf(tier.Rarity) > rankOf(rolled) then tier.Rarity else rolled
		end
	end
	return rolled
end

-- A suitcase brought home: the droughts of everything up to its rarity end, the others go on.
local function recordTaken(player: Player, rarity: string)
	local luck = luckOf(player)
	if not luck then
		return
	end
	luck.Taken += 1
	for _, tier in Config.LuckyBreak.Tiers do
		if tier.HardAt then
			luck[tier.Rarity] = if rankOf(rarity) >= rankOf(tier.Rarity) then 0 else (luck[tier.Rarity] or 0) + 1
		end
	end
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

-- The worst suitcase carried, if this rarity is better than it (a full back swaps it).
local function swapIndex(list: { Carried }, rarity: string): number?
	local worst: number? = nil
	for i, item in list do
		if not worst or rankOf(item.rarity) < rankOf(list[worst].rarity) then
			worst = i
		end
	end
	return if worst and rankOf(rarity) > rankOf(list[worst].rarity) then worst else nil
end

local spawnSuitcase: any

-- A room can stop a take and deal with it itself (MimicService: the wrong bag bites).
local takeGuards: { (player: Player, model: Model) -> boolean } = {}

local function take(player: Player, model: Model, rarity: string, gate: number, run)
	local root = getAliveRoot(player)
	local list = carried[player] or {}
	local handle = model.PrimaryPart
	local full = #list >= Perks.MaxSuitcases(player)
	local swap = if full then swapIndex(list, rarity) else nil
	if
		not model.Parent
		or not run or run.ended or not model:IsDescendantOf(run.folder)
		or RunService.IsInTransition(player) or player:GetAttribute("Downed") == true
		or model:GetAttribute(`Taken_{player.UserId}`) == true
		or (model:GetAttribute("PickupOwner") ~= nil and model:GetAttribute("PickupOwner") ~= player.UserId)
		or not root
		or not handle
		or RunService.GetRun(player) ~= run
		or (full and not swap)
		or (root.Position - handle.Position).Magnitude > Config.MaxDistance
	then
		return
	end
	for _, guard in takeGuards do
		if not guard(player, model) then
			return
		end
	end
	local silent = model:GetAttribute("SilentSuitcase") == true
	local position = handle.Position
	local parent = model.Parent
	local floor = model:GetPivot() * CFrame.new(0, -model:GetExtentsSize().Y / 2, 0)
	-- Reserve before changing inventory: repeated triggers cannot grant a second copy.
	model:SetAttribute(`Taken_{player.UserId}`, true)
	model:SetAttribute("TakenCount", ((model:GetAttribute("TakenCount") :: number?) or 0) + 1)
	local item: Carried = { rarity = rarity, gate = gate, model = nil }
	carried[player] = list
	if swap then
		-- The worse suitcase is left where the better one lay.
		local dropped = list[swap]
		if dropped.model then
			dropped.model:Destroy()
		end
		list[swap] = item
		attachToBack(player, item, swap)
		spawnSuitcase(parent, floor, dropped.rarity, dropped.gate, run, player.UserId)
	else
		table.insert(list, item)
		attachToBack(player, item, #list)
	end
	Feedback.Send(player, "Suitcase", { rarity = rarity, position = position, silent = silent })
	local tier = AllConfig.Feedback.Tiers[rarity]
	if tier and tier.Server then
		Feedback.Broadcast("Announce", { text = `{player.DisplayName} found a {string.upper(rarity)} suitcase at GATE {gate}`, rarity = rarity, owner = player })
	end
	refreshAttributes(player)
	print(`[SuitcaseService] {player.Name} took a {rarity} suitcase at gate {gate}`)
end

spawnSuitcase = function(parent: Instance, cframe: CFrame, rarity: string, gate: number, run, owner: number?)
	local model = templates[rarity]:Clone()
	local height = model:GetExtentsSize().Y
	model:PivotTo(cframe * CFrame.new(0, height / 2, 0))
	model:SetAttribute("PickupOwner", owner)
	CollectionService:AddTag(model, "PersonalPickup")
	model:SetAttribute("Rarity", rarity)
	model:SetAttribute("Gate", gate)
	model:SetAttribute("SilentSuitcase", parent:GetAttribute("MuteSuitcases") == true)
	addGlow(model, getRarity(rarity))
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = PROMPT_NAME
	prompt.ActionText = "Take"
	prompt.ObjectText = `{rarity} suitcase`
	prompt.HoldDuration = Config.TakeSeconds
	prompt.MaxActivationDistance = 8
	prompt.RequiresLineOfSight = false
	-- One prompt per key, the one you look at: with AlwaysShow, two suitcases side by side both showed
	-- and one press of the key took both.
	prompt.Exclusivity = Enum.ProximityPromptExclusivity.OnePerButton
	prompt.Parent = model.PrimaryPart
	prompt.Triggered:Connect(function(player: Player)
		take(player, model, rarity, gate, run)
	end)
	model.Name = "Suitcase"
	model.Parent = parent
	return model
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
	local rolled = rarity or rollFor(run, index, 0)
	spawnSuitcase(room, CFrame.new(spot.Position) * yaw, rolled, index, run)
	return true
end

-- One suitcase every RoomsPerSuitcase rooms from MinRoomIndex (2, 4, 6...), on a steady beat a
-- player can count on; if that room has no place for it, it goes in the next one that does.
local function onRoomGenerated(room: Model, index: number, run)
	if run.tutorial or index < Config.MinRoomIndex or Progression.IsArrival(run, index) then
		return
	end
	local state = run.data.Suitcases
	if (index - Config.MinRoomIndex) % Config.RoomsPerSuitcase == 0 then
		state.owed += 1
	end
	if state.owed > 0 and placeInRoom(room, index, run, nil) then
		state.owed -= 1
	end
end

-- Studio tests (Debug): a suitcase lying in the player's run, taken as its prompt would.
function SuitcaseService.DebugTake(player: Player, model: Model)
	assert(game:GetService("RunService"):IsStudio(), "Studio only")
	take(player, model, model:GetAttribute("Rarity") :: string, (model:GetAttribute("Gate") :: number?) or 1, RunService.GetRun(player))
end

-- The tutorial's suitcase, of a set rarity (TutorialService).
function SuitcaseService.PlaceInRoom(room: Model, index: number, run, rarity: string)
	placeInRoom(room, index, run, rarity)
end

-- A suitcase set down at a given point (its floor), `rowsDeeper` rows deeper in the rarity table
-- than the room: the carousel's bags (CarouselService), each one rarer than the last.
function SuitcaseService.PlaceAt(room: Model, at: CFrame, index: number, run, rowsDeeper: number, rarity: string?): Model
	return spawnSuitcase(room, at, rarity or rollFor(run, index, rowsDeeper), index, run)
end

-- A rarity rolled for a room, `rowsDeeper` rows deeper (CarouselService keeps its drops rising).
function SuitcaseService.RollRarity(run, index: number, rowsDeeper: number): string
	return rollFor(run, index, rowsDeeper)
end

-- Every guard must agree (MimicService's bites, LabService's sealed case).
function SuitcaseService.SetTakeGuard(guard: (player: Player, model: Model) -> boolean)
	table.insert(takeGuards, guard)
end

-- A challenge's prize (RunChallengeService): one row deeper in the rarity table than the room,
-- set down at the given point (its floor).
function SuitcaseService.PlaceReward(room: Model, at: CFrame, index: number, run)
	spawnSuitcase(room, at, rollFor(run, index, 1), index, run)
end

-- Every dark wing hides one, and it tends to be rarer than the rooms around it.
function SuitcaseService.PlaceWingSuitcase(wing: Model, index: number, run)
	local point = (wing:FindFirstChild("Spawns") :: Folder):FindFirstChild("Suitcase") :: Attachment
	local state = run.data.Suitcases
	local yaw = CFrame.Angles(0, state.pointRng:NextNumber() * 2 * math.pi, 0)
	spawnSuitcase(wing, CFrame.new(point.WorldPosition) * yaw, rollFor(run, index, 1), index, run)
end

local function onPlayerLeftRun(run, player: Player, kind: string)
	local list = carried[player] or {}
	carried[player] = nil
	-- The lucky break counts suitcases brought home, not picked up: one lost by fainting (or left
	-- for a better one) does not end a drought.
	if kind == "Extracted" and not run.tutorial then
		for _, item in list do
			recordTaken(player, item.rarity)
		end
	end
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
	-- The release cut scene shows the suitcase a ghost came out of (ReleaseCinematic).
	local previews = folder:Clone()
	previews.Name = "SuitcasePreviews"
	previews.Parent = ReplicatedStorage
	for _, wing in (ServerStorage:WaitForChild("Wings") :: Folder):GetChildren() do
		local point = (wing:FindFirstChild("Spawns") :: Folder):FindFirstChild("Suitcase")
		assert(point and point:IsA("Attachment"), `{wing.Name}: needs a Spawns/Suitcase attachment`)
	end

	RunService.OnRunCreated(function(run)
		-- Own streams: suitcases must not change which rooms a seed generates.
		run.data.Suitcases = {
			rng = Random.new(run.seed + 18),
			pointRng = Random.new(run.seed + 19),
			-- Suitcases still to place (a room with no place for one passes it on).
			owed = 0,
		}
	end)
	RunService.OnPlayerLeftRun(onPlayerLeftRun)
	RoomService.OnRoomGenerated(onRoomGenerated)
	-- Perks change how many fit on the back (BIG BACKPACK) and what they weigh.
	PerkEvents.OnChanged(function(player: Player)
		player:SetAttribute("MaxSuitcases", Perks.MaxSuitcases(player))
		Movement.Refresh(player)
	end)

	local function onPlayerAdded(player: Player)
		player:SetAttribute("SuitcaseCount", 0)
		player:SetAttribute("MaxSuitcases", Perks.MaxSuitcases(player))
		player:SetAttribute("CarriedSuitcases", "")
		player.CharacterAdded:Connect(function()
			task.defer(Movement.Refresh, player)
		end)
		-- Runs are walked slower than the hangar (Config.Movement.RunWalkSpeed).
		player:GetAttributeChangedSignal("RunId"):Connect(function()
			Movement.Refresh(player)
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
