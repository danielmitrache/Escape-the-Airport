--!strict
-- THE BLIND SPOT, client side: its eyes (they turn to you and blink, slowly, together), the way it
-- comes apart when the light gets it, the sound when you walk into a room it is in, the reddened
-- screen edges and low rumble when it is close (BlindSpotNear), and the HEARTBEAT SENSOR: a
-- handheld device in the right hand (ReplicatedStorage/Viewmodels, authored in Studio) whose
-- screen shows the room from above, you at the centre and a red pulse where it is. The server
-- decides all of it (Sensor* attributes); this only draws and plays. No heartbeat sounds.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = (require(Shared:WaitForChild("Config") :: ModuleScript) :: any).BlindSpot
local RunUtil = require(Shared:WaitForChild("RunUtil") :: ModuleScript) :: any
local Viewmodel = require(script.Parent:WaitForChild("Viewmodel") :: ModuleScript) :: any

local ACTION = "ToggleSensor"
local LOOK_INTERVAL = 0.1
-- Where the device sits in front of the camera: low on the right, turned towards you and tilted.
local HOLD = CFrame.new(1.15, -1.05, -2.35) * CFrame.Angles(math.rad(-18), math.rad(-24), math.rad(10))
-- The radar: centre (where you are) and radius in pixels for the sensor's range.
local RADAR_CENTER = Vector2.new(156, 166)
local RADAR_RADIUS = 140

local BlindSpotController = {}

local player: Player
local rng = Random.new()
local roomSound: Sound
local nearSound: Sound
local beepSound: Sound
local edges: { Frame } = {}
local shownNear = 0
local lastRoom: Instance? = nil
local nextBlink = 0
local blinkUntil = 0

-- The device.
local device: Model? = nil
local radar: Frame
local status: TextLabel
local blip: Frame
local blipGlow: Frame
local outline: { Frame } = {}
local blipWorld: Vector3? = nil
local blipAt = 0
local bobTime = 0

local function makeSound(id: string, volume: number, looped: boolean): Sound
	local sound = Instance.new("Sound")
	sound.SoundId = id
	sound.Volume = volume
	sound.Looped = looped
	sound.Parent = SoundService
	return sound
end

local function myRooms(): { Instance }
	local run = RunUtil.GetMyRun()
	local rooms = run and run:FindFirstChild("Rooms")
	return if rooms then rooms:GetChildren() else {}
end

-- The CLOSED CIRCUIT room the player stands in (same bounds as ClosedCircuitController).
local function currentRoom(root: BasePart): Model?
	for _, room in myRooms() do
		if room:IsA("Model") and room:GetAttribute("ClosedCircuit") == true and room.PrimaryPart then
			local point = room.PrimaryPart.CFrame:PointToObjectSpace(root.Position)
			local width = (room:GetAttribute("CCWidth") :: number?) or 0
			local depth = (room:GetAttribute("CCDepth") :: number?) or 0
			local height = (room:GetAttribute("CeilingHeight") :: number?) or 20
			local bottom = (room:GetAttribute("CCBottom") :: number?) or 0
			if math.abs(point.X) < width / 2 and point.Z < 0 and point.Z > -depth and point.Y > bottom - 7 and point.Y < height then
				return room
			end
		end
	end
	return nil
end

local function buildEdges(gui: ScreenGui)
	local specs = {
		{ UDim2.new(1, 0, 0.22, 0), UDim2.fromScale(0, 0), 90 },
		{ UDim2.new(1, 0, 0.22, 0), UDim2.fromScale(0, 0.78), -90 },
		{ UDim2.new(0.18, 0, 1, 0), UDim2.fromScale(0, 0), 0 },
		{ UDim2.new(0.18, 0, 1, 0), UDim2.fromScale(0.82, 0), 180 },
	}
	for _, spec in specs do
		local frame = Instance.new("Frame")
		frame.Size = spec[1]
		frame.Position = spec[2]
		frame.BorderSizePixel = 0
		frame.BackgroundColor3 = Color3.fromRGB(150, 10, 10)
		frame.BackgroundTransparency = 1
		local gradient = Instance.new("UIGradient")
		gradient.Rotation = spec[3]
		gradient.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.15), NumberSequenceKeypoint.new(1, 1) })
		gradient.Parent = frame
		frame.Parent = gui
		table.insert(edges, frame)
	end
end

local function dot(parent: Instance, size: number, color: Color3, z: number): Frame
	local frame = Instance.new("Frame")
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Size = UDim2.fromOffset(size, size)
	frame.BackgroundColor3 = color
	frame.BorderSizePixel = 0
	frame.ZIndex = z
	Instance.new("UICorner", frame).CornerRadius = UDim.new(1, 0)
	frame.Parent = parent
	return frame
end

-- The device comes out of the pocket: the Studio model, plus the moving marks on its screen.
local function takeOut()
	if device then
		return
	end
	local prefab = (ReplicatedStorage:WaitForChild("Viewmodels") :: Folder):WaitForChild("HeartbeatSensor") :: Model
	local model = Viewmodel.Make(prefab, workspace.CurrentCamera)
	local screen = model:WaitForChild("Screen") :: BasePart
	local display = screen:WaitForChild("Display") :: SurfaceGui
	radar = display:WaitForChild("Radar") :: Frame
	status = radar:WaitForChild("Status") :: TextLabel
	-- You: a small arrow pointing where you look (always up on the screen).
	local you = Instance.new("TextLabel")
	you.Name = "You"
	you.AnchorPoint = Vector2.new(0.5, 0.5)
	you.Position = UDim2.fromOffset(RADAR_CENTER.X, RADAR_CENTER.Y)
	you.Size = UDim2.fromOffset(26, 26)
	you.BackgroundTransparency = 1
	you.Text = "▲"
	you.TextScaled = true
	you.TextColor3 = Color3.fromRGB(120, 255, 150)
	you.ZIndex = 6
	you.Parent = radar
	-- The room's walls, four lines.
	table.clear(outline)
	for _ = 1, 4 do
		local line = Instance.new("Frame")
		line.AnchorPoint = Vector2.new(0.5, 0.5)
		line.BackgroundColor3 = Color3.fromRGB(70, 170, 95)
		line.BorderSizePixel = 0
		line.ZIndex = 3
		line.Visible = false
		line.Parent = radar
		table.insert(outline, line)
	end
	-- It: a red pulse with a soft ring.
	blipGlow = dot(radar, 40, Color3.fromRGB(255, 40, 30), 4)
	blipGlow.BackgroundTransparency = 0.6
	blip = dot(radar, 18, Color3.fromRGB(255, 70, 50), 5)
	blip.Visible, blipGlow.Visible = false, false
	device = model
end

local function putAway()
	if device then
		device:Destroy()
		device = nil
	end
	blipWorld = nil
end

-- A point in the world on the radar: relative to you, turned so that where you look is up.
local function toRadar(offset: Vector3, forward: Vector3, range: number): Vector2
	local right = Vector3.new(-forward.Z, 0, forward.X)
	local x = offset:Dot(right)
	local y = offset:Dot(forward)
	local scale = RADAR_RADIUS / range
	return RADAR_CENTER + Vector2.new(x * scale, -y * scale)
end

local function drawLine(line: Frame, a: Vector2, b: Vector2)
	local d = b - a
	line.Visible = true
	line.Position = UDim2.fromOffset((a.X + b.X) / 2, (a.Y + b.Y) / 2)
	line.Size = UDim2.fromOffset(d.Magnitude, 3)
	line.Rotation = math.deg(math.atan2(d.Y, d.X))
end

local function updateDevice(deltaTime: number, now: number, camera: Camera, root: BasePart?)
	local on = player:GetAttribute("SensorOn") == true and root ~= nil
	if not on then
		putAway()
		return
	end
	takeOut()
	local model = device :: Model

	-- Held low on the right, swaying a little as you walk.
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	local moving = humanoid and humanoid.MoveDirection.Magnitude > 0.1
	bobTime += deltaTime * (if moving then 7 else 1.5)
	local amount = if moving then 0.045 else 0.012
	local bob = CFrame.new(math.cos(bobTime) * amount, math.abs(math.sin(bobTime)) * amount, 0)
	model:PivotTo(Viewmodel.Place(camera, HOLD * bob, deltaTime))

	local look = camera.CFrame.LookVector
	local forward = Vector3.new(look.X, 0, look.Z)
	forward = if forward.Magnitude > 0.01 then forward.Unit else Vector3.new(0, 0, -1)
	local range = (player:GetAttribute("SensorRange") :: number?) or 20
	local position = (root :: BasePart).Position

	-- The room you are in, from above.
	local room = currentRoom(root :: BasePart)
	if room and room.PrimaryPart then
		local entrance = room.PrimaryPart.CFrame
		local w = ((room:GetAttribute("CCWidth") :: number?) or 0) / 2
		local d = (room:GetAttribute("CCDepth") :: number?) or 0
		local corners = {
			entrance:PointToWorldSpace(Vector3.new(-w, 0, 0)),
			entrance:PointToWorldSpace(Vector3.new(w, 0, 0)),
			entrance:PointToWorldSpace(Vector3.new(w, 0, -d)),
			entrance:PointToWorldSpace(Vector3.new(-w, 0, -d)),
		}
		for i = 1, 4 do
			local a = corners[i] - position
			local b = corners[i % 4 + 1] - position
			drawLine(outline[i], toRadar(Vector3.new(a.X, 0, a.Z), forward, range), toRadar(Vector3.new(b.X, 0, b.Z), forward, range))
		end
	else
		for _, line in outline do
			line.Visible = false
		end
	end

	-- It: where the server last placed it, pulsing; a beep each time the reading comes in.
	local has = player:GetAttribute("SensorHas") == true
	if has and blipWorld then
		local offset = blipWorld - position
		local spot = toRadar(Vector3.new(offset.X, 0, offset.Z), forward, range)
		local pulse = 0.5 + 0.5 * math.sin((now - blipAt) * 9)
		blip.Visible, blipGlow.Visible = true, true
		blip.Position = UDim2.fromOffset(spot.X, spot.Y)
		blipGlow.Position = blip.Position
		blipGlow.Size = UDim2.fromOffset(26 + pulse * 26, 26 + pulse * 26)
		blipGlow.BackgroundTransparency = 0.45 + pulse * 0.35
	else
		blip.Visible, blipGlow.Visible = false, false
	end
	if player:GetAttribute("SensorWarn") == true then
		status.Text = if (now % 0.6) < 0.4 then "IT IS COMING" else ""
		status.TextColor3 = Color3.fromRGB(255, 110, 90)
	else
		status.Text = if has then "SIGNAL" else "NO SIGNAL"
		status.TextColor3 = Color3.fromRGB(90, 255, 130)
	end
end

local function onBlip()
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local offset = player:GetAttribute("SensorBlip") :: Vector3?
	if not root or not offset then
		return
	end
	blipWorld = root.Position + offset
	blipAt = os.clock()
	if player:GetAttribute("SensorOn") == true and player:GetAttribute("SensorHas") == true then
		beepSound.PlaybackSpeed = 0.95 + rng:NextNumber(0, 0.1)
		beepSound:Play()
	end
end

-- Its body, posed every frame from where the server has put it (the Root): a slow, long-legged
-- walk while it moves, a sway and the odd jerk of the head while it stands.
type Limb = { part: BasePart, rest: CFrame, kind: string, side: number }
type Rig = { limbs: { Limb }, eyesRest: CFrame, last: Vector3, phase: number, move: number, twitchAt: number, twitchUntil: number }
local rigs: { [Model]: Rig } = {}

-- Joint positions in the prefab's Root space (ServerStorage/Entities/BlindSpot).
local HIP = Vector3.new(0.45, 4.9, 0.1)
local KNEE = Vector3.new(0.55, 2.5, -0.25)
local SHOULDER = Vector3.new(1.0, 7.5, -0.15)
local KINDS: { [string]: string } = {
	Thigh = "Leg", Shin = "Shin", Foot = "Shin",
	UpperArm = "Arm", Forearm = "Arm", Finger = "Arm",
	Pelvis = "Body", Torso = "Body", Shoulders = "Body", Neck = "Head", Head = "Head", Haze = "Body", HazeLow = "Body",
}

local function getRig(shape: Model): Rig?
	local rig = rigs[shape]
	if rig then
		return rig
	end
	local root = shape:FindFirstChild("Root") :: BasePart?
	local eyes = shape:FindFirstChild("Eyes") :: Model?
	if not root or not eyes then
		return nil
	end
	local limbs: { Limb } = {}
	for _, part in shape:GetChildren() do
		local kind = KINDS[part.Name]
		if kind and part:IsA("BasePart") then
			local rest = root.CFrame:ToObjectSpace(part.CFrame)
			table.insert(limbs, { part = part, rest = rest, kind = kind, side = if rest.Position.X < 0 then -1 else 1 })
		end
	end
	rig = { limbs = limbs, eyesRest = root.CFrame:ToObjectSpace(eyes:GetPivot()), last = root.Position, phase = 0, move = 0, twitchAt = os.clock() + rng:NextNumber(4, 9), twitchUntil = 0 }
	rigs[shape] = rig
	shape.AncestryChanged:Connect(function()
		if not shape:IsDescendantOf(workspace) then
			rigs[shape] = nil
		end
	end)
	return rig
end

-- Turns a rest CFrame (Root space) about a joint by an angle around the Root's X axis.
local function swing(rest: CFrame, joint: Vector3, angle: number): CFrame
	return CFrame.new(joint) * CFrame.Angles(angle, 0, 0) * CFrame.new(-joint) * rest
end

local function animate(shape: Model, rig: Rig, deltaTime: number, now: number): CFrame
	local root = shape:FindFirstChild("Root") :: BasePart
	local position = root.Position
	local moved = Vector3.new(position.X - rig.last.X, 0, position.Z - rig.last.Z).Magnitude
	rig.last = position
	local speed = if deltaTime > 0 then moved / deltaTime else 0
	rig.move += (math.clamp(speed / 4, 0, 1) - rig.move) * math.min(1, deltaTime * 6)
	rig.phase += moved * 0.75
	local m = rig.move
	local stride = math.sin(rig.phase)
	local sway = math.sin(now * 0.9)
	-- Now and then the head jerks to one side and back.
	if now >= rig.twitchAt then
		rig.twitchUntil = now + 0.35
		rig.twitchAt = now + rng:NextNumber(4, 9)
	end
	local twitch = if now < rig.twitchUntil then math.rad(16) * math.sin((rig.twitchUntil - now) / 0.35 * math.pi) else 0
	local bob = CFrame.new(0, math.abs(stride) * 0.18 * m, 0) * CFrame.Angles(0, 0, math.rad(3) * stride * m + math.rad(1.5) * sway * (1 - m))
	local base = root.CFrame
	for _, limb in rig.limbs do
		local side = limb.side
		local pose: CFrame
		if limb.kind == "Leg" or limb.kind == "Shin" then
			local hip = Vector3.new(HIP.X * side, HIP.Y, HIP.Z)
			pose = swing(limb.rest, hip, math.rad(26) * stride * side * m)
			if limb.kind == "Shin" then
				local knee = Vector3.new(KNEE.X * side, KNEE.Y, KNEE.Z)
				pose = swing(pose, knee, -math.rad(22) * math.max(0, stride * side) * m)
			end
		elseif limb.kind == "Arm" then
			local shoulder = Vector3.new(SHOULDER.X * side, SHOULDER.Y, SHOULDER.Z)
			local angle = -math.rad(16) * stride * side * m + math.rad(4) * math.sin(now * 0.7 + side) * (1 - m)
			pose = bob * swing(limb.rest, shoulder, angle)
		elseif limb.kind == "Head" then
			pose = bob * CFrame.new(0, 7.9, -0.3) * CFrame.Angles(0, 0, twitch) * CFrame.new(0, -7.9, 0.3) * limb.rest
		else
			pose = bob * limb.rest
		end
		limb.part.CFrame = base * pose
	end
	return base * bob * CFrame.new(0, 7.9, -0.3) * CFrame.Angles(0, 0, twitch) * CFrame.new(0, -7.9, 0.3) * rig.eyesRest
end

local function updateEyes(now: number, deltaTime: number, camera: Camera)
	local blinking = now < blinkUntil
	if now >= nextBlink then
		blinkUntil = now + 0.22
		nextBlink = now + rng:NextNumber(4, 7)
	end
	for _, room in myRooms() do
		local shape = room:FindFirstChild("BlindSpot")
		local eyes = shape and shape:FindFirstChild("Eyes")
		if shape and shape:IsA("Model") and eyes and eyes:IsA("Model") then
			local rig = getRig(shape)
			local pivot = if rig then animate(shape, rig, deltaTime, now) else eyes:GetPivot()
			local target = Vector3.new(camera.CFrame.Position.X, pivot.Position.Y, camera.CFrame.Position.Z)
			if (target - pivot.Position).Magnitude > 0.1 then
				eyes:PivotTo(CFrame.lookAt(pivot.Position, target))
			end
			for _, eye in eyes:GetChildren() do
				if eye:IsA("BasePart") then
					eye.Transparency = if blinking then 1 else 0
				end
			end
		end
	end
end

-- The light got it: it comes apart (it is removed by the server a moment later).
local function watchRoom(room: Instance)
	room:GetAttributeChangedSignal("BlindSpotBanishedAt"):Connect(function()
		local shape = room:FindFirstChild("BlindSpot")
		if not shape then
			return
		end
		for _, part in shape:GetDescendants() do
			if part:IsA("BasePart") and part.Transparency < 1 then
				TweenService:Create(part, TweenInfo.new(0.3), { Transparency = 1 }):Play()
			elseif part:IsA("ParticleEmitter") then
				part:Emit(20)
			end
		end
	end)
end

local function anyActive(): boolean
	for _, room in myRooms() do
		if room:GetAttribute("BlindSpotActive") == true then
			return true
		end
	end
	return false
end

function BlindSpotController.Start()
	player = Players.LocalPlayer
	local remotes = ReplicatedStorage:WaitForChild("Remotes") :: Folder
	local toggleRemote = remotes:WaitForChild("ToggleSensor") :: RemoteEvent
	local lookRemote = remotes:WaitForChild("CameraLook") :: UnreliableRemoteEvent

	local gui = Instance.new("ScreenGui")
	gui.Name = "BlindSpotHUD"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 4
	gui.Parent = player:WaitForChild("PlayerGui")
	buildEdges(gui)

	roomSound = makeSound(Config.RoomSoundId, Config.RoomVolume, false)
	nearSound = makeSound(Config.NearSoundId, 0, true)
	nearSound.PlaybackSpeed = 0.6
	beepSound = makeSound(Config.BeepSoundId, Config.BeepVolume, false)

	local function toggle()
		toggleRemote:FireServer()
	end
	-- The controller's D-pad right (GamepadController).
	BlindSpotController.ToggleSensor = toggle
	ContextActionService:BindAction(ACTION, function(_, state: Enum.UserInputState)
		if state == Enum.UserInputState.Begin then
			toggle()
		end
		return Enum.ContextActionResult.Pass
	end, false, Enum.KeyCode.R)
	-- On a phone the sensor is picked from the toolbelt and used with USE (ToolbeltController).
	player:GetAttributeChangedSignal("SensorBlip"):Connect(onBlip)
	player:GetAttributeChangedSignal("SensorHas"):Connect(onBlip)

	RunUtil.WatchRunChild("Rooms", function(rooms: Instance)
		rooms.ChildAdded:Connect(watchRoom)
		for _, room in rooms:GetChildren() do
			watchRoom(room)
		end
	end)

	-- The server needs to know where the camera (and so the flashlight) points.
	task.spawn(function()
		while true do
			task.wait(LOOK_INTERVAL)
			local camera = workspace.CurrentCamera
			if camera and (player:GetAttribute("FlashlightOn") == true or player:GetAttribute("SensorOn") == true) and anyActive() then
				lookRemote:FireServer(camera.CFrame.Position, camera.CFrame.LookVector)
			end
		end
	end)

	RunService.RenderStepped:Connect(function(deltaTime: number)
		local now = os.clock()
		local camera = workspace.CurrentCamera
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?

		-- Walking into a room it is in.
		local room = if root then currentRoom(root) else nil
		if room ~= lastRoom then
			lastRoom = room
			if room and room:GetAttribute("BlindSpotActive") == true then
				roomSound:Play()
			end
		end

		-- Close by: red corners and a low rumble, smoothed.
		local near = (player:GetAttribute("BlindSpotNear") :: number?) or 0
		shownNear += (near - shownNear) * math.min(1, deltaTime * 3)
		for _, frame in edges do
			frame.BackgroundTransparency = 1 - shownNear * 0.55
		end
		nearSound.Volume = Config.NearVolume * shownNear
		if shownNear > 0.01 and not nearSound.IsPlaying then
			nearSound:Play()
		elseif shownNear <= 0.01 and nearSound.IsPlaying then
			nearSound:Stop()
		end

		if camera then
			updateEyes(now, deltaTime, camera)
			updateDevice(deltaTime, now, camera, root)
		end
	end)
end

return BlindSpotController
