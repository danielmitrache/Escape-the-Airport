--!strict
-- The Queue on the client: reports where the camera looks while the figure is out, plays its sound
-- when it appears, tints the screen and raises a sound as this player's gaze adds up (the server's
-- QueueGaze attribute, 0 to 1), and rushes the figure at the screen when it takes this player.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = (require(Shared:WaitForChild("Config") :: ModuleScript) :: any).Queue
local RunUtil = require(Shared:WaitForChild("RunUtil") :: ModuleScript) :: any
local Feedback = require(script.Parent:WaitForChild("FeedbackController") :: ModuleScript) :: any

-- The figure rushes from this far in front of the camera to this close.
local LUNGE_FROM = 9
local LUNGE_TO = 1.4
local GAZE_SMOOTHING = 10

local QueueController = {}

local player: Player
local tint: Frame
local edges: Frame
local appearSound: Sound
local gazeSound: Sound
local takenSound: Sound
local shownGaze = 0
local lungeUntil = 0

local function makeSound(id: string, volume: number, looped: boolean): Sound
	local sound = Instance.new("Sound")
	sound.SoundId = id
	sound.Volume = volume
	sound.Looped = looped
	sound.Parent = SoundService
	return sound
end

local function anyShown(): boolean
	local run = RunUtil.GetMyRun()
	local rooms = run and run:FindFirstChild("Rooms")
	if not rooms then
		return false
	end
	for _, room in rooms:GetChildren() do
		if room:GetAttribute("QueueShown") == true then
			return true
		end
	end
	return false
end

local function onShownChanged(room: Instance)
	if room:GetAttribute("QueueShown") ~= true then
		return
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root and room:IsA("Model") and (room:GetPivot().Position - root.Position).Magnitude <= Config.AppearHearRange then
		appearSound:Play()
		Feedback.Alert("DON'T LOOK!", "Keep your eyes off the figure")
	end
end

local function watchRoom(room: Instance)
	room:GetAttributeChangedSignal("QueueShown"):Connect(function()
		onShownChanged(room)
	end)
end

local function lunge(figure: Model)
	if not figure or not figure:IsA("Model") then
		return
	end
	local copy = figure:Clone()
	for _, part in copy:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = true
		end
	end
	copy.Parent = workspace
	figure:Destroy()
	takenSound:Play()
	local started = os.clock()
	lungeUntil = started + Config.LungeSeconds + 0.4
	local connection: RBXScriptConnection
	connection = RunService.RenderStepped:Connect(function()
		local camera = workspace.CurrentCamera
		local progress = math.clamp((os.clock() - started) / Config.LungeSeconds, 0, 1)
		local distance = LUNGE_FROM + (LUNGE_TO - LUNGE_FROM) * progress ^ 2
		local spot = camera.CFrame * CFrame.new(0, -2.2, -distance)
		copy:PivotTo(CFrame.lookAt(spot.Position, camera.CFrame.Position * Vector3.new(1, 0, 1) + Vector3.new(0, spot.Position.Y, 0)))
		if os.clock() >= lungeUntil then
			connection:Disconnect()
			copy:Destroy()
		end
	end)
end

local function render(deltaTime: number)
	local target = (player:GetAttribute("QueueGaze") :: number?) or 0
	if os.clock() < lungeUntil then
		target = 1
	end
	shownGaze += (target - shownGaze) * math.min(1, deltaTime * GAZE_SMOOTHING)
	if shownGaze < 0.005 then
		shownGaze = 0
	end
	local strength = shownGaze * Config.GazeTint
	tint.BackgroundTransparency = 1 - strength
	edges.BackgroundTransparency = 1 - math.min(1, strength * 1.2)
	gazeSound.Volume = Config.GazeVolume * shownGaze
	if shownGaze > 0 and not gazeSound.IsPlaying then
		gazeSound:Play()
	elseif shownGaze == 0 and gazeSound.IsPlaying then
		gazeSound:Stop()
	end
end

function QueueController.Start()
	player = Players.LocalPlayer
	local remotes = ReplicatedStorage:WaitForChild("Remotes") :: Folder
	local lookRemote = remotes:WaitForChild("CameraLook") :: UnreliableRemoteEvent
	local takenRemote = remotes:WaitForChild("QueueTaken") :: RemoteEvent
	local gui = (player:WaitForChild("PlayerGui") :: PlayerGui):WaitForChild("QueueHUD")
	tint = gui:WaitForChild("Tint") :: Frame
	edges = gui:WaitForChild("Edges") :: Frame
	appearSound = makeSound(Config.AppearSoundId, Config.AppearVolume, false)
	gazeSound = makeSound(Config.GazeSoundId, 0, true)
	takenSound = makeSound(Config.TakenSoundId, Config.TakenVolume, false)

	-- Every run's rooms; only the sound checks distance, and other runs are far away.
	RunUtil.WatchRunChild("Rooms", function(rooms: Instance)
		rooms.ChildAdded:Connect(watchRoom)
		for _, room in rooms:GetChildren() do
			watchRoom(room)
		end
	end)
	takenRemote.OnClientEvent:Connect(lunge)
	RunService.RenderStepped:Connect(render)

	task.spawn(function()
		while true do
			task.wait(Config.LookSendInterval)
			local camera = workspace.CurrentCamera
			if camera and anyShown() then
				local cframe = camera.CFrame
				lookRemote:FireServer(cframe.Position, cframe.LookVector)
			end
		end
	end)
end

return QueueController
