--!strict
-- The server owns the hold's deadline and fainting. This only renders its LED boards and
-- builds tension for its occupant; all sounds stop on leaving, being downed, or changing runs.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = (require(Shared.Config) :: any).MimicHold
local RunUtil = require(Shared.RunUtil)
local Feedback = require(script.Parent.FeedbackController)

local MimicController = {}
local AMBER = Color3.fromRGB(255, 175, 65)
local RED = Color3.fromRGB(255, 65, 45)

type Display = { Gui: SurfaceGui, Light: PointLight? }

local player: Player
local music: Sound
local ticking: Sound
local alarm: Sound
local current: Model? = nil
local displays: { Display } = {}

local function makeSound(name: string, id: string): Sound
	local sound = Instance.new("Sound")
	sound.Name, sound.SoundId, sound.Volume, sound.Looped = name, id, 0, true
	sound.Parent = SoundService
	return sound
end

local function stop()
	for _, sound in { music, ticking, alarm } do
		sound:Stop()
		sound.Volume = 0
	end
	current = nil
	table.clear(displays)
end

local function getWing(): Model?
	if player:GetAttribute("InMimicHold") ~= true or player:GetAttribute("Downed") == true then return nil end
	local index = player:GetAttribute("InWing")
	local run = RunUtil.GetMyRun()
	local wings = run and run:FindFirstChild("Wings")
	local wing = wings and index and wings:FindFirstChild(`Wing_{index}`)
	return if wing and wing:IsA("Model") and wing:GetAttribute("Mimic") == true then wing else nil
end

local function watch(wing: Model)
	stop()
	current = wing
	music:Play()
	ticking:Play()
	for _, part in wing:GetDescendants() do
		if part:IsA("BasePart") and part:GetAttribute("EvacuationDisplay") == true then
			local gui = part:FindFirstChild("EvacuationGui")
			if gui and gui:IsA("SurfaceGui") then
				table.insert(displays, { Gui = gui, Light = part:FindFirstChild("EvacuationLight") :: PointLight? })
			end
		end
	end
	Feedback.Toast("UNCLAIMED HOLD · Match your bag and leave before the air purge.", AMBER)
end

local function step(dt: number)
	local wing = getWing()
	if not wing then
		if current then stop() end
		return
	end
	-- Parts may replicate after InWing. Retry until both wall displays are present.
	if wing ~= current then watch(wing) end
	if #displays < 2 then
		table.clear(displays)
		for _, part in wing:GetDescendants() do
			if part:IsA("BasePart") and part:GetAttribute("EvacuationDisplay") == true then
				local gui = part:FindFirstChild("EvacuationGui")
				if gui and gui:IsA("SurfaceGui") then
					table.insert(displays, { Gui = gui, Light = part:FindFirstChild("EvacuationLight") :: PointLight? })
				end
			end
		end
	end
	local deadline = wing:GetAttribute("EvacuateAt") :: number?
	if not deadline then return end
	local now = workspace:GetServerTimeNow()
	local remaining = math.max(0, deadline - now)
	local seconds = math.ceil(remaining)
	local urgent = remaining <= Config.WarningSeconds
	local critical = remaining <= Config.CriticalSeconds
	local urgency = 1 - math.clamp(remaining / Config.Seconds, 0, 1)
	local color = if urgent then RED else AMBER
	local pulse = if critical then 0.65 + 0.35 * math.abs(math.sin(now * math.pi * 2)) else 1
	local text = string.format("%02d:%02d", math.floor(seconds / 60), seconds % 60)
	for _, display in displays do
		local gui = display.Gui
		local countdown = gui:FindFirstChild("Countdown") :: TextLabel?
		local title = gui:FindFirstChild("Title") :: TextLabel?
		local status = gui:FindFirstChild("Status") :: TextLabel?
		if countdown then countdown.Text, countdown.TextColor3 = text, color:Lerp(Color3.new(), 1 - pulse) end
		if title then title.TextColor3 = color end
		if status then
			status.TextColor3 = color
			status.Text = if remaining <= 0 then "AIR PURGE ACTIVE · HOLD SEALED"
				elseif critical then "LEAVE NOW. DO NOT STOP FOR BAGS."
				elseif urgent then "AIR PURGE IMMINENT · RETURN TO THE DOOR"
				else "MATCH YOUR BAG. LEAVE BEFORE 00:00."
		end
		local track = gui:FindFirstChild("Track")
		local fill = track and track:FindFirstChild("Remaining") :: Frame?
		if fill then fill.Size, fill.BackgroundColor3 = UDim2.fromScale(remaining / Config.Seconds, 1), color end
		if display.Light then
			display.Light.Color, display.Light.Brightness = color, (if urgent then 1.2 else 0.7) * pulse
		end
	end
	local blend = math.min(1, dt * 4)
	music.Volume += (Config.MusicVolume * (0.55 + urgency * 0.45) - music.Volume) * blend
	music.PlaybackSpeed = 1 + urgency * 0.1
	ticking.Volume += (Config.TickVolume * (0.5 + urgency * 0.5) - ticking.Volume) * blend
	ticking.PlaybackSpeed = if critical then 2.2 else 1 + urgency * 0.5
	if urgent and not alarm.IsPlaying then alarm:Play() end
	alarm.Volume += ((if urgent then Config.AlarmVolume * (if critical then 1 else 0.55) else 0) - alarm.Volume) * blend
	alarm.PlaybackSpeed = if critical then 1.15 else 0.95
end

function MimicController.Start()
	player = Players.LocalPlayer
	music = makeSound("MimicHoldMusic", Config.MusicSoundId)
	music.SoundGroup = SoundService:FindFirstChild("Music") :: SoundGroup?
	ticking = makeSound("MimicHoldTick", Config.TickSoundId)
	alarm = makeSound("MimicHoldAlarm", Config.AlarmSoundId)
	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt: number)
		elapsed += dt
		if elapsed < Config.Tick then return end
		local stepSeconds = elapsed
		elapsed = 0
		step(stepSeconds)
	end)
end

return MimicController
