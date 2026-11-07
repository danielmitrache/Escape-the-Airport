--!strict
-- Ghosts: the passengers who never left. A hatched suitcase gives one, rolled on the server:
-- its type (by the suitcase's rarity), era, mutation and destination; the deeper the suitcase was
-- found, the likelier the rare variations. A ghost stands on a free pad of its owner's cell as a
-- semi-transparent R15 avatar with a tag above its head. Clients make it float.
-- Not yet (M6B): Miles production, clothes and accessories, saving.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AllConfig = require(Shared:WaitForChild("Config") :: ModuleScript) :: any
local Config = AllConfig.Ghosts
local SuitcaseConfig = AllConfig.Suitcases
local Costumes = require(script.Parent.Parent:WaitForChild("Util"):WaitForChild("GhostCostumes") :: ModuleScript) :: any

local GHOST_TAG = "Ghost"
local COLLISION_GROUP = "Ghosts"

-- Players walk through ghosts: their group collides with nothing, registered once, as the module loads.
local PhysicsService = game:GetService("PhysicsService")
if not PhysicsService:IsCollisionGroupRegistered(COLLISION_GROUP) then
	PhysicsService:RegisterCollisionGroup(COLLISION_GROUP)
end
for _, group in PhysicsService:GetRegisteredCollisionGroups() do
	PhysicsService:CollisionGroupSetCollidable(COLLISION_GROUP, group.name, false)
end

export type GhostData = {
	type: string,
	rarity: string,
	era: string,
	mutation: string,
	destination: string,
	gate: number,
	-- One of a kind (rolled at hatching; ghosts saved before these existed get them on load).
	id: string?,
	height: number?,
	weight: number?,
	year: number?,
}

local GhostService = {}

local rng = Random.new()

local function pickWeighted(entries: { any }, weightOf: (any) -> number): any
	local total = 0
	for _, entry in entries do
		total += weightOf(entry)
	end
	local roll = rng:NextNumber() * total
	for _, entry in entries do
		roll -= weightOf(entry)
		if roll <= 0 then
			return entry
		end
	end
	return entries[#entries]
end

local function findMutation(name: string): any
	for _, mutation in Config.Mutations do
		if mutation.Name == name then
			return mutation
		end
	end
	return Config.Mutations[1]
end

local function findType(rarity: string, name: string): any
	for _, entry in Config.Types[rarity] do
		if entry.Name == name then
			return entry
		end
	end
	return Config.Types[rarity][1]
end

local function rarityColor(name: string): Color3
	for _, rarity in SuitcaseConfig.Rarities do
		if rarity.Name == name then
			return rarity.Color
		end
	end
	return Color3.new(1, 1, 1)
end

function GhostService.Roll(rarity: string, gate: number): GhostData
	local types = Config.Types[rarity] or Config.Types.Common
	local depthBonus = 1 + gate / Config.DepthFactor
	local mutation = pickWeighted(Config.Mutations, function(entry): number
		return if entry.Name == "None" then entry.Weight else entry.Weight * depthBonus
	end)
	local rareDestination = rng:NextNumber() < Config.RareDestinationChance * depthBonus
	local destinations = if rareDestination then Config.RareDestinations else Config.Destinations
	return GhostService.FillSpecimen({
		type = types[rng:NextInteger(1, #types)].Name,
		rarity = rarity,
		era = Config.Eras[rng:NextInteger(1, #Config.Eras)].Name,
		mutation = mutation.Name,
		destination = destinations[rng:NextInteger(1, #destinations)],
		gate = gate,
	})
end

local function getEra(name: string): any
	for _, era in Config.Eras do
		if era.Name == name then
			return era
		end
	end
	return Config.Eras[1]
end

-- What makes this ghost one of a kind: an ID, a height, a weight and the year it started waiting.
-- Only the missing ones are rolled, so a saved ghost keeps its own.
function GhostService.FillSpecimen(data: GhostData): GhostData
	local scale = findType(data.rarity, data.type).Scale or 1
	if data.id == nil then
		data.id = string.format("%06d", rng:NextInteger(0, 999999))
	end
	if data.height == nil then
		data.height = math.floor(rng:NextNumber(Config.HeightCm[1], Config.HeightCm[2]) * scale + 0.5)
	end
	if data.weight == nil then
		local metres = (data.height :: number) / 100
		data.weight = math.floor(metres * metres * rng:NextNumber(Config.BodyMassIndex[1], Config.BodyMassIndex[2]) + 0.5)
	end
	if data.year == nil then
		local years = getEra(data.era).Years
		data.year = rng:NextInteger(years[1], years[2])
	end
	return data
end

-- Miles per second: the rarity's rate, times the mutation's bonus, times the rare destination's.
function GhostService.GetRate(data: GhostData): number
	local rate = Config.MilesPerSecond[data.rarity] or 0
	rate *= Config.MutationMultiplier[data.mutation] or 1
	if table.find(Config.RareDestinations, data.destination) then
		rate *= Config.RareDestinationMultiplier
	end
	return rate
end

-- A ghost's data back from its model's attributes.
function GhostService.ReadData(model: Instance): GhostData
	return {
		type = model:GetAttribute("type") :: string,
		rarity = model:GetAttribute("rarity") :: string,
		era = model:GetAttribute("era") :: string,
		mutation = model:GetAttribute("mutation") :: string,
		destination = model:GetAttribute("destination") :: string,
		gate = (model:GetAttribute("gate") :: number?) or 1,
		id = model:GetAttribute("id") :: string?,
		height = model:GetAttribute("height") :: number?,
		weight = model:GetAttribute("weight") :: number?,
		year = model:GetAttribute("year") :: number?,
	}
end

local function bodyColor(data: GhostData): Color3
	local color = findType(data.rarity, data.type).Color:Lerp(getEra(data.era).Tint, Config.EraTint)
	local mutation = findMutation(data.mutation)
	if mutation.Color then
		color = color:Lerp(mutation.Color, if data.mutation == "Cancelled" then 0.9 else 0.55)
	end
	return color
end

local function addTag(model: Model, data: GhostData)
	local head = model:FindFirstChild("Head") :: BasePart?
	if not head then
		return
	end
	local gui = Instance.new("BillboardGui")
	gui.Name = "GhostTag"
	-- Sized in studs, so neighbours' tags do not run into each other.
	gui.Size = UDim2.fromScale(3.4, 0.9)
	gui.StudsOffset = Vector3.new(0, 1.6, 0)
	-- Only up close: from afar, a full cell's tags would pile up.
	gui.MaxDistance = 14
	gui.LightInfluence = 0
	gui.Parent = head
	local name = Instance.new("TextLabel")
	name.Size = UDim2.new(1, 0, 0.5, 0)
	name.BackgroundTransparency = 1
	name.Font = Enum.Font.GothamBold
	name.TextScaled = true
	name.TextColor3 = rarityColor(data.rarity)
	name.TextStrokeTransparency = 0.5
	name.Text = string.upper(data.type)
	name.Parent = gui
	local details = Instance.new("TextLabel")
	details.Size = UDim2.new(1, 0, 0.45, 0)
	details.Position = UDim2.fromScale(0, 0.52)
	details.BackgroundTransparency = 1
	details.Font = Enum.Font.RobotoMono
	details.TextScaled = true
	details.TextColor3 = Color3.fromRGB(230, 230, 220)
	details.TextStrokeTransparency = 0.5
	local parts = if data.id then { `#{data.id}`, data.era } else { data.era }
	if data.mutation ~= "None" then
		table.insert(parts, string.upper(data.mutation))
	end
	table.insert(parts, `→ {data.destination}`)
	table.insert(parts, `+{GhostService.GetRate(data)}/s`)
	details.Text = table.concat(parts, " · ")
	details.Parent = gui
end

-- Newer rigs come with AnimationConstraints (physics joints). A ghost is a statue that only clients
-- pose, so each joint becomes a plain Motor6D at the same spot, posed through its Transform.
local function useRigidJoints(model: Model)
	for _, joint in model:GetDescendants() do
		if joint:IsA("AnimationConstraint") then
			local a0, a1 = joint.Attachment0, joint.Attachment1
			if a0 and a1 and a0.Parent and a1.Parent then
				local motor = Instance.new("Motor6D")
				motor.Name = joint.Name
				motor.Part0 = a0.Parent :: BasePart
				motor.Part1 = a1.Parent :: BasePart
				motor.C0 = a0.CFrame
				motor.C1 = a1.CFrame
				motor.Parent = a1.Parent
			end
			joint:Destroy()
		elseif joint:IsA("BallSocketConstraint") then
			joint:Destroy()
		end
	end
end

-- The type's clothes and props, welded to the rig's attachments.
local function addCostume(model: Model, ghostType: string, scale: number)
	local folder = Instance.new("Folder")
	folder.Name = "Costume"
	for _, piece in Costumes[ghostType] or {} do
		local attachment = model:FindFirstChild(piece.at, true) :: Attachment?
		if attachment and attachment.Parent and attachment.Parent:IsA("BasePart") then
			local part = Instance.new("Part")
			part.Name = "CostumePiece"
			part.Size = piece.size * scale
			if piece.shape then
				part.Shape = piece.shape
			end
			part.Color = piece.color
			part.Material = piece.material or Enum.Material.SmoothPlastic
			part.Transparency = Config.CostumeTransparency
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.CastShadow = false
			part.Massless = true
			-- In the body part's own frame (Y up), at the attachment's spot: some rig attachments are
			-- turned (the grips), which would send "up" sideways.
			local body = attachment.Parent :: BasePart
			local offset = piece.offset
			local spot = body.CFrame * CFrame.new(attachment.Position)
			part.CFrame = spot * CFrame.new(offset.Position * scale) * offset.Rotation
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = attachment.Parent :: BasePart
			weld.Part1 = part
			weld.Parent = part
			part.Parent = folder
		end
	end
	folder.Parent = model
end

local function addMutationEffect(model: Model, data: GhostData)
	local head = model:FindFirstChild("Head") :: BasePart?
	local torso = model:FindFirstChild("UpperTorso") :: BasePart?
	if data.mutation == "Soaked" and torso then
		local drip = Instance.new("ParticleEmitter")
		drip.Name = "Drips"
		drip.Rate = 8
		drip.Lifetime = NumberRange.new(0.6, 0.9)
		drip.Speed = NumberRange.new(0)
		drip.Acceleration = Vector3.new(0, -20, 0)
		drip.Size = NumberSequence.new(0.1)
		drip.Color = ColorSequence.new(Color3.fromRGB(150, 200, 235))
		drip.Shape = Enum.ParticleEmitterShape.Box
		drip.Parent = torso
	elseif data.mutation == "Delayed" and torso then
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(255, 200, 80)
		light.Range = 8
		light.Brightness = 1.5
		light.Parent = torso
	elseif data.mutation == "Red-Eye" and head then
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(255, 40, 40)
		light.Range = 6
		light.Brightness = 3
		light.Parent = head
	end
end

local function rarityRank(name: string): number
	for i, rarity in SuitcaseConfig.Rarities do
		if rarity.Name == name then
			return i
		end
	end
	return 1
end

-- The rig comes with a dynamic head, which does not draw at all once it is see-through. It is hidden
-- and a classic head, welded to it, takes its place: it turns with the neck like the old one.
local function addClassicHead(model: Model, color: Color3)
	local head = model:FindFirstChild("Head") :: BasePart?
	if not head then
		return
	end
	for _, child in head:GetChildren() do
		if child:IsA("FaceControls") or child:IsA("WrapTarget") or child:IsA("Decal") then
			child:Destroy()
		end
	end
	head.Transparency = 1
	local classic = Instance.new("Part")
	classic.Name = "GhostHead"
	classic.Size = Vector3.new(1.2, 1.2, 1.2) * (head.Size.Y / 1.18)
	classic.CFrame = head.CFrame
	classic.Color = color
	classic.Material = Config.Material
	classic.Transparency = Config.Transparency
	classic.CanCollide = false
	classic.CanQuery = false
	classic.CanTouch = false
	classic.CastShadow = false
	classic.Massless = true
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Head
	mesh.Scale = Vector3.new(1.25, 1.25, 1.25)
	mesh.Parent = classic
	local face = Instance.new("Decal")
	face.Name = "Face"
	face.Texture = "rbxasset://textures/face.png"
	face.Face = Enum.NormalId.Front
	face.Transparency = 0.2
	face.Parent = classic
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = head
	weld.Part1 = classic
	weld.Parent = classic
	classic.Parent = model
end

-- What makes a ghost a ghost: legs fading into nothing, mist drifting off it, a faint light, and
-- from Rare up an outline and eyes that glow, in the rarity's colour.
local function addSpectacle(model: Model, data: GhostData, color: Color3)
	local glow = rarityColor(data.rarity)
	local rank = rarityRank(data.rarity)
	local fade = { LeftUpperLeg = 0.5, RightUpperLeg = 0.5, LeftLowerLeg = 0.7, RightLowerLeg = 0.7, LeftFoot = 0.88, RightFoot = 0.88 }
	for name, transparency in fade do
		local part = model:FindFirstChild(name) :: BasePart?
		if part then
			part.Transparency = math.max(part.Transparency, transparency)
		end
	end
	local torso = model:FindFirstChild("UpperTorso") :: BasePart?
	local lower = model:FindFirstChild("LowerTorso") :: BasePart?
	if lower then
		local mist = Instance.new("ParticleEmitter")
		mist.Name = "Mist"
		mist.Texture = "rbxasset://textures/particles/smoke_main.dds"
		mist.Color = ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.4))
		mist.LightEmission = 0.4
		mist.Rate = 3 + rank
		mist.Lifetime = NumberRange.new(1.5, 2.5)
		mist.Speed = NumberRange.new(0.2, 0.6)
		mist.Acceleration = Vector3.new(0, -0.6, 0)
		mist.SpreadAngle = Vector2.new(40, 40)
		mist.EmissionDirection = Enum.NormalId.Bottom
		mist.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 2) })
		mist.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.75), NumberSequenceKeypoint.new(1, 1) })
		mist.Parent = lower
	end
	if torso then
		local light = Instance.new("PointLight")
		light.Name = "GhostLight"
		light.Color = glow
		light.Range = 5 + rank
		light.Brightness = 0.6 + rank * 0.15
		light.Parent = torso
		if rank >= 4 then
			local motes = Instance.new("ParticleEmitter")
			motes.Name = "Motes"
			motes.Texture = "rbxasset://textures/particles/sparkles_main.dds"
			motes.Color = ColorSequence.new(glow)
			motes.LightEmission = 1
			motes.Rate = rank * 1.5
			motes.Lifetime = NumberRange.new(1, 2)
			motes.Speed = NumberRange.new(0.3, 1)
			motes.SpreadAngle = Vector2.new(180, 180)
			motes.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.3, 0.2), NumberSequenceKeypoint.new(1, 0) })
			motes.Parent = torso
		end
	end
	if rank >= 3 then
		local outline = Instance.new("Highlight")
		outline.Name = "Outline"
		outline.FillTransparency = 0.85
		outline.FillColor = glow
		outline.OutlineColor = glow
		outline.OutlineTransparency = if rank >= 5 then 0 else 0.35
		outline.DepthMode = Enum.HighlightDepthMode.Occluded
		outline.Parent = model
		local head = model:FindFirstChild("GhostHead") :: BasePart?
		if head then
			for _, side in { -1, 1 } do
				local eye = Instance.new("Part")
				eye.Name = "Eye"
				eye.Shape = Enum.PartType.Ball
				eye.Size = Vector3.new(0.16, 0.16, 0.16) * (head.Size.Y / 1.2)
				eye.Material = Enum.Material.Neon
				eye.Color = glow
				eye.CanCollide = false
				eye.CanQuery = false
				eye.CanTouch = false
				eye.CastShadow = false
				eye.Massless = true
				eye.CFrame = head.CFrame * CFrame.new(side * 0.2 * head.Size.X, 0.12 * head.Size.Y, -0.5 * head.Size.Z)
				local weld = Instance.new("WeldConstraint")
				weld.Part0 = head
				weld.Part1 = eye
				weld.Parent = eye
				eye.Parent = model
			end
		end
	end
end

-- Builds the ghost and stands it on the pad, facing the aisle.
function GhostService.Spawn(data: GhostData, stand: CFrame, parent: Instance, owner: Player?): Model
	local entry = findType(data.rarity, data.type)
	local scale = entry.Scale or 1
	local color = bodyColor(data)
	local description = Instance.new("HumanoidDescription")
	description.HeadColor = color
	description.TorsoColor = color
	description.LeftArmColor = color
	description.RightArmColor = color
	description.LeftLegColor = color
	description.RightLegColor = color
	description.HeightScale = scale
	description.WidthScale = scale
	description.DepthScale = scale
	description.HeadScale = scale
	local model = Players:CreateHumanoidModelFromDescription(description, Enum.HumanoidRigType.R15)
	useRigidJoints(model)
	model.Name = data.type
	local humanoid = model:FindFirstChildOfClass("Humanoid") :: Humanoid
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	-- An Animator would put every joint back each frame, undoing the idle poses clients give it.
	local animator = humanoid:FindFirstChildOfClass("Animator")
	if animator then
		animator:Destroy()
	end
	local animate = model:FindFirstChild("Animate")
	if animate then
		animate:Destroy()
	end
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			-- Only the root is anchored: the limbs hang on their joints, so clients can pose them.
			part.Anchored = part.Name == "HumanoidRootPart"
			part.Massless = true
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.CastShadow = false
			if part.Name ~= "HumanoidRootPart" then
				part.Transparency = Config.Transparency
				part.Material = Config.Material
			end
		end
	end
	-- A ghost is never in anyone's way, whatever its Humanoid would like to switch on.
	humanoid.EvaluateStateMachine = false
	humanoid.RequiresNeck = false
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.CollisionGroup = COLLISION_GROUP
		end
	end
	addClassicHead(model, color)
	addCostume(model, data.type, scale)
	-- Feet on the pad: the rig's pivot is its root, which stands HipHeight plus half its own height up.
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart
	model.PrimaryPart = root
	model:PivotTo(stand * CFrame.new(0, humanoid.HipHeight + root.Size.Y / 2, 0))
	for key, value in data do
		model:SetAttribute(key, value)
	end
	if owner then
		model:SetAttribute("OwnerUserId", owner.UserId)
	end
	addTag(model, data)
	addMutationEffect(model, data)
	addSpectacle(model, data, color)
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.CanCollide = false
			part.CollisionGroup = COLLISION_GROUP
		end
	end
	CollectionService:AddTag(model, GHOST_TAG)
	model.Parent = parent
	return model
end


-- One still model of every ghost type in ReplicatedStorage/GhostPreviews, for the Registry's
-- pictures: plain (Modern, no mutation), without a tag, posed as they spawn, all anchored.
local function buildPreviews()
	local folder = Instance.new("Folder")
	folder.Name = "GhostPreviews"
	for rarity, types in Config.Types do
		for _, entry in types do
			local model = GhostService.Spawn({
				type = entry.Name,
				rarity = rarity,
				era = "Modern",
				mutation = "None",
				destination = "",
				gate = 1,
			}, CFrame.new(), folder, nil)
			CollectionService:RemoveTag(model, GHOST_TAG)
			local tag = model:FindFirstChild("GhostTag", true)
			if tag then
				tag:Destroy()
			end
			for _, part in model:GetDescendants() do
				if part:IsA("BasePart") then
					part.Anchored = true
				end
			end
		end
	end
	folder.Parent = ReplicatedStorage
end

task.defer(buildPreviews)

return GhostService
