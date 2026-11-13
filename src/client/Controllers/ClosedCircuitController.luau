--!strict
-- Animate authored lights/screens and play the room's verified sound prototypes locally.
-- All architecture, dressing, emitters and SurfaceGuis live in the serialized room models.
-- The horror layer is cosmetic and local: static that crawls on screens and walls, eyes in the
-- dark that are gone when you come close or stare, sounds placed in the room that play at random,
-- a figure that is a little closer whenever you were not looking, and brief VHS tracking glitches.
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local RunUtil = require(RS.Shared.RunUtil)

local Controller = {}
type Flicker = { part: BasePart, color: Color3, lights: { { light: Light, brightness: number } } }
type Eyes = { model: Model, parts: { BasePart }, hiddenUntil: number, stare: number, blinkUntil: number }
type Creep = { model: Model, start: CFrame, target: Vector3, steps: number, lastStep: number }
type RandomSound = { sound: Sound, nextAt: number }

-- Static frames (images verified in Studio); a screen jumps between them and jitters its offset.
local STATIC_IMAGES = { "rbxassetid://131684951307487", "rbxassetid://134346506410955", "rbxassetid://111170376588693" }
local GLITCH_SOUND = "rbxassetid://101950628492250"
-- The rooms' Muzak, whatever the room's own bank says: a soft, nostalgic late-90s/2000s track
-- ("you are d r e a m i n g", DistrokidOfficial, licensed), heard through the walls.
local MUZAK_ID = "rbxassetid://125558481619731"
local MUZAK_VOLUME = 0.12
-- APM "Life in an Elevator", still in the rooms' banks (.rbxm): rock, not wanted anywhere.
local OLD_MUSIC_ID = "rbxassetid://1841647093"
-- Room "Drone" loops that turn out to have loud guitar passages in them (measured in Studio: bright,
-- rhythmic stretches every minute or so), swapped for plain APM drones.
local DRONE_SWAPS: { [string]: string } = {
	["rbxassetid://96966688360416"] = "rbxassetid://1843770513", -- Underground Tunnel Soundscape -> Low Drone 44
	["rbxassetid://139935905572584"] = "rbxassetid://1843756238", -- Corroded industrial drone -> Low Drone 25
	["rbxassetid://131190991150526"] = "rbxassetid://1843933541", -- Industrial horror ambience -> Heavy Drone 17
}

local current: Model? = nil
local loops: { Sound } = {}
local tubes: { Flicker } = {}
local scanLines: { Frame } = {}
local phones: { Sound } = {}
local fans: { { model: Model, rest: CFrame } } = {}
local statics: { ImageLabel } = {}
local staticTextures: { Texture } = {}
local eyes: { Eyes } = {}
local creeps: { Creep } = {}
local randomSounds: { RandomSound } = {}
local rng = Random.new()
local nextRing = 0
local nextGlitch = 0
local muzak: Sound? = nil

-- Full-screen tracking glitch, built once.
local glitchGui: ScreenGui
local glitchImage: ImageLabel
local glitchBars: { Frame } = {}
local glitchSound: Sound

local function buildGlitch()
	glitchGui = Instance.new("ScreenGui")
	glitchGui.Name = "ClosedCircuitGlitch"
	glitchGui.IgnoreGuiInset = true
	glitchGui.ResetOnSpawn = false
	glitchGui.DisplayOrder = 50
	glitchGui.Enabled = false
	glitchImage = Instance.new("ImageLabel")
	glitchImage.BackgroundTransparency = 1
	glitchImage.Image = STATIC_IMAGES[1]
	glitchImage.ImageTransparency = 0.72
	glitchImage.ScaleType = Enum.ScaleType.Tile
	glitchImage.TileSize = UDim2.fromOffset(320, 240)
	glitchImage.Size = UDim2.new(1, 320, 1, 240)
	glitchImage.Parent = glitchGui
	for i = 1, 3 do
		local bar = Instance.new("Frame")
		bar.BorderSizePixel = 0
		bar.BackgroundColor3 = if i == 2 then Color3.fromRGB(220, 220, 210) else Color3.fromRGB(10, 10, 12)
		bar.BackgroundTransparency = 0.55
		bar.Parent = glitchGui
		table.insert(glitchBars, bar)
	end
	glitchGui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	glitchSound = Instance.new("Sound")
	glitchSound.Name = "ClosedCircuitGlitch"
	glitchSound.SoundId = GLITCH_SOUND
	glitchSound.Volume = 0.25
	glitchSound.Parent = SoundService
end

local function glitch(seconds: number)
	if not glitchGui then return end
	glitchGui.Enabled = true
	glitchSound.PlaybackSpeed = rng:NextNumber(0.85, 1.15)
	glitchSound:Play()
	local stopAt = os.clock() + seconds
	task.spawn(function()
		while os.clock() < stopAt do
			glitchImage.Image = STATIC_IMAGES[rng:NextInteger(1, #STATIC_IMAGES)]
			glitchImage.Position = UDim2.fromOffset(-rng:NextInteger(0, 320), -rng:NextInteger(0, 240))
			for _, bar in glitchBars do
				bar.Size = UDim2.new(1.2, 0, rng:NextNumber(0.01, 0.07), 0)
				bar.Position = UDim2.new(rng:NextNumber(-0.2, 0), 0, rng:NextNumber(0, 1), 0)
			end
			task.wait(0.04)
		end
		glitchGui.Enabled = false
		glitchSound:Stop()
	end)
end

local function setEyesVisible(e: Eyes, visible: boolean)
	for _, part in e.parts do part.Transparency = if visible then 0 else 1 end
end

local function leaveRoom()
	for _, sound in loops do
		TweenService:Create(sound, TweenInfo.new(0.35), { Volume = 0 }):Play()
		task.delay(0.4, function() sound:Destroy() end)
	end
	for _, sound in phones do sound:Stop(); sound.Volume = 0 end
	for _, entry in randomSounds do entry.sound:Stop() end
	for _, tube in tubes do
		if tube.part.Parent and current and current:GetAttribute("Dark") ~= true then tube.part.Color = tube.color end
		for _, entry in tube.lights do
			if entry.light.Parent then entry.light.Brightness = entry.brightness end
		end
	end
	for _, fan in fans do if fan.model.Parent then fan.model:PivotTo(fan.rest) end end
	-- The figure is back where it started next time; the eyes are watching again.
	for _, c in creeps do if c.model.Parent then c.model:PivotTo(c.start) end end
	for _, e in eyes do if e.model.Parent then setEyesVisible(e, true) end end
	loops, tubes, scanLines, phones = {}, {}, {}, {}
	fans, statics, staticTextures, eyes, creeps, randomSounds = {}, {}, {}, {}, {}, {}
	muzak = nil
end

local function changeRoom(room: Model?)
	if room == current then return end
	leaveRoom()
	current = room
	if not room then return end
	local now = os.clock()
	local bank = room:FindFirstChild("Atmosphere")
	if bank then
		for _, prototype in bank:GetChildren() do
			if not prototype:IsA("Sound") then continue end
			-- The old APM track (the one with drums and guitars) never plays: as the chapel's
			-- "Organ" it is dropped, as Muzak it is swapped below.
			if prototype.SoundId == OLD_MUSIC_ID and prototype.Name ~= "Muzak" then continue end
			local sound = prototype:Clone()
			sound.Name = `ClosedCircuit_{prototype.Name}`
			sound.SoundId = DRONE_SWAPS[sound.SoundId] or sound.SoundId
			sound.Volume = 0
			local volume = (prototype:GetAttribute("CCVolume") :: number?) or 0.1
			if prototype.Name == "Muzak" then
				-- Muffled: from a speaker somewhere behind the walls.
				sound.SoundId = MUZAK_ID
				volume = MUZAK_VOLUME
				local eq = Instance.new("EqualizerSoundEffect")
				eq.HighGain, eq.MidGain, eq.LowGain = -30, -9, 1
				eq.Parent = sound
				local reverb = Instance.new("ReverbSoundEffect")
				reverb.DecayTime, reverb.WetLevel, reverb.DryLevel = 2.2, -5, -3
				reverb.Parent = sound
				muzak = sound
			end
			sound.Parent = SoundService
			sound:Play()
			TweenService:Create(sound, TweenInfo.new(0.8), { Volume = volume }):Play()
			table.insert(loops, sound)
		end
	end
	for _, instance in room:GetDescendants() do
		if instance:IsA("BasePart") and instance:GetAttribute("CCFlicker") == true then
			local tube: Flicker = { part = instance, color = instance.Color, lights = {} }
			for _, light in instance:GetChildren() do
				if light:IsA("Light") then table.insert(tube.lights, { light = light, brightness = light.Brightness }) end
			end
			table.insert(tubes, tube)
		elseif instance:IsA("Frame") and instance.Name == "TrackingLine" then
			table.insert(scanLines, instance)
		elseif instance:IsA("Sound") and instance.Name == "RarePhoneRing" then
			table.insert(phones, instance)
		elseif instance:IsA("Sound") and instance:GetAttribute("CCRandom") == true then
			local min = (instance:GetAttribute("CCMin") :: number?) or 25
			table.insert(randomSounds, { sound = instance, nextAt = now + rng:NextNumber(min * 0.3, min) })
		elseif instance:IsA("Model") and instance:GetAttribute("CCFan") == true then
			table.insert(fans, { model = instance, rest = instance:GetPivot() })
		elseif instance:IsA("ImageLabel") and instance:GetAttribute("CCStatic") == true then
			table.insert(statics, instance)
		elseif instance:IsA("Texture") and instance:GetAttribute("CCStatic") == true then
			table.insert(staticTextures, instance)
		elseif instance:IsA("Model") and instance:GetAttribute("CCEyes") == true then
			local parts = {}
			for _, part in instance:GetDescendants() do if part:IsA("BasePart") then table.insert(parts, part) end end
			table.insert(eyes, { model = instance, parts = parts, hiddenUntil = 0, stare = 0, blinkUntil = 0 })
		elseif instance:IsA("Model") and typeof(instance:GetAttribute("CCCreepTarget")) == "Vector3" then
			local entrance = room.PrimaryPart :: BasePart
			local target = entrance.CFrame:PointToWorldSpace(instance:GetAttribute("CCCreepTarget") :: Vector3)
			table.insert(creeps, { model = instance, start = instance:GetPivot(), target = target, steps = 0, lastStep = now })
		end
	end
	nextRing = now + rng:NextNumber(35, 70)
	-- Crossing into the recording: a short tracking glitch.
	glitch(0.25)
	nextGlitch = now + rng:NextNumber(50, 110)
end

local function findRoom(): Model?
	local player = Players.LocalPlayer
	if player:GetAttribute("InWing") ~= nil or player:GetAttribute("Downed") == true then return nil end
	local run = RunUtil.GetMyRun()
	local rooms = run and run:FindFirstChild("Rooms")
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not rooms or not root then return nil end
	for _, room in rooms:GetChildren() do
		if not room:IsA("Model") or room:GetAttribute("ClosedCircuit") ~= true or not room.PrimaryPart then continue end
		local point = room.PrimaryPart.CFrame:PointToObjectSpace(root.Position)
		local width = (room:GetAttribute("CCWidth") :: number?) or 0
		local depth = (room:GetAttribute("CCDepth") :: number?) or 0
		local height = (room:GetAttribute("CeilingHeight") :: number?) or 20
		-- Vertical rooms reach below the entrance floor (CCBottom, negative studs).
		local bottom = (room:GetAttribute("CCBottom") :: number?) or 0
		if math.abs(point.X) < width / 2 and point.Z < 0 and point.Z > -depth and point.Y > bottom - 7 and point.Y < height then return room end
	end
	return nil
end

local function updateEyes(now: number, dt: number, camera: Camera)
	for _, e in eyes do
		local pos = e.model:GetPivot().Position
		local offset = pos - camera.CFrame.Position
		local distance = offset.Magnitude
		local visible = now >= e.hiddenUntil
		if visible then
			-- Staring at them, or walking up to them, makes them go.
			if camera.CFrame.LookVector:Dot(offset.Unit) > 0.985 then e.stare += dt else e.stare = 0 end
			if distance < 14 or e.stare > 1.2 then
				e.hiddenUntil = now + rng:NextNumber(18, 40)
				e.stare = 0
				visible = false
			elseif now >= e.blinkUntil + 3 and rng:NextNumber() < 0.04 then
				e.blinkUntil = now + 0.15
			end
		elseif distance < 22 then
			-- They only come back where you are not.
			e.hiddenUntil = math.max(e.hiddenUntil, now + 2)
		end
		setEyesVisible(e, visible and now >= e.blinkUntil)
	end
end

local function updateCreeps(now: number, camera: Camera)
	for _, c in creeps do
		local maxSteps = (c.model:GetAttribute("CCCreepSteps") :: number?) or 6
		if c.steps >= maxSteps or now - c.lastStep < 2.5 then continue end
		local pivot = c.model:GetPivot()
		local _, onScreen = camera:WorldToViewportPoint(pivot.Position + Vector3.new(0, 4, 0))
		local near = (pivot.Position - camera.CFrame.Position).Magnitude < 70
		if onScreen or not near then continue end
		local toTarget = c.target - pivot.Position
		local flat = Vector3.new(toTarget.X, 0, toTarget.Z)
		if flat.Magnitude < 1 then continue end
		local step = flat.Unit * math.min(3, flat.Magnitude)
		local newPos = pivot.Position + step
		-- Always turned towards where you are.
		local look = Vector3.new(camera.CFrame.Position.X, newPos.Y, camera.CFrame.Position.Z)
		c.model:PivotTo(CFrame.lookAt(newPos, look))
		c.steps += 1
		c.lastStep = now
	end
end

function Controller.Start()
	buildGlitch()
	local elapsed = 0
	local staticElapsed = 0
	RunService.RenderStepped:Connect(function(dt: number)
		staticElapsed += dt
		if staticElapsed < 0.05 or not current then return end
		staticElapsed = 0
		for _, image in statics do
			if rng:NextNumber() < 0.5 then image.Image = STATIC_IMAGES[rng:NextInteger(1, #STATIC_IMAGES)] end
			image.Position = UDim2.fromOffset(-rng:NextInteger(0, 200), -rng:NextInteger(0, 200))
		end
		for _, texture in staticTextures do
			texture.OffsetStudsU = rng:NextNumber(0, texture.StudsPerTileU)
			texture.OffsetStudsV = rng:NextNumber(0, texture.StudsPerTileV)
		end
	end)
	RunService.Heartbeat:Connect(function(dt: number)
		elapsed += dt
		if elapsed < 0.1 then return end
		local step = elapsed
		elapsed = 0
		changeRoom(findRoom())
		if not current then return end
		local now = os.clock()
		local camera = workspace.CurrentCamera
		for i, tube in tubes do
			if current:GetAttribute("Dark") == true then continue end
			-- A brief double flicker every 11–15 seconds; Enabled remains the power system's.
			local phase = (now + i * 2.37) % (11 + i % 5)
			local dim = phase < 0.10 or (phase > 0.19 and phase < 0.25)
			tube.part.Color = if dim then tube.color:Lerp(Color3.fromRGB(72, 81, 61), 0.65) else tube.color
			for _, entry in tube.lights do entry.light.Brightness = entry.brightness * (if dim then 0.2 else 1) end
		end
		for i, line in scanLines do line.Position = UDim2.fromScale(0, (now * 0.13 + i * 0.17) % 1) end
		for _, fan in fans do fan.model:PivotTo(fan.rest * CFrame.Angles(0, now * 2.2, 0)) end
		if muzak then muzak.PlaybackSpeed = 0.94 + math.sin(now * 0.72) * 0.006 + math.sin(now * 2.1) * 0.002 end
		if now >= nextRing and #phones > 0 then
			local phone = phones[rng:NextInteger(1, #phones)]
			phone.Volume = (phone:GetAttribute("CCVolume") :: number?) or 0.35
			phone:Play()
			nextRing = now + rng:NextNumber(45, 90)
		end
		for _, entry in randomSounds do
			if now >= entry.nextAt then
				local sound = entry.sound
				sound.Volume = (sound:GetAttribute("CCVolume") :: number?) or 0.4
				sound.PlaybackSpeed = rng:NextNumber(0.85, 1.05)
				sound:Play()
				local min = (sound:GetAttribute("CCMin") :: number?) or 25
				local max = (sound:GetAttribute("CCMax") :: number?) or 60
				entry.nextAt = now + rng:NextNumber(min, max)
			end
		end
		if camera then
			updateEyes(now, step, camera)
			updateCreeps(now, camera)
		end
		if now >= nextGlitch then
			glitch(rng:NextNumber(0.12, 0.3))
			nextGlitch = now + (if current:GetAttribute("Dark") == true then rng:NextNumber(25, 60) else rng:NextNumber(60, 140))
		end
	end)
end

return Controller
