--!strict
-- No Take prompts while the player cannot carry more (the server owns SuitcaseCount and validates
-- every pickup; RunHudController shows what is carried). Suitcases lying in a run announce
-- themselves by rarity (Config.Feedback): sparkles, a beam of light, motes, pulses on the floor,
-- turning rays, a sound heard only from inside its room, a tint on the screen for the very rarest,
-- and a sting the first time a rare one comes into view and in sight. All of it is local. With a
-- full back the prompt offers a swap for the worst one carried, when this one is better.

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local PersonalPickup = require(Shared.PersonalPickup)
local AllConfig = require(Shared:WaitForChild("Config") :: ModuleScript) :: any
local Config = AllConfig.Suitcases
local FeedbackConfig = AllConfig.Feedback
local RunUtil = require(Shared:WaitForChild("RunUtil") :: ModuleScript) :: any
local Art = require(Shared.UIAssets)
local Feedback = require(script.Parent:WaitForChild("FeedbackController") :: ModuleScript) :: any

local PROMPT_NAME = "TakeSuitcase"
local SPOT_INTERVAL = 0.25
local BEAM_HEIGHT = 26
local RAYS_SIZE = 12
local RAYS_SPEED = 25
local PULSE_SECONDS = 1.6
local PULSE_WIDTH = 16
local ROOM_MARGIN = 1
local ROOM_FADE = TweenInfo.new(0.5)
-- The sound starts this close at full volume (the room gate decides whether it is heard at all).
local SOUND_FULL_DISTANCE = 20

local SuitcaseController = {}

local player: Player
local prompts: { [ProximityPrompt]: boolean } = {}
-- Suitcases lying in runs that are rare enough to be spotted, and whether they have been.
local spottable: { [Model]: boolean } = {}
-- Their turning rays, and the ones that tint the screen as the player comes near.
local rays: { ImageLabel } = {}
local tinting: { [Model]: any } = {}
-- Every suitcase's room and sounds: heard from inside the room only.
local inRooms: { [Model]: any } = {}
local tint: ColorCorrectionEffect
local blur: BlurEffect

-- On a full back, only a suitcase better than the worst one carried can be taken: it swaps.
local function refreshPrompt(prompt: ProximityPrompt)
	local count = (player:GetAttribute("SuitcaseCount") :: number?) or 0
	local max = (player:GetAttribute("MaxSuitcases") :: number?) or Config.MaxCarried
	local full = count >= max
	local suitcase = prompt:FindFirstAncestorOfClass("Model")
	local rank = Feedback.GetRarityRank(suitcase and suitcase:GetAttribute("Rarity") or "Common")
	local worst = math.huge
	for _, name in string.split((player:GetAttribute("CarriedSuitcases") :: string?) or "", ",") do
		if name ~= "" then
			worst = math.min(worst, Feedback.GetRarityRank(name))
		end
	end
	prompt.Enabled = suitcase ~= nil and not PersonalPickup.IsHidden(suitcase, player.UserId)
		and player:GetAttribute("Downed") ~= true and (not full or rank > worst)
	prompt.ActionText = if full then "Swap" else "Take"
end

local function refresh()
	for prompt in prompts do
		refreshPrompt(prompt)
	end
end

local function watchPrompt(instance: Instance)
	if instance:IsA("ProximityPrompt") and instance.Name == PROMPT_NAME then
		prompts[instance] = true
		local suitcase = instance:FindFirstAncestorOfClass("Model")
		if suitcase then
			local changed = suitcase:GetAttributeChangedSignal(`Taken_{player.UserId}`):Connect(function()
				refreshPrompt(instance)
			end)
			instance.Destroying:Once(function() changed:Disconnect() end)
		end
		task.defer(refreshPrompt, instance)
		instance.Destroying:Connect(function()
			prompts[instance] = nil
		end)
	end
end

local function addSparkles(handle: BasePart, color: Color3, rank: number)
	local sparkles = Instance.new("ParticleEmitter")
	sparkles.Name = "RaritySparkles"
	sparkles.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	sparkles.Color = ColorSequence.new(color)
	sparkles.LightEmission = 1
	sparkles.Rate = 3 + rank * 2
	sparkles.Lifetime = NumberRange.new(0.8, 1.6)
	sparkles.Speed = NumberRange.new(0.5, 2)
	sparkles.SpreadAngle = Vector2.new(180, 180)
	sparkles.Acceleration = Vector3.new(0, 1.5, 0)
	sparkles.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.3, 0.35),
		NumberSequenceKeypoint.new(1, 0),
	})
	sparkles.Parent = handle
end

local function addBeam(handle: BasePart, color: Color3, rank: number)
	local bottom = Instance.new("Attachment")
	bottom.Name = "BeamBottom"
	bottom.Parent = handle
	local top = Instance.new("Attachment")
	top.Name = "BeamTop"
	top.Position = handle.CFrame:VectorToObjectSpace(Vector3.new(0, BEAM_HEIGHT, 0))
	top.Parent = handle
	local beam = Instance.new("Beam")
	beam.Name = "RarityBeam"
	beam.Attachment0 = bottom
	beam.Attachment1 = top
	beam.FaceCamera = true
	beam.LightEmission = 1
	beam.LightInfluence = 0
	beam.Width0 = 1.2 + rank * 0.15
	beam.Width1 = 0.2
	beam.Color = ColorSequence.new(color)
	beam.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.35),
		NumberSequenceKeypoint.new(1, 1),
	})
	beam.Parent = handle
end

-- Slow points of light rising around the suitcase.
local function addMotes(handle: BasePart, color: Color3, rank: number)
	local motes = Instance.new("ParticleEmitter")
	motes.Name = "RarityMotes"
	motes.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	motes.Color = ColorSequence.new(color, Color3.new(1, 1, 1))
	motes.LightEmission = 1
	motes.Rate = rank * 2
	motes.Lifetime = NumberRange.new(2, 3.5)
	motes.Speed = NumberRange.new(1.5, 3.5)
	motes.SpreadAngle = Vector2.new(35, 35)
	motes.EmissionDirection = Enum.NormalId.Top
	motes.Drag = 0.5
	motes.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.2, 0.7),
		NumberSequenceKeypoint.new(1, 0),
	})
	motes.Parent = handle
end

-- A ring of light spreading over the floor, again and again.
local function addFloorPulse(model: Model, handle: BasePart, color: Color3)
	local size = model:GetExtentsSize()
	local disc = Instance.new("Part")
	disc.Name = "RarityPulse"
	disc.Shape = Enum.PartType.Cylinder
	disc.Anchored = true
	disc.CanCollide, disc.CanQuery, disc.CanTouch, disc.CastShadow = false, false, false, false
	disc.Material = Enum.Material.Neon
	disc.Color = color
	disc.Transparency = 0.45
	disc.Size = Vector3.new(0.1, 1, 1)
	disc.CFrame = CFrame.new(handle.Position - Vector3.new(0, size.Y / 2 - 0.1, 0)) * CFrame.Angles(0, 0, math.pi / 2)
	disc.Parent = model
	TweenService:Create(disc, TweenInfo.new(PULSE_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, -1), {
		Size = Vector3.new(0.1, PULSE_WIDTH, PULSE_WIDTH),
		Transparency = 1,
	}):Play()
end

local function addRays(handle: BasePart, color: Color3)
	local board = Instance.new("BillboardGui")
	board.Name = "RarityRays"
	board.Size = UDim2.fromScale(RAYS_SIZE, RAYS_SIZE)
	board.LightInfluence = 0
	board.MaxDistance = 120
	board.Adornee = handle
	local image = Instance.new("ImageLabel")
	image.Size = UDim2.fromScale(1, 1)
	image.BackgroundTransparency = 1
	image.Image = Art.ShopRays
	image.ImageColor3 = color
	image.ImageTransparency = 0.35
	image.Parent = board
	board.Parent = handle
	table.insert(rays, image)
end

local FINDING_SOUNDS = false

-- Silent until the player is inside the suitcase's room (a check in checkRooms); then the sound's
-- own roll-off makes it grow as they come near.
local function addProximitySound(handle: BasePart, proximity: any): { any }
	local sounds = {}
	for i, layer in proximity.Layers do
		local sound = Instance.new("Sound")
		sound.Name = `RarityHum{i}`
		sound.SoundId = layer.SoundId
		sound.Volume = 0
		sound.PlaybackSpeed = layer.Pitch or 1
		sound.Looped = true
		sound.RollOffMode = Enum.RollOffMode.Linear
		sound.RollOffMinDistance = SOUND_FULL_DISTANCE
		sound.RollOffMaxDistance = proximity.Distance
		sound.Parent = handle
		sound:Play()
		table.insert(sounds, { Sound = sound, Volume = layer.Volume })
	end
	return sounds
end

local function addShine(model: Model, rarity: string)
	local handle = model.PrimaryPart
	if not handle then
		return
	end
	local rank = Feedback.GetRarityRank(rarity)
	local color = Feedback.GetRarityColor(rarity)
	local function from(name: string): boolean
		return rank >= Feedback.GetRarityRank(name)
	end
	if from(FeedbackConfig.SparkleFrom) then
		addSparkles(handle, color, rank)
	end
	if from(FeedbackConfig.BeamFrom) then
		addBeam(handle, color, rank)
		addMotes(handle, color, rank)
	end
	if from(FeedbackConfig.PulseFrom) then
		addFloorPulse(model, handle, color)
	end
	if from(FeedbackConfig.RaysFrom) then
		addRays(handle, color)
		tinting[model] = { Color = color, Distance = FeedbackConfig.TintDistance, Blur = rarity == "Secret" }
		model.Destroying:Connect(function()
			tinting[model] = nil
		end)
	end
	local proximity = FeedbackConfig.Proximity[rarity]
	local room = model.Parent
	local silent = model:GetAttribute("SilentSuitcase") == true or (room and room:GetAttribute("MuteSuitcases") == true)
	if room and room:IsA("Model") then
		local box, size = room:GetBoundingBox()
		inRooms[model] = {
			Box = box,
			Half = size / 2 + Vector3.one * ROOM_MARGIN,
			-- Finding one makes no sound (hums, pings and stings were too much, and the same every
			-- time): only taking it does (FeedbackController, Suitcase). FINDING_SOUNDS brings them back.
			Sounds = if FINDING_SOUNDS and proximity and not silent then addProximitySound(handle, proximity) else {},
			Rarity = rarity,
			Inside = false,
			Pinged = silent or not FINDING_SOUNDS,
		}
		model.Destroying:Connect(function()
			inRooms[model] = nil
		end)
	end
	if not silent and from(FeedbackConfig.SpotFrom) and spottable[model] == nil then
		spottable[model] = false
		model.Destroying:Connect(function()
			spottable[model] = nil
		end)
	end
end

local function watchSuitcase(instance: Instance)
	if not instance:IsA("Model") or instance.Name ~= "Suitcase" then
		return
	end
	-- Attributes and parts can land a moment after the model.
	task.defer(function()
		local rarity = instance:GetAttribute("Rarity") :: string?
		if not instance.PrimaryPart then
			task.wait(0.5)
		end
		if rarity and instance.Parent and not PersonalPickup.IsHidden(instance, player.UserId) then
			addShine(instance, rarity)
		end
	end)
end

-- The player walking into a suitcase's room: its sound fades in, and the ones too plain for a sting
-- ping once to say one is here.
local function checkRooms()
	local run = RunUtil.GetMyRun()
	local position = workspace.CurrentCamera.CFrame.Position
	for model, state in inRooms do
		local point = state.Box:PointToObjectSpace(position)
		local inside = not PersonalPickup.IsHidden(model, player.UserId) and run ~= nil and model:IsDescendantOf(run)
			and math.abs(point.X) <= state.Half.X and math.abs(point.Y) <= state.Half.Y and math.abs(point.Z) <= state.Half.Z
		if inside ~= state.Inside then
			state.Inside = inside
			for _, entry in state.Sounds do
				TweenService:Create(entry.Sound, ROOM_FADE, { Volume = if inside then entry.Volume else 0 }):Play()
			end
			if inside and not state.Pinged then
				state.Pinged = true
				if Feedback.GetRarityRank(state.Rarity) < Feedback.GetRarityRank(FeedbackConfig.SpotFrom) then
					local tier = Feedback.GetTier(state.Rarity)
					Feedback.PlaySound(tier.Sound, 0.6, tier.Pitch)
				end
			end
		end
	end
end

-- A rare suitcase seen for the first time: on screen, close, and nothing in the way.
local function checkSpotted()
	local run = RunUtil.GetMyRun()
	local character = player.Character
	local camera = workspace.CurrentCamera
	if not run or not character then
		return
	end
	for model, spotted in spottable do
		local handle = model.PrimaryPart
		if not spotted and handle and model:IsDescendantOf(run) and not PersonalPickup.IsHidden(model, player.UserId) then
			local offset = handle.Position - camera.CFrame.Position
			if offset.Magnitude <= FeedbackConfig.SpotDistance then
				local _, onScreen = camera:WorldToViewportPoint(handle.Position)
				if onScreen then
					local params = RaycastParams.new()
					params.FilterType = Enum.RaycastFilterType.Exclude
					params.FilterDescendantsInstances = { character, model }
					local hit = workspace:Raycast(camera.CFrame.Position, offset, params)
					if not hit then
						spottable[model] = true
						local rarity = (model:GetAttribute("Rarity") :: string?) or "Common"
						if FINDING_SOUNDS then
							local tier = Feedback.GetTier(rarity)
							-- Each rarity has its own sting, and the top ones a second on top.
							Feedback.PlaySound(tier.Sound or FeedbackConfig.SpotSoundId, 0.8, tier.Pitch)
							if tier.Sting then
								Feedback.PlaySound(tier.Sting, 0.6)
							end
						end
						Feedback.Toast(`Something glints… {string.upper(rarity)} SUITCASE`, Feedback.GetRarityColor(rarity))
					end
				end
			end
		end
	end
end

local function step()
	local t = os.clock()
	for i = #rays, 1, -1 do
		local image = rays[i]
		if image.Parent then
			image.Rotation = (t * RAYS_SPEED) % 360
		else
			table.remove(rays, i)
		end
	end
	-- The nearest of the very rarest tints the screen, more as the player comes near.
	local closeness, color, secret = 0, Color3.new(1, 1, 1), false
	local run = RunUtil.GetMyRun()
	if run then
		for model, entry in tinting do
			if model.PrimaryPart and model:IsDescendantOf(run) and not PersonalPickup.IsHidden(model, player.UserId) then
				local near = 1 - (model.PrimaryPart.Position - workspace.CurrentCamera.CFrame.Position).Magnitude / entry.Distance
				if near > closeness then
					closeness, color, secret = near, entry.Color, entry.Blur
				end
			end
		end
	end
	tint.TintColor = Color3.new(1, 1, 1):Lerp(color, closeness * FeedbackConfig.TintAmount)
	blur.Size = if secret then closeness * (2 + math.sin(t * 3)) * FeedbackConfig.SecretBlur else 0
end

function SuitcaseController.Start()
	player = Players.LocalPlayer
	tint = Instance.new("ColorCorrectionEffect")
	tint.Name = "SuitcaseTint"
	tint.Parent = Lighting
	blur = Instance.new("BlurEffect")
	blur.Name = "SuitcaseBlur"
	blur.Size = 0
	blur.Parent = Lighting
	local runs = workspace:WaitForChild("Runs")
	runs.DescendantAdded:Connect(function(descendant: Instance)
		watchPrompt(descendant)
		watchSuitcase(descendant)
	end)
	for _, descendant in runs:GetDescendants() do
		watchPrompt(descendant)
		watchSuitcase(descendant)
	end
	player:GetAttributeChangedSignal("SuitcaseCount"):Connect(refresh)
	player:GetAttributeChangedSignal("MaxSuitcases"):Connect(refresh)
	player:GetAttributeChangedSignal("CarriedSuitcases"):Connect(refresh)
	player:GetAttributeChangedSignal("Downed"):Connect(refresh)
	refresh()
	RunService.RenderStepped:Connect(step)
	task.spawn(function()
		while true do
			task.wait(SPOT_INTERVAL)
			checkRooms()
			checkSpotted()
		end
	end)
end

return SuitcaseController
