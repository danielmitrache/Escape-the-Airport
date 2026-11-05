--!strict
-- Renders The Announcement from the phase the server writes on RunState: sounds and lights.
-- The board text is BoardUIController's; who faints is decided on the server.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = (require(Shared:WaitForChild("Config") :: ModuleScript) :: any).Announcement
local AtmosphereController = require(script.Parent:WaitForChild("AtmosphereController") :: ModuleScript) :: any

local AnnouncementController = {}

local function makeSound(name: string, soundId: string, volume: number): Sound
	local sound = Instance.new("Sound")
	sound.Name = name
	sound.SoundId = soundId
	sound.Volume = volume
	sound.Parent = SoundService
	return sound
end

function AnnouncementController.Start()
	local runState = ReplicatedStorage:WaitForChild("RunState")
	local chime = makeSound("AnnouncementChime", Config.ChimeSoundId, Config.ChimeVolume)
	local voice = makeSound("AnnouncementVoice", Config.VoiceSoundId, Config.VoiceVolume)
	local buildUp = makeSound("AnnouncementBuildUp", Config.BuildUpSoundId, Config.BuildUpVolume)
	local wave = makeSound("AnnouncementWave", Config.WaveSoundId, Config.WaveVolume)
	local danger = makeSound("AnnouncementDanger", Config.DangerSoundId, Config.DangerVolume)
	danger.Looped = true
	local allClear = makeSound("AnnouncementAllClear", Config.AllClearSoundId, Config.AllClearVolume)
	local dangerFade = TweenService:Create(danger, TweenInfo.new(Config.DangerFadeSeconds), { Volume = 0 })
	dangerFade.Completed:Connect(function(state: Enum.PlaybackState)
		if state == Enum.PlaybackState.Completed then
			danger:Stop()
		end
	end)
	local inWave = false

	local function isWarning(): boolean
		return runState:GetAttribute("AnnouncementPhase") == "Warning"
	end

	local function onPhaseChanged()
		local phase = runState:GetAttribute("AnnouncementPhase")
		if phase == "Warning" then
			chime:Play()
			AtmosphereController.SetWarning(true, Config.WarningSeconds)
			task.delay(Config.VoiceDelay, function()
				if isWarning() then
					voice:Play()
				end
			end)
			task.delay(Config.WarningSeconds - Config.BuildUpLead, function()
				if isWarning() then
					buildUp:Play()
				end
			end)
		elseif phase == "Wave" then
			inWave = true
			voice:Stop()
			wave:Play()
			dangerFade:Cancel()
			danger.Volume = Config.DangerVolume
			danger:Play()
			AtmosphereController.SetWarning(false, Config.WarningSeconds)
			AtmosphereController.SetWave(true, Config.WaveFadeSeconds)
		else
			voice:Stop()
			buildUp:Stop()
			AtmosphereController.SetWarning(false, Config.WarningSeconds)
			AtmosphereController.SetWave(false, Config.WaveFadeSeconds)
			if inWave then
				inWave = false
				dangerFade:Play()
				allClear:Play()
			end
		end
	end

	runState:GetAttributeChangedSignal("AnnouncementPhase"):Connect(onPhaseChanged)
	if runState:GetAttribute("AnnouncementPhase") == "Wave" then
		onPhaseChanged()
	end
end

return AnnouncementController
