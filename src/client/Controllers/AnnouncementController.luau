--!strict
-- Renders The Announcement from the phase the server writes on the State of the local player's run:
-- sounds and lights.
-- The board text is BoardUIController's; who faints is decided on the server.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = (require(Shared:WaitForChild("Config") :: ModuleScript) :: any).Announcement
local RunUtil = require(Shared:WaitForChild("RunUtil") :: ModuleScript) :: any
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
	-- The local player's run; in the hangar there is none, which reads as no announcement.
	local runState: Instance? = nil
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

	local function getPhase(): string?
		return runState and runState:GetAttribute("AnnouncementPhase") :: string?
	end

	local function isWarning(): boolean
		return getPhase() == "Warning"
	end

	-- Leaving the run in the middle of an announcement just cuts it, without the all-clear.
	local function silence()
		chime:Stop()
		voice:Stop()
		buildUp:Stop()
		wave:Stop()
		dangerFade:Cancel()
		danger:Stop()
		AtmosphereController.SetWarning(false, Config.WarningSeconds)
		AtmosphereController.SetWave(false, 0)
		inWave = false
	end

	local function onPhaseChanged()
		local phase = getPhase()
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

	local connection: RBXScriptConnection? = nil
	local hurryConnection: RBXScriptConnection? = nil
	RunUtil.WatchMyRun(function(run: Instance?)
		if connection then
			connection:Disconnect()
			connection = nil
		end
		if hurryConnection then
			hurryConnection:Disconnect()
			hurryConnection = nil
		end
		silence()
		runState = run and run:FindFirstChild("State")
		if runState then
			connection = runState:GetAttributeChangedSignal("AnnouncementPhase"):Connect(onPhaseChanged)
			-- Everyone seated: the server brings the wave forward, so the build-up starts now.
			local state = runState
			hurryConnection = state:GetAttributeChangedSignal("AnnouncementHurry"):Connect(function()
				if state:GetAttribute("AnnouncementHurry") == true and isWarning() and not buildUp.IsPlaying then
					buildUp:Play()
				end
			end)
			if getPhase() == "Wave" then
				onPhaseChanged()
			end
		end
	end)
end

return AnnouncementController
