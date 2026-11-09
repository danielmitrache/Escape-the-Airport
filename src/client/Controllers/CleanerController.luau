--!strict
-- The sounds of The Cleaner's visits, for the players inside its wing only: a warning that it is
-- coming, a drone while it roams, and a door closing behind it when it is gone. The server owns the
-- wing's CleanerPhase attribute; this only plays what it says.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = (require(Shared:WaitForChild("Config") :: ModuleScript) :: any).Cleaner
local RunUtil = require(Shared:WaitForChild("RunUtil") :: ModuleScript) :: any
local Feedback = require(script.Parent:WaitForChild("FeedbackController") :: ModuleScript) :: any

local CleanerController = {}

local player: Player
local warningSound: Sound
local roamSound: Sound
local goneSound: Sound
local roamTween: Tween?
local watchedWing: Instance?
local phaseConnection: RBXScriptConnection?
local lastPhase: string?

local function makeSound(id: string, volume: number, looped: boolean): Sound
	local sound = Instance.new("Sound")
	sound.SoundId = id
	sound.Volume = volume
	sound.Looped = looped
	sound.Parent = SoundService
	return sound
end

local function fadeRoam(on: boolean)
	if roamTween then
		roamTween:Cancel()
	end
	if on and not roamSound.IsPlaying then
		roamSound.Volume = 0
		roamSound:Play()
	end
	local tween = TweenService:Create(
		roamSound,
		TweenInfo.new(Config.RoamFadeSeconds),
		{ Volume = if on then Config.RoamVolume else 0 }
	)
	if not on then
		tween.Completed:Connect(function(state: Enum.PlaybackState)
			if state == Enum.PlaybackState.Completed then
				roamSound:Stop()
			end
		end)
	end
	roamTween = tween
	tween:Play()
end

-- Entering mid-visit only resumes the drone; the one-off sounds belong to the moment they happen.
local function onPhase(phase: string?, entering: boolean)
	if phase == lastPhase then
		return
	end
	local previous = lastPhase
	lastPhase = phase
	fadeRoam(phase == "Roaming")
	if entering then
		return
	end
	if phase == "Warning" then
		warningSound:Play()
		Feedback.Alert("HIDE!", "The Cleaner is coming")
	elseif phase == "Gone" and previous == "Roaming" then
		goneSound:Play()
	end
end

local function watchWing(wing: Instance?)
	if wing == watchedWing then
		return
	end
	if phaseConnection then
		phaseConnection:Disconnect()
		phaseConnection = nil
	end
	watchedWing = wing
	if not wing then
		warningSound:Stop()
		onPhase(nil, true)
		return
	end
	phaseConnection = wing:GetAttributeChangedSignal("CleanerPhase"):Connect(function()
		onPhase(wing:GetAttribute("CleanerPhase") :: string?, false)
	end)
	onPhase(wing:GetAttribute("CleanerPhase") :: string?, true)
end

local function refreshWing()
	local index = player:GetAttribute("InWing") :: number?
	if not index then
		watchWing(nil)
		return
	end
	-- The wing is in the player'"'"'s own run.
	local run = RunUtil.GetMyRun()
	local wingsFolder = run and run:FindFirstChild("Wings")
	if not wingsFolder then
		watchWing(nil)
		return
	end
	watchWing(wingsFolder:FindFirstChild(`Wing_{index}`) or wingsFolder:WaitForChild(`Wing_{index}`, 5))
end

function CleanerController.Start()
	player = Players.LocalPlayer
	warningSound = makeSound(Config.WarningSoundId, Config.WarningVolume, false)
	roamSound = makeSound(Config.RoamSoundId, 0, true)
	goneSound = makeSound(Config.GoneSoundId, Config.GoneVolume, false)

	player:GetAttributeChangedSignal("InWing"):Connect(function()
		task.spawn(refreshWing)
	end)
	refreshWing()
end

return CleanerController
