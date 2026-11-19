--!strict
-- The Main Terminal's room sounds, on this client: each kind of room has its own (the room's
-- TerminalAmbience, set by MainTerminalDressing; WardSoundBank's loops), faded in as the player walks
-- into it and out as they leave. The room the player is in comes from the server (AssistRoom,
-- NewPlayerAssistService).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Bank = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("WardSoundBank") :: ModuleScript) :: any

local MainTerminalController = {}

-- The room sounds sit a little under the Ward's, which are louder by design.
local VOLUME_SCALE = 0.8
local STEP_SECONDS = 0.2

local player: Player
local current: Model? = nil
local ambience: Sound? = nil

local function currentRoom(): Model?
	local id = player:GetAttribute("RunId")
	local index = player:GetAttribute("AssistRoom")
	local runs = workspace:FindFirstChild("Runs")
	local run = id and runs and runs:FindFirstChild(`Run_{id}`)
	local rooms = run and run:FindFirstChild("Rooms")
	local room = rooms and index and rooms:FindFirstChild(`Room_{index}`)
	if room and room:IsA("Model") and player:GetAttribute("InWing") == nil then
		return room
	end
	return nil
end

local function changeRoom(room: Model?)
	if room == current then return end
	current = room
	local previous = ambience
	ambience = nil
	if previous then
		TweenService:Create(previous, TweenInfo.new(0.6), { Volume = 0 }):Play()
		task.delay(0.65, function() previous:Destroy() end)
	end
	local style = room and room:GetAttribute("TerminalAmbience") :: string?
	local entry = style and Bank.Ambience[style]
	if not entry then return end
	local sound = Instance.new("Sound")
	sound.Name, sound.SoundId = "TerminalRoomAmbience", entry.Id
	sound.Volume, sound.PlaybackSpeed, sound.Looped = 0, entry.Speed, true
	sound.Parent = SoundService
	ambience = sound
	sound:Play()
	TweenService:Create(sound, TweenInfo.new(1), { Volume = entry.Volume * VOLUME_SCALE }):Play()
end

function MainTerminalController.Start()
	player = Players.LocalPlayer
	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed < STEP_SECONDS then return end
		elapsed = 0
		changeRoom(currentRoom())
	end)
end

return MainTerminalController
