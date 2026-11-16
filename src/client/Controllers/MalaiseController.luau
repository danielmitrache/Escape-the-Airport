--!strict
-- Renders the Malaise attribute the server writes on the local Player: vignette, muffled sound and
-- a slight sway of the camera (the bar is RunHudController's). It decides nothing.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = (require(Shared:WaitForChild("Config") :: ModuleScript) :: any).Malaise

local RENDER_STEP = "MalaiseEffects"
local RENDER_STEP_UNDO = "MalaiseUndoSway"

local MalaiseController = {}

local worldSounds: SoundGroup

local function adopt(instance: Instance)
	-- A sound already in a group of its own (the hangar's music, in Music) keeps it.
	if instance:IsA("Sound") and instance.SoundGroup == nil then
		instance.SoundGroup = worldSounds
	end
end

-- 0 below the threshold, 1 at full Malaise.
local function strength(value: number, threshold: number): number
	return math.clamp((value - threshold) / (Config.Max - threshold), 0, 1)
end

function MalaiseController.Start()
	local player = Players.LocalPlayer
	local gui = (player:WaitForChild("PlayerGui") :: PlayerGui):WaitForChild("MalaiseHUD")
	local edges = gui:WaitForChild("Vignette"):GetChildren()

	worldSounds = Instance.new("SoundGroup")
	worldSounds.Name = "WorldSounds"
	worldSounds.Parent = SoundService
	local equalizer = Instance.new("EqualizerSoundEffect")
	equalizer.Parent = worldSounds

	-- Ambience lives on SoundService and on the parts of the runs; the player's own sounds stay clear.
	for _, instance in SoundService:GetDescendants() do
		adopt(instance)
	end
	SoundService.DescendantAdded:Connect(adopt)
	local rooms = workspace:WaitForChild("Runs")
	for _, instance in rooms:GetDescendants() do
		adopt(instance)
	end
	rooms.DescendantAdded:Connect(adopt)

	-- The camera scripts build each frame on the previous camera CFrame, so the sway has to come
	-- off before they run; otherwise it would add up and tilt the view for good.
	local appliedSway = CFrame.identity
	RunService:BindToRenderStep(RENDER_STEP_UNDO, Enum.RenderPriority.Camera.Value - 1, function()
		local camera = workspace.CurrentCamera
		camera.CFrame *= appliedSway:Inverse()
		appliedSway = CFrame.identity
	end)

	local shown = 0
	RunService:BindToRenderStep(RENDER_STEP, Enum.RenderPriority.Camera.Value + 1, function(deltaTime: number)
		local value = if player:GetAttribute("Spectating") == true then 0 else (player:GetAttribute("Malaise") :: number?) or 0
		if player:GetAttribute("Spectating") == true then shown = 0 end
		-- The server updates in steps; this keeps the effects from stepping with it.
		shown += (value - shown) * math.min(deltaTime * Config.EffectSmoothing, 1)

		local vignette = strength(shown, Config.VignetteFrom)
		for _, edge in edges do
			(edge :: Frame).BackgroundTransparency = 1 - vignette
		end

		local muffle = strength(shown, Config.MuffleFrom)
		equalizer.HighGain = Config.MuffleHighGain * muffle
		equalizer.MidGain = Config.MuffleMidGain * muffle

		local touchFactor = if UserInputService.TouchEnabled then Config.SwayTouchFactor else 1
		local sway = strength(shown, Config.SwayFrom) ^ 2 * touchFactor
		if sway > 0 then
			local now = os.clock()
			local amount = math.rad(Config.SwayDegrees) * sway
			appliedSway = CFrame.Angles(
				math.sin(now * Config.SwaySpeed * 0.7) * amount * 0.4,
				0,
				math.sin(now * Config.SwaySpeed) * amount
			)
			local camera = workspace.CurrentCamera
			camera.CFrame *= appliedSway
		end
	end)
end

return MalaiseController
