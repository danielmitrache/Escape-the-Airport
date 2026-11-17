--!strict
-- The cut scene when one of the player's own ghosts comes out of its suitcase. It plays on a stage
-- of its own, far from the hangar, so nothing ever stands in the shot. The camera glides, pans,
-- tilts and cuts from shot to shot; every fact that lands hits like an impact (a jolt, a zoom kick,
-- a flash, a shockwave on the floor, sparks and a thump):
--   1. out of black, the camera glides down to the suitcase it came out of, floating over a
--      pedestal and rattling harder as sparks rush into it;
--   2. a timeline from 1950 to 2030: a marker slides to the ghost's year while the year rolls down;
--   3. a world map: a plane flies in from off the map along a dotted arc, lands on the city it was
--      bound for and the map zooms in on it. A rare destination is announced first (a drum roll,
--      lines one under the other, RARE DESTINATION!), plays a scene of its own and shows its odds;
--   4. a mutation has a scene of its own, on screen and on the stage (Soaked: a storm with
--      lightning; Delayed: a board and a clock gone mad; Cancelled: every flight turns CANCELLED
--      and a red X slams onto the suitcase; Red-Eye: the dark, two eyes, then madness), and odds;
--   5. a beat of silence, a frozen frame, then the suitcase bursts: shockwaves, fireworks, rays,
--      and the ghost on the pedestal with its name spelled out and the odds of this very ghost.
-- A click or tap jumps to the ghost; once it is there, the scene waits for a click to close. With
-- no room in the cell it ends on SENT TO STORAGE. Not a controller: FeedbackController calls Play.

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AllConfig = require(Shared:WaitForChild("Config") :: ModuleScript) :: any
local Economy = require(Shared:WaitForChild("Economy") :: ModuleScript) :: any
local Config = AllConfig.Feedback
local Sound = Config.Cinematic
local Art = require(Shared.UIAssets)
local WindowUtil = require(script.Parent.WindowUtil) :: any
local InputHints = require(script.Parent.InputHints) :: any

local RARE, EPIC, MYTHIC, SECRET = 3, 4, 6, 7
local INK = Color3.fromRGB(11, 12, 19)
local WHITE = Color3.new(1, 1, 1)
local GOLD = Color3.fromRGB(255, 205, 60)
local MAP_DOTS = Color3.fromRGB(95, 110, 150)
local CONFETTI = { Color3.fromRGB(255, 70, 90), GOLD, Color3.fromRGB(90, 225, 120), Color3.fromRGB(70, 170, 255), Color3.fromRGB(205, 110, 255) }
local BASE_FOV = 50
-- The stage, far above everything, and the camera's shots on it: from, at (relative to the stage)
-- and a roll in degrees for the tilted ones.
local STAGE = Vector3.new(0, 4000, 0)
local PEDESTAL_TOP = 1
local SHOTS: { [string]: { any } } = {
	Far = { Vector3.new(0, 18, 38), Vector3.new(0, 2.5, 0), 0 },
	Wide = { Vector3.new(0, 4.4, 15), Vector3.new(0, 3.2, 0), 0 },
	Low = { Vector3.new(-10, 1.4, 8), Vector3.new(0, 3.6, 0), -9 },
	LowRight = { Vector3.new(9, 1.8, 10), Vector3.new(0, 3.4, 0), 7 },
	High = { Vector3.new(8, 9, 9), Vector3.new(0, 2.4, 0), 6 },
	HighLeft = { Vector3.new(-5, 7.5, 12), Vector3.new(0, 2.8, 0), -4 },
	Close = { Vector3.new(0, 3.3, 6.2), Vector3.new(0, 3.1, 0), 0 },
	CloseTilt = { Vector3.new(2.5, 2.6, 5.6), Vector3.new(0, 3.3, 0), 12 },
	Up = { Vector3.new(0, 2, 9), Vector3.new(0, 9, -6), 0 },
	-- The reveal looks above the ghost, so it stands low in the frame and its name, at the top,
	-- never covers its face.
	Reveal = { Vector3.new(0, 4.6, 10.5), Vector3.new(0, 5.4, 0), 0 },
	RevealOrbit = { Vector3.new(4, 4.4, 9.5), Vector3.new(0, 5.4, 0), 2 },
}
-- The map image's projection (Art.WorldMap).
local MAP_TOP, MAP_BOTTOM = 80, -60
local MAP_SIZE = Vector2.new(900, 350)
local CITIES: { [string]: Vector2 } = {
	["NEW YORK"] = Vector2.new(-74, 40.7), DUBAI = Vector2.new(55.3, 25.2), LONDON = Vector2.new(-0.1, 51.5),
	PARIS = Vector2.new(2.35, 48.9), ROME = Vector2.new(12.5, 41.9), BERLIN = Vector2.new(13.4, 52.5),
	MADRID = Vector2.new(-3.7, 40.4), VIENNA = Vector2.new(16.4, 48.2), ISTANBUL = Vector2.new(29, 41),
	TOKYO = Vector2.new(139.7, 35.7), ATLANTIS = Vector2.new(-32, 31), HOME = Vector2.new(25, 45),
}
local TIMELINE_FROM, TIMELINE_TO = 1950, 2030

local ReleaseCinematic = {}

local playing = false
local stage: Model? = nil

-- Odds (shared/GhostOdds): the same rules as a real release, without luck upgrades or droughts.
local GhostOdds = require(Shared:WaitForChild("GhostOdds") :: ModuleScript) :: any
local mutationChance = GhostOdds.MutationChance
local destinationChance = GhostOdds.DestinationChance
local ghostChance = GhostOdds.Chance
local oneIn = GhostOdds.OneIn

local function thousands(value: number): string
	local digits = tostring(math.floor(value))
	local out = digits:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	return (out:gsub("^,", ""))
end

-- UI helpers ------------------------------------------------------------------------------------

local function frame(parent: Instance, color: Color3, size: UDim2, position: UDim2, anchor: Vector2?, z: number?): Frame
	local f = Instance.new("Frame")
	f.BackgroundColor3, f.BorderSizePixel = color, 0
	f.Size, f.Position, f.AnchorPoint = size, position, anchor or Vector2.zero
	f.ZIndex = z or 1
	f.Parent = parent
	return f
end

-- A panel that fades in and out as a whole.
local function panel(parent: Instance, size: UDim2, position: UDim2, anchor: Vector2, accent: Color3): CanvasGroup
	local group = Instance.new("CanvasGroup")
	group.BackgroundColor3, group.BackgroundTransparency, group.BorderSizePixel = INK, 0.15, 0
	group.Size, group.Position, group.AnchorPoint = size, position, anchor
	group.GroupTransparency = 1
	group.ZIndex = 10
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 24)
	corner.Parent = group
	local outline = Instance.new("UIStroke")
	outline.Color, outline.Thickness = accent, 3
	outline.Parent = group
	group.Parent = parent
	return group
end

local function round(object: GuiObject, radius: UDim?)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = radius or UDim.new(0.5, 0)
	corner.Parent = object
end

local function text(parent: Instance, value: string, size: UDim2, position: UDim2, textSize: number, color: Color3, z: number?): TextLabel
	local label = Instance.new("TextLabel")
	label.Text, label.Size, label.Position = value, size, position
	-- A full-width line is anchored at its middle, so it stays centred when a UIScale shrinks it.
	if size.X.Scale == 1 and position.X.Scale == 0 and position.X.Offset == 0 then
		label.AnchorPoint = Vector2.new(0.5, 0)
		label.Position = UDim2.new(0.5, 0, position.Y.Scale, position.Y.Offset)
	end
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.FredokaOne
	label.TextSize, label.TextColor3 = textSize, color
	label.ZIndex = z or 5
	local stroke = Instance.new("UIStroke")
	stroke.Color, stroke.Thickness = INK, if textSize >= 40 then 5 else 3
	stroke.Parent = label
	label.Parent = parent
	return label
end

local function tween(object: Instance, seconds: number, goal: { [string]: any }, style: Enum.EasingStyle?, direction: Enum.EasingDirection?): Tween
	local t = TweenService:Create(object, TweenInfo.new(seconds, style or Enum.EasingStyle.Quad, direction or Enum.EasingDirection.Out), goal)
	t:Play()
	return t
end

local function mapPoint(lonLat: Vector2): UDim2
	return UDim2.fromScale((lonLat.X + 180) / 360, (MAP_TOP - lonLat.Y) / (MAP_TOP - MAP_BOTTOM))
end

-- The stage ----------------------------------------------------------------------------------------

local function part(parent: Instance, name: string, size: Vector3, cframe: CFrame, color: Color3, material: Enum.Material?): Part
	local p = Instance.new("Part")
	p.Name, p.Size, p.CFrame, p.Color = name, size, cframe, color
	p.Material = material or Enum.Material.SmoothPlastic
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function getStage(): Model
	if stage and stage.Parent then
		return stage
	end
	local model = Instance.new("Model")
	model.Name = "ReleaseStage"
	local dark = Color3.fromRGB(14, 15, 22)
	-- A closed room, so no sky and no hangar light gets in.
	for _, def in {
		{ Vector3.new(140, 1, 140), Vector3.new(0, -0.5, 0) }, { Vector3.new(140, 1, 140), Vector3.new(0, 60, 0) },
		{ Vector3.new(140, 60, 1), Vector3.new(0, 30, -50) }, { Vector3.new(140, 60, 1), Vector3.new(0, 30, 50) },
		{ Vector3.new(1, 60, 140), Vector3.new(-50, 30, 0) }, { Vector3.new(1, 60, 140), Vector3.new(50, 30, 0) },
	} do
		part(model, "Wall", def[1], CFrame.new(STAGE + def[2]), dark)
	end
	local floor = part(model, "Floor", Vector3.new(0.4, 40, 40), CFrame.new(STAGE + Vector3.new(0, 0.2, 0)) * CFrame.Angles(0, 0, math.pi / 2), Color3.fromRGB(24, 26, 36), Enum.Material.Glass)
	floor.Shape = Enum.PartType.Cylinder
	local pedestal = part(model, "Pedestal", Vector3.new(PEDESTAL_TOP, 7, 7), CFrame.new(STAGE + Vector3.new(0, PEDESTAL_TOP / 2, 0)) * CFrame.Angles(0, 0, math.pi / 2), Color3.fromRGB(34, 36, 48), Enum.Material.Metal)
	pedestal.Shape = Enum.PartType.Cylinder
	for i, radius in { 7.6, 12, 18 } do
		local ring = part(model, "Ring", Vector3.new(0.06, radius, radius), CFrame.new(STAGE + Vector3.new(0, 0.42 + i * 0.002, 0)) * CFrame.Angles(0, 0, math.pi / 2), WHITE, Enum.Material.Neon)
		ring.Shape = Enum.PartType.Cylinder
		ring.Transparency = 0.2 + i * 0.2
		local inner = part(model, "RingHole", Vector3.new(0.07, radius - 0.35, radius - 0.35), ring.CFrame, Color3.fromRGB(24, 26, 36), Enum.Material.Glass)
		inner.Shape = Enum.PartType.Cylinder
	end
	local lamp = part(model, "Lamp", Vector3.one, CFrame.lookAt(STAGE + Vector3.new(0, 26, 6), STAGE), WHITE)
	lamp.Transparency = 1
	local spot = Instance.new("SpotLight")
	spot.Name, spot.Face, spot.Angle, spot.Range, spot.Brightness, spot.Shadows = "Key", Enum.NormalId.Front, 40, 45, 6, true
	spot.Parent = lamp
	local glow = part(model, "Glow", Vector3.one, CFrame.new(STAGE + Vector3.new(0, 3, 2)), WHITE)
	glow.Transparency = 1
	local fill = Instance.new("PointLight")
	fill.Name, fill.Range, fill.Brightness = "Fill", 22, 1.5
	fill.Parent = glow
	model.Parent = workspace
	stage = model
	return model
end

-- The scene ----------------------------------------------------------------------------------------

local function eraOf(name: string): any
	for _, era in AllConfig.Ghosts.Eras do
		if era.Name == name then
			return era
		end
	end
	return nil
end

local function mutationColor(name: string): Color3
	for _, mutation in AllConfig.Ghosts.Mutations do
		if mutation.Name == name then
			return mutation.Color or WHITE
		end
	end
	return WHITE
end

-- Whether a cut scene is on screen (the tutorial waits for it before its last banner).
function ReleaseCinematic.IsPlaying(): boolean
	return playing
end

function ReleaseCinematic.Play(feedback: any, data: any, _at: BasePart?, isNew: boolean, stored: boolean?, hideOdds: boolean?)
	if playing then
		return
	end
	playing = true
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui") :: PlayerGui
	local rarity = tostring(data.rarity or "Common")
	local rank = feedback.GetRarityRank(rarity)
	local color = feedback.GetRarityColor(rarity)
	local mutation = tostring(data.mutation or "None")
	local destination = tostring(data.destination or "?")
	local gate = tonumber(data.gate) or 1
	local camera = workspace.CurrentCamera
	local cleanup: { () -> () } = {}
	local skipped = false
	local closing = false
	local function pause(seconds: number)
		local untilTime = os.clock() + seconds
		while not skipped and os.clock() < untilTime do
			task.wait()
		end
	end
	local function play(id: string?, volume: number?, pitch: number?): Sound?
		if not skipped then
			return feedback.PlaySound(id, volume, pitch)
		end
		return nil
	end
	-- A sound cut short with a quick fade (the build-up must not run on under what follows it).
	local function hush(sound: Sound?, seconds: number)
		if sound and sound.Parent then
			tween(sound, seconds, { Volume = 0 })
			task.delay(seconds, function()
				sound:Destroy()
			end)
		end
	end

	-- The hangar's music fades out for the scene and comes back after it.
	local musicGroup = SoundService:FindFirstChild("Music") :: SoundGroup?
	if musicGroup then
		tween(musicGroup, 0.6, { Volume = 0 })
		table.insert(cleanup, function()
			tween(musicGroup, 1.5, { Volume = 1 })
		end)
	end

	-- Every other screen steps aside.
	local hiddenGuis: { ScreenGui } = {}
	for _, child in playerGui:GetChildren() do
		if child:IsA("ScreenGui") and child.Enabled and child.Name ~= "FeedbackHUD" then
			child.Enabled = false
			table.insert(hiddenGuis, child)
		end
	end
	table.insert(cleanup, function()
		for _, gui in hiddenGuis do
			gui.Enabled = true
		end
	end)
	local gui = Instance.new("ScreenGui")
	gui.Name = "ReleaseCinematicHUD"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 45
	-- Panels are CanvasGroups, which only clip and fade as one under Sibling.
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = playerGui
	table.insert(cleanup, function()
		gui:Destroy()
	end)
	-- On a phone everything is a size smaller, and there are no cinema bars eating the screen.
	local mobile = WindowUtil.IsMobile()
	local fit = math.clamp(gui.AbsoluteSize.X / 1100, 0.55, 1) * (if mobile then 0.75 else 1)
	local function scaled(object: GuiObject, extra: number?)
		local s = Instance.new("UIScale")
		s.Scale = fit * (extra or 1)
		s.Parent = object
	end

	-- The stage.
	local set = getStage()
	local key = (set:FindFirstChild("Lamp") :: BasePart):FindFirstChild("Key") :: SpotLight
	local fill = (set:FindFirstChild("Glow") :: BasePart):FindFirstChild("Fill") :: PointLight
	key.Color, key.Brightness, key.Angle = color:Lerp(WHITE, 0.6), 6, 40
	fill.Color = color
	for _, ring in set:GetChildren() do
		if ring.Name == "Ring" then
			(ring :: BasePart).Color = color
		end
	end
	local temp = Instance.new("Model")
	temp.Name = "ReleaseTemp"
	temp.Parent = workspace
	table.insert(cleanup, function()
		temp:Destroy()
	end)
	local grade = Instance.new("ColorCorrectionEffect")
	grade.Name = "ReleaseGrade"
	grade.Parent = Lighting
	local blur = Instance.new("BlurEffect")
	blur.Name, blur.Size = "ReleaseBlur", 0
	blur.Parent = Lighting
	-- The pedestal is in focus; whatever stands far behind it goes soft.
	local focus = Instance.new("DepthOfFieldEffect")
	focus.Name = "ReleaseFocus"
	focus.FocusDistance, focus.InFocusRadius = 10, 6
	focus.FarIntensity, focus.NearIntensity = 1, 0
	focus.Parent = Lighting
	table.insert(cleanup, function()
		grade:Destroy()
		blur:Destroy()
		focus:Destroy()
	end)

	-- The camera: shots glide from one to the next, or cut; impacts kick the zoom and jolt it.
	local previousType, previousCFrame, previousFov = camera.CameraType, camera.CFrame, camera.FieldOfView
	camera.CameraType = Enum.CameraType.Scriptable
	camera.FieldOfView = BASE_FOV
	local shot = { From = SHOTS.Far[1], At = SHOTS.Far[2], Roll = 0, FromStart = SHOTS.Far[1], AtStart = SHOTS.Far[2], RollStart = 0, Start = os.clock(), Length = 0.01 }
	local shake, fovKick = 0, 0
	local sceneStart = os.clock()
	local function current(): (Vector3, Vector3, number)
		local t = math.clamp((os.clock() - shot.Start) / shot.Length, 0, 1)
		local eased = if t < 0.5 then 4 * t * t * t else 1 - (-2 * t + 2) ^ 3 / 2
		return shot.FromStart:Lerp(shot.From, eased), shot.AtStart:Lerp(shot.At, eased), shot.RollStart + (shot.Roll - shot.RollStart) * eased
	end
	local function move(name: string, seconds: number)
		shot.FromStart, shot.AtStart, shot.RollStart = current()
		shot.From, shot.At, shot.Roll = SHOTS[name][1], SHOTS[name][2], SHOTS[name][3]
		shot.Start, shot.Length = os.clock(), math.max(seconds, 0.01)
	end
	local function cut(name: string, drift: string?, seconds: number?)
		shot.FromStart, shot.AtStart, shot.RollStart = SHOTS[name][1], SHOTS[name][2], SHOTS[name][3]
		shot.From, shot.At, shot.Roll = shot.FromStart, shot.AtStart, shot.RollStart
		shot.Start, shot.Length = os.clock(), 0.01
		play(Sound.Whoosh, 0.55, 0.95 + math.random() * 0.3)
		shake = math.max(shake, 0.35)
		fovKick = math.max(fovKick, 4)
		if drift then
			move(drift, seconds or 3)
		end
	end
	local cameraLoop = RunService.RenderStepped:Connect(function(dt: number)
		local from, at, roll = current()
		local jolt = Vector3.new((math.random() - 0.5) * shake, (math.random() - 0.5) * shake, 0)
		-- A hand-held drift, always, under the jolts.
		local clock = os.clock()
		local hand = Vector3.new(math.noise(clock * 0.5, 0.3) * 0.35, math.noise(0.7, clock * 0.5) * 0.25, 0)
		local tilt = math.rad(roll) + math.noise(clock * 0.4, 5.1) * 0.02 + (math.random() - 0.5) * shake * 0.05
		camera.CFrame = CFrame.lookAt(STAGE + from + jolt + hand, STAGE + at) * CFrame.Angles(0, 0, tilt)
		camera.FieldOfView = BASE_FOV - fovKick
		shake = math.max(0, shake - dt * 1.2)
		fovKick = math.max(0, fovKick - dt * 22)
		blur.Size = math.max(0, blur.Size - dt * 50)
	end)
	table.insert(cleanup, function()
		cameraLoop:Disconnect()
		camera.CameraType = previousType
		camera.CFrame = previousCFrame
		camera.FieldOfView = previousFov
	end)

	-- Out of black, gliding down; cinema bars.
	local black = frame(gui, Color3.new(0, 0, 0), UDim2.fromScale(1, 1), UDim2.new(), nil, 50)
	tween(black, 0.7, { BackgroundTransparency = 1 })
	if not mobile then
		frame(gui, Color3.new(0, 0, 0), UDim2.fromScale(1, 0.08), UDim2.new(), nil, 40)
		frame(gui, Color3.new(0, 0, 0), UDim2.fromScale(1, 0.08), UDim2.fromScale(0, 1), Vector2.new(0, 1), 40)
	end
	local function blink(seconds: number)
		black.BackgroundTransparency = 0
		task.delay(seconds, function()
			black.BackgroundTransparency = 1
		end)
	end
	move("Wide", 1.6)

	-- The background: dust in the light, beams sweeping the stage, the walls breathing in the
	-- rarity's colour, and a low drone under it all.
	local center = STAGE + Vector3.new(0, PEDESTAL_TOP + 2.2, 0)
	local air = part(temp, "Air", Vector3.new(60, 26, 60), CFrame.new(STAGE + Vector3.new(0, 13, 0)), WHITE)
	air.Transparency = 1
	local motes = Instance.new("ParticleEmitter")
	motes.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	motes.Color = ColorSequence.new(color:Lerp(WHITE, 0.5), color)
	motes.LightEmission = 1
	motes.Shape = Enum.ParticleEmitterShape.Box
	motes.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	motes.Speed = NumberRange.new(0.2, 0.8)
	motes.SpreadAngle = Vector2.new(180, 180)
	motes.Lifetime = NumberRange.new(4, 6)
	motes.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.5, 0.25), NumberSequenceKeypoint.new(1, 0) })
	motes.Rate = 30 + rank * 10
	motes.Parent = air
	local beams = {}
	for i = 1, 6 do
		local top = Instance.new("Attachment")
		local angle = i / 6 * math.pi * 2
		top.WorldPosition = STAGE + Vector3.new(math.cos(angle) * 16, 40, math.sin(angle) * 16 - 10)
		top.Parent = air
		local floorPoint = Instance.new("Attachment")
		floorPoint.Parent = air
		local beam = Instance.new("Beam")
		beam.Attachment0, beam.Attachment1 = top, floorPoint
		beam.Width0, beam.Width1 = 5, 1
		beam.Color = ColorSequence.new(color:Lerp(WHITE, 0.3))
		beam.Transparency = NumberSequence.new(0.8, 0.95)
		beam.LightEmission, beam.FaceCamera = 1, true
		beam.Parent = air
		beams[i] = { Beam = beam, Floor = floorPoint, Phase = angle }
	end
	local walls = {}
	for _, wall in set:GetChildren() do
		if wall.Name == "Wall" then
			table.insert(walls, wall)
		end
	end
	local wallDark = Color3.fromRGB(14, 15, 22)
	local beamSpeed = 0.5
	local backdrop = RunService.RenderStepped:Connect(function()
		local t = os.clock()
		for _, beam in beams do
			local a = beam.Phase + t * beamSpeed
			beam.Floor.WorldPosition = STAGE + Vector3.new(math.cos(a) * 9, 0.4, math.sin(a) * 9)
		end
		local breath = (math.sin(t * 1.6) + 1) / 2
		for _, wall in walls do
			wall.Color = wallDark:Lerp(color, 0.06 + breath * 0.08)
		end
	end)
	local drone = Instance.new("Sound")
	drone.SoundId = Config.Proximity.Epic.Layers[1].SoundId
	drone.Looped, drone.Volume, drone.PlaybackSpeed = true, 0, 0.6
	drone.Parent = SoundService
	drone:Play()
	tween(drone, 1, { Volume = 0.45 })
	table.insert(cleanup, function()
		backdrop:Disconnect()
		for _, wall in walls do
			wall.Color = wallDark
		end
		drone:Destroy()
	end)

	-- The very suitcase it came out of (its rarity's model), big. It stays exactly as it was
	-- collected: it only floats, turns slowly and rattles harder as the light around it grows.
	local suitcase: Model
	local suitcasePreviews = ReplicatedStorage:FindFirstChild("SuitcasePreviews")
	local suitcaseSource = suitcasePreviews and suitcasePreviews:FindFirstChild(rarity) :: Model?
	if suitcaseSource then
		suitcase = suitcaseSource:Clone()
	else
		suitcase = Instance.new("Model")
		suitcase.PrimaryPart = part(suitcase, "Body", Vector3.new(2.6, 1.9, 1), CFrame.new(), color)
	end
	for _, node in suitcase:GetDescendants() do
		if node:IsA("BasePart") then
			node.Anchored, node.CanCollide, node.CanQuery, node.CanTouch = true, false, false, false
		elseif node:IsA("BaseScript") or node:IsA("ProximityPrompt") then
			node:Destroy()
		end
	end
	local _, suitcaseSize = suitcase:GetBoundingBox()
	suitcase:ScaleTo(suitcase:GetScale() * 3.4 / math.max(suitcaseSize.X, suitcaseSize.Y, suitcaseSize.Z, 0.1))
	suitcase.Parent = temp
	local glowPart = part(temp, "Glow", Vector3.one, CFrame.new(center), WHITE)
	glowPart.Transparency = 1
	local caseLight = Instance.new("PointLight")
	caseLight.Color, caseLight.Range, caseLight.Brightness = color, 14, 2
	caseLight.Parent = glowPart
	local well = part(temp, "Well", Vector3.new(9, 9, 9), CFrame.new(center), WHITE)
	well.Shape = Enum.PartType.Ball
	well.Transparency = 1
	local function emitter(colors: ColorSequence): ParticleEmitter
		local e = Instance.new("ParticleEmitter")
		e.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		e.Color = colors
		e.LightEmission = 1
		e.Rate = 0
		e.Parent = well
		return e
	end
	local inward = emitter(ColorSequence.new(color, WHITE))
	inward.Shape = Enum.ParticleEmitterShape.Sphere
	inward.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
	inward.ShapeInOut = Enum.ParticleEmitterShapeInOut.Inward
	inward.Speed = NumberRange.new(6, 8)
	inward.Lifetime = NumberRange.new(0.5, 0.7)
	inward.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.45), NumberSequenceKeypoint.new(1, 0) })
	inward.Rate = 20 + rank * 10
	local sparks = emitter(ColorSequence.new(color, WHITE))
	sparks.Speed = NumberRange.new(10, 22)
	sparks.SpreadAngle = Vector2.new(180, 180)
	sparks.Lifetime = NumberRange.new(0.5, 1)
	sparks.Drag = 3
	sparks.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.4), NumberSequenceKeypoint.new(1, 0) })
	local lightColor = color
	local caseShake = 0.03
	local caseVisible = true
	local frozen = false
	local caseLoop = RunService.RenderStepped:Connect(function()
		if not caseVisible or frozen then
			return
		end
		local t = os.clock()
		local build = math.min(1, (t - sceneStart) / 12)
		local amount = caseShake + build * 0.08
		local rattle = Vector3.new((math.random() - 0.5) * amount, math.sin(t * 2.4) * 0.18, (math.random() - 0.5) * amount)
		suitcase:PivotTo(CFrame.new(center + rattle) * CFrame.Angles(0, t * 0.9, 0))
		caseLight.Color = lightColor
		caseLight.Brightness = 2 + build * 4
	end)
	table.insert(cleanup, function()
		caseLoop:Disconnect()
	end)

	-- Effects that every scene uses -----------------------------------------------------------
	-- A ring of light that races out over the floor.
	local function shockwave(tint: Color3, width: number, seconds: number?)
		local ring = part(temp, "Shock", Vector3.new(0.1, 2, 2), CFrame.new(STAGE + Vector3.new(0, 0.5, 0)) * CFrame.Angles(0, 0, math.pi / 2), tint, Enum.Material.Neon)
		ring.Shape = Enum.PartType.Cylinder
		tween(ring, seconds or 0.9, { Size = Vector3.new(0.1, width, width), Transparency = 1 })
		task.delay((seconds or 0.9) + 0.1, function()
			ring:Destroy()
		end)
	end
	-- A fact lands: the camera jolts and kicks in, the screen flashes, a shockwave, sparks, a thump.
	local function impact(strength: number, tint: Color3)
		if skipped then
			return
		end
		shake = math.max(shake, strength * 0.8)
		fovKick = math.max(fovKick, strength * 9)
		blur.Size = math.max(blur.Size, strength * 12)
		feedback.ScreenFlash(0.12 + strength * 0.2, tint:Lerp(WHITE, 0.4))
		shockwave(tint, 14 + strength * 18)
		sparks:Emit(math.floor(15 + strength * 40))
		feedback.PlaySound(Sound.Thump, math.min(1, 0.6 + strength * 0.5), 0.9 + math.random() * 0.2)
		feedback.PlaySound(Sound.Boom, math.min(1, 0.15 + strength * 0.65), 1.1 + math.random() * 0.3)
		if strength >= 0.8 then
			feedback.PlaySound(Config.SpotSoundId, 0.4, 1.3 + math.random() * 0.2)
		end
	end
	-- Text that types itself in, a tick per letter.
	local function typeIn(label: TextLabel, value: string, perLetter: number)
		label.Text = ""
		for i = 1, #value do
			if skipped then
				break
			end
			label.Text = string.sub(value, 1, i)
			if string.sub(value, i, i) ~= " " then
				feedback.PlaySound(Config.ClickSoundId, 0.25, 1.3 + math.random() * 0.4)
			end
			task.wait(perLetter)
		end
		label.Text = value
	end
	-- A number counting up from 1 to its value, faster and faster, ending on an impact.
	local function countUp(label: TextLabel, prefix: string, value: number, seconds: number, tint: Color3)
		local started = os.clock()
		local last = -1
		while not skipped and os.clock() - started < seconds do
			local t = (os.clock() - started) / seconds
			local shown = math.max(1, math.floor(value ^ (t ^ 0.6) + 0.5))
			if shown ~= last then
				last = shown
				label.Text = prefix .. thousands(shown)
				feedback.PlaySound(Config.ClickSoundId, 0.15, 1.2 + t)
				shake = math.max(shake, t * 0.15)
			end
			task.wait(0.03)
		end
		label.Text = prefix .. thousands(value)
		local pop = label:FindFirstChildOfClass("UIScale") or Instance.new("UIScale")
		pop.Parent = label
		pop.Scale = fit * 1.4
		tween(pop, 0.35, { Scale = fit }, Enum.EasingStyle.Back)
		impact(0.8, tint)
	end
	-- A word that slams onto the screen from big.
	local function slam(parent: Instance, value: string, y: number, size: number, tint: Color3): TextLabel
		local label = text(parent, value, UDim2.new(1, 0, 0, size + 10), UDim2.fromScale(0, y), size, tint, 30)
		local pop = Instance.new("UIScale")
		pop.Scale = 3
		pop.Parent = label
		label.TextTransparency = 1
		tween(label, 0.12, { TextTransparency = 0 })
		tween(pop, 0.2, { Scale = fit }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		task.delay(0.2, function()
			impact(1, tint)
		end)
		return label
	end
	-- Rings rippling out from a point on the map, each with a ping, until the map goes.
	local function ripples(parent: GuiObject, position: UDim2, tint: Color3)
		task.spawn(function()
			while parent.Parent do
				local ring = frame(parent, tint, UDim2.fromOffset(8, 8), position, Vector2.new(0.5, 0.5), 14)
				ring.BackgroundTransparency = 1
				round(ring)
				local stroke = Instance.new("UIStroke")
				stroke.Color, stroke.Thickness = tint, 3
				stroke.Parent = ring
				tween(ring, 1.2, { Size = UDim2.fromOffset(110, 110) })
				tween(stroke, 1.2, { Transparency = 1, Thickness = 1 })
				feedback.PlaySound(Config.UnlockSoundId, 0.16, 1.6)
				task.delay(1.25, function()
					ring:Destroy()
				end)
				task.wait(0.5)
			end
		end)
	end
	-- Fireworks over the stage.
	local function firework(position: Vector3, tint: Color3)
		local shell = part(temp, "Firework", Vector3.one, CFrame.new(position), WHITE)
		shell.Transparency = 1
		local burst = Instance.new("ParticleEmitter")
		burst.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		burst.Color = ColorSequence.new(tint, WHITE)
		burst.LightEmission = 1
		burst.Speed = NumberRange.new(16, 26)
		burst.SpreadAngle = Vector2.new(180, 180)
		burst.Drag = 3
		burst.Acceleration = Vector3.new(0, -8, 0)
		burst.Lifetime = NumberRange.new(1, 1.6)
		burst.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 0) })
		burst.Rate = 0
		burst.Parent = shell
		burst:Emit(80)
		local flash = Instance.new("PointLight")
		flash.Color, flash.Range, flash.Brightness = tint, 30, 6
		flash.Parent = shell
		tween(flash, 0.8, { Brightness = 0 })
		feedback.PlaySound(Sound.Thump, 0.6, 1.5 + math.random() * 0.4)
		feedback.PlaySound(Config.SpotSoundId, 0.25, 1.6 + math.random() * 0.4)
		shake = math.max(shake, 0.25)
		task.delay(2, function()
			shell:Destroy()
		end)
	end

	-- A lightning bolt: a zig-zag of neon from the ceiling down, at x/z on the stage.
	local function bolt(x: number, z: number, volume: number)
		local last = STAGE + Vector3.new(x, 26, z)
		for i = 1, 6 do
			local nextPoint = STAGE + Vector3.new(x + (math.random() - 0.5) * 4, 26 - i * 4.3, z + (math.random() - 0.5) * 2)
			local segment = part(temp, "Bolt", Vector3.new(0.3, 0.3, (nextPoint - last).Magnitude), CFrame.lookAt((last + nextPoint) / 2, nextPoint), Color3.fromRGB(200, 230, 255), Enum.Material.Neon)
			local light = Instance.new("PointLight")
			light.Color, light.Range, light.Brightness = Color3.fromRGB(180, 210, 255), 30, 4
			light.Parent = segment
			task.delay(0.12, function()
				segment:Destroy()
			end)
			last = nextPoint
		end
		feedback.PlaySound(Sound.Thunder, volume, 0.9 + math.random() * 0.3)
	end

	-- Rain pouring from a part: long, bright streaks falling straight down.
	local function rainOn(cloud: BasePart, rate: number): ParticleEmitter
		local rain = Instance.new("ParticleEmitter")
		rain.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		rain.Color = ColorSequence.new(Color3.fromRGB(170, 215, 255))
		rain.LightEmission = 1
		rain.Shape = Enum.ParticleEmitterShape.Box
		rain.EmissionDirection = Enum.NormalId.Bottom
		rain.Orientation = Enum.ParticleOrientation.VelocityParallel
		rain.Speed = NumberRange.new(45, 55)
		rain.Lifetime = NumberRange.new(0.6, 0.8)
		rain.Size = NumberSequence.new(0.35)
		-- Along the velocity, the particle's width is what stretches.
		rain.Squash = NumberSequence.new(-2.5)
		rain.Transparency = NumberSequence.new(0.3)
		rain.Rate = rate
		rain.Parent = cloud
		return rain
	end

	-- The mutation's world, built on the stage behind the pedestal (soft, out of focus). It comes
	-- up in the mutation's own scene and stays behind the ghost to the end.
	local backdropBuilt = false
	local clockSpeed = 1
	local clockFaces: { SurfaceGui } = {}
	local function mutationBackdrop()
		if backdropBuilt or mutation == "None" then
			return
		end
		backdropBuilt = true
		local function behind(): Vector3
			return STAGE + Vector3.new((math.random() - 0.5) * 60, 5 + math.random() * 20, -18 - math.random() * 22)
		end
		if mutation == "Delayed" then
			-- Clocks everywhere, each keeping a time of its own, some running backwards.
			local hands = {}
			for _ = 1, 16 do
				local size = 4 + math.random() * 6
				local at = STAGE + Vector3.new((math.random() - 0.5) * 70, 4 + math.random() * 26, -26 - math.random() * 20)
				local plate = part(temp, "Clock", Vector3.new(size, size, 0.2), CFrame.new(at) * CFrame.Angles(0, (math.random() - 0.5) * 0.6, (math.random() - 0.5) * 0.3), WHITE)
				plate.Transparency = 1
				local surface = Instance.new("SurfaceGui")
				surface.Face = Enum.NormalId.Back
				surface.CanvasSize = Vector2.new(200, 200)
				surface.LightInfluence = 0
				surface.Brightness = 1.2
				surface.Parent = plate
				table.insert(clockFaces, surface)
				local face = frame(surface, Color3.fromRGB(40, 32, 20), UDim2.fromScale(1, 1), UDim2.new(), nil, 1)
				face.BackgroundTransparency = 0.2
				round(face)
				local rim = Instance.new("UIStroke")
				rim.Color, rim.Thickness = mutationColor("Delayed"), 10
				rim.Parent = face
				for i = 0, 11 do
					local tickHolder = frame(face, WHITE, UDim2.fromScale(1, 1), UDim2.fromScale(0.5, 0.5), Vector2.new(0.5, 0.5), 2)
					tickHolder.BackgroundTransparency = 1
					tickHolder.Rotation = i * 30
					frame(tickHolder, mutationColor("Delayed"), UDim2.new(0, 6, 0.08, 0), UDim2.new(0.5, 0, 0, 12), Vector2.new(0.5, 0), 2)
				end
				local speed = (40 + math.random() * 300) * (if math.random() < 0.3 then -1 else 1)
				for i, length in { 0.4, 0.27 } do
					local holder = frame(face, WHITE, UDim2.fromScale(1, 1), UDim2.fromScale(0.5, 0.5), Vector2.new(0.5, 0.5), 3)
					holder.BackgroundTransparency = 1
					holder.Rotation = math.random(0, 359)
					local hand = frame(holder, WHITE, UDim2.new(0, 10 - i * 2, length, 0), UDim2.fromScale(0.5, 0.5), Vector2.new(0.5, 1), 3)
					round(hand)
					table.insert(hands, { Holder = holder, Speed = speed / (if i == 1 then 1 else 12) })
				end
			end
			local spin = RunService.RenderStepped:Connect(function(dt: number)
				for _, hand in hands do
					hand.Holder.Rotation += hand.Speed * dt * clockSpeed
				end
			end)
			table.insert(cleanup, function()
				spin:Disconnect()
			end)
		elseif mutation == "Cancelled" then
			-- Red X's hanging everywhere, flickering like a broken sign.
			local bars = {}
			for _ = 1, 10 do
				local at = CFrame.new(behind()) * CFrame.Angles(0, 0, (math.random() - 0.5) * 0.4)
				local size = 3 + math.random() * 4
				for _, angle in { 45, -45 } do
					local bar = part(temp, "CancelX", Vector3.new(0.4, size, 0.4), at * CFrame.Angles(0, 0, math.rad(angle)), Color3.fromRGB(255, 30, 30), Enum.Material.Neon)
					table.insert(bars, bar)
				end
			end
			task.spawn(function()
				while temp.Parent do
					for i = 1, #bars, 2 do
						local off = math.random() < 0.08
						bars[i].Transparency = if off then 0.9 else 0
						bars[i + 1].Transparency = bars[i].Transparency
					end
					task.wait(0.1)
				end
			end)
		elseif mutation == "Soaked" then
			-- It never stops raining, and lightning keeps striking far behind.
			local cloud = part(temp, "Cloud", Vector3.new(70, 1, 50), CFrame.new(STAGE + Vector3.new(0, 30, -10)), WHITE)
			cloud.Transparency = 1
			rainOn(cloud, 500)
			-- Rain running down the lens, faint, behind the words.
			task.spawn(function()
				while temp.Parent do
					local streak = frame(gui, Color3.fromRGB(170, 210, 255), UDim2.fromOffset(2, math.random(40, 90)), UDim2.fromScale(math.random(), -0.1), nil, 2)
					streak.BackgroundTransparency = 0.6
					streak.Rotation = 10
					tween(streak, 0.5, { Position = UDim2.fromScale(streak.Position.X.Scale - 0.08, 1.1) }, Enum.EasingStyle.Linear)
					task.delay(0.55, function()
						streak:Destroy()
					end)
					task.wait(0.04)
				end
			end)
			task.spawn(function()
				task.wait(1.5)
				while temp.Parent do
					bolt((math.random() - 0.5) * 50, -20 - math.random() * 15, 0.4)
					feedback.ScreenFlash(0.25, WHITE)
					shake = math.max(shake, 0.15)
					task.wait(1.5 + math.random() * 2)
				end
			end)
		elseif mutation == "Red-Eye" then
			-- Pairs of red eyes in the dark, blinking, and two big ones over it all.
			local eyes = {}
			for i = 1, 16 do
				local at = if i <= 2 then STAGE + Vector3.new((i - 1.5) * 7, 9, -25) else behind()
				local width = if i <= 2 then 3 else 0.8 + math.random() * 1.2
				for _, dx in { -1, 1 } do
					local eye = part(temp, "StageEye", Vector3.new(width, width * 0.4, 0.3), CFrame.new(at + Vector3.new(dx * width * 0.8, 0, 0)), Color3.fromRGB(255, 20, 20), Enum.Material.Neon)
					if i <= 2 then
						local glowLight = Instance.new("PointLight")
						glowLight.Color, glowLight.Range, glowLight.Brightness = Color3.fromRGB(255, 30, 30), 30, 5
						glowLight.Parent = eye
					end
					table.insert(eyes, { Part = eye, Size = eye.Size })
				end
			end
			task.spawn(function()
				while temp.Parent do
					for i = 1, #eyes, 2 do
						if math.random() < 0.06 then
							for j = i, i + 1 do
								local eye = eyes[j]
								eye.Part.Size = Vector3.new(eye.Size.X, 0.05, eye.Size.Z)
								task.delay(0.12, function()
									eye.Part.Size = eye.Size
								end)
							end
						end
					end
					task.wait(0.1)
				end
			end)
		end
	end

	local skipConnection = UserInputService.InputBegan:Connect(function(input: InputObject)
		local t = input.UserInputType
		-- A controller's face buttons too: without them a console player would wait here forever.
		local k = input.KeyCode
		local pad = k == Enum.KeyCode.ButtonA or k == Enum.KeyCode.ButtonB or k == Enum.KeyCode.ButtonX or k == Enum.KeyCode.ButtonY
		if t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch or t == Enum.UserInputType.Keyboard or pad then
			if skipped then
				closing = true
			end
			skipped = true
		end
	end)
	table.insert(cleanup, function()
		skipConnection:Disconnect()
	end)

	-- 1. The suitcase arrives.
	play(Sound.Spirit, 0.6, 0.9)
	play(Config.HatchSoundId, 0.7, 0.7 + rank * 0.05)
	pause(1.5)
	impact(0.5, color)
	pause(0.3)

	-- 2. The timeline: a low, tilted shot panning round to the other side.
	if not skipped then
		cut("Low", "LowRight", 4.5)
		local era = eraOf(tostring(data.era))
		local years = era and era.Years or { 2000, 2000 }
		local tint = (era and era.Tint) or color
		local year = tonumber(data.year) or math.floor((years[1] + years[2]) / 2)
		local box = panel(gui, UDim2.fromOffset(900, 170), UDim2.new(0.5, -260, 1, -0.1 * gui.AbsoluteSize.Y - 10), Vector2.new(0.5, 1), tint)
		scaled(box)
		local caption = text(box, "FROM THE", UDim2.new(0.4, 0, 0, 30), UDim2.fromOffset(30, 14), 26, tint:Lerp(WHITE, 0.3), 12)
		caption.TextXAlignment = Enum.TextXAlignment.Left
		local eraName = if tostring(data.era) == "Modern" then "PRESENT DAY" else string.upper(tostring(data.era))
		local eraLabel = text(box, "", UDim2.new(0.5, 0, 0, 56), UDim2.fromOffset(30, 40), 52, WHITE, 12)
		eraLabel.TextXAlignment = Enum.TextXAlignment.Left
		local counter = text(box, tostring(TIMELINE_TO), UDim2.new(0.4, 0, 0, 80), UDim2.new(0.58, 0, 0, 14), 78, GOLD, 12)
		counter.TextXAlignment = Enum.TextXAlignment.Right
		local line = frame(box, Color3.fromRGB(80, 86, 104), UDim2.new(1, -60, 0, 6), UDim2.new(0, 30, 1, -40), nil, 11)
		round(line)
		local span = TIMELINE_TO - TIMELINE_FROM
		local band = frame(line, tint, UDim2.new(0, 0, 1, 8), UDim2.new((years[1] - TIMELINE_FROM) / span, 0, 0.5, 0), Vector2.new(0, 0.5), 12)
		round(band)
		for decade = TIMELINE_FROM, TIMELINE_TO, 10 do
			local x = (decade - TIMELINE_FROM) / span
			frame(line, Color3.fromRGB(150, 156, 175), UDim2.fromOffset(3, 14), UDim2.new(x, 0, 0.5, 0), Vector2.new(0.5, 0.5), 12)
			local tick = text(line, tostring(decade), UDim2.fromOffset(60, 20), UDim2.new(x, 0, 0.5, 14), 16, Color3.fromRGB(170, 176, 195), 12)
			tick.AnchorPoint = Vector2.new(0.5, 0)
		end
		local marker = frame(line, GOLD, UDim2.fromOffset(22, 22), UDim2.new(1, 0, 0.5, 0), Vector2.new(0.5, 0.5), 14)
		round(marker)
		local markerStroke = Instance.new("UIStroke")
		markerStroke.Color, markerStroke.Thickness = INK, 3
		markerStroke.Parent = marker
		tween(box, 0.45, { Position = UDim2.new(0.5, 0, 1, -0.1 * gui.AbsoluteSize.Y - 10), GroupTransparency = 0 }, Enum.EasingStyle.Quint)
		play(Sound.Whoosh, 0.6, 1.3)
		pause(0.3)
		typeIn(eraLabel, eraName, 0.05)
		local rollStart, rollTime = os.clock(), 1.5
		local lastShown = TIMELINE_TO
		tween(marker, rollTime, { Position = UDim2.new((year - TIMELINE_FROM) / span, 0, 0.5, 0) }, Enum.EasingStyle.Quart)
		while not skipped and os.clock() - rollStart < rollTime do
			local t = 1 - (1 - (os.clock() - rollStart) / rollTime) ^ 4
			local shown = math.floor(TIMELINE_TO + (year - TIMELINE_TO) * t + 0.5)
			if shown ~= lastShown then
				lastShown = shown
				counter.Text = tostring(shown)
				feedback.PlaySound(Config.ClickSoundId, 0.25, 1.6)
				shake = math.max(shake, 0.06)
			end
			task.wait()
		end
		counter.Text = tostring(year)
		tween(band, 0.35, { Size = UDim2.new((years[2] - years[1] + 1) / span, 0, 1, 8) }, Enum.EasingStyle.Back)
		local pop = Instance.new("UIScale")
		pop.Parent = counter
		pop.Scale = 1.5
		tween(pop, 0.35, { Scale = 1 }, Enum.EasingStyle.Back)
		impact(0.9, tint)
		pause(1.1)
		tween(box, 0.35, { Position = UDim2.new(0.5, 260, box.Position.Y.Scale, box.Position.Y.Offset), GroupTransparency = 1 }, Enum.EasingStyle.Quint, Enum.EasingDirection.In)
		play(Sound.Whoosh, 0.4, 1.5)
		task.delay(0.4, function()
			box:Destroy()
		end)
		pause(0.3)
	end

	-- 3. The map.
	if not skipped then
		local rare = table.find(AllConfig.Ghosts.RareDestinations, destination) ~= nil
		-- A rare destination is announced first: a drum roll, lines one under the other, then the title.
		if rare then
			cut("CloseTilt", "Wide", 3.5)
			play(Sound.DrumRoll, 0.9, 1)
			play(Sound.Riser, 0.7, 1)
			beamSpeed = 2.5
			local layer = frame(gui, Color3.new(0, 0, 0), UDim2.fromScale(1, 1), UDim2.new(), nil, 25)
			layer.BackgroundTransparency = 1
			for i, words in { "WAIT...", "THIS FLIGHT ISN'T", "ON ANY MAP..." } do
				if skipped then
					break
				end
				blink(0.05)
				local label = text(layer, words, UDim2.new(1, 0, 0, 60), UDim2.fromScale(0, 0.2 + (i - 1) * 0.1), 52, WHITE, 26)
				local pop = Instance.new("UIScale")
				pop.Scale = 1.8
				pop.Parent = label
				tween(pop, 0.3, { Scale = fit }, Enum.EasingStyle.Back)
				shot.FromStart = SHOTS.Close[1] + Vector3.new((i - 2) * 1.8, (i - 2) * 0.5, 0)
				shot.RollStart = (i - 2) * 10
				shot.Start = os.clock()
				impact(0.4 + i * 0.15, GOLD)
				pause(1)
			end
			if not skipped then
				blink(0.1)
				feedback.ScreenFlash(0.9, GOLD)
				slam(layer, "RARE DESTINATION!", 0.56, 84, GOLD)
				for _ = 1, 3 do
					shockwave(GOLD, 40, 1.2)
					task.wait(0.12)
				end
				pause(1.4)
			end
			beamSpeed = 0.5
			layer:Destroy()
		end
		cut("High", "HighLeft", 5)
		local accent = if rare then GOLD else color
		local holder = panel(gui, UDim2.fromOffset(960, 440), UDim2.fromScale(0.5, 0.36), Vector2.new(0.5, 0.5), accent)
		holder.BackgroundTransparency = 0.2
		scaled(holder, if mobile then 0.85 else 1)
		-- The map sits in a window that clips it (so it can zoom in without spilling out) and whose
		-- edges fade softly, one CanvasGroup fading the sides and one the top and bottom.
		local edges = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.1, 0),
			NumberSequenceKeypoint.new(0.9, 0), NumberSequenceKeypoint.new(1, 1),
		})
		local window = Instance.new("CanvasGroup")
		window.BackgroundTransparency = 1
		window.Size, window.Position = UDim2.fromOffset(MAP_SIZE.X, MAP_SIZE.Y), UDim2.fromOffset(30, 70)
		window.ZIndex = 11
		window.Parent = holder
		local sides = Instance.new("UIGradient")
		sides.Transparency = edges
		sides.Parent = window
		local inner = Instance.new("CanvasGroup")
		inner.BackgroundTransparency = 1
		inner.Size = UDim2.fromScale(1, 1)
		inner.ZIndex = 11
		inner.Parent = window
		local topBottom = Instance.new("UIGradient")
		topBottom.Transparency = edges
		topBottom.Rotation = 90
		topBottom.Parent = inner
		local mapBox = frame(inner, INK, UDim2.fromOffset(MAP_SIZE.X, MAP_SIZE.Y), UDim2.new(), nil, 11)
		mapBox.BackgroundTransparency = 1
		local map = Instance.new("ImageLabel")
		map.Size = UDim2.fromScale(1, 1)
		map.BackgroundTransparency = 1
		map.Image = Art.WorldMap
		map.ImageColor3 = MAP_DOTS
		map.ZIndex = 11
		map.Parent = mapBox
		-- The heading sits over the map, on a band of its own.
		local heading = frame(holder, INK, UDim2.new(1, 0, 0, 70), UDim2.new(), nil, 18)
		heading.BackgroundTransparency = 0.1
		local caption = text(heading, if rare then "BOUND FOR..." else "BOUND FOR", UDim2.new(0.6, 0, 0, 28), UDim2.fromOffset(30, 10), 24, accent:Lerp(WHITE, 0.3), 19)
		caption.TextXAlignment = Enum.TextXAlignment.Left
		local city = text(heading, "", UDim2.new(0.6, 0, 0, 40), UDim2.fromOffset(30, 34), 40, if rare then GOLD else WHITE, 19)
		city.TextXAlignment = Enum.TextXAlignment.Left
		local coords = text(heading, "", UDim2.new(0.4, -30, 0, 30), UDim2.new(0.6, 0, 0, 22), 22, Color3.fromRGB(170, 176, 195), 19)
		coords.TextXAlignment = Enum.TextXAlignment.Right
		tween(holder, 0.5, { Position = UDim2.fromScale(0.5, 0.42), GroupTransparency = 0 }, Enum.EasingStyle.Quint)
		play(Sound.Whoosh, 0.6, 1)
		task.delay(0.4, function()
			impact(0.4, accent)
		end)
		pause(0.45)
		-- The plane comes in from off the map, along a dotted arc.
		local target = CITIES[destination]
		local moon = destination == "THE MOON"
		local to = if target then mapPoint(target) elseif moon then UDim2.fromScale(0.62, 0.05) else UDim2.fromScale(0.5, 0.5)
		local from = UDim2.fromScale(-0.1, math.clamp(to.Y.Scale + 0.15, 0.2, 0.8))
		local plane = Instance.new("ImageLabel")
		plane.Size = UDim2.fromOffset(50, 50)
		plane.AnchorPoint = Vector2.new(0.5, 0.5)
		plane.BackgroundTransparency = 1
		plane.Image = Art.Plane
		plane.ZIndex = 15
		plane.Position = from
		plane.Parent = mapBox
		play(Sound.WhooshFly, 0.8, 0.9)
		local flight, flown = 1.3, os.clock()
		local lastDot = -1
		while not skipped do
			local t = math.min(1, (os.clock() - flown) / flight)
			local eased = 1 - (1 - t) ^ 2
			local x = from.X.Scale + (to.X.Scale - from.X.Scale) * eased
			local y = from.Y.Scale + (to.Y.Scale - from.Y.Scale) * eased - math.sin(eased * math.pi) * 0.14
			local ahead = math.min(1, eased + 0.02)
			local nx = from.X.Scale + (to.X.Scale - from.X.Scale) * ahead
			local ny = from.Y.Scale + (to.Y.Scale - from.Y.Scale) * ahead - math.sin(ahead * math.pi) * 0.14
			plane.Position = UDim2.fromScale(x, y)
			plane.Rotation = math.deg(math.atan2((ny - y) * MAP_SIZE.Y, (nx - x) * MAP_SIZE.X)) + 45
			local step = math.floor(eased * 20)
			if step ~= lastDot and x > 0 then
				lastDot = step
				local dot = frame(mapBox, accent, UDim2.fromOffset(0, 0), UDim2.fromScale(x, y), Vector2.new(0.5, 0.5), 13)
				round(dot)
				tween(dot, 0.2, { Size = UDim2.fromOffset(7, 7) }, Enum.EasingStyle.Back)
			end
			if t >= 1 then
				break
			end
			task.wait()
		end
		plane.Visible = false
		local function land(position: UDim2): Frame
			local pin = frame(mapBox, accent, UDim2.fromOffset(22, 22), position, Vector2.new(0.5, 0.5), 15)
			round(pin)
			local pinStroke = Instance.new("UIStroke")
			pinStroke.Color, pinStroke.Thickness = WHITE, 3
			pinStroke.Parent = pin
			local pinScale = Instance.new("UIScale")
			pinScale.Scale = 0
			pinScale.Parent = pin
			tween(pinScale, 0.45, { Scale = 1 }, Enum.EasingStyle.Back)
			ripples(mapBox, position, accent)
			impact(0.9, accent)
			return pin
		end
		-- The map flies in on a point, centring it.
		local function zoomOn(position: UDim2, zoom: number, seconds: number)
			local size = MAP_SIZE * zoom
			local view = MAP_SIZE / 2
			local offset = view - Vector2.new(position.X.Scale * size.X, position.Y.Scale * size.Y)
			tween(mapBox, seconds, { Size = UDim2.fromOffset(size.X, size.Y), Position = UDim2.fromOffset(offset.X, offset.Y) }, Enum.EasingStyle.Quint, Enum.EasingDirection.InOut)
			play(Sound.Whoosh, 0.5, 0.8)
		end
		-- A rare destination leaves the map: the panel's frame and backing fade away and the
		-- scene plays free, with only the soft-edged window left.
		if rare then
			local outline = holder:FindFirstChildOfClass("UIStroke")
			if outline then
				tween(outline, 0.6, { Transparency = 1 })
			end
			tween(holder, 0.6, { BackgroundTransparency = 1 })
			tween(heading, 0.6, { BackgroundTransparency = 1 })
		end
		-- Things that keep happening on the map while a scene plays (bubbles, stars, hearts).
		local function every(seconds: number, interval: number, spawn: () -> ())
			task.spawn(function()
				local untilTime = os.clock() + seconds
				while mapBox.Parent and os.clock() < untilTime do
					spawn()
					task.wait(interval)
				end
			end)
		end
		local function rise(object: GuiObject, seconds: number, drift: number)
			tween(object, seconds, { Position = UDim2.fromScale(object.Position.X.Scale + drift, -0.15) }, Enum.EasingStyle.Sine)
			task.delay(seconds, function()
				object:Destroy()
			end)
		end
		if destination == "THE MOON" then
			-- The camera tilts up; the map falls away, the stars come out, the Moon rises with its
			-- glow, and the plane climbs to it.
			move("Up", 2.2)
			tween(map, 0.9, { Position = UDim2.fromScale(0, 0.9), ImageTransparency = 1 })
			grade.TintColor = Color3.fromRGB(205, 215, 255)
			play(Sound.Riser, 0.7, 0.8)
			every(4, 0.03, function()
				local star = frame(mapBox, WHITE, UDim2.fromOffset(3, 3), UDim2.fromScale(math.random(), math.random()), Vector2.new(0.5, 0.5), 12)
				star.BackgroundTransparency = 1
				round(star)
				tween(star, 0.4, { BackgroundTransparency = math.random() * 0.3 })
			end)
			local halo = frame(mapBox, Color3.fromRGB(255, 250, 220), UDim2.fromOffset(250, 250), UDim2.fromScale(0.62, 1.4), Vector2.new(0.5, 0.5), 12)
			halo.BackgroundTransparency = 0.85
			round(halo)
			local moonDisc = frame(mapBox, Color3.fromRGB(235, 232, 210), UDim2.fromOffset(170, 170), UDim2.fromScale(0.62, 1.4), Vector2.new(0.5, 0.5), 13)
			round(moonDisc)
			for _, crater in { { 0.3, 0.35, 38 }, { 0.62, 0.55, 28 }, { 0.45, 0.74, 20 }, { 0.7, 0.25, 16 } } do
				local c = frame(moonDisc, Color3.fromRGB(200, 196, 170), UDim2.fromOffset(crater[3], crater[3]), UDim2.fromScale(crater[1], crater[2]), Vector2.new(0.5, 0.5), 14)
				round(c)
			end
			tween(moonDisc, 1.4, { Position = UDim2.fromScale(0.62, 0.42) }, Enum.EasingStyle.Back)
			tween(halo, 1.4, { Position = UDim2.fromScale(0.62, 0.42) }, Enum.EasingStyle.Back)
			pause(1.2)
			-- The plane climbs from the bottom to the Moon.
			plane.Visible = true
			plane.Position = UDim2.fromScale(0.2, 1.1)
			plane.Rotation = 0
			tween(plane, 0.9, { Position = UDim2.fromScale(0.58, 0.46), Size = UDim2.fromOffset(20, 20) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			play(Sound.WhooshFly, 0.8, 1.2)
			pause(0.9)
			plane.Visible = false
			play(Config.FanfareSoundId, 0.6, 0.8)
			tween(halo, 0.6, { Size = UDim2.fromOffset(330, 330), BackgroundTransparency = 0.7 }, Enum.EasingStyle.Back)
			coords.Text = "384,400 KM UP"
			land(UDim2.fromScale(0.62, 0.42))
			zoomOn(UDim2.fromScale(0.62, 0.42), 1.5, 1)
			grade.TintColor = WHITE
		elseif destination == "ATLANTIS" then
			-- The sea rises over the map with a wavy top, light shafts sway down through it, bubbles
			-- stream up, and the pin sinks to the lost city.
			local position = mapPoint(target :: Vector2)
			local sea = frame(mapBox, Color3.fromRGB(30, 90, 170), UDim2.fromScale(1, 0), UDim2.fromScale(0, 1), Vector2.new(0, 1), 12)
			sea.BackgroundTransparency = 0.25
			local depth = Instance.new("UIGradient")
			depth.Color = ColorSequence.new(Color3.fromRGB(90, 180, 240), Color3.fromRGB(10, 40, 110))
			depth.Rotation = 90
			depth.Parent = sea
			local waves = {}
			for i = 0, 24 do
				local wave = frame(mapBox, Color3.fromRGB(110, 190, 245), UDim2.fromOffset(52, 22), UDim2.fromScale(i / 24, 1), Vector2.new(0.5, 0.5), 12)
				wave.BackgroundTransparency = 0.3
				round(wave)
				waves[i + 1] = wave
			end
			local shafts = {}
			for i = 1, 4 do
				local shaft = frame(mapBox, Color3.fromRGB(200, 235, 255), UDim2.new(0, 40, 1.4, 0), UDim2.fromScale(0.15 + i * 0.18, -0.2), Vector2.new(0.5, 0), 12)
				shaft.BackgroundTransparency = 1
				local fadeDown = Instance.new("UIGradient")
				fadeDown.Transparency = NumberSequence.new(0.6, 1)
				fadeDown.Rotation = 90
				fadeDown.Parent = shaft
				shafts[i] = shaft
			end
			local started = os.clock()
			local swell = RunService.RenderStepped:Connect(function()
				local t = os.clock() - started
				local level = math.min(1, t / 1.2)
				local top = 1 - (1 - (1 - level) ^ 2)
				sea.Size = UDim2.fromScale(1, 1 - top)
				for i, wave in waves do
					wave.Position = UDim2.new(wave.Position.X.Scale, 0, top, math.sin(t * 4 + i * 0.7) * 6)
				end
				for i, shaft in shafts do
					shaft.BackgroundTransparency = 1 - level * 0.75
					shaft.Rotation = math.sin(t * 0.8 + i) * 8
				end
			end)
			mapBox.Destroying:Connect(function()
				swell:Disconnect()
			end)
			play(Sound.Spirit, 0.8, 0.6)
			play(Sound.Riser, 0.5, 0.5)
			tween(grade, 1, { TintColor = Color3.fromRGB(190, 215, 255) })
			every(5, 0.05, function()
				local size = math.random(5, 16)
				local bubble = frame(mapBox, Color3.fromRGB(180, 225, 255), UDim2.fromOffset(size, size), UDim2.fromScale(math.random(), 1.05), Vector2.new(0.5, 0.5), 13)
				bubble.BackgroundTransparency = 1
				round(bubble)
				local rim = Instance.new("UIStroke")
				rim.Color, rim.Transparency = Color3.fromRGB(200, 235, 255), 0.3
				rim.Parent = bubble
				rise(bubble, 1 + math.random() * 1.5, (math.random() - 0.5) * 0.1)
			end)
			pause(1.3)
			coords.Text = "5,000 M DOWN"
			local pin = land(position)
			tween(pin, 1.4, { Position = position + UDim2.fromOffset(0, 30) }, Enum.EasingStyle.Sine)
			zoomOn(position, 2.2, 1.1)
			task.delay(2, function()
				tween(grade, 0.6, { TintColor = WHITE })
			end)
		elseif destination == "YESTERDAY" then
			-- Everything rewinds like a tape: the clock runs backwards a whole day, the picture
			-- strips and jumps, the colours turn old.
			local tape = text(mapBox, "◀◀ REWIND", UDim2.fromOffset(300, 60), UDim2.fromScale(0.5, 0.35), 54, WHITE, 16)
			tape.AnchorPoint = Vector2.new(0.5, 0.5)
			local dayClock = text(mapBox, "00:00:00", UDim2.fromOffset(300, 60), UDim2.fromScale(0.5, 0.6), 50, GOLD, 16)
			dayClock.AnchorPoint = Vector2.new(0.5, 0.5)
			play(Sound.Riser, 0.8, 0.6)
			local started = os.clock()
			local untilTime = started + 1.6
			while not skipped and os.clock() < untilTime do
				local back = math.floor(((os.clock() - started) / 1.6) ^ 2 * 86400)
				local left = 86400 - back
				dayClock.Text = string.format("%02d:%02d:%02d", (left // 3600) % 24, (left // 60) % 60, left % 60)
				grade.Saturation = -0.6
				grade.TintColor = Color3.fromRGB(255, 225, 190)
				map.Position = UDim2.fromOffset(math.random(-30, 30), 0)
				tape.Visible = math.floor(os.clock() * 4) % 2 == 0
				shake = math.max(shake, 0.2)
				local streak = frame(mapBox, WHITE, UDim2.new(1, 0, 0, math.random(2, 6)), UDim2.fromScale(0, math.random()), nil, 17)
				streak.BackgroundTransparency = 0.5
				task.delay(0.1, function()
					streak:Destroy()
				end)
				feedback.PlaySound(Config.ClickSoundId, 0.15, 0.6)
				task.wait(0.04)
			end
			dayClock.Text = "-24:00:00"
			grade.Saturation, grade.TintColor = 0, WHITE
			map.Position = UDim2.new()
			tape:Destroy()
			coords.Text = "24 HOURS AGO"
			land(UDim2.fromScale(0.5, 0.5))
		elseif destination == "GATE 0" then
			-- The map glitches and breaks into a single gate of light, rays turning behind it.
			local untilTime = os.clock() + 0.9
			while not skipped and os.clock() < untilTime do
				map.Position = UDim2.fromOffset(math.random(-20, 20), math.random(-8, 8))
				map.ImageColor3 = if math.random() < 0.4 then accent else MAP_DOTS
				shake = math.max(shake, 0.25)
				feedback.PlaySound(Config.ClickSoundId, 0.2, 0.5 + math.random())
				task.wait(0.05)
			end
			tween(map, 0.4, { ImageTransparency = 1 })
			local rays = Instance.new("ImageLabel")
			rays.AnchorPoint = Vector2.new(0.5, 0.5)
			rays.Position = UDim2.fromScale(0.5, 0.55)
			rays.Size = UDim2.fromOffset(0, 0)
			rays.BackgroundTransparency = 1
			rays.Image = Art.ShopRays
			rays.ImageColor3 = GOLD
			rays.ImageTransparency = 0.3
			rays.ZIndex = 14
			rays.Parent = mapBox
			tween(rays, 0.8, { Size = UDim2.fromOffset(500, 500) })
			local turning = RunService.RenderStepped:Connect(function(dt: number)
				rays.Rotation += dt * 40
			end)
			mapBox.Destroying:Connect(function()
				turning:Disconnect()
			end)
			local door = frame(mapBox, GOLD, UDim2.fromOffset(0, 0), UDim2.fromScale(0.5, 0.55), Vector2.new(0.5, 0.5), 15)
			door.BackgroundTransparency = 0.1
			tween(door, 0.6, { Size = UDim2.fromOffset(110, 200) }, Enum.EasingStyle.Back)
			text(door, "0", UDim2.fromScale(1, 1), UDim2.new(), 90, INK, 16)
			play(Config.FanfareSoundId, 0.6, 1.1)
			impact(1, GOLD)
			pause(0.6)
			coords.Text = "NOW BOARDING"
			ripples(mapBox, UDim2.fromScale(0.5, 0.55), GOLD)
		elseif destination == "HOME" then
			-- The map warms, a little house lights up where the heart is and hearts float up.
			local position = mapPoint(target :: Vector2)
			tween(map, 0.8, { ImageColor3 = Color3.fromRGB(255, 190, 120) })
			tween(grade, 0.8, { TintColor = Color3.fromRGB(255, 235, 215) })
			local glow = frame(mapBox, Color3.fromRGB(255, 200, 120), UDim2.fromOffset(0, 0), position, Vector2.new(0.5, 0.5), 14)
			glow.BackgroundTransparency = 0.75
			round(glow)
			tween(glow, 0.8, { Size = UDim2.fromOffset(160, 160) }, Enum.EasingStyle.Back)
			local house = frame(mapBox, GOLD, UDim2.fromOffset(0, 0), position, Vector2.new(0.5, 0.5), 15)
			house.BackgroundTransparency = 1
			local body = frame(house, Color3.fromRGB(255, 230, 170), UDim2.fromScale(0.7, 0.55), UDim2.fromScale(0.5, 1), Vector2.new(0.5, 1), 16)
			local roof = frame(house, Color3.fromRGB(230, 90, 70), UDim2.fromScale(0.62, 0.62), UDim2.fromScale(0.5, 0.42), Vector2.new(0.5, 0.5), 15)
			roof.Rotation = 45
			frame(body, Color3.fromRGB(255, 200, 60), UDim2.fromScale(0.3, 0.35), UDim2.fromScale(0.5, 0.35), Vector2.new(0.5, 0), 17)
			tween(house, 0.6, { Size = UDim2.fromOffset(70, 70) }, Enum.EasingStyle.Back)
			play(Config.ReadySoundId, 0.8, 0.9)
			impact(0.8, GOLD)
			every(4, 0.15, function()
				local heart = text(mapBox, "♥", UDim2.fromOffset(30, 30), position + UDim2.fromOffset(math.random(-40, 40), 0), math.random(18, 34), Color3.fromRGB(255, 110, 130), 16)
				heart.AnchorPoint = Vector2.new(0.5, 0.5)
				rise(heart, 1.5 + math.random(), (math.random() - 0.5) * 0.1)
				tween(heart, 2, { TextTransparency = 1 })
			end)
			pause(0.7)
			coords.Text = "WHERE THE HEART IS"
			ripples(mapBox, position, GOLD)
			zoomOn(position, 2.2, 1.1)
			task.delay(2.5, function()
				tween(grade, 0.6, { TintColor = WHITE })
			end)
		elseif destination == "NOWHERE" then
			-- The map dissolves into a slow, dark swirl, and the pin drops into the empty middle.
			tween(map, 1.2, { ImageTransparency = 1, Size = UDim2.fromScale(1.3, 1.3), Position = UDim2.fromScale(-0.15, -0.15), Rotation = 25 })
			play(Sound.Spirit, 0.8, 0.5)
			tween(grade, 1, { Saturation = -0.8 })
			every(3, 0.08, function()
				local mark = text(mapBox, "?", UDim2.fromOffset(30, 30), UDim2.fromScale(math.random(), math.random()), math.random(16, 40), Color3.fromRGB(150, 156, 175), 13)
				mark.AnchorPoint = Vector2.new(0.5, 0.5)
				mark.TextTransparency = 1
				tween(mark, 0.4, { TextTransparency = 0.4 })
				tween(mark, 1.2, { Position = UDim2.fromScale(0.5, 0.5), Rotation = 180, TextSize = 4 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
				task.delay(1.2, function()
					mark:Destroy()
				end)
			end)
			pause(1.4)
			coords.Text = "NOTHING HERE"
			land(UDim2.fromScale(0.5, 0.5))
			task.delay(1.5, function()
				tween(grade, 0.6, { Saturation = 0 })
			end)
		elseif target then
			local lat, lon = target.Y, target.X
			coords.Text = string.format("%.1f°%s  %.1f°%s", math.abs(lat), if lat >= 0 then "N" else "S", math.abs(lon), if lon >= 0 then "E" else "W")
			local position = mapPoint(target)
			land(position)
			pause(0.25)
			zoomOn(position, 2.4, 1)
		else
			land(UDim2.fromScale(0.5, 0.5))
		end
		typeIn(city, destination, 0.06)
		if rare and not skipped then
			local pop = Instance.new("UIScale")
			pop.Scale = 2
			pop.Parent = city
			tween(pop, 0.3, { Scale = 1 }, Enum.EasingStyle.Back)
			play(Sound.RareCity, 0.9, 1)
			local odds = text(holder, "1 IN 1", UDim2.new(1, 0, 0, 60), UDim2.new(0, 0, 1, -70), 54, GOLD, 20)
			countUp(odds, "1 IN ", oneIn(destinationChance(destination, gate)), 1.3, GOLD)
			pause(1.3)
		else
			impact(0.5, accent)
			pause(1.2)
		end
		tween(holder, 0.35, { Position = UDim2.fromScale(0.5, 0.3), GroupTransparency = 1 }, Enum.EasingStyle.Quint, Enum.EasingDirection.In)
		play(Sound.Whoosh, 0.4, 1.5)
		task.delay(0.4, function()
			holder:Destroy()
		end)
		pause(0.3)
	end

	-- 4. The mutation: a tilted close shot, then its own scene on screen and on the stage.
	if mutation ~= "None" and not skipped then
		local tint = mutationColor(mutation)
		-- The build-up: the lights die, the screen goes black, a heartbeat, and a warning that
		-- flickers like a broken sign before the mutation shows itself.
		tween(drone, 0.2, { Volume = 0 })
		black.BackgroundTransparency = 0
		-- No riser here: its hard stop landed somewhere in the middle of the mutation's scene. The
		-- build-up is a boom and a heartbeat, both cut when the mutation shows itself, and each
		-- mutation starts its own sound on that very frame.
		local buildUp = { play(Sound.Boom, 1, 0.5), play(Config.HeartbeatSoundId, 1, 1) }
		shake = math.max(shake, 0.6)
		local warning = text(gui, "SOMETHING'S WRONG...", UDim2.new(1, 0, 0, 70), UDim2.fromScale(0, 0.44), 60, tint, 55)
		scaled(warning)
		warning.Visible = false
		pause(0.5)
		local warnUntil = os.clock() + 1.4
		while not skipped and os.clock() < warnUntil do
			local on = math.random() < 0.75
			if on ~= warning.Visible then
				warning.Visible = on
				feedback.PlaySound(Config.ClickSoundId, 0.35, 0.5 + math.random() * 0.8)
			end
			warning.Position = UDim2.new(0.5 + (math.random() - 0.5) * 0.01, 0, 0.44, 0)
			task.wait(0.05)
		end
		warning:Destroy()
		black.BackgroundTransparency = 1
		if mutation ~= "Red-Eye" then
			tween(drone, 0.6, { Volume = 0.45 })
		end
		for _, sound in buildUp do
			hush(sound, 0.15)
		end
		cut("CloseTilt", "Close", 2.5)
		impact(1, tint)
		lightColor = tint
		local layer = frame(gui, Color3.new(0, 0, 0), UDim2.fromScale(1, 1), UDim2.new(), nil, 20)
		layer.BackgroundTransparency = 1
		local untilTime = os.clock() + 2.4
		if mutation == "Soaked" then
			-- A storm: rain on the stage and on the lens, lightning bolts, thunder, splashes.
			grade.TintColor = Color3.fromRGB(170, 200, 255)
			play(Sound.Thunder, 0.8, 1.1)
			local cloud = part(temp, "Cloud", Vector3.new(30, 1, 30), CFrame.new(STAGE + Vector3.new(0, 24, 0)), WHITE)
			cloud.Transparency = 1
			local rain = rainOn(cloud, 700)
			mutationBackdrop()
			local nextBolt = os.clock() + 0.2
			while not skipped and os.clock() < untilTime do
				if os.clock() > nextBolt then
					nextBolt = os.clock() + 0.5 + math.random() * 0.4
					bolt((math.random() - 0.5) * 16, -4 - math.random() * 6, 0.9)
					feedback.ScreenFlash(0.9, WHITE)
					shake = math.max(shake, 0.7)
					fovKick = math.max(fovKick, 5)
					shockwave(Color3.fromRGB(150, 200, 255), 20, 0.6)
				end
				local streak = frame(layer, Color3.fromRGB(170, 210, 255), UDim2.fromOffset(3, math.random(30, 80)), UDim2.fromScale(math.random(), -0.1), nil, 21)
				streak.BackgroundTransparency = 0.4
				streak.Rotation = 12
				tween(streak, 0.45, { Position = UDim2.fromScale(streak.Position.X.Scale - 0.08, 1.1) }, Enum.EasingStyle.Linear)
				task.delay(0.5, function()
					streak:Destroy()
				end)
				if math.random() < 0.2 then
					local drop = frame(layer, Color3.fromRGB(190, 220, 255), UDim2.fromOffset(0, 0), UDim2.fromScale(math.random(), math.random()), Vector2.new(0.5, 0.5), 22)
					drop.BackgroundTransparency = 0.55
					round(drop)
					tween(drop, 0.25, { Size = UDim2.fromOffset(math.random(30, 80), math.random(30, 80)) })
				end
				task.wait(0.02)
			end
			rain.Rate = 0
			grade.TintColor = WHITE
		elseif mutation == "Delayed" then
			-- A departure board's letters flip, a clock spins out of control, minutes pile up, and the
			-- camera ticks in with each second.
			mutationBackdrop()
			clockSpeed = 4
			local clock = frame(layer, Color3.fromRGB(30, 26, 18), UDim2.fromOffset(220, 220), UDim2.fromScale(0.5, 0.62), Vector2.new(0.5, 0.5), 21)
			round(clock)
			scaled(clock)
			local face = Instance.new("UIStroke")
			face.Color, face.Thickness = tint, 8
			face.Parent = clock
			-- Each hand rides a full-size frame centred on the face, which is what turns (a GUI
			-- object turns about its own centre, not its end).
			local hands = {}
			for i, length in { 0.42, 0.3 } do
				local holder = frame(clock, tint, UDim2.fromScale(1, 1), UDim2.fromScale(0.5, 0.5), Vector2.new(0.5, 0.5), 22)
				holder.BackgroundTransparency = 1
				local hand = frame(holder, tint, UDim2.new(0, 10 - i * 2, length, 0), UDim2.fromScale(0.5, 0.5), Vector2.new(0.5, 1), 22)
				round(hand)
				hands[i] = holder
			end
			local hub = frame(clock, tint, UDim2.fromOffset(18, 18), UDim2.fromScale(0.5, 0.5), Vector2.new(0.5, 0.5), 23)
			round(hub)
			local name = text(layer, "", UDim2.new(1, 0, 0, 90), UDim2.fromScale(0, 0.2), 84, tint, 25)
			local late = text(layer, "+0 MIN", UDim2.new(1, 0, 0, 50), UDim2.fromScale(0, 0.33), 44, WHITE, 25)
			local letters = "ABCDEFGHIJKLMNOPQRSTUVWXYZ"
			local word = string.upper(mutation)
			local settleAt = os.clock() + 1.3
			local started = os.clock()
			local lastSecond = -1
			-- The clock is heard from the first frame, ticking faster and faster with its hands;
			-- when the word settles an alarm clock goes off.
			local ticking = Instance.new("Sound")
			ticking.SoundId, ticking.Looped, ticking.Volume, ticking.PlaybackSpeed = Sound.ClockTick, true, 0.9, 1
			ticking.Parent = SoundService
			if not skipped then
				ticking:Play()
			end
			table.insert(cleanup, function()
				ticking:Destroy()
			end)
			tween(ticking, untilTime - os.clock(), { PlaybackSpeed = 3.2 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			local alarm: Sound? = nil
			while not skipped and os.clock() < untilTime do
				if not alarm and os.clock() > settleAt + 0.1 then
					alarm = play(Sound.ClockAlarm, 0.8, 1.05)
					hush(ticking, 0.25)
				end
				local shown = {}
				for i = 1, #word do
					local settled = os.clock() > settleAt - 0.6 + i * 0.08
					local pick = math.random(#letters)
					shown[i] = if settled then string.sub(word, i, i) else string.sub(letters, pick, pick)
				end
				name.Text = table.concat(shown)
				late.Text = `+{math.floor((os.clock() - started) ^ 2 * 60)} MIN`
				hands[1].Rotation = (os.clock() * 1100) % 360
				hands[2].Rotation = (os.clock() * 180) % 360
				grade.TintColor = if math.floor(os.clock() * 6) % 2 == 0 then Color3.fromRGB(255, 230, 170) else WHITE
				local second = math.floor((os.clock() - started) * 3)
				if second ~= lastSecond then
					lastSecond = second
					fovKick = math.max(fovKick, 3)
					shake = math.max(shake, 0.2)
				end
				task.wait(0.05)
			end
			name.Text = word
			grade.TintColor = WHITE
			clockSpeed = 1
			impact(1, tint)
			hush(ticking, 0.2)
			-- The alarm rings on under the slam that follows, then fades.
			if alarm then
				local ringing = alarm
				task.delay(1.2, function()
					hush(ringing, 0.6)
				end)
			end
		elseif mutation == "Cancelled" then
			-- A departures board: every flight on it flips to CANCELLED, row by row, then a band of
			-- tape slaps across the screen and a red X slams onto the suitcase.
			local board = frame(layer, Color3.fromRGB(16, 16, 20), UDim2.fromOffset(760, 420), UDim2.fromScale(0.5, 0.5), Vector2.new(0.5, 0.5), 21)
			round(board, UDim.new(0, 16))
			scaled(board)
			local title = text(board, "DEPARTURES", UDim2.new(1, -40, 0, 44), UDim2.fromOffset(20, 10), 38, GOLD, 22)
			title.TextXAlignment = Enum.TextXAlignment.Left
			local rows = {}
			local cities = AllConfig.Ghosts.Destinations
			for i = 1, 7 do
				local y = 62 + (i - 1) * 50
				local flight = text(board, string.format("HP %03d", math.random(100, 999)), UDim2.fromOffset(130, 40), UDim2.fromOffset(20, y), 30, WHITE, 22)
				flight.TextXAlignment = Enum.TextXAlignment.Left
				local where = text(board, cities[(i % #cities) + 1], UDim2.fromOffset(280, 40), UDim2.fromOffset(160, y), 30, WHITE, 22)
				where.TextXAlignment = Enum.TextXAlignment.Left
				local status = text(board, "ON TIME", UDim2.fromOffset(260, 40), UDim2.fromOffset(470, y), 30, Color3.fromRGB(110, 230, 120), 22)
				status.TextXAlignment = Enum.TextXAlignment.Left
				rows[i] = status
			end
			pause(0.3)
			for _, status in rows do
				if skipped then
					break
				end
				for _ = 1, 3 do
					status.Text = string.sub("ABCDEFGHIJKLMNOPQRSTUVWXYZ", math.random(26), math.random(26)) .. "####"
					feedback.PlaySound(Config.ClickSoundId, 0.3, 1.5)
					task.wait(0.025)
				end
				status.Text = "CANCELLED"
				status.TextColor3 = Color3.fromRGB(240, 60, 60)
				feedback.PlaySound(Config.ClickSoundId, 0.5, 0.8)
				shake = math.max(shake, 0.2)
				task.wait(0.09)
			end
			tween(grade, 0.3, { Saturation = -1 })
			local tape = frame(layer, Color3.fromRGB(230, 50, 50), UDim2.new(1.6, 0, 0, 120), UDim2.fromScale(-1.4, 0.5), Vector2.new(0, 0.5), 24)
			tape.Rotation = -12
			text(tape, "CANCELLED  ✕  CANCELLED  ✕  CANCELLED  ✕  CANCELLED", UDim2.fromScale(1, 1), UDim2.new(), 70, WHITE, 25)
			tween(tape, 0.18, { Position = UDim2.fromScale(-0.3, 0.5) }, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
			task.delay(0.18, function()
				impact(1.3, Color3.fromRGB(230, 50, 50))
			end)
			pause(0.6)
			-- The X, on the stage.
			if not skipped then
				board.Visible, tape.Visible = false, false
				-- The lights drop and the X burns red over the suitcase.
				grade.Saturation = 0
				grade.Brightness = -0.15
				move("Wide", 0.4)
				local bars = {}
				for _, angle in { 45, -45 } do
					local bar = part(temp, "CancelX", Vector3.new(0.35, 0.1, 0.35), CFrame.new(center + Vector3.new(0, 0, 1.6)) * CFrame.Angles(0, 0, math.rad(angle)), Color3.fromRGB(255, 30, 30), Enum.Material.Neon)
					tween(bar, 0.15, { Size = Vector3.new(0.35, 4.6, 0.35) }, Enum.EasingStyle.Back)
					table.insert(bars, bar)
				end
				impact(1.2, Color3.fromRGB(255, 40, 40))
				mutationBackdrop()
				pause(1)
				for _, bar in bars do
					tween(bar, 0.3, { Transparency = 1 })
				end
			end
			tween(grade, 0.4, { Saturation = 0, Brightness = 0 })
		elseif mutation == "Red-Eye" then
			-- Black. Silence. A heartbeat. Two red eyes open slowly... then madness, with eyes
			-- glowing on the stage itself.
			local dark = frame(layer, Color3.new(0, 0, 0), UDim2.fromScale(1, 1), UDim2.new(), nil, 21)
			tween(drone, 0.3, { Volume = 0 })
			play(Config.HeartbeatSoundId, 1, 0.8)
			pause(0.6)
			local function eyePair(x: number, y: number, width: number, z: number): { Frame }
				local pair = {}
				for i, dx in { -1, 1 } do
					local eye = frame(layer, Color3.fromRGB(255, 25, 25), UDim2.fromOffset(width, 0), UDim2.new(x, dx * width * 0.75, y, 0), Vector2.new(0.5, 0.5), z)
					round(eye)
					local glow = Instance.new("UIStroke")
					glow.Color, glow.Thickness, glow.Transparency = Color3.fromRGB(255, 60, 60), 6, 0.4
					glow.Parent = eye
					pair[i] = eye
				end
				return pair
			end
			local eyes = eyePair(0.5, 0.48, 120 * fit, 23)
			for _, eye in eyes do
				tween(eye, 1.4, { Size = UDim2.fromOffset(120 * fit, 46 * fit) }, Enum.EasingStyle.Sine)
			end
			pause(1.6)
			-- Madness.
			dark.BackgroundTransparency = 0.35
			mutationBackdrop()
			key.Brightness = 0
			play(Sound.Scare, 1, 1)
			play(AllConfig.Queue.TakenSoundId, 0.8, 1.1)
			local crazyUntil = os.clock() + 1.8
			local extra = 0
			local title = text(layer, "RED-EYE", UDim2.new(1, 0, 0, 140), UDim2.fromScale(0, 0.68), 130, Color3.fromRGB(255, 40, 40), 30)
			while not skipped and os.clock() < crazyUntil do
				dark.BackgroundColor3 = if math.random() < 0.3 then Color3.fromRGB(120, 0, 0) else Color3.new(0, 0, 0)
				for _, eye in eyes do
					eye.Size = UDim2.fromOffset(120 * fit, if math.random() < 0.3 then 4 else 46 * fit)
				end
				if extra < 40 then
					extra += 2
					for _, eye in eyePair(math.random(), math.random(), math.random(20, 60), 22) do
						tween(eye, 0.15, { Size = UDim2.fromOffset(eye.Size.X.Offset, eye.Size.X.Offset * 0.4) })
					end
				end
				title.Rotation = (math.random() - 0.5) * 10
				-- text() anchors a full-width line at its middle, so it jitters around 0.5.
				title.Position = UDim2.new(0.5 + (math.random() - 0.5) * 0.03, 0, 0.68, 0)
				shake = math.max(shake, 0.9)
				fovKick = math.max(fovKick, math.random() * 8)
				task.wait(0.04)
			end
			key.Brightness = 6
			tween(drone, 0.5, { Volume = 0.45 })
		else
			text(layer, string.upper(mutation), UDim2.new(1, 0, 0, 90), UDim2.fromScale(0, 0.3), 84, tint, 25)
			pause(1.6)
		end
		-- Its odds.
		if not skipped then
			layer.BackgroundTransparency = 1
			for _, child in layer:GetChildren() do
				child:Destroy()
			end
			feedback.ScreenFlash(0.8, tint)
			slam(layer, "MUTATION: " .. string.upper(mutation), 0.3, 64, tint)
			-- A sting of its own over the slam, and the floor ringing out.
			local sting = ({
				Delayed = { Config.UnlockSoundId, 0.7, 0.6 },
				Cancelled = { Config.ErrorSoundId, 0.8, 0.9 },
				["Red-Eye"] = { Sound.Scare, 0.6, 1.2 },
			} :: { [string]: { any } })[mutation]
			task.delay(0.2, function()
				play(Sound.MutationHit, 0.9, 1)
				if sting then
					play(sting[1], sting[2], sting[3])
				end
			end)
			for _ = 1, 3 do
				shockwave(tint, 40, 1.2)
				task.wait(0.12)
			end
			local odds = text(layer, "1 IN 1", UDim2.new(1, 0, 0, 60), UDim2.fromScale(0, 0.42), 54, WHITE, 30)
			pause(0.3)
			countUp(odds, "1 IN ", oneIn(mutationChance(mutation, gate)), 1, tint)
			pause(1)
		end
		layer:Destroy()
		grade.TintColor, grade.Saturation = WHITE, 0
	end

	-- 5. The opening: a beat of silence on a frozen frame, then everything at once.
	inward.Rate = 0
	black.BackgroundTransparency = 1
	if not skipped then
		cut("Close")
		caseShake = 0.45
		play(Sound.Riser, 0.9, 1.2)
		play(Config.HeartbeatSoundId, 0.8, 1.4)
		beamSpeed = 3
		pause(0.9)
		-- The freeze: no sound, no movement, the picture stark.
		frozen = true
		tween(drone, 0.1, { Volume = 0 })
		grade.Contrast, grade.Saturation = 0.5, -0.3
		pause(0.35)
		grade.Contrast, grade.Saturation = 0, 0
	end
	skipped = true
	frozen = false
	beamSpeed = 0.8
	tween(drone, 1, { Volume = 0.35 })
	cut("Wide", "Reveal", 3)
	task.delay(3, function()
		if temp.Parent then
			move("RevealOrbit", 8)
		end
	end)
	-- The suitcase bursts: every piece of it flies off, spinning, and fades.
	caseVisible = false
	caseLight.Enabled = false
	local pieces = {}
	for _, node in suitcase:GetDescendants() do
		if node:IsA("BasePart") then
			local away = node.Position - center
			away = if away.Magnitude > 0.01 then away.Unit else Vector3.yAxis
			table.insert(pieces, {
				Part = node,
				Velocity = away * math.random(16, 30) + Vector3.new(0, math.random(8, 16), 0),
				Spin = CFrame.Angles(math.random() * 0.3, math.random() * 0.3, math.random() * 0.3),
				Fade = node.Transparency,
			})
		elseif node:IsA("ParticleEmitter") or node:IsA("Beam") or node:IsA("Light") then
			node.Enabled = false
		end
	end
	local burstStart = os.clock()
	local flying = RunService.RenderStepped:Connect(function(dt: number)
		local t = os.clock() - burstStart
		for _, piece in pieces do
			piece.Velocity += Vector3.new(0, -40 * dt, 0)
			piece.Part.CFrame = (piece.Part.CFrame + piece.Velocity * dt) * piece.Spin
			piece.Part.Transparency = math.min(1, piece.Fade + t / 1.3)
		end
	end)
	task.delay(1.4, function()
		flying:Disconnect()
		suitcase:Destroy()
	end)
	mutationBackdrop()
	-- Ghosts are see-through, and depth of field would blur them like the wall behind them.
	focus.FarIntensity = 0
	for _, face in clockFaces do
		face.Brightness = 0.45
	end
	feedback.Celebrate(rarity, nil)
	feedback.PlaySound(Sound.Boom, 1, 0.9)
	feedback.PlaySound(Sound.Boom, 0.7, 1.4)
	feedback.ScreenFlash(0.95, color:Lerp(WHITE, 0.6))
	shake, fovKick, blur.Size = 1.2 + rank * 0.12, 14, 24
	for i = 0, 2 + math.ceil(rank / 2) do
		task.delay(i * 0.14, function()
			if temp.Parent then
				shockwave(if i % 2 == 0 then color else WHITE, 30 + rank * 6 + i * 4, 1.2)
			end
		end)
	end
	-- A star of light where the suitcase was.
	local star = Instance.new("ImageLabel")
	star.AnchorPoint = Vector2.new(0.5, 0.5)
	star.Position = UDim2.fromScale(0.5, 0.48)
	star.Size = UDim2.fromOffset(0, 0)
	star.BackgroundTransparency = 1
	star.Image = Art.ShopSparkles
	star.ImageColor3 = color:Lerp(WHITE, 0.5)
	star.ZIndex = 35
	star.Parent = gui
	tween(star, 0.25, { Size = UDim2.fromOffset(900, 900), Rotation = 45 })
	task.delay(0.25, function()
		tween(star, 0.5, { ImageTransparency = 1, Size = UDim2.fromOffset(1300, 1300) })
	end)
	local outward = emitter(ColorSequence.new(color, WHITE))
	outward.Speed = NumberRange.new(16, 34)
	outward.SpreadAngle = Vector2.new(180, 180)
	outward.Lifetime = NumberRange.new(0.8, 1.8)
	outward.Drag = 2
	outward.Acceleration = Vector3.new(0, -6, 0)
	outward.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.8), NumberSequenceKeypoint.new(1, 0) })
	outward:Emit(150 + rank * 80)
	local aura = emitter(ColorSequence.new(color, WHITE))
	aura.Speed = NumberRange.new(1, 3)
	aura.SpreadAngle = Vector2.new(180, 180)
	aura.Lifetime = NumberRange.new(1.5, 2.5)
	aura.Acceleration = Vector3.new(0, 2, 0)
	aura.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.3, 0.3), NumberSequenceKeypoint.new(1, 0) })
	aura.Rate = 12 + rank * 8
	-- Fireworks, more the rarer.
	task.spawn(function()
		for i = 1, 2 + rank * 2 do
			if not temp.Parent then
				return
			end
			local tint = if i % 2 == 0 then color else CONFETTI[(i % #CONFETTI) + 1]
			firework(STAGE + Vector3.new((math.random() - 0.5) * 30, 9 + math.random() * 10, -6 - math.random() * 12), tint)
			task.wait(0.15 + math.random() * 0.25)
		end
	end)
	if rank >= EPIC then
		local confetti = emitter(ColorSequence.new(CONFETTI[1]))
		confetti.LightEmission = 0
		confetti.Speed = NumberRange.new(12, 22)
		confetti.SpreadAngle = Vector2.new(50, 50)
		confetti.EmissionDirection = Enum.NormalId.Top
		confetti.Acceleration = Vector3.new(0, -14, 0)
		confetti.Lifetime = NumberRange.new(2, 3)
		confetti.RotSpeed = NumberRange.new(-300, 300)
		confetti.Size = NumberSequence.new(0.4)
		for _, c in CONFETTI do
			confetti.Color = ColorSequence.new(c)
			confetti:Emit(25 + rank * 10)
		end
		feedback.PlaySound(Config.FanfareSoundId, 0.9)
	end
	if rank >= MYTHIC then
		tween(grade, 0.5, { Brightness = -0.25, Contrast = 0.3 })
		key.Brightness, key.Angle = 12, 25
	end
	if rank >= SECRET then
		local glitch = RunService.RenderStepped:Connect(function()
			local active = math.random() < 0.15
			grade.Saturation = if active then -1 else 0
			grade.TintColor = if active then color else WHITE
		end)
		table.insert(cleanup, function()
			glitch:Disconnect()
		end)
	end
	if rank >= RARE then
		local anchor = part(temp, "RaysAnchor", Vector3.one, CFrame.new(STAGE + Vector3.new(0, 3.5, -1.5)), WHITE)
		anchor.Transparency = 1
		local board = Instance.new("BillboardGui")
		board.Size = UDim2.fromScale(12 + rank * 2, 12 + rank * 2)
		board.LightInfluence = 0
		board.Adornee = anchor
		board.Parent = anchor
		local rays = Instance.new("ImageLabel")
		rays.Size = UDim2.fromScale(1, 1)
		rays.BackgroundTransparency = 1
		rays.Image = Art.ShopRays
		rays.ImageColor3 = color
		rays.ImageTransparency = 1
		rays.Parent = board
		tween(rays, 0.4, { ImageTransparency = 0.25 })
		local spin = RunService.RenderStepped:Connect(function()
			rays.Rotation = (os.clock() * 30) % 360
		end)
		table.insert(cleanup, function()
			spin:Disconnect()
		end)
	end
	-- The ghost, from its preview, facing the camera and swaying a little.
	local previews = ReplicatedStorage:FindFirstChild("GhostPreviews")
	local source = previews and previews:FindFirstChild(tostring(data.type)) :: Model?
	if source then
		local ghost = source:Clone()
		for _, node in ghost:GetDescendants() do
			if node:IsA("BaseScript") then
				node:Destroy()
			elseif node:IsA("BasePart") then
				node.Anchored, node.CanCollide, node.CanQuery, node.CanTouch = true, false, false, false
			end
		end
		-- At most this tall, whatever its type, so it always fits the shot.
		local _, size = ghost:GetBoundingBox()
		local full = ghost:GetScale() * math.min(1, 5.5 / math.max(size.Y, 0.1))
		local height = size.Y * full / ghost:GetScale()
		local stand = STAGE + Vector3.new(0, PEDESTAL_TOP + height / 2, 0)
		ghost.Parent = temp
		-- A Red-Eye ghost looks back with glowing red eyes.
		local head = ghost:FindFirstChild("Head", true)
		local redEyes: { BasePart } = {}
		if mutation == "Red-Eye" and head and head:IsA("BasePart") then
			for _ = 1, 2 do
				local eye = part(temp, "RedEye", Vector3.one, CFrame.new(), Color3.fromRGB(255, 20, 20), Enum.Material.Neon)
				local glowLight = Instance.new("PointLight")
				glowLight.Color, glowLight.Range, glowLight.Brightness = Color3.fromRGB(255, 30, 30), 4, 3
				glowLight.Parent = eye
				table.insert(redEyes, eye)
			end
		end
		local born = os.clock()
		local grown = false
		local turn = RunService.RenderStepped:Connect(function()
			local t = os.clock() - born
			-- It pops out a little bigger than it is, then settles.
			if not grown then
				local grow = math.min(1, t / 0.45)
				local pop = 1 + math.sin(grow * math.pi) * 0.18
				ghost:ScaleTo(full * math.max(0.1, grow) * pop)
				grown = grow >= 1
			end
			ghost:PivotTo(CFrame.new(stand) * CFrame.Angles(0, math.rad(180) + math.sin(t * 0.8) * 0.55, 0))
			if #redEyes > 0 and head and head:IsA("BasePart") then
				local s = head.Size
				for i, eye in redEyes do
					eye.Size = Vector3.new(s.X * 0.26, s.Y * 0.16, 0.05)
					eye.CFrame = head.CFrame * CFrame.new((i - 1.5) * s.X * 0.42, s.Y * 0.08, -s.Z / 2 - 0.03)
				end
			end
		end)
		table.insert(cleanup, function()
			turn:Disconnect()
		end)
	end
	-- Its name spelled out letter by letter, what it makes, and the odds of this very ghost.
	task.wait(0.5)
	local name = text(gui, "", UDim2.new(1, 0, 0, 96), UDim2.fromScale(0, 0.1), 88, color:Lerp(WHITE, 0.15), 30)
	scaled(name)
	local shine = Instance.new("UIGradient")
	shine.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, WHITE), ColorSequenceKeypoint.new(0.45, WHITE),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 255, 220)), ColorSequenceKeypoint.new(0.55, WHITE), ColorSequenceKeypoint.new(1, WHITE),
	})
	shine.Offset = Vector2.new(-1, 0)
	shine.Parent = name
	local value = string.upper(tostring(data.type or ""))
	for i = 1, #value do
		name.Text = string.sub(value, 1, i)
		if string.sub(value, i, i) ~= " " then
			feedback.PlaySound(Sound.Thump, 0.35, 1.4 + i * 0.03)
			shake = math.max(shake, 0.2)
		end
		task.wait(0.06)
	end
	impact(1, color)
	tween(shine, 0.9, { Offset = Vector2.new(1, 0) }, Enum.EasingStyle.Sine)
	local line = string.upper(rarity) .. (if mutation ~= "None" then ` · {string.upper(mutation)}` else "") .. (if isNew then " · NEW!" else "")
	local sub = text(gui, line, UDim2.new(1, 0, 0, 50), UDim2.fromScale(0, 0.21), 42, if isNew then GOLD else WHITE, 30)
	local rate = text(gui, if data.rate then Economy.FormatRate(data.rate) else "", UDim2.new(1, 0, 0, 44), UDim2.fromScale(0, 0.27), 38, Color3.fromRGB(115, 239, 80), 30)
	for _, label in { sub, rate } do
		local pop = Instance.new("UIScale")
		pop.Scale = 0.2
		pop.Parent = label
		tween(pop, 0.45, { Scale = fit }, Enum.EasingStyle.Back)
	end
	play(Sound.Whoosh, 0.4, 1.2)
	task.wait(0.6)
	-- A ghost that was given (the STARTER PACK's) was never a matter of luck: no odds for it.
	if not hideOdds then
		local odds = text(gui, "1 IN 1", UDim2.new(1, 0, 0, 50), UDim2.fromScale(0, 0.74), 44, GOLD, 30)
		scaled(odds)
		skipped = false
		countUp(odds, "ONE IN ", oneIn(ghostChance(data)), 1 + rank * 0.15, GOLD)
		skipped = true
	end
	if stored then
		local note = text(gui, "NO ROOM IN YOUR SPACE · SENT TO STORAGE", UDim2.new(1, 0, 0, 40), UDim2.fromScale(0, 0.8), 32, GOLD, 30)
		scaled(note)
	end
	-- It stays until the player is done looking.
	local hint = text(gui, if InputHints.UsingGamepad() then `PRESS {InputHints.ButtonName(Enum.KeyCode.ButtonA)} TO CONTINUE`
		elseif UserInputService.TouchEnabled then "TAP TO CONTINUE" else "CLICK TO CONTINUE", UDim2.new(1, 0, 0, 36), UDim2.fromScale(0, 0.85), 30, WHITE, 30)
	scaled(hint)
	closing = false
	while not closing do
		hint.TextTransparency = (math.sin(os.clock() * 4) + 1) / 4
		task.wait()
	end
	feedback.PlaySound(Config.ClickSoundId, 0.5, 1)
	local fade = frame(gui, Color3.new(0, 0, 0), UDim2.fromScale(1, 1), UDim2.new(), nil, 60)
	fade.BackgroundTransparency = 1
	tween(fade, 0.25, { BackgroundTransparency = 0 })
	task.wait(0.25)
	for _, done in cleanup do
		done()
	end
	playing = false
end

return ReleaseCinematic
