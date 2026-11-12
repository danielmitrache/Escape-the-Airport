--!strict
-- Inspection Ward dressing, a lean into frutiger aero: the ward as a 2007 wellness brochure that went
-- wrong underground. Built into the ward templates at server start (after WardFixes), so every run
-- gets the same rooms:
--   - an aquarium column (glass, chrome, glowing water, bubbles, a few fish; WardController swims them)
--   - potted ferns in glossy white pots
--   - a "simulated sky" lightbox (a fake window with clouds) and a glossy aqua wellness sign
--   - a thin mint mist that stays on the floor (never a room-filling fog)
-- Spots were found in Studio by a clearance scan (relative to the entrance, floor at y = -6): wall
-- spots have a 6.6x4.2 free face, floor spots a 3.8-stud column 9 high, both against a wall and
-- 8+ studs from the doors and from every spawn point (pizza included).
local ServerStorage = game:GetService("ServerStorage")
local CollectionService = game:GetService("CollectionService")

local WardDressing = {}

type Spot = { Walls: { { Vector3 } }, Floor: { Vector3 } }

local V = Vector3.new
local SPOTS: { [string]: Spot } = {
	InspectionIntake = { Walls = { { V(-18.9, 1.0, -48.1), V(1, 0, 0) }, { V(12.9, 1.0, -1.1), V(0, 0, -1) } }, Floor = { V(-16.6, -6, -53.6), V(-16.6, -6, -20.6), V(-16.6, -6, -8.6) } },
	SterilePassage = { Walls = { { V(12.9, 1.0, -9.1), V(-1, 0, 0) }, { V(-12.9, 1.0, -21.1), V(1, 0, 0) } }, Floor = { V(-4.6, -6, -25.1), V(8.9, -6, -16.1) } },
	ObservationBend = { Walls = { { V(10.9, 1.0, -1.1), V(0, 0, -1) }, { V(-31.1, 1.0, -18.1), V(0, 0, -1) } }, Floor = { V(-24.6, -6, -27.6), V(2.4, -6, -21.6), V(8.4, -6, -3.6) } },
	ClearanceBend = { Walls = { { V(19.4, 1.0, -29.9), V(0, 0, 1) }, { V(-10.6, 1.0, -1.1), V(0, 0, -1) } }, Floor = { V(-11.6, -6, -5.1), V(-8.6, -6, -20.1), V(21.4, -6, -20.1) } },
	DecontaminationBay = { Walls = { { V(-20.9, 1.0, -39.1), V(1, 0, 0) }, { V(16.9, 1.0, -1.1), V(0, 0, -1) } }, Floor = { V(-18.6, -6, -41.6), V(-18.6, -6, -14.6), V(-9.6, -6, -32.6) } },
	ConfiscatedArchive = { Walls = { { V(-19.1, 1.0, -80.9), V(0, 0, 1) }, { V(13.9, 1.0, -1.1), V(0, 0, -1) } }, Floor = { V(-24.6, -6, -51.6), V(-24.6, -6, -39.6), V(-24.6, -6, -24.6) } },
	XRayGallery = { Walls = { { V(-10.4, 1.0, -47.1), V(-1, 0, 0) }, { V(30.9, 1.0, -5.1), V(-1, 0, 0) } }, Floor = { V(-16.6, -6, -3.1), V(-15.1, -6, -88.6), V(-15.1, -6, -18.1) } },
	ObservationTheatre = { Walls = { { V(-25.1, 1.0, -94.9), V(0, 0, 1) }, { V(19.9, 1.0, -1.1), V(0, 0, -1) } }, Floor = { V(-26.1, -6, -92.6), V(-18.6, -6, -4.1), V(-17.1, -6, -20.6) } },
	RecordsStairwell = { Walls = { { V(-25.4, 1.0, -44.1), V(1, 0, 0) }, { V(25.4, 1.0, -14.1), V(-1, 0, 0) } }, Floor = { V(-23.0, -6, -58.6), V(-23.0, -6, -40.6), V(-23.0, -6, -28.6) } },
	VentilationAtrium = { Walls = { { V(-23.5, 1.0, -102.9), V(0, 0, 1) }, { V(18.5, 1.0, -1.1), V(0, 0, -1) } }, Floor = { V(-29.0, -6, -73.6), V(-29.0, -6, -55.6), V(-29.0, -6, -10.6) } },
	DualIsolation = { Walls = { { V(-0.6, 1.0, -42.1), V(-1, 0, 0) }, { V(24.5, 1.0, -1.1), V(0, 0, -1) } }, Floor = { V(-26.0, -6, -26.6), V(-26.0, -6, -14.6), V(-24.5, -6, -58.1) } },
	AuthorizationArchive = { Walls = { { V(-25.4, 1.0, -39.1), V(1, 0, 0) }, { V(25.4, 1.0, -72.1), V(-1, 0, 0) } }, Floor = { V(-23.0, -6, -47.6), V(-23.0, -6, -23.6), V(-18.5, -6, -35.6) } },
	TimedTransfer = { Walls = { { V(-19.5, 1.0, -80.9), V(0, 0, 1) }, { V(13.5, 1.0, -1.1), V(0, 0, -1) } }, Floor = { V(-25.0, -6, -17.1), V(-22.0, -6, -59.1), V(-22.0, -6, -42.6) } },
	PressureReservoir = { Walls = { { V(-28.4, 1.0, -46.1), V(1, 0, 0) }, { V(28.4, 1.0, -82.1), V(-1, 0, 0) } }, Floor = { V(-26.0, -6, -60.6), V(-26.0, -6, -42.6), V(-26.0, -6, -30.6) } },
	StaffBreakLoop = { Walls = { { V(-15.5, 1.0, -66.9), V(0, 0, 1) }, { V(17.5, 1.0, -1.1), V(0, 0, -1) } }, Floor = { V(-21.0, -6, -24.1), V(-21.0, -6, -4.6), V(-15.0, -6, -64.6) } },
	CableAccess = { Walls = { { V(14.4, 1.0, -54.1), V(-1, 0, 0) }, { V(-9.8, 1.0, -1.1), V(0, 0, -1) } }, Floor = { V(-7.8, -6, -38.6), V(-7.8, -6, -26.6), V(4.2, -6, -47.6) } },
	SpecimenSplit = { Walls = { { V(-28.4, 1.0, -40.1), V(1, 0, 0) }, { V(28.4, 1.0, -70.1), V(-1, 0, 0) } }, Floor = { V(-26.2, -6, -48.6), V(-26.2, -6, -30.6), V(-26.2, -6, -18.6) } },
	ShutterCrossing = { Walls = { { V(-21.4, 1.0, -46.1), V(1, 0, 0) }, { V(16.5, 1.0, -1.1), V(0, 0, -1) } }, Floor = { V(-19.0, -6, -51.6), V(-19.0, -6, -39.6), V(-19.0, -6, -27.6) } },
	DeadLetterOffice = { Walls = { { V(-26.4, 1.0, -41.1), V(1, 0, 0) }, { V(26.4, 1.0, -5.1), V(-1, 0, 0) } }, Floor = { V(-24.1, -6, -52.6), V(-24.1, -6, -34.6), V(-24.1, -6, -22.6) } },
	InspectionSweep = { Walls = { { V(-28.9, 1.0, -59.1), V(1, 0, 0) }, { V(28.9, 1.0, -5.1), V(-1, 0, 0) } }, Floor = { V(-26.6, -6, -61.6), V(-26.6, -6, -45.1), V(-26.6, -6, -33.1) } },
}

local AQUARIUM_ROOMS = {
	InspectionIntake = true,
	StaffBreakLoop = true,
	ObservationTheatre = true,
	DecontaminationBay = true,
	PressureReservoir = true,
}

local SLOGANS = {
	"BREATHE IN · BREATHE OUT",
	"YOU ARE IN GOOD HANDS",
	"PLEASE REMAIN CALM",
	"YOUR WAIT IS VALUED",
	"WELLNESS LEVEL 3",
	"SMILE · YOU ARE OBSERVED",
	"HYDRATION IS HAPPINESS",
	"EVERYTHING IS FINE",
	"FRESH AIR · CLEAN MIND",
	"THANK YOU FOR WAITING",
}

local CHROME = Color3.fromRGB(222, 230, 236)
local MINT = Color3.fromRGB(205, 255, 236)
local WATER = Color3.fromRGB(70, 195, 235)
local BUBBLE_SOUND = "rbxassetid://9112752575"

local function hash(text: string): number
	local h = 0
	for i = 1, #text do
		h = (h * 31 + string.byte(text, i)) % 1000003
	end
	return h
end

local function part(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.CastShadow = false
	p.Parent = parent
	return p
end

-- A vertical cylinder standing on `base` (the floor point), `height` tall.
local function column(parent: Instance, name: string, base: CFrame, y: number, height: number, diameter: number, color: Color3, material: Enum.Material?): Part
	local p = part(parent, name, V(height, diameter, diameter), base * CFrame.new(0, y + height / 2, 0) * CFrame.Angles(0, 0, math.pi / 2), color, material)
	p.Shape = Enum.PartType.Cylinder
	return p
end

local function corner(parent: Instance, scale: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(scale, 0)
	c.Parent = parent
end

local function frame(parent: Instance, pos: UDim2, size: UDim2, color: Color3, transparency: number): Frame
	local f = Instance.new("Frame")
	f.Position, f.Size = pos, size
	f.BackgroundColor3, f.BackgroundTransparency = color, transparency
	f.BorderSizePixel = 0
	f.Parent = parent
	return f
end

local function gradient(parent: Instance, top: Color3, bottom: Color3)
	local g = Instance.new("UIGradient")
	g.Color = ColorSequence.new(top, bottom)
	g.Rotation = 90
	g.Parent = parent
end

-- The glossy band over the top half that every aero surface has.
local function gloss(parent: Instance, strength: number)
	local shine = frame(parent, UDim2.fromScale(0.03, 0.04), UDim2.fromScale(0.94, 0.46), Color3.new(1, 1, 1), 0)
	corner(shine, 0.5)
	local fade = Instance.new("UIGradient")
	fade.Rotation = 90
	fade.Transparency = NumberSequence.new(1 - strength, 1)
	fade.Parent = shine
end

local function surface(target: BasePart, w: number, h: number): SurfaceGui
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.new(w * 100, h * 100)
	gui.LightInfluence = 0
	gui.Brightness = 1.3
	gui.Parent = target
	return gui
end

local function aquarium(folder: Instance, base: CFrame, seed: number)
	local model = Instance.new("Model")
	model.Name = "Aquarium"
	model.Parent = folder
	column(model, "Plinth", base, 0, 0.9, 3.8, CHROME, Enum.Material.Metal).Reflectance = 0.25
	local glass = column(model, "Glass", base, 0.9, 6.4, 3.4, Color3.fromRGB(190, 240, 255), Enum.Material.Glass)
	glass.Transparency = 0.72
	local water = column(model, "Water", base, 1.0, 5.9, 3.1, WATER, Enum.Material.Neon)
	water.Transparency = 0.82
	water.CanCollide, water.CanQuery, water.CanTouch = false, false, false
	column(model, "Cap", base, 7.3, 0.6, 3.8, CHROME, Enum.Material.Metal).Reflectance = 0.25
	-- Gravel and a small plant at the bottom.
	local gravel = column(model, "Gravel", base, 1.0, 0.35, 3.0, Color3.fromRGB(236, 226, 200), Enum.Material.Pebble)
	gravel.CanCollide = false
	model.PrimaryPart = water
	local light = Instance.new("PointLight")
	light.Color, light.Range, light.Brightness, light.Shadows = Color3.fromRGB(120, 225, 255), 8, 0.9, false
	light.Parent = water
	local spout = Instance.new("Attachment")
	spout.Position = V(-2.6, 0, 0) -- the cylinder's axis is its X: this is near the bottom
	spout.Parent = water
	local bubbles = Instance.new("ParticleEmitter")
	bubbles.Name = "Bubbles"
	bubbles.Color = ColorSequence.new(Color3.fromRGB(235, 252, 255))
	bubbles.LightEmission = 0.6
	bubbles.Size = NumberSequence.new(0.12, 0.2)
	bubbles.Transparency = NumberSequence.new(0.2, 0.6)
	bubbles.Lifetime = NumberRange.new(2.2, 2.6)
	bubbles.Speed = NumberRange.new(2, 2.4)
	bubbles.SpreadAngle = Vector2.new(6, 6)
	bubbles.EmissionDirection = Enum.NormalId.Right -- along the axis: up
	bubbles.Rate = 7
	bubbles.Parent = spout
	local sound = Instance.new("Sound")
	sound.Name = "Bubbling"
	sound.SoundId = BUBBLE_SOUND
	sound.Looped, sound.Volume = true, 0.3
	sound.RollOffMinDistance, sound.RollOffMaxDistance = 4, 26
	sound.Playing = true
	sound.Parent = water
	-- Fish: WardController swims them round the column.
	local fishColors = { Color3.fromRGB(255, 150, 60), Color3.fromRGB(255, 220, 80), Color3.fromRGB(255, 120, 160) }
	for i = 1, 3 do
		local fish = part(model, "Fish", V(0.55, 0.32, 0.14), base * CFrame.new(0.8, 2.5 + i * 1.1, 0), fishColors[(seed + i) % 3 + 1], Enum.Material.Neon)
		fish.CanCollide, fish.CanQuery, fish.CanTouch = false, false, false
		fish:SetAttribute("Orbit", 0.7 + (i % 2) * 0.35)
		fish:SetAttribute("Height", 2.4 + i * 1.2)
		fish:SetAttribute("Phase", (seed % 7 + i * 2.1))
		fish:SetAttribute("Speed", 0.5 + i * 0.15)
		CollectionService:AddTag(fish, "WardFish")
	end
end

local function fern(folder: Instance, base: CFrame, seed: number)
	local model = Instance.new("Model")
	model.Name = "Fern"
	model.Parent = folder
	local pot = column(model, "Pot", base, 0, 1.7, 1.9, Color3.fromRGB(248, 250, 252))
	pot.Reflectance = 0.18
	column(model, "Rim", base, 1.55, 0.25, 2.1, Color3.fromRGB(248, 250, 252)).Reflectance = 0.18
	local soil = column(model, "Soil", base, 1.62, 0.12, 1.7, Color3.fromRGB(70, 52, 40), Enum.Material.Ground)
	soil.CanCollide = false
	local greens = { Color3.fromRGB(96, 196, 92), Color3.fromRGB(128, 218, 104), Color3.fromRGB(70, 168, 86) }
	-- Fronds in two segments: up and out, then drooping, each narrower towards the tip.
	local fronds = 13
	for i = 1, fronds do
		local yaw = (i / fronds) * math.pi * 2 + seed * 0.37
		local rise = math.rad(18 + (i * 37 + seed) % 30)
		local length = 1.3 + ((i * 13 + seed) % 10) / 14
		local colour = greens[(i + seed) % 3 + 1]
		local root = base * CFrame.new(0, 1.7, 0) * CFrame.Angles(0, yaw, 0) * CFrame.Angles(rise, 0, 0)
		local inner = part(model, "Frond", V(0.3, 0.05, length), root * CFrame.new(0, 0, -length / 2), colour)
		local tipRoot = root * CFrame.new(0, 0, -length) * CFrame.Angles(math.rad(-38), 0, 0)
		local outer = part(model, "Frond", V(0.2, 0.05, length * 0.9), tipRoot * CFrame.new(0, 0, -length * 0.45), colour:Lerp(Color3.fromRGB(180, 240, 120), 0.15))
		for _, p in { inner, outer } do
			p.CanCollide, p.CanQuery, p.CanTouch = false, false, false
		end
	end
	-- Two young upright leaves in the middle.
	for i = 1, 2 do
		local leaf = part(model, "Shoot", V(0.3, 1.6, 0.06),
			base * CFrame.new((i - 1.5) * 0.3, 2.5, 0) * CFrame.Angles(0, seed + i, math.rad((i - 1.5) * 16)), greens[2])
		leaf.CanCollide, leaf.CanQuery, leaf.CanTouch = false, false, false
	end
end

local function skyWindow(folder: Instance, at: CFrame, seed: number)
	local back = part(folder, "SkyFrame", V(6.6, 4.2, 0.12), at * CFrame.new(0, 0, 0.06), CHROME, Enum.Material.Metal)
	back.Reflectance = 0.3
	local screen = part(folder, "SimulatedSky", V(6.2, 3.8, 0.1), at * CFrame.new(0, 0, -0.05), Color3.fromRGB(160, 215, 255), Enum.Material.SmoothPlastic)
	screen.CanCollide = false
	local gui = surface(screen, 6.2, 3.8)
	local sky = frame(gui, UDim2.new(), UDim2.fromScale(1, 1), Color3.new(1, 1, 1), 0)
	local g = Instance.new("UIGradient")
	g.Rotation = 90
	g.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(70, 160, 245)),
		ColorSequenceKeypoint.new(0.6, Color3.fromRGB(165, 220, 255)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(225, 250, 245)),
	})
	g.Parent = sky
	local sun = frame(sky, UDim2.fromScale(0.72, 0.1), UDim2.fromScale(0.14, 0.23), Color3.fromRGB(255, 252, 230), 0.15)
	corner(sun, 1)
	local rng = Random.new(seed)
	for _ = 1, 5 do
		local x, y = rng:NextNumber(-0.05, 0.8), rng:NextNumber(0.2, 0.7)
		local w = rng:NextNumber(0.18, 0.3)
		local cloud = frame(sky, UDim2.fromScale(x, y), UDim2.fromScale(w, w * 0.32), Color3.new(1, 1, 1), 0.08)
		corner(cloud, 1)
		local puff = frame(cloud, UDim2.fromScale(0.2, -0.45), UDim2.fromScale(0.45, 0.9), Color3.new(1, 1, 1), 0.08)
		corner(puff, 1)
	end
	gloss(sky, 0.35)
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Position, label.Size = UDim2.fromScale(0.03, 0.86), UDim2.fromScale(0.6, 0.1)
	label.Text = `VIEW {string.format("%02d", seed % 40 + 1)} · SIMULATED SKY`
	label.TextScaled, label.TextXAlignment = true, Enum.TextXAlignment.Left
	label.FontFace = Font.new("rbxasset://fonts/families/RobotoMono.json")
	label.TextColor3, label.TextTransparency = Color3.fromRGB(40, 90, 140), 0.3
	label.Parent = sky
	local light = Instance.new("SurfaceLight")
	light.Face, light.Color, light.Range, light.Brightness, light.Angle = Enum.NormalId.Front, Color3.fromRGB(190, 230, 255), 7, 0.8, 100
	light.Shadows = false
	light.Parent = screen
end

local function wellnessSign(folder: Instance, at: CFrame, slogan: string)
	local back = part(folder, "SignBack", V(6.2, 1.9, 0.12), at * CFrame.new(0, 1, 0.06), CHROME, Enum.Material.Metal)
	back.Reflectance = 0.3
	local face = part(folder, "WellnessSign", V(6, 1.7, 0.08), at * CFrame.new(0, 1, -0.04), Color3.fromRGB(40, 150, 230))
	face.CanCollide = false
	local gui = surface(face, 6, 1.7)
	local pill = frame(gui, UDim2.new(), UDim2.fromScale(1, 1), Color3.new(1, 1, 1), 0)
	corner(pill, 0.5)
	gradient(pill, Color3.fromRGB(110, 225, 255), Color3.fromRGB(20, 115, 205))
	local stroke = Instance.new("UIStroke")
	stroke.Color, stroke.Thickness, stroke.Transparency = Color3.new(1, 1, 1), 5, 0.25
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = pill
	gloss(pill, 0.55)
	-- A bubble mark on the left.
	local bubble = frame(pill, UDim2.fromScale(0.035, 0.18), UDim2.fromScale(0.11, 0.64), Color3.fromRGB(230, 252, 255), 0.1)
	bubble.SizeConstraint = Enum.SizeConstraint.RelativeYY
	bubble.Size = UDim2.fromScale(0.64, 0.64)
	corner(bubble, 1)
	local shine = frame(bubble, UDim2.fromScale(0.2, 0.14), UDim2.fromScale(0.32, 0.32), Color3.new(1, 1, 1), 0)
	corner(shine, 1)
	local text = Instance.new("TextLabel")
	text.BackgroundTransparency = 1
	text.Position, text.Size = UDim2.fromScale(0.16, 0.18), UDim2.fromScale(0.8, 0.64)
	text.Text = slogan
	text.TextScaled = true
	text.FontFace = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Bold)
	text.TextColor3 = Color3.new(1, 1, 1)
	text.TextStrokeColor3, text.TextStrokeTransparency = Color3.fromRGB(10, 70, 140), 0.6
	text.Parent = pill
	local light = Instance.new("SurfaceLight")
	light.Face, light.Color, light.Range, light.Brightness, light.Angle = Enum.NormalId.Front, Color3.fromRGB(120, 210, 255), 5, 0.6, 90
	light.Shadows = false
	light.Parent = face
end

-- A low mint mist: big soft particles that barely rise, so it pools on the floor.
local function mist(folder: Instance, room: Model, entrance: BasePart)
	local cf, size = room:GetBoundingBox()
	local floorY = entrance.Position.Y - entrance.Size.Y / 2
	local area = math.max(1, (size.X - 6) * (size.Z - 6))
	local sheet = part(folder, "FloorMist", V(math.max(4, size.X - 6), 0.2, math.max(4, size.Z - 6)),
		CFrame.new(cf.X, floorY + 0.4, cf.Z) * entrance.CFrame.Rotation, MINT)
	sheet.Transparency = 1
	sheet.CanCollide, sheet.CanQuery, sheet.CanTouch = false, false, false
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "Mist"
	emitter.Texture = "rbxasset://textures/particles/smoke_main.dds"
	emitter.Color = ColorSequence.new(MINT)
	emitter.LightInfluence = 0.6
	emitter.LightEmission = 0.05
	emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 5), NumberSequenceKeypoint.new(1, 9) })
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.35, 0.9),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Lifetime = NumberRange.new(10, 14)
	emitter.Speed = NumberRange.new(0.05, 0.15)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Acceleration = V(0, 0, 0)
	emitter.Drag = 1
	emitter.RotSpeed = NumberRange.new(-6, 6)
	emitter.Rotation = NumberRange.new(0, 360)
	emitter.Rate = math.clamp(area / 360, 2, 12)
	emitter.Parent = sheet
end

function WardDressing.Dress(room: Model)
	local spot = SPOTS[room.Name]
	-- Not PrimaryPart: RoomService binds it after this runs (live sync can leave it unset).
	local entrance = room:FindFirstChild("Entrance") :: BasePart?
	if not spot or not entrance or room:FindFirstChild("AeroDressing") then
		return
	end
	local folder = Instance.new("Folder")
	folder.Name = "AeroDressing"
	local seed = hash(room.Name)
	local origin = entrance.CFrame
	-- Looking along the wall's normal: the Front face (the SurfaceGui's) faces into the room and
	-- local +Z points into the wall.
	local function wallFrame(entry: { Vector3 }): CFrame
		local pos = origin:PointToWorldSpace(entry[1])
		local normal = origin:VectorToWorldSpace(entry[2])
		return CFrame.lookAt(pos, pos + normal)
	end
	local walls = spot.Walls
	if walls[1] then skyWindow(folder, wallFrame(walls[1]), seed) end
	if walls[2] then wellnessSign(folder, wallFrame(walls[2]), SLOGANS[seed % #SLOGANS + 1]) end
	-- The aquarium takes the floor spot furthest from the wall panels (it is taller than them).
	local floors = table.clone(spot.Floor)
	local best, bestDistance = 1, -1
	for i, f in floors do
		local nearest = math.huge
		for _, w in walls do
			nearest = math.min(nearest, (V(w[1].X, 0, w[1].Z) - V(f.X, 0, f.Z)).Magnitude)
		end
		if nearest > bestDistance then
			best, bestDistance = i, nearest
		end
	end
	local rotation = origin.Rotation
	local function floorFrame(f: Vector3): CFrame
		return CFrame.new(origin:PointToWorldSpace(f)) * rotation
	end
	-- Aquariums are a treat, not furniture: only in a few rooms (about one in four).
	if AQUARIUM_ROOMS[room.Name] and bestDistance >= 5 then
		aquarium(folder, floorFrame(table.remove(floors, best) :: Vector3), seed)
	end
	for i, f in floors do
		if i > 2 then break end
		fern(folder, floorFrame(f), seed + i)
	end
	mist(folder, room, entrance)
	folder.Parent = room
end

function WardDressing.Apply()
	local rooms = ServerStorage:FindFirstChild("Rooms")
	if not rooms then
		return
	end
	local dressed = 0
	for name in SPOTS do
		local room = rooms:FindFirstChild(name)
		if room and room:IsA("Model") then
			WardDressing.Dress(room)
			if room:FindFirstChild("AeroDressing") then dressed += 1 end
		end
	end
	if game:GetService("RunService"):IsStudio() then
		print(`[WardDressing] dressed {dressed} ward rooms`)
	end
end

return WardDressing
