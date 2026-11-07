--!strict
-- Sounds for the big moments, and the hangar's music. All local, from what the server already says:
--   - the flashlight's click of other players (FlashlightOn), from their head;
--   - arriving in a run (RunId set), stepping into a dark wing (InWing set);
--   - the run ending through EXIT or by fainting (RunEnd feedback, as the screen goes black);
--   - music in the hangar, a playlist in turn, faded out in the terminal.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = (require(Shared:WaitForChild("Config") :: ModuleScript) :: any).Feedback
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

	Players.PlayerAdded:Connect(watchFlashlight)
	for _, other in Players:GetPlayers() do
		watchFlashlight(other)
	end

	music = Instance.new("Sound")
	music.Name = "LobbyMusic"
	music.Volume = 0
	music.Looped = false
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
		if player:GetAttribute("InWing") ~= nil then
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
