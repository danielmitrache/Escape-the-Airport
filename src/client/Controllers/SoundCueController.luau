--!strict
-- Sounds for the big moments, and the hangar's music. All local, from what the server already says:
--   - the flashlight's click of other players (FlashlightOn), from their head;
--   - arriving in a run (RunId set), stepping into a dark wing (InWing set);
--   - the run ending through EXIT or by fainting (RunEnd feedback, as the screen goes black);
--   - music in the hangar, a playlist in turn, faded out in the terminal;
--   - sitting down, hiding in a locker, a key used on a door, the battery running low and out, and
--     the heart beating as Malaise gets high.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = (require(Shared:WaitForChild("Config") :: ModuleScript) :: any).Feedback
local FlashlightConfig = (require(Shared:WaitForChild("Config") :: ModuleScript) :: any).Flashlight
local RunUtil = require(Shared:WaitForChild("RunUtil") :: ModuleScript) :: any
local Feedback = require(script.Parent:WaitForChild("FeedbackController") :: ModuleScript) :: any

local SoundCueController = {}

local player: Player
local music: Sound
local track = 0
local musicWanted = true

local function playAll(ids: { string }, volume: number)
	for _, id in ids do
		Feedback.PlaySound(id, volume)
	end
end

-- The flashlight ------------------------------------------------------------------------------

-- The local player's own click plays on the key press (FlashlightController); this is for the others.
local function watchFlashlight(other: Player)
	if other == player then
		return
	end
	other:GetAttributeChangedSignal("FlashlightOn"):Connect(function()
		local head = other.Character and other.Character:FindFirstChild("Head")
		local on = other:GetAttribute("FlashlightOn") == true
		-- Off clicks a little lower than on.
		Feedback.PlaySound(Config.FlashlightSoundId, Config.FlashlightVolume, if on then 1.1 else 0.9, head)
	end)
end

-- The small moments of a run --------------------------------------------------------------------

local function watchSeated(character: Model)
	local humanoid = character:WaitForChild("Humanoid", 10) :: Humanoid?
	if humanoid then
		humanoid.Seated:Connect(function(active: boolean)
			if active and RunUtil.GetMyRunId() ~= nil then
				Feedback.PlaySound(Config.SitSoundId, Config.SitVolume)
			end
		end)
	end
end

local function watchSmallMoments()
	player.CharacterAdded:Connect(watchSeated)
	if player.Character then
		task.spawn(watchSeated, player.Character)
	end
	player:GetAttributeChangedSignal("Hidden"):Connect(function()
		Feedback.PlaySound(Config.LockerSoundId, Config.LockerVolume)
	end)
	-- A key gone during a run was used on a door (a run that ends takes them too).
	for _, attribute in { "HasKeycard", "HasMasterKey" } do
		player:GetAttributeChangedSignal(attribute):Connect(function()
			if player:GetAttribute(attribute) ~= true and RunUtil.GetMyRunId() ~= nil then
				Feedback.PlaySound(Config.UnlockSoundId, Config.UnlockVolume)
			end
		end)
	end
	local lastBattery = (player:GetAttribute("FlashlightBattery") :: number?) or 0
	player:GetAttributeChangedSignal("FlashlightBattery"):Connect(function()
		local battery = (player:GetAttribute("FlashlightBattery") :: number?) or 0
		local low = FlashlightConfig.LowBattery
		if RunUtil.GetMyRunId() ~= nil and ((lastBattery >= low and battery < low) or (lastBattery > 0 and battery <= 0)) then
			Feedback.PlaySound(Config.BatteryLowSoundId, Config.BatteryLowVolume, if battery <= 0 then 0.6 else 0.85)
		end
		lastBattery = battery
	end)
	local heart = Instance.new("Sound")
	heart.Name = "Heartbeat"
	heart.SoundId = Config.HeartbeatSoundId
	heart.Looped = true
	heart.Volume = 0
	heart.Parent = SoundService
	RunService.Heartbeat:Connect(function()
		local malaise = (player:GetAttribute("Malaise") :: number?) or 0
		local strength = if RunUtil.GetMyRunId() ~= nil then math.clamp((malaise - Config.HeartbeatFrom) / (100 - Config.HeartbeatFrom), 0, 1) else 0
		heart.Volume = strength * Config.HeartbeatVolume
		heart.PlaybackSpeed = 1 + strength * 0.4
		if strength > 0 and not heart.IsPlaying then
			heart:Play()
		elseif strength <= 0 and heart.IsPlaying then
			heart:Stop()
		end
	end)
end

-- The hangar's music --------------------------------------------------------------------------

local function nextTrack()
	track = track % #Config.LobbyMusicIds + 1
	music.SoundId = Config.LobbyMusicIds[track]
	music.TimePosition = 0
	music:Play()
end

local function setMusic(wanted: boolean)
	musicWanted = wanted
	local info = TweenInfo.new(Config.LobbyMusicFade)
	if wanted then
		if not music.IsPlaying then
			if track == 0 then
				nextTrack()
			else
				music:Resume()
			end
		end
		TweenService:Create(music, info, { Volume = Config.LobbyMusicVolume }):Play()
	else
		TweenService:Create(music, info, { Volume = 0 }):Play()
		task.delay(Config.LobbyMusicFade, function()
			if not musicWanted then
				music:Pause()
			end
		end)
	end
end

function SoundCueController.Start()
	player = Players.LocalPlayer
	watchSmallMoments()

	Players.PlayerAdded:Connect(watchFlashlight)
	for _, other in Players:GetPlayers() do
		watchFlashlight(other)
	end

	music = Instance.new("Sound")
	music.Name = "LobbyMusic"
	music.Volume = 0
	music.Looped = false
	-- In the Music group, which the release cut scene silences while it plays.
	music.SoundGroup = SoundService:FindFirstChild("Music") :: SoundGroup?
	music.Parent = SoundService
	music.Ended:Connect(function()
		if musicWanted then
			nextTrack()
		end
	end)

	local wasInRun = false
	RunUtil.WatchMyRun(function(run: Instance?)
		local inRun = run ~= nil
		if inRun and not wasInRun then
			playAll(Config.RunStartSoundIds, Config.RunStartVolume)
		end
		wasInRun = inRun
		setMusic(not inRun)
	end)

	player:GetAttributeChangedSignal("InWing"):Connect(function()
		if player:GetAttribute("InWing") ~= nil and player:GetAttribute("InMimicHold") ~= true then
			Feedback.PlaySound(Config.WingSoundId, Config.WingVolume)
		end
	end)

	local remote = (ReplicatedStorage:WaitForChild("Remotes") :: Folder):WaitForChild("Feedback") :: RemoteEvent
	remote.OnClientEvent:Connect(function(kind: string, payload: any)
		if kind ~= "RunEnd" or type(payload) ~= "table" then
			return
		end
		if payload.kind == "Extracted" then
			Feedback.PlaySound(Config.ExtractedSoundId, Config.ExtractedVolume)
			Feedback.ScreenFlash(0.35, Color3.fromRGB(190, 255, 200))
		elseif payload.kind == "Fainted" then
			playAll(Config.FaintedSoundIds, Config.FaintedVolume)
			Feedback.ScreenFlash(0.6, Color3.fromRGB(150, 20, 20))
			Feedback.Shake(0.5)
		end
	end)
end

return SoundCueController
