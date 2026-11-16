--!strict
-- The rush, driven only by server-confirmed activation: the shot (click, hiss, boom, a jolt of the
-- view), then a pounding heart and hard breathing over a muffled world, throbbing pale edges and a
-- wider view for the speed. In the last seconds the heart slows and the world comes back.
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local ContentProvider = game:GetService("ContentProvider")
local Config = require(RS.Shared.Config).Adrenaline
local Controller = {}

local function edge(parent: Instance, name: string, position: UDim2, size: UDim2, rotation: number): Frame
	local frame = Instance.new("Frame")
	frame.Name, frame.Position, frame.Size = name, position, size
	frame.BorderSizePixel = 0
	frame.BackgroundColor3 = Color3.fromRGB(250, 251, 237)
	frame.BackgroundTransparency = 1
	local gradient = Instance.new("UIGradient")
	gradient.Rotation = rotation
	gradient.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.4, 0.55),
		NumberSequenceKeypoint.new(1, 1),
	})
	gradient.Parent = frame
	frame.Parent = parent
	return frame
end

function Controller.Start()
	local player = Players.LocalPlayer
	local soundFolder = Instance.new("Folder")
	soundFolder.Name, soundFolder.Parent = "AdrenalineSFX", SoundService
	-- Internal body sounds stay clear of WorldSounds' 0.5 gain and Malaise EQ.
	local soundGroup = Instance.new("SoundGroup")
	soundGroup.Name, soundGroup.Volume, soundGroup.Parent = "AdrenalineAudio", 1, SoundService
	local function sound(name: string, id: string, volume: number, looped: boolean): Sound
		local item = Instance.new("Sound")
		item.Name, item.SoundId, item.Volume, item.Looped = name, id, volume, looped
		item.SoundGroup = soundGroup
		item.Parent = soundFolder
		return item
	end
	local useClick = sound("UseClick", Config.UseClickSoundId, Config.UseClickVolume, false)
	local useHiss = sound("UseHiss", Config.UseHissSoundId, Config.UseHissVolume, false)
	useHiss.PlaybackSpeed = Config.UseHissPlaybackSpeed
	local useBoom = sound("UseBoom", Config.UseBoomSoundId, Config.UseBoomVolume, false)
	local pulse = sound("Pulse", Config.PulseSoundId, 0, true)
	local breath = sound("Breath", Config.BreathSoundId, 0, true)
	local cues = {useClick, useHiss, useBoom}
	local loops = {pulse, breath}
	task.spawn(function()
		-- An unavailable sound must never delay or interrupt the ability.
		pcall(function() ContentProvider:PreloadAsync({useClick, useHiss, useBoom, pulse, breath}) end)
	end)

	-- Our own EQ on the world group, next to Malaise's; each controller drives only its own.
	local muffle = Instance.new("EqualizerSoundEffect")
	muffle.Name, muffle.LowGain, muffle.MidGain, muffle.HighGain = "AdrenalineMuffle", 0, 0, 0
	muffle.Enabled = false
	task.spawn(function()
		muffle.Parent = SoundService:WaitForChild("WorldSounds")
	end)

	local lastActivation = 0
	local cueDeadline = 0
	local joltAt = -math.huge
	local pendingCues: {[Sound]: boolean} = {}
	local function onActivation()
		local untilTime = (player:GetAttribute("AdrenalineUntil") :: number?) or 0
		if untilTime <= workspace:GetServerTimeNow() or untilTime == lastActivation
			or player:GetAttribute("RunId") == nil or player:GetAttribute("Downed") == true
			or player:GetAttribute("ExitBlackout") == true then return end
		lastActivation = untilTime
		cueDeadline = workspace:GetServerTimeNow() + 0.5
		joltAt = os.clock()
		for _, item in cues do
			pendingCues[item] = true
		end
		for _, item in loops do
			item:Stop()
		end
	end
	player:GetAttributeChangedSignal("AdrenalineUntil"):Connect(onActivation)

	local gui = Instance.new("ScreenGui")
	gui.Name, gui.IgnoreGuiInset, gui.ResetOnSpawn, gui.DisplayOrder = "AdrenalineHUD", true, false, 3
	gui.Enabled = false
	gui.Parent = player:WaitForChild("PlayerGui")
	local edges = {
		edge(gui, "Left", UDim2.new(), UDim2.fromScale(0.24, 1), 0),
		edge(gui, "Right", UDim2.fromScale(0.76, 0), UDim2.fromScale(0.24, 1), 180),
		edge(gui, "Top", UDim2.new(), UDim2.fromScale(1, 0.22), 90),
		edge(gui, "Bottom", UDim2.fromScale(0, 0.78), UDim2.fromScale(1, 0.22), 270),
	}
	-- A white flash for the moment the shot lands.
	local flash = Instance.new("Frame")
	flash.Name, flash.Size, flash.BorderSizePixel = "Flash", UDim2.fromScale(1, 1), 0
	flash.BackgroundColor3 = Color3.fromRGB(255, 255, 245)
	flash.BackgroundTransparency = 1
	flash.Parent = gui

	local correction = Instance.new("ColorCorrectionEffect")
	correction.Name = "AdrenalineRush"
	correction.Enabled = false
	local intensity = 0
	local throbPhase = 0
	local appliedCamera: Camera? = nil
	local previousFov, appliedFov = 70, 70
	-- Restore only our own last FOV; a cutscene changing it retains control.
	RunService:BindToRenderStep("AdrenalineUndoZoom", Enum.RenderPriority.Camera.Value - 3, function()
		if appliedCamera and math.abs(appliedCamera.FieldOfView - appliedFov) < 0.001 then
			appliedCamera.FieldOfView = previousFov
		end
		appliedCamera = nil
	end)
	RunService:BindToRenderStep("AdrenalineRush", Enum.RenderPriority.Camera.Value + 4, function(dt: number)
		local camera = workspace.CurrentCamera
		local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		local present = camera ~= nil and camera.CameraType == Enum.CameraType.Custom
			and player:GetAttribute("RunId") ~= nil and player:GetAttribute("ExitBlackout") ~= true
			and player:GetAttribute("Downed") ~= true and humanoid ~= nil and humanoid.Health > 0
		local remaining = ((player:GetAttribute("AdrenalineUntil") :: number?) or 0) - workspace:GetServerTimeNow()
		for item in pendingCues do
			-- Give cold-cache audio a short grace period without playing stale cues.
			if not present or remaining <= 0 or workspace:GetServerTimeNow() > cueDeadline then
				pendingCues[item] = nil
			elseif item.IsLoaded then
				item.TimePosition = 0
				item:Play()
				pendingCues[item] = nil
			end
		end
		-- 1 through the burst, falling to 0 over the comedown.
		local target = if present then math.clamp(remaining / Config.ComedownSeconds, 0, 1) else 0
		intensity = if present then intensity + (target - intensity) * (1 - math.exp(-dt * 10)) else 0
		local active = present and remaining > 0

		-- The heart races, then slows as the rush leaves; breathing stays heavy a little longer.
		pulse.Volume = Config.PulseVolume * math.sqrt(intensity)
		pulse.PlaybackSpeed = Config.PulsePlaybackSpeed * (0.75 + 0.25 * intensity)
		breath.Volume = Config.BreathVolume * math.sqrt(intensity)
		for _, item in loops do
			if active and item.IsLoaded and not item.IsPlaying then
				item.TimePosition = 0
				item:Play()
			elseif intensity <= 0.005 and item.IsPlaying then
				item:Stop()
			end
		end
		if not present then
			for _, item in cues do
				item:Stop()
			end
		end

		muffle.Enabled = intensity > 0.005
		muffle.HighGain = Config.MuffleHighGain * intensity
		muffle.MidGain = Config.MuffleMidGain * intensity

		local sinceJolt = os.clock() - joltAt
		local jolt = if present then math.exp(-sinceJolt * 7) else 0
		throbPhase = (throbPhase + dt * Config.ThrobRate * pulse.PlaybackSpeed / Config.PulsePlaybackSpeed) % 1
		local throb = 1 - Config.ThrobAmount * (1 - math.abs(math.sin(throbPhase * math.pi)) ^ 6)
		local edgeStrength = math.clamp(intensity * throb + 0.6 * jolt, 0, 1)

		gui.Enabled = intensity > 0.005 or jolt > 0.01
		for _, frame in edges do
			frame.BackgroundTransparency = 1 - Config.EdgeOpacity * edgeStrength
		end
		flash.BackgroundTransparency = 1 - 0.35 * jolt
		if camera then
			correction.Parent = camera
			correction.Enabled = intensity > 0.005 or jolt > 0.01
			correction.Brightness = 0.04 * intensity + 0.12 * jolt
			correction.Contrast = 0.12 * intensity
			correction.Saturation = 0.2 * intensity
			if present and (intensity > 0.005 or jolt > 0.01) then
				previousFov = camera.FieldOfView
				-- The shot pulls the view in for a beat, then it opens wide with the speed.
				local widen = Config.WidenDegrees * intensity * (1 - jolt)
				appliedFov = math.clamp(previousFov + widen - Config.JoltDegrees * jolt, 20, 110)
				camera.FieldOfView = appliedFov
				appliedCamera = camera
			end
		end
	end)
end

return Controller
