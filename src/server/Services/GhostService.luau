--!strict
-- Passenger identities and economy stay saved as before; presentation is rebuilt from a deterministic R15 rig.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local PhysicsService = game:GetService("PhysicsService")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local AllConfig = require(Shared.Config) :: any
local Config = AllConfig.Ghosts
local Economy = require(Shared.Economy) :: any
local Presentation = require(Shared.GhostPresentation)
local Util = script.Parent.Parent.Util
local Rig = require(Util.GhostRig)
local FaceSeparator = require(Util.FaceSeparator)
local Costumes = require(Util.GhostCostumes)
local Effects = require(Util.GhostEffects)
local GhostService = {}
local rng = Random.new()
local COLLISION_GROUP = "Ghosts"
if not PhysicsService:IsCollisionGroupRegistered(COLLISION_GROUP) then PhysicsService:RegisterCollisionGroup(COLLISION_GROUP) end
for _, group in PhysicsService:GetRegisteredCollisionGroups() do PhysicsService:CollisionGroupSetCollidable(COLLISION_GROUP, group.name, false) end

export type GhostData = { type: string, rarity: string, era: string, mutation: string, destination: string, gate: number,
	id: string?, height: number?, weight: number?, year: number? }

local function pickWeighted(entries: { any }, weightOf: (any) -> number): any
	local total = 0
	for _, entry in entries do total += weightOf(entry) end
	local roll = rng:NextNumber() * total
	for _, entry in entries do roll -= weightOf(entry) if roll <= 0 then return entry end end
	return entries[#entries]
end
local function findType(rarity: string, name: string): any
	local types = Config.Types[rarity] or Config.Types.Common
	for _, entry in types do if entry.Name == name then return entry end end
	return types[1]
end
local function getEra(name: string): any
	for _, era in Config.Eras do if era.Name == name then return era end end
	return Config.Eras[1]
end
local function findMutation(name: string): any
	for _, mutation in Config.Mutations do if mutation.Name == name then return mutation end end
	return Config.Mutations[1]
end
local function rarityInfo(name: string): (number, Color3)
	for i, rarity in AllConfig.Suitcases.Rarities do if rarity.Name == name then return i, rarity.Color end end
	return 1, Color3.fromRGB(220, 226, 241)
end

function GhostService.FillSpecimen(data: GhostData): GhostData
	local scale = findType(data.rarity, data.type).Scale or 1
	if data.id == nil then data.id = string.format("%06d", rng:NextInteger(0, 999999)) end
	if data.height == nil then data.height = math.floor(rng:NextNumber(Config.HeightCm[1], Config.HeightCm[2]) * scale + 0.5) end
	if data.weight == nil then
		local metres = (data.height :: number) / 100
		data.weight = math.floor(metres * metres * rng:NextNumber(Config.BodyMassIndex[1], Config.BodyMassIndex[2]) + 0.5)
	end
	if data.year == nil then local years = getEra(data.era).Years data.year = rng:NextInteger(years[1], years[2]) end
	return data
end

-- The STARTER PACK's ghost: fixed down to its ID and size (Config.Monetization.StarterGhost).
function GhostService.Starter(): GhostData
	local fixed = AllConfig.Monetization.StarterGhost
	local scale = findType(fixed.Rarity, fixed.Type).Scale or 1
	return { type = fixed.Type, rarity = fixed.Rarity, era = fixed.Era, year = fixed.Year, mutation = fixed.Mutation,
		destination = fixed.Destination, gate = 1, id = fixed.Id, height = math.floor(fixed.HeightCm * scale + 0.5),
		weight = fixed.Weight }
end

-- How much likelier something rare has become after `drought` releases without it (Config.Pity).
local function pityBoost(drought: number?, growth: number): number
	return math.min(Config.Pity.MaxMultiplier, 1 + growth * (drought or 0))
end

-- pity: the player's droughts (profile Pity), or nil for a roll that ignores them. typeName fixes
-- the type (a grant such as the STARTER PACK's); everything else is rolled as usual.
function GhostService.Roll(rarity: string, gate: number, pity: any?, typeName: string?): GhostData
	local types = Config.Types[rarity] or Config.Types.Common
	local depthBonus = 1 + gate / Config.DepthFactor
	local mutations = pity and pity.Mutations or {}
	local mutation = pickWeighted(Config.Mutations, function(entry): number
		return if entry.Name == "None" then entry.Weight else entry.Weight * depthBonus * pityBoost(mutations[entry.Name], Config.Pity.MutationGrowth)
	end)
	local rareChance = Config.RareDestinationChance * depthBonus * pityBoost(pity and pity.RareDestination, Config.Pity.DestinationGrowth)
	local destinations = if rng:NextNumber() < rareChance then Config.RareDestinations else Config.Destinations
	local kind = if typeName then findType(rarity, typeName)
		else pickWeighted(types, function(entry): number return entry.Weight or 1 end)
	return GhostService.FillSpecimen({ type = kind.Name, rarity = rarity,
		era = Config.Eras[rng:NextInteger(1, #Config.Eras)].Name, mutation = mutation.Name,
		destination = destinations[rng:NextInteger(1, #destinations)], gate = gate })
end

-- After a release: the drought of whatever it had ends, every other one grows by one.
function GhostService.RecordPity(pity: any, data: GhostData)
	local rare = table.find(Config.RareDestinations, data.destination) ~= nil
	pity.RareDestination = if rare then 0 else (pity.RareDestination or 0) + 1
	pity.Mutations = pity.Mutations or {}
	for _, mutation in Config.Mutations do
		if mutation.Name ~= "None" then
			pity.Mutations[mutation.Name] = if data.mutation == mutation.Name then 0 else (pity.Mutations[mutation.Name] or 0) + 1
		end
	end
end

function GhostService.GetRate(data: GhostData): number return Economy.GhostRate(data) end

function GhostService.ReadData(model: Instance): GhostData
	return { type = model:GetAttribute("type") :: string, rarity = model:GetAttribute("rarity") :: string,
		era = model:GetAttribute("era") :: string, mutation = model:GetAttribute("mutation") :: string,
		destination = model:GetAttribute("destination") :: string, gate = (model:GetAttribute("gate") :: number?) or 1,
		id = model:GetAttribute("id") :: string?, height = model:GetAttribute("height") :: number?,
		weight = model:GetAttribute("weight") :: number?, year = model:GetAttribute("year") :: number? }
end

local function tag(model: Model, data: GhostData, glow: Color3)
	local gui = Instance.new("BillboardGui")
	gui.Name, gui.Size, gui.StudsOffset = "GhostTag", UDim2.fromScale(4.2, 1.25), Vector3.new(0, 1.1 * model:GetScale(), 0)
	-- Drawn over everything, or the ghost's own hat and aura cover it.
	gui.MaxDistance, gui.LightInfluence, gui.AlwaysOnTop, gui.Parent = 18, 0, true, model:FindFirstChild("Head")
	for index, line in { string.upper(data.type), string.upper(data.rarity), Economy.FormatRate(GhostService.GetRate(data)) } do
		local label = Instance.new("TextLabel")
		label.Name, label.Text, label.Font = ({"Name", "Rarity", "Rate"})[index], line, Enum.Font.FredokaOne
		label.Size, label.Position = UDim2.new(1, 0, if index == 1 then 0.42 else 0.28, 0), UDim2.fromScale(0, ({0, 0.44, 0.72})[index])
		label.BackgroundTransparency, label.TextScaled, label.TextColor3 = 1, true, if index == 2 then glow else Color3.new(1, 1, 1)
		label.TextStrokeColor3, label.TextStrokeTransparency, label.Parent = Color3.fromRGB(11, 16, 30), 0.1, gui
	end
end

local function mutation(model: Model, data: GhostData)
	local torso = model:FindFirstChild("UpperTorso") :: BasePart
	if data.mutation == "Soaked" then
		local drip = Instance.new("ParticleEmitter")
		drip.Name, drip.Rate, drip.Lifetime, drip.Speed = "Drips", 5, NumberRange.new(0.6, 0.9), NumberRange.new(0)
		drip.Acceleration, drip.Size, drip.Color = Vector3.new(0, -12, 0), NumberSequence.new(0.07), ColorSequence.new(Color3.fromRGB(150, 210, 255))
		drip.Parent = torso
	elseif data.mutation == "Delayed" or data.mutation == "Red-Eye" then
		local l = Instance.new("PointLight")
		l.Name, l.Color, l.Range, l.Brightness = "MutationLight", if data.mutation == "Red-Eye" then Color3.fromRGB(255, 56, 80) else Color3.fromRGB(255, 200, 80), 5, 0.7
		l.Parent = torso
	end
end

function GhostService.Spawn(data: GhostData, stand: CFrame, parent: Instance, owner: Player?, preview: boolean?): Model
	local entry = findType(data.rarity, data.type)
	local rank, labelColor = rarityInfo(data.rarity)
	local glow = (Config.VisualAccents or {})[data.rarity] or labelColor
	local color = entry.Color:Lerp(getEra(data.era).Tint, Config.EraTint):Lerp(Color3.fromRGB(208, 238, 255), 0.28)
	local change = findMutation(data.mutation)
	if change.Color then color = color:Lerp(change.Color, if data.mutation == "Cancelled" then 0.75 else 0.40) end
	local scale = (Config.RarityScale[data.rarity] or 1) * ((Config.VisualTypeScale or {})[data.type] or 1)
	local model = Rig.Build(color, glow, rank, data.type)
	model.Name = data.type
	Costumes.Build(model, data.type, glow)
	Effects.Build(model, data.type, rank, glow)
	local effectCount = 0
	for _, node in model:GetDescendants() do if node:IsA("Motor6D") and node:GetAttribute("GhostMotion") then effectCount += 1 end end
	model:SetAttribute("AnimatedEffectCount", effectCount)
	mutation(model, data)
	model:ScaleTo(scale)
	Presentation.Capture(model)
	-- Only a still preview (anchored, never in the workspace) keeps a baked pose. A live ghost's joints
	-- go back to rest when it enters the workspace, but what is welded to a hand stayed where the
	-- pose had put it, and the weld kept that: wands and stamps hung in the air. Live poses come from
	-- the client's idles (HatchController).
	if preview then Presentation.BakePose(model, data.type) end
	-- Parts barely see-through are drawn as see-through all the same, sorted part by part, so
	-- overlapping ones flicker as the camera turns (the Ghost Index's spin most of all). They are
	-- made solid; the clearly faded ones (legs, feet) and glass stay as they are.
	for _, node in model:GetDescendants() do
		if node:IsA("BasePart") and node.Transparency > 0 and node.Transparency < 0.25 and node.Material ~= Enum.Material.Glass then
			node.Transparency = 0
		end
	end
	-- Flush faces flicker too: the smaller part grows just past the other's face.
	FaceSeparator.Separate(model, "Grow", 0.03, math.max(0.03, 0.03 * scale))
	model:SetAttribute("RarityScale", Config.RarityScale[data.rarity] or 1)
	model:SetAttribute("VisualScale", scale)
	model:SetAttribute("RarityRank", rank)
	model:SetAttribute("BodyHeight", 5.43 * scale)
	model:PivotTo(stand * CFrame.new(0, 2.89 * scale, 0))
	for key, value in data do model:SetAttribute(key, value) end
	if owner then model:SetAttribute("OwnerUserId", owner.UserId) end
	tag(model, data, labelColor)
	local lowest = stand.Position.Y
	local radius = 0
	local groundProps = 0
	local root = model.PrimaryPart :: BasePart
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			if part:GetAttribute("GroundProp") then groundProps += 1 end
			part.CanCollide, part.CanTouch, part.CanQuery, part.CollisionGroup = false, false, false, COLLISION_GROUP
			if part.Transparency < 1 then
				local cf, size = part.CFrame, part.Size
				local half = (math.abs(cf.RightVector.Y) * size.X + math.abs(cf.UpVector.Y) * size.Y + math.abs(cf.LookVector.Y) * size.Z) / 2
				lowest = math.min(lowest, cf.Y - half)
				local localCF = root.CFrame:ToObjectSpace(cf)
				local halfX = (math.abs(localCF.RightVector.X) * size.X + math.abs(localCF.UpVector.X) * size.Y + math.abs(localCF.LookVector.X) * size.Z) / 2
				local halfZ = (math.abs(localCF.RightVector.Z) * size.X + math.abs(localCF.UpVector.Z) * size.Y + math.abs(localCF.LookVector.Z) * size.Z) / 2
				local reach = Vector2.new(localCF.X, localCF.Z).Magnitude + Vector2.new(halfX, halfZ).Magnitude
				local group = part.Parent
				if group and group ~= model and group:IsA("Model") and group.PrimaryPart then
					local motor = group.PrimaryPart:FindFirstChildOfClass("Motor6D")
					if motor and motor:GetAttribute("GhostMotion") == "Orbit" then reach += ((motor:GetAttribute("Radius") :: number?) or 0) * scale end
				end
				radius = math.max(radius, reach)
			end
		end
	end
	model:SetAttribute("GroundY", stand.Position.Y)
	model:SetAttribute("GroundPropCount", groundProps)
	model:SetAttribute("HoverClearance", math.max(0, stand.Position.Y - lowest) + 0.22 * scale)
	model:SetAttribute("FootprintRadius", math.max(radius + 0.25 * scale, ((model:GetAttribute("AuraRadius") :: number?) or 0) * scale * 1.08 + 0.25 * scale, if data.type == "The Surfer" then 3.1 * scale elseif data.type == "The Carousel" then 3.0 * scale elseif data.type == "The Honeymooners" then 3.4 * scale elseif data.type == "The Last Bus" then 4.2 * scale else 0))
	CollectionService:AddTag(model, "Ghost")
	model.Parent = parent
	return model
end

local function buildPreviews()
	local folder = Instance.new("Folder")
	folder.Name = "GhostPreviews"
	for _, rarity in AllConfig.Suitcases.Rarities do
		for _, entry in Config.Types[rarity.Name] or {} do
			local model = GhostService.Spawn({ type = entry.Name, rarity = rarity.Name, era = "Modern", mutation = "None", destination = "", gate = 1 }, CFrame.new(), folder, nil, true)
			CollectionService:RemoveTag(model, "Ghost")
			model:SetAttribute("GhostPreview", true)
			local label = model:FindFirstChild("GhostTag", true)
			if label then label:Destroy() end
			for _, part in model:GetDescendants() do if part:IsA("BasePart") then part.Anchored = true end end
			Presentation.Step(Presentation.New(model), 0)
			-- Replication can expose a model before all its parts arrive on the client.
			model:SetAttribute("PreviewDescendantCount", #model:GetDescendants())
		end
		task.wait()
	end
	folder.Parent = ReplicatedStorage
end
task.defer(buildPreviews)
return GhostService
