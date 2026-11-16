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
local enterSound: Sound
local shownGaze = 0
local lungeUntil = 0
-- Figures whose room this player has already walked into (the choir plays once per figure), and
-- each room's box, measured once.
local entered: { [Instance]: boolean } = setmetatable({}, { __mode = "k" }) :: any
local roomBoxes: { [Instance]: { cframe: CFrame, half: Vector3 } } = setmetatable({}, { __mode = "k" }) :: any

-- Its one-shots are long recordings (6-7 s); only the start is wanted. Each plays for `seconds`, then
-- fades out over FADE_SECONDS; hush() fades every one of them at once (it is gone).
local FADE_SECONDS = 0.5
local playToken: { [Sound]: number } = {}

local function fadeOut(sound: Sound)
	if not sound.IsPlaying then
		return
	end
	local token = (playToken[sound] or 0) + 1
	playToken[sound] = token
	local from = sound.Volume
	local started = os.clock()
	task.spawn(function()
		while playToken[sound] == token do
			local t = (os.clock() - started) / FADE_SECONDS
			if t >= 1 then
				sound:Stop()
				break
			end
			sound.Volume = from * (1 - t)
			task.wait()
		end
	end)
end

local function playShort(sound: Sound, volume: number, seconds: number)
	local token = (playToken[sound] or 0) + 1
	playToken[sound] = token
	sound.Volume = volume
	sound.TimePosition = 0
	sound:Play()
	task.delay(seconds, function()
		if playToken[sound] == token then
			fadeOut(sound)
		end
	end)
end

local function hush()
	fadeOut(appearSound)
	fadeOut(enterSound)
end

-- Walking into the room where it waits: a choir, slowed, once per figure (cut short).
local function checkEntered()
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local run = RunUtil.GetMyRun()
	local rooms = run and run:FindFirstChild("Rooms")
	if not root or not rooms then
		return
	end
	for _, room in rooms:GetChildren() do
		local figure = room:FindFirstChild("QueueFigure")
		if figure and not entered[figure] and room:IsA("Model") then
			local box = roomBoxes[room]
			if not box then
				local cframe, size = room:GetBoundingBox()
				box = { cframe = cframe, half = size / 2 }
				roomBoxes[room] = box
			end
			local point = box.cframe:PointToObjectSpace(root.Position)
			if math.abs(point.X) <= box.half.X and math.abs(point.Y) <= box.half.Y and math.abs(point.Z) <= box.half.Z then
				entered[figure] = true
				enterSound.PlaybackSpeed = Config.EnterPitch * (0.97 + math.random() * 0.06)
				playShort(enterSound, Config.EnterVolume, Config.EnterSeconds)
			end
		end
	end
end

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
		-- Gone: its sounds go with it.
		hush()
		return
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root and room:IsA("Model") and (room:GetPivot().Position - root.Position).Magnitude <= Config.AppearHearRange then
		-- Its own sound is the warning; no text on screen.
		playShort(appearSound, Config.AppearVolume, Config.AppearSeconds)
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
	hush()
	playShort(takenSound, Config.TakenVolume, Config.TakenSeconds)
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

-- Where each wing rests relative to the root, the first time it is seen (the server never moves them).
local wingRest: { [Instance]: CFrame } = setmetatable({}, { __mode = "k" }) :: any

-- The eye follows you: it turns to the camera wherever you are, and floats a little. Around it the
-- wheels turn, each on its own tilt (Ring attributes TiltX, TiltZ, Spin), and the six wings turn to
-- face you and beat, slowly.
local function followEyes(now: number)
	local run = RunUtil.GetMyRun()
	local rooms = run and run:FindFirstChild("Rooms")
	local camera = workspace.CurrentCamera
	if not rooms or not camera then
		return
	end
	for _, room in rooms:GetChildren() do
		local figure = room:FindFirstChild("QueueFigure")
		local root = figure and figure:FindFirstChild("Root") :: BasePart?
		local eye = figure and figure:FindFirstChild("Eye") :: Model?
		if figure and root and eye then
			local bob = math.sin(now * 1.3) * 0.15
			local center = root.Position + Vector3.new(0, Config.EyeHeight + bob, 0)
			local target = camera.CFrame.Position
			-- A slow turn: it keeps up, but never quite snaps.
			local current = eye:GetPivot()
			local wanted = CFrame.lookAt(center, target)
			eye:PivotTo(CFrame.new(center) * current.Rotation:Lerp(wanted.Rotation, 0.12))

			local rings = figure:FindFirstChild("Rings")
			if rings then
				for _, ring in rings:GetChildren() do
					if ring:IsA("Model") then
						local tiltX = math.rad((ring:GetAttribute("TiltX") :: number?) or 0)
						local tiltZ = math.rad((ring:GetAttribute("TiltZ") :: number?) or 0)
						local spin = (ring:GetAttribute("Spin") :: number?) or 0.3
						ring:PivotTo(CFrame.new(center) * CFrame.Angles(tiltX, now * spin * 0.35, tiltZ) * CFrame.Angles(0, now * spin, 0))
					end
				end
			end

			local wings = figure:FindFirstChild("Wings")
			if wings then
				local flat = (target - root.Position) * Vector3.new(1, 0, 1)
				local facing = if flat.Magnitude > 0.01 then CFrame.lookAt(root.Position, root.Position + flat) else root.CFrame
				local frame = facing + Vector3.new(0, bob, 0)
				for _, wing in wings:GetChildren() do
					if wing:IsA("Model") then
						local rest = wingRest[wing]
						if not rest then
							rest = root.CFrame:ToObjectSpace(wing:GetPivot())
							wingRest[wing] = rest
						end
						local side = (wing:GetAttribute("Side") :: number?) or 1
						local beat = math.sin(now * 1.6 + (if side > 0 then 0 else 0.2)) * 0.16
						wing:PivotTo(frame * rest * CFrame.Angles(0, -side * beat, side * beat * 0.5))
					end
				end
			end
		end
	end
end

local function render(deltaTime: number)
	followEyes(os.clock())
	checkEntered()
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
	local lookRemote = remotes:WaitForChild("QueueLook") :: RemoteEvent
	local takenRemote = remotes:WaitForChild("QueueTaken") :: RemoteEvent
	local gui = (player:WaitForChild("PlayerGui") :: PlayerGui):WaitForChild("QueueHUD")
	tint = gui:WaitForChild("Tint") :: Frame
	edges = gui:WaitForChild("Edges") :: Frame
	appearSound = makeSound(Config.AppearSoundId, Config.AppearVolume, false)
	enterSound = makeSound(Config.EnterSoundId, Config.EnterVolume, false)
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
			-- Keep reporting through the lunge so turning away can still stop it.
			if camera and (anyShown() or os.clock() < lungeUntil) then
				local cframe = camera.CFrame
				lookRemote:FireServer(cframe.Position, cframe.LookVector, workspace:GetServerTimeNow())
			end
		end
	end)
end

return QueueController
