--!strict
-- Carried suitcases on the HUD, coloured by rarity, and no Take prompts while the player cannot
-- carry more. The server owns SuitcaseCount and CarriedSuitcases, and validates every pickup.
-- Suitcases lying in a run shine by rarity (sparkles, then a beam of light), and the first time a
-- rare one comes into view and in sight, a sting plays (Config.Feedback). All of it is local.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AllConfig = require(Shared:WaitForChild("Config") :: ModuleScript) :: any
local Config = AllConfig.Suitcases
local FeedbackConfig = AllConfig.Feedback
local RunUtil = require(Shared:WaitForChild("RunUtil") :: ModuleScript) :: any
local Feedback = require(script.Parent:WaitForChild("FeedbackController") :: ModuleScript) :: any

local PROMPT_NAME = "TakeSuitcase"
local FULL_COLOR = Color3.fromRGB(255, 160, 70)
local SPOT_INTERVAL = 0.25
local BEAM_HEIGHT = 26

local SuitcaseController = {}

local player: Player
local title: TextLabel
local titleColor = Color3.new(1, 1, 1)
local items: { TextLabel } = {}
local prompts: { [ProximityPrompt]: boolean } = {}
-- Suitcases lying in runs that are rare enough to be spotted, and whether they have been.
local spottable: { [Model]: boolean } = {}
local lastCount = 0

local function refresh()
	local count = (player:GetAttribute("SuitcaseCount") :: number?) or 0
	local names = string.split((player:GetAttribute("CarriedSuitcases") :: string?) or "", ",")
	title.Visible = count > 0
	-- In first person the suitcases on the back are out of sight: the HUD says what they cost.
	local slow = string.format("%g", count * Config.SlowPerSuitcase)
	title.Text = `SUITCASES {count}/{Config.MaxCarried} · -{slow} SPEED`
	title.TextColor3 = if count >= Config.MaxCarried then FULL_COLOR else titleColor
	for i, label in items do
		local name = names[i]
		local shown = i <= count and name ~= nil and name ~= ""
		label.Visible = shown
		if shown then
			label.Text = string.upper(name)
			label.TextColor3 = Feedback.GetRarityColor(name)
		end
	end
	-- The row just taken pops.
	if count > lastCount and items[count] then
		local label = items[count]
		local scale = label:FindFirstChildOfClass("UIScale") or Instance.new("UIScale")
		scale.Parent = label
		scale.Scale = 1.6
		TweenService:Create(scale, TweenInfo.new(0.4, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	end
	lastCount = count
	local full = count >= Config.MaxCarried
	for prompt in prompts do
		prompt.Enabled = not full
	end
end

local function watchPrompt(instance: Instance)
	if instance:IsA("ProximityPrompt") and instance.Name == PROMPT_NAME then
		prompts[instance] = true
		instance.Enabled = ((player:GetAttribute("SuitcaseCount") :: number?) or 0) < Config.MaxCarried
		instance.Destroying:Connect(function()
			prompts[instance] = nil
		end)
	end
end

local function addShine(model: Model, rarity: string)
	local handle = model.PrimaryPart
	if not handle then
		return
	end
	local rank = Feedback.GetRarityRank(rarity)
	local color = Feedback.GetRarityColor(rarity)
	if rank >= Feedback.GetRarityRank(FeedbackConfig.SparkleFrom) then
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
	if rank >= Feedback.GetRarityRank(FeedbackConfig.BeamFrom) then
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
	if rank >= Feedback.GetRarityRank(FeedbackConfig.SpotFrom) and spottable[model] == nil then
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
		if rarity and instance.Parent then
			addShine(instance, rarity)
		end
	end)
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
		if not spotted and handle and model:IsDescendantOf(run) then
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
						Feedback.PlaySound(FeedbackConfig.SpotSoundId, 0.7)
						Feedback.Toast(`Something glints… {string.upper(rarity)} SUITCASE`, Feedback.GetRarityColor(rarity))
					end
				end
			end
		end
	end
end

function SuitcaseController.Start()
	player = Players.LocalPlayer
	local list = (player:WaitForChild("PlayerGui") :: PlayerGui):WaitForChild("SuitcaseHUD"):WaitForChild("List")
	title = list:WaitForChild("Title") :: TextLabel
	titleColor = title.TextColor3
	for i = 1, Config.MaxCarried do
		items[i] = list:WaitForChild(`Item{i}`) :: TextLabel
	end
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
	player:GetAttributeChangedSignal("CarriedSuitcases"):Connect(refresh)
	lastCount = (player:GetAttribute("SuitcaseCount") :: number?) or 0
	refresh()
	task.spawn(function()
		while true do
			task.wait(SPOT_INTERVAL)
			checkSpotted()
		end
	end)
end

return SuitcaseController
