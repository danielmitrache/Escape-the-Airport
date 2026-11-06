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

local GHOST_TAG = "Ghost"

export type GhostData = {
	type: string,
	rarity: string,
	era: string,
	mutation: string,
	destination: string,
	gate: number,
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
	return {
		type = types[rng:NextInteger(1, #types)].Name,
		rarity = rarity,
		era = Config.Eras[rng:NextInteger(1, #Config.Eras)].Name,
		mutation = mutation.Name,
		destination = destinations[rng:NextInteger(1, #destinations)],
		gate = gate,
	}
end

local function getEra(name: string): any
	for _, era in Config.Eras do
		if era.Name == name then
			return era
		end
	end
	return Config.Eras[1]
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
	gui.Size = UDim2.fromScale(4.5, 1.2)
	gui.StudsOffset = Vector3.new(0, 2, 0)
	-- Only up close: from afar, a full cell's tags would pile up.
	gui.MaxDistance = 22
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
	local parts = { data.era }
	if data.mutation ~= "None" then
		table.insert(parts, string.upper(data.mutation))
	end
	table.insert(parts, `→ {data.destination}`)
	details.Text = table.concat(parts, " · ")
	details.Parent = gui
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

-- Builds the ghost and stands it on the pad, facing the aisle.
function GhostService.Spawn(data: GhostData, stand: CFrame, parent: Instance, owner: Player): Model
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
	model.Name = data.type
	local humanoid = model:FindFirstChildOfClass("Humanoid") :: Humanoid
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = true
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.CastShadow = false
			if part.Name ~= "HumanoidRootPart" then
				part.Transparency = Config.Transparency
				part.Material = Enum.Material.SmoothPlastic
			end
		end
	end
	local height = model:GetExtentsSize().Y
	model:PivotTo(stand * CFrame.new(0, height / 2, 0))
	for key, value in data do
		model:SetAttribute(key, value)
	end
	model:SetAttribute("OwnerUserId", owner.UserId)
	addTag(model, data)
	addMutationEffect(model, data)
	CollectionService:AddTag(model, GHOST_TAG)
	model.Parent = parent
	return model
end

return GhostService
