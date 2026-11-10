--!strict
-- The cut scene when one of the player's own ghosts comes out of its suitcase. It plays on a stage
-- of its own, far from the hangar, so nothing ever stands in the shot, and the camera moves and cuts
-- from shot to shot with a sound for each:
--   1. out of black, the camera glides down to the suitcase floating over a pedestal, glowing in its
--      rarity's colour as sparks rush into it;
--   2. a timeline from 1950 to 2030: a marker slides to the ghost's year while the year rolls down,
--      and lands with a thump;
--   3. a world map: a plane flies in from off the map, along a dotted line, to the city it was bound
--      for, where rings ripple out. A rare destination is announced first (a drum roll, quick cuts
--      to black, RARE DESTINATION!), plays an animation of its own, and shows its odds (1 IN ...);
--   4. a mutation has a scene of its own (Soaked: a storm; Delayed: a board and a clock gone mad;
--      Cancelled: a departures board where every flight turns to CANCELLED; Red-Eye: the dark, two
--      eyes opening, then madness), and shows its odds;
--   5. the suitcase bursts and the ghost stands on the pedestal with its name and the odds of this
--      exact ghost counting up; bigger the rarer (confetti, a spotlight, a glitch for the Secret).
-- A click or tap jumps to the ghost; once it is there, the scene waits for a click to close. With
-- no room in the cell it ends on SENT TO STORAGE. Not a controller: FeedbackController calls Play.

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AllConfig = require(Shared:WaitForChild("Config") :: ModuleScript) :: any
local Economy = require(Shared:WaitForChild("Economy") :: ModuleScript) :: any
local Config = AllConfig.Feedback
local Sound = Config.Cinematic
local Art = require(Shared.UIAssets)

local RARE, EPIC, MYTHIC, SECRET = 3, 4, 6, 7
local INK = Color3.fromRGB(11, 12, 19)
local WHITE = Color3.new(1, 1, 1)
local GOLD = Color3.fromRGB(255, 205, 60)
local MAP_DOTS = Color3.fromRGB(95, 110, 150)
local CONFETTI = { Color3.fromRGB(255, 70, 90), GOLD, Color3.fromRGB(90, 225, 120), Color3.fromRGB(70, 170, 255), Color3.fromRGB(205, 110, 255) }
-- The stage, far above everything, and the camera's shots on it (relative to the stage).
local STAGE = Vector3.new(0, 4000, 0)
local PEDESTAL_TOP = 1
local AT = Vector3.new(0, 3.2, 0)
local SHOTS = {
	Far = { Vector3.new(0, 16, 36), Vector3.new(0, 2.5, 0) },
	Wide = { Vector3.new(0, 4.4, 15), AT },
	Low = { Vector3.new(-9, 1.6, 9), Vector3.new(0, 3.4, 0) },
	LowDrift = { Vector3.new(-6, 2.2, 11.5), Vector3.new(0, 3.2, 0) },
	High = { Vector3.new(7, 8, 10), Vector3.new(0, 2.6, 0) },
	HighDrift = { Vector3.new(4, 7, 12), Vector3.new(0, 2.8, 0) },
	Close = { Vector3.new(0, 3.3, 6.2), Vector3.new(0, 3.1, 0) },
	Up = { Vector3.new(0, 2, 9), Vector3.new(0, 9, -6) },
	Reveal = { Vector3.new(0, 3.9, 10.5), Vector3.new(0, 3.4, 0) },
}
-- The map image's projection (Art.WorldMap).
local MAP_TOP, MAP_BOTTOM = 80, -60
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

-- Odds ------------------------------------------------------------------------------------------
-- The same rules as a real release (GhostService.Roll, SuitcaseService): rarity from the depth
-- table at the suitcase's gate (or the lucky break's chance where the table has none), then a type,
-- a mutation and a destination. The luck upgrades are left out.

local function depthBonus(gate: number): number
	return 1 + gate / AllConfig.Ghosts.DepthFactor
end

local function mutationChance(name: string, gate: number): number
	local bonus = depthBonus(gate)
	local total, mine = 0, 0
	for _, mutation in AllConfig.Ghosts.Mutations do
		local weight = if mutation.Name == "None" then mutation.Weight else mutation.Weight * bonus
		total += weight
		if mutation.Name == name then
			mine = weight
		end
	end
	return mine / total
end

local function destinationChance(name: string, gate: number): number
	local rare = math.min(1, AllConfig.Ghosts.RareDestinationChance * depthBonus(gate))
	if table.find(AllConfig.Ghosts.RareDestinations, name) then
		return rare / #AllConfig.Ghosts.RareDestinations
	end
	return (1 - rare) / #AllConfig.Ghosts.Destinations
end

local function rarityChance(rarity: string, gate: number): number
	local suitcases = AllConfig.Suitcases
	local row = suitcases.Depth[1]
	for _, entry in suitcases.Depth do
		if gate >= entry.MinGate then
			row = entry
		end
	end
	local total = 0
	for _, weight in row.Weights do
		total += weight
	end
	for i, entry in suitcases.Rarities do
		if entry.Name == rarity and row.Weights[i] > 0 then
			return row.Weights[i] / total
		end
	end
	for _, tier in suitcases.LuckyBreak.Tiers do
		if tier.Rarity == rarity then
			return tier.Chance
		end
	end
	return 1
end

local function ghostChance(data: any): number
	local gate = tonumber(data.gate) or 1
	local types = AllConfig.Ghosts.Types[data.rarity] or {}
	return rarityChance(data.rarity, gate) / math.max(1, #types)
		* mutationChance(data.mutation or "None", gate) * destinationChance(data.destination or "", gate)
end

local function oneIn(chance: number): number
	return math.max(1, math.floor(1 / math.max(chance, 1e-9) + 0.5))
end

local function thousands(value: number): string
	local text = tostring(math.floor(value))
	local out = text:reverse():gsub("(%d%d%d)", "%1,"):reverse()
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

local function round(object: GuiObject, radius: UDim?)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = radius or UDim.new(0.5, 0)
	corner.Parent = object
end

local function text(parent: Instance, value: string, size: UDim2, position: UDim2, textSize: number, color: Color3, z: number?): TextLabel
	local label = Instance.new("TextLabel")
	label.Text, label.Size, label.Position = value, size, position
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

-- Rings that ripple out from a point, each with a ping, until the parent goes.
local function ripples(feedback: any, parent: GuiObject, position: UDim2, color: Color3, z: number)
	task.spawn(function()
		while parent.Parent do
			local ring = frame(parent, color, UDim2.fromOffset(8, 8), position, Vector2.new(0.5, 0.5), z)
			ring.BackgroundTransparency = 1
			round(ring)
			local stroke = Instance.new("UIStroke")
			stroke.Color, stroke.Thickness = color, 3
			stroke.Parent = ring
			tween(ring, 1.2, { Size = UDim2.fromOffset(100, 100) })
			tween(stroke, 1.2, { Transparency = 1, Thickness = 1 })
			feedback.PlaySound(Config.UnlockSoundId, 0.18, 1.6)
			task.delay(1.25, function()
				ring:Destroy()
			end)
			task.wait(0.5)
		end
	end)
end

-- A word that slams onto the screen from big, with a thump.
local function slam(feedback: any, parent: Instance, value: string, y: number, size: number, color: Color3, scale: number): TextLabel
	local label = text(parent, value, UDim2.new(1, 0, 0, size + 10), UDim2.fromScale(0, y), size, color, 30)
	local pop = Instance.new("UIScale")
	pop.Scale = 3
	pop.Parent = label
	label.TextTransparency = 1
	tween(label, 0.12, { TextTransparency = 0 })
	tween(pop, 0.2, { Scale = scale }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	task.delay(0.2, function()
		feedback.PlaySound(Sound.Thump, 1, 1)
	end)
	return label
end

-- A number counting up from 1 to its value, faster and faster, ending on a boom.
local function countUp(feedback: any, label: TextLabel, prefix: string, value: number, seconds: number)
	local started = os.clock()
	local last = -1
	while os.clock() - started < seconds do
		local t = (os.clock() - started) / seconds
		local shown = math.max(1, math.floor(value ^ (t ^ 0.6) + 0.5))
		if shown ~= last then
			last = shown
			label.Text = prefix .. thousands(shown)
			feedback.PlaySound(Config.ClickSoundId, 0.15, 1.2 + t)
		end
		task.wait(0.03)
	end
	label.Text = prefix .. thousands(value)
	feedback.PlaySound(Sound.Thump, 1, 0.9)
end

-- The stage ----------------------------------------------------------------------------------------

local function part(parent: Instance, name: string, size: Vector3, cframe: CFrame, color: Color3, material: Enum.Material?): Part
	local p = Instance.new("Part")
	p.Name, p.Size, p.CFrame, p.Color = name, size, cframe, color
	p.Material = material or Enum.Material.SmoothPlastic
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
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

function ReleaseCinematic.Play(feedback: any, data: any, _at: BasePart?, isNew: boolean, stored: boolean?)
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
	local function play(id: string?, volume: number?, pitch: number?)
		if not skipped then
			feedback.PlaySound(id, volume, pitch)
		end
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
	gui.Parent = playerGui
	table.insert(cleanup, function()
		gui:Destroy()
	end)
	local fit = math.clamp(gui.AbsoluteSize.X / 1100, 0.55, 1)
	local function scaled(object: GuiObject)
		local s = Instance.new("UIScale")
		s.Scale = fit
		s.Parent = object
	end

	-- The stage and the camera on it: shots glide from one to the next, or cut.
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
	local previousType, previousCFrame, previousFov = camera.CameraType, camera.CFrame, camera.FieldOfView
	camera.CameraType = Enum.CameraType.Scriptable
	camera.FieldOfView = 50
	local shot = { From = SHOTS.Far[1], At = SHOTS.Far[2], FromStart = SHOTS.Far[1], AtStart = SHOTS.Far[2], Start = os.clock(), Length = 0.01 }
	local shake = 0
	local sceneStart = os.clock()
	local function move(name: string, seconds: number)
		local now = os.clock()
		local t = math.clamp((now - shot.Start) / shot.Length, 0, 1)
		local eased = 1 - (1 - t) ^ 3
		shot.FromStart = shot.FromStart:Lerp(shot.From, eased)
		shot.AtStart = shot.AtStart:Lerp(shot.At, eased)
		shot.From, shot.At = SHOTS[name][1], SHOTS[name][2]
		shot.Start, shot.Length = now, math.max(seconds, 0.01)
	end
	local function cut(name: string, drift: string?, seconds: number?)
		shot.FromStart, shot.AtStart = SHOTS[name][1], SHOTS[name][2]
		shot.From, shot.At = shot.FromStart, shot.AtStart
		shot.Start, shot.Length = os.clock(), 0.01
		play(Sound.Whoosh, 0.5, 1.1)
		shake = math.max(shake, 0.3)
		if drift then
			move(drift, seconds or 3)
		end
	end
	local cameraLoop = RunService.RenderStepped:Connect(function()
		local t = math.clamp((os.clock() - shot.Start) / shot.Length, 0, 1)
		local eased = 1 - (1 - t) ^ 3
		local from = shot.FromStart:Lerp(shot.From, eased)
		local at = shot.AtStart:Lerp(shot.At, eased)
		local jolt = Vector3.new((math.random() - 0.5) * shake, (math.random() - 0.5) * shake, 0)
		-- A hand-held drift, always, under the jolts.
		local clock = os.clock()
		local hand = Vector3.new(math.noise(clock * 0.5, 0.3) * 0.35, math.noise(0.7, clock * 0.5) * 0.25, 0)
		camera.CFrame = CFrame.lookAt(STAGE + from + jolt + hand, STAGE + at) * CFrame.Angles(0, 0, math.noise(clock * 0.4, 5.1) * 0.02 + (math.random() - 0.5) * shake * 0.03)
		shake = math.max(0, shake - 0.015)
	end)
	table.insert(cleanup, function()
		cameraLoop:Disconnect()
		camera.CameraType = previousType
		camera.CFrame = previousCFrame
		camera.FieldOfView = previousFov
	end)
	local grade = Instance.new("ColorCorrectionEffect")
	grade.Name = "ReleaseGrade"
	grade.Parent = Lighting
	table.insert(cleanup, function()
		grade:Destroy()
	end)
	-- Out of black, gliding down.
	local black = frame(gui, Color3.new(0, 0, 0), UDim2.fromScale(1, 1), UDim2.new(), nil, 50)
	tween(black, 0.6, { BackgroundTransparency = 1 })
	frame(gui, Color3.new(0, 0, 0), UDim2.fromScale(1, 0.08), UDim2.new(), nil, 40)
	frame(gui, Color3.new(0, 0, 0), UDim2.fromScale(1, 0.08), UDim2.fromScale(0, 1), Vector2.new(0, 1), 40)
	-- Quick black frames between shots.
	local function blink(seconds: number)
		black.BackgroundTransparency = 0
		task.delay(seconds, function()
			black.BackgroundTransparency = 1
		end)
	end
	move("Wide", 1.4)

	-- 1. The suitcase.
	local center = STAGE + Vector3.new(0, PEDESTAL_TOP + 2.2, 0)
	local temp = Instance.new("Model")
	temp.Name = "ReleaseTemp"
	temp.Parent = workspace
	table.insert(cleanup, function()
		temp:Destroy()
	end)
	-- The very suitcase it came out of (its rarity's model), big, with a glow that builds up.
	local suitcase: Model
	local suitcasePreviews = ReplicatedStorage:FindFirstChild("SuitcasePreviews")
	local suitcaseSource = suitcasePreviews and suitcasePreviews:FindFirstChild(rarity) :: Model?
	if suitcaseSource then
		suitcase = suitcaseSource:Clone()
	else
		suitcase = Instance.new("Model")
		local body = part(suitcase, "Body", Vector3.new(2.6, 1.9, 1), CFrame.new(), color, Enum.Material.Neon)
		suitcase.PrimaryPart = body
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
	-- The background: dust in the light, beams sweeping the stage, the walls breathing in the
	-- rarity's colour, and a low drone under it all.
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
	for i = 1, 5 do
		local top = Instance.new("Attachment")
		local angle = i / 5 * math.pi * 2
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
		beams[i] = { Floor = floorPoint, Phase = angle }
	end
	local walls = {}
	for _, wall in set:GetChildren() do
		if wall.Name == "Wall" then
			table.insert(walls, wall)
		end
	end
	local wallDark = Color3.fromRGB(14, 15, 22)
	local backdrop = RunService.RenderStepped:Connect(function()
		local t = os.clock()
		for _, beam in beams do
			local a = beam.Phase + t * 0.5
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
	drone.Parent = game:GetService("SoundService")
	drone:Play()
	tween(drone, 1, { Volume = 0.45 })
	table.insert(cleanup, function()
		backdrop:Disconnect()
		for _, wall in walls do
			wall.Color = wallDark
		end
		drone:Destroy()
	end)
	local inward = emitter(ColorSequence.new(color, WHITE))
	inward.Shape = Enum.ParticleEmitterShape.Sphere
	inward.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
	inward.ShapeInOut = Enum.ParticleEmitterShapeInOut.Inward
	inward.Speed = NumberRange.new(6, 8)
	inward.Lifetime = NumberRange.new(0.5, 0.7)
	inward.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.45), NumberSequenceKeypoint.new(1, 0) })
	inward.Rate = 20 + rank * 10
	local caseColor = color
	local caseShake = 0.03
	local caseVisible = true
	local caseLoop = RunService.RenderStepped:Connect(function()
		if not caseVisible then
			return
		end
		local t = os.clock()
		-- The suitcase stays exactly as it was collected: it only floats, turns slowly and, as the
		-- scene goes on, rattles in place harder while the light around it grows.
		local build = math.min(1, (t - sceneStart) / 12)
		local amount = caseShake + build * 0.08
		local rattle = Vector3.new((math.random() - 0.5) * amount, math.sin(t * 2.4) * 0.18, (math.random() - 0.5) * amount)
		suitcase:PivotTo(CFrame.new(center + rattle) * CFrame.Angles(0, t * 0.9, 0))
		caseLight.Color = caseColor
		caseLight.Brightness = 2 + build * 4
	end)
	table.insert(cleanup, function()
		caseLoop:Disconnect()
	end)
	local skipConnection = UserInputService.InputBegan:Connect(function(input: InputObject)
		local t = input.UserInputType
		if t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch or t == Enum.UserInputType.Keyboard then
			if skipped then
				closing = true
			end
			skipped = true
		end
	end)
	table.insert(cleanup, function()
		skipConnection:Disconnect()
	end)
	play(Sound.Spirit, 0.6, 0.9)
	play(Config.HatchSoundId, 0.7, 0.7 + rank * 0.05)
	pause(1.4)

	-- 2. The timeline: a low shot, drifting.
	if not skipped then
		cut("Low", "LowDrift", 3.4)
		local era = eraOf(tostring(data.era))
		local years = era and era.Years or { 2000, 2000 }
		local tint = (era and era.Tint) or color
		local year = tonumber(data.year) or math.floor((years[1] + years[2]) / 2)
		local panel = frame(gui, INK, UDim2.fromOffset(900, 170), UDim2.new(-0.6, 0, 1, -0.1 * gui.AbsoluteSize.Y - 10), Vector2.new(0.5, 1), 10)
		panel.BackgroundTransparency = 0.15
		round(panel, UDim.new(0, 22))
		scaled(panel)
		local outline = Instance.new("UIStroke")
		outline.Color, outline.Thickness = tint, 3
		outline.Parent = panel
		local caption = text(panel, "FROM THE", UDim2.new(0.4, 0, 0, 30), UDim2.fromOffset(30, 14), 26, tint:Lerp(WHITE, 0.3), 12)
		caption.TextXAlignment = Enum.TextXAlignment.Left
		local eraName = if tostring(data.era) == "Modern" then "PRESENT DAY" else string.upper(tostring(data.era))
		local eraLabel = text(panel, eraName, UDim2.new(0.5, 0, 0, 56), UDim2.fromOffset(30, 40), 52, WHITE, 12)
		eraLabel.TextXAlignment = Enum.TextXAlignment.Left
		local counter = text(panel, tostring(TIMELINE_TO), UDim2.new(0.4, 0, 0, 80), UDim2.new(0.58, 0, 0, 14), 78, GOLD, 12)
		counter.TextXAlignment = Enum.TextXAlignment.Right
		local line = frame(panel, Color3.fromRGB(80, 86, 104), UDim2.new(1, -60, 0, 6), UDim2.new(0, 30, 1, -40), nil, 11)
		round(line)
		local span = TIMELINE_TO - TIMELINE_FROM
		local band = frame(line, tint, UDim2.new((years[2] - years[1] + 1) / span, 0, 1, 8), UDim2.new((years[1] - TIMELINE_FROM) / span, 0, 0.5, 0), Vector2.new(0, 0.5), 12)
		round(band)
		band.BackgroundTransparency = 1
		for decade = TIMELINE_FROM, TIMELINE_TO, 10 do
			local x = (decade - TIMELINE_FROM) / span
			frame(line, Color3.fromRGB(150, 156, 175), UDim2.fromOffset(3, 14), UDim2.new(x, 0, 0.5, 0), Vector2.new(0.5, 0.5), 12)
			local tick = text(line, tostring(decade), UDim2.fromOffset(60, 20), UDim2.new(x, 0, 0.5, 14), 16, Color3.fromRGB(170, 176, 195), 12)
			tick.AnchorPoint = Vector2.new(0.5, 0)
		end
		local marker = frame(line, GOLD, UDim2.fromOffset(20, 20), UDim2.new(1, 0, 0.5, 0), Vector2.new(0.5, 0.5), 14)
		round(marker)
		local markerStroke = Instance.new("UIStroke")
		markerStroke.Color, markerStroke.Thickness = INK, 3
		markerStroke.Parent = marker
		tween(panel, 0.4, { Position = UDim2.new(0.5, 0, 1, -0.1 * gui.AbsoluteSize.Y - 10) }, Enum.EasingStyle.Back)
		play(Sound.Whoosh, 0.6, 1.3)
		pause(0.35)
		local rollStart, rollTime = os.clock(), 1.4
		local lastShown = TIMELINE_TO
		tween(marker, rollTime, { Position = UDim2.new((year - TIMELINE_FROM) / span, 0, 0.5, 0) }, Enum.EasingStyle.Quart)
		while not skipped and os.clock() - rollStart < rollTime do
			local t = 1 - (1 - (os.clock() - rollStart) / rollTime) ^ 4
			local shown = math.floor(TIMELINE_TO + (year - TIMELINE_TO) * t + 0.5)
			if shown ~= lastShown then
				lastShown = shown
				counter.Text = tostring(shown)
				feedback.PlaySound(Config.ClickSoundId, 0.25, 1.6)
			end
			task.wait()
		end
		counter.Text = tostring(year)
		tween(band, 0.3, { BackgroundTransparency = 0.1 })
		play(Sound.Thump, 1, 1)
		play(Sound.Boom, 0.35, 1.4)
		play(Config.SpotSoundId, 0.4, 1.3)
		shake = 0.55
		feedback.ScreenFlash(0.25, tint)
		local pop = Instance.new("UIScale")
		pop.Parent = counter
		pop.Scale = 1.4
		tween(pop, 0.35, { Scale = 1 }, Enum.EasingStyle.Back)
		pause(1)
		tween(panel, 0.3, { Position = UDim2.new(1.6, 0, panel.Position.Y.Scale, panel.Position.Y.Offset) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		task.delay(0.35, function()
			panel:Destroy()
		end)
	end

	-- 3. The map: a high shot looking down.
	if not skipped then
		local rare = table.find(AllConfig.Ghosts.RareDestinations, destination) ~= nil
		-- A rare destination is announced first: a drum roll, cuts to black, then the title.
		if rare then
			cut("Close", "Wide", 2.5)
			play(Sound.DrumRoll, 0.9, 1)
			play(Sound.Riser, 0.7, 1)
			local layer = frame(gui, Color3.new(0, 0, 0), UDim2.fromScale(1, 1), UDim2.new(), nil, 25)
			layer.BackgroundTransparency = 1
			-- One line under the other, each staying, so there is time to read them.
			for i, line in { "WAIT...", "THIS FLIGHT ISN'T", "ON ANY MAP..." } do
				if skipped then
					break
				end
				blink(0.06)
				local words = text(layer, line, UDim2.new(1, 0, 0, 60), UDim2.fromScale(0, 0.2 + (i - 1) * 0.1), 52, WHITE, 26)
				local pop = Instance.new("UIScale")
				pop.Scale = 1.6
				pop.Parent = words
				tween(pop, 0.25, { Scale = fit }, Enum.EasingStyle.Back)
				feedback.PlaySound(Sound.Thump, 0.8, 0.9 + i * 0.1)
				shot.FromStart = SHOTS.Close[1] + Vector3.new((i - 2) * 1.6, (i - 2) * 0.4, 0)
				shot.Start = os.clock()
				shake = 0.25 * i
				pause(1)
			end
			if not skipped then
				blink(0.1)
				feedback.ScreenFlash(0.8, GOLD)
				play(Sound.Boom, 1, 1)
				shake = 1
				slam(feedback, layer, "RARE DESTINATION!", 0.56, 84, GOLD, fit)
				pause(1.5)
			end
			layer:Destroy()
		end
		cut("High", "HighDrift", 4)
		local accent = if rare then GOLD else color
		local holder = frame(gui, INK, UDim2.fromOffset(960, 440), UDim2.fromScale(0.5, -0.6), Vector2.new(0.5, 0.5), 10)
		holder.BackgroundTransparency = 0.2
		holder.ClipsDescendants = true
		round(holder, UDim.new(0, 26))
		scaled(holder)
		local outline = Instance.new("UIStroke")
		outline.Color, outline.Thickness = accent, 3
		outline.Parent = holder
		local mapBox = frame(holder, INK, UDim2.fromOffset(900, 350), UDim2.fromOffset(30, 70), nil, 11)
		mapBox.BackgroundTransparency = 1
		local map = Instance.new("ImageLabel")
		map.Size = UDim2.fromScale(1, 1)
		map.BackgroundTransparency = 1
		map.Image = Art.WorldMap
		map.ImageColor3 = MAP_DOTS
		map.ZIndex = 11
		map.Parent = mapBox
		local caption = text(holder, if rare then "BOUND FOR..." else "BOUND FOR", UDim2.new(0.6, 0, 0, 28), UDim2.fromOffset(30, 10), 24, accent:Lerp(WHITE, 0.3), 12)
		caption.TextXAlignment = Enum.TextXAlignment.Left
		local city = text(holder, if rare then "???" else destination, UDim2.new(0.6, 0, 0, 40), UDim2.fromOffset(30, 34), 40, if rare then GOLD else WHITE, 12)
		city.TextXAlignment = Enum.TextXAlignment.Left
		local coords = text(holder, "", UDim2.new(0.4, -30, 0, 30), UDim2.new(0.6, 0, 0, 22), 22, Color3.fromRGB(170, 176, 195), 12)
		coords.TextXAlignment = Enum.TextXAlignment.Right
		tween(holder, 0.5, { Position = UDim2.fromScale(0.5, 0.42) }, Enum.EasingStyle.Back)
		play(Sound.Whoosh, 0.6, 1)
		task.delay(0.35, function()
			shake = math.max(shake, 0.3)
			play(Sound.Thump, 0.6, 1.2)
		end)
		pause(0.4)
		-- The plane comes in from off the map, along a dotted arc.
		local target = CITIES[destination]
		local moon = destination == "THE MOON"
		local to = if target then mapPoint(target) elseif moon then UDim2.fromScale(0.62, 0.05) else UDim2.fromScale(0.5, 0.5)
		local from = UDim2.fromScale(-0.08, math.clamp(to.Y.Scale + 0.15, 0.2, 0.8))
		local plane = Instance.new("ImageLabel")
		plane.Size = UDim2.fromOffset(48, 48)
		plane.AnchorPoint = Vector2.new(0.5, 0.5)
		plane.BackgroundTransparency = 1
		plane.Image = Art.Plane
		plane.ZIndex = 15
		plane.Position = from
		plane.Parent = mapBox
		play(Sound.WhooshFly, 0.8, 0.9)
		local steps, flight = 18, 1.2
		for i = 1, steps do
			if skipped then
				break
			end
			local t = i / steps
			local x = from.X.Scale + (to.X.Scale - from.X.Scale) * t
			local y = from.Y.Scale + (to.Y.Scale - from.Y.Scale) * t - math.sin(t * math.pi) * 0.14
			if x > 0 then
				local dot = frame(mapBox, accent, UDim2.fromOffset(6, 6), UDim2.fromScale(x, y), Vector2.new(0.5, 0.5), 13)
				round(dot)
			end
			local nextT = math.min(1, (i + 1) / steps)
			local nx = from.X.Scale + (to.X.Scale - from.X.Scale) * nextT
			local ny = from.Y.Scale + (to.Y.Scale - from.Y.Scale) * nextT - math.sin(nextT * math.pi) * 0.14
			plane.Rotation = math.deg(math.atan2((ny - y) * 350, (nx - x) * 900)) + 45
			tween(plane, flight / steps, { Position = UDim2.fromScale(x, y) }, Enum.EasingStyle.Linear)
			task.wait(flight / steps)
		end
		plane.Visible = false
		local function land(position: UDim2)
			local pin = frame(mapBox, accent, UDim2.fromOffset(20, 20), position, Vector2.new(0.5, 0.5), 15)
			round(pin)
			local pinStroke = Instance.new("UIStroke")
			pinStroke.Color, pinStroke.Thickness = WHITE, 3
			pinStroke.Parent = pin
			local pinScale = Instance.new("UIScale")
			pinScale.Scale = 0
			pinScale.Parent = pin
			tween(pinScale, 0.4, { Scale = 1 }, Enum.EasingStyle.Back)
			ripples(feedback, mapBox, position, accent, 14)
			play(Sound.Thump, 0.9, 1.1)
			play(Sound.Boom, 0.3, 1.5)
			shake = 0.55
			feedback.ScreenFlash(0.2, accent)
			return pin
		end
		if destination == "THE MOON" then
			-- The camera tilts up; the map falls away into stars and the Moon rises.
			move("Up", 2)
			tween(map, 0.9, { Position = UDim2.fromScale(0, 0.8), ImageTransparency = 0.8 })
			for _ = 1, 40 do
				local star = frame(mapBox, WHITE, UDim2.fromOffset(3, 3), UDim2.fromScale(math.random(), math.random() * 0.7), nil, 12)
				star.BackgroundTransparency = 1
				round(star)
				tween(star, 0.6 + math.random(), { BackgroundTransparency = math.random() * 0.4 })
			end
			local moonDisc = frame(mapBox, Color3.fromRGB(235, 232, 210), UDim2.fromOffset(170, 170), UDim2.fromScale(0.62, 1.3), Vector2.new(0.5, 0.5), 13)
			round(moonDisc)
			for _, crater in { { 0.3, 0.35, 38 }, { 0.62, 0.55, 28 }, { 0.45, 0.74, 20 } } do
				local c = frame(moonDisc, Color3.fromRGB(200, 196, 170), UDim2.fromOffset(crater[3], crater[3]), UDim2.fromScale(crater[1], crater[2]), Vector2.new(0.5, 0.5), 14)
				round(c)
			end
			tween(moonDisc, 1.1, { Position = UDim2.fromScale(0.62, 0.45) }, Enum.EasingStyle.Back)
			play(Config.FanfareSoundId, 0.6, 0.8)
			pause(1.1)
			coords.Text = "384,400 KM UP"
			land(UDim2.fromScale(0.62, 0.45))
		elseif destination == "ATLANTIS" then
			-- The sea rises over the map, bubbles go up, and the pin sinks to the lost city.
			local position = mapPoint(target :: Vector2)
			local sea = frame(mapBox, Color3.fromRGB(30, 90, 170), UDim2.fromScale(1, 0), UDim2.fromScale(0, 1), Vector2.new(0, 1), 12)
			sea.BackgroundTransparency = 0.35
			tween(sea, 1.2, { Size = UDim2.fromScale(1, 1) }, Enum.EasingStyle.Sine)
			play(Sound.Spirit, 0.8, 0.6)
			for _ = 1, 30 do
				local bubble = frame(mapBox, Color3.fromRGB(180, 220, 255), UDim2.fromOffset(math.random(6, 16), math.random(6, 16)), UDim2.fromScale(math.random(), 1.05), Vector2.new(0.5, 0.5), 13)
				bubble.BackgroundTransparency = 0.5
				round(bubble)
				tween(bubble, 1 + math.random() * 1.5, { Position = UDim2.fromScale(bubble.Position.X.Scale + (math.random() - 0.5) * 0.1, -0.1) }, Enum.EasingStyle.Sine)
			end
			pause(1.1)
			coords.Text = "31.0°N 32.0°W · 5,000 M DOWN"
			local pin = land(position)
			tween(pin, 1.2, { Position = position + UDim2.fromOffset(0, 26) })
		elseif destination == "YESTERDAY" then
			-- Everything rewinds: the screen strips back like a tape, the colours turn.
			local tape = text(mapBox, "◀◀ REWIND", UDim2.fromOffset(300, 60), UDim2.fromScale(0.5, 0.5), 54, WHITE, 16)
			tape.AnchorPoint = Vector2.new(0.5, 0.5)
			play(Sound.Riser, 0.8, 0.6)
			local untilTime = os.clock() + 1.4
			while not skipped and os.clock() < untilTime do
				grade.Saturation = -0.6
				grade.TintColor = Color3.fromRGB(200, 220, 255)
				map.Position = UDim2.fromOffset(math.random(-30, 30), 0)
				local streak = frame(mapBox, WHITE, UDim2.new(1, 0, 0, math.random(2, 6)), UDim2.fromScale(0, math.random()), nil, 17)
				streak.BackgroundTransparency = 0.5
				task.delay(0.1, function()
					streak:Destroy()
				end)
				task.wait(0.04)
			end
			grade.Saturation, grade.TintColor = 0, WHITE
			map.Position = UDim2.new()
			tape:Destroy()
			coords.Text = "24 HOURS AGO"
			land(UDim2.fromScale(0.5, 0.5))
		elseif destination == "GATE 0" then
			-- The map breaks into a single gate of light.
			local untilTime = os.clock() + 0.9
			while not skipped and os.clock() < untilTime do
				map.Position = UDim2.fromOffset(math.random(-20, 20), math.random(-8, 8))
				map.ImageColor3 = if math.random() < 0.4 then accent else MAP_DOTS
				task.wait(0.05)
			end
			tween(map, 0.4, { ImageTransparency = 1 })
			local door = frame(mapBox, GOLD, UDim2.fromOffset(0, 0), UDim2.fromScale(0.5, 0.55), Vector2.new(0.5, 0.5), 15)
			door.BackgroundTransparency = 0.1
			tween(door, 0.6, { Size = UDim2.fromOffset(110, 200) }, Enum.EasingStyle.Back)
			text(door, "0", UDim2.fromScale(1, 1), UDim2.new(), 90, INK, 16)
			play(Sound.Boom, 0.9, 1.2)
			pause(0.6)
			coords.Text = "GATE 0 · NOW BOARDING"
			ripples(feedback, mapBox, UDim2.fromScale(0.5, 0.55), GOLD, 14)
		elseif destination == "HOME" then
			-- The map warms, and a little house lights up where the heart is.
			local position = mapPoint(target :: Vector2)
			tween(map, 0.8, { ImageColor3 = Color3.fromRGB(255, 190, 120) })
			local house = frame(mapBox, GOLD, UDim2.fromOffset(0, 0), position, Vector2.new(0.5, 0.5), 15)
			house.BackgroundTransparency = 1
			local body = frame(house, Color3.fromRGB(255, 230, 170), UDim2.fromScale(0.7, 0.55), UDim2.fromScale(0.5, 1), Vector2.new(0.5, 1), 16)
			local roof = frame(house, Color3.fromRGB(230, 90, 70), UDim2.fromScale(0.62, 0.62), UDim2.fromScale(0.5, 0.42), Vector2.new(0.5, 0.5), 15)
			roof.Rotation = 45
			frame(body, Color3.fromRGB(255, 200, 60), UDim2.fromScale(0.3, 0.35), UDim2.fromScale(0.5, 0.35), Vector2.new(0.5, 0), 17)
			tween(house, 0.6, { Size = UDim2.fromOffset(70, 70) }, Enum.EasingStyle.Back)
			play(Config.ReadySoundId, 0.8, 0.9)
			pause(0.7)
			coords.Text = "WHERE THE HEART IS"
			ripples(feedback, mapBox, position, GOLD, 14)
		elseif destination == "NOWHERE" then
			-- The map dissolves, and the pin drops into the empty middle.
			tween(map, 1.2, { ImageTransparency = 1, Size = UDim2.fromScale(1.2, 1.2), Position = UDim2.fromScale(-0.1, -0.1) })
			play(Sound.Spirit, 0.8, 0.5)
			pause(1.2)
			coords.Text = "0.0°N 0.0°E · NOTHING HERE"
			land(UDim2.fromScale(0.5, 0.5))
		elseif target then
			local lat, lon = target.Y, target.X
			coords.Text = string.format("%.1f°%s  %.1f°%s", math.abs(lat), if lat >= 0 then "N" else "S", math.abs(lon), if lon >= 0 then "E" else "W")
			land(mapPoint(target))
		else
			land(UDim2.fromScale(0.5, 0.5))
		end
		if rare and not skipped then
			city.Text = destination
			local pop = Instance.new("UIScale")
			pop.Scale = 2
			pop.Parent = city
			tween(pop, 0.3, { Scale = 1 }, Enum.EasingStyle.Back)
			play(Config.RecordSoundId, 0.8, 1.1)
			-- The odds of this destination, counting up.
			local odds = text(holder, "1 IN 1", UDim2.new(1, 0, 0, 60), UDim2.new(0, 0, 1, -70), 54, GOLD, 20)
			countUp(feedback, odds, "1 IN ", oneIn(destinationChance(destination, gate)), 1.2)
			shake = 0.5
			feedback.ScreenFlash(0.4, GOLD)
			pause(1.2)
		else
			pause(1.1)
		end
		tween(holder, 0.3, { Position = UDim2.fromScale(0.5, -0.6) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		task.delay(0.35, function()
			holder:Destroy()
		end)
	end

	-- 4. The mutation: a close shot, then its own scene.
	if mutation ~= "None" and not skipped then
		cut("Close", "Wide", 3)
		local tint = mutationColor(mutation)
		caseColor = tint
		local layer = frame(gui, Color3.new(0, 0, 0), UDim2.fromScale(1, 1), UDim2.new(), nil, 20)
		layer.BackgroundTransparency = 1
		local untilTime = os.clock() + 2.2
		if mutation == "Soaked" then
			-- A storm: lightning, thunder, rain across the screen and drops on the lens.
			grade.TintColor = Color3.fromRGB(170, 200, 255)
			local rain = emitter(ColorSequence.new(Color3.fromRGB(150, 200, 255)))
			rain.Speed = NumberRange.new(16, 20)
			rain.EmissionDirection = Enum.NormalId.Bottom
			rain.SpreadAngle = Vector2.new(10, 10)
			rain.Lifetime = NumberRange.new(0.5, 0.8)
			rain.Size = NumberSequence.new(0.15)
			rain.Rate = 200
			local nextBolt = os.clock() + 0.2
			while not skipped and os.clock() < untilTime do
				if os.clock() > nextBolt then
					nextBolt = os.clock() + 0.6 + math.random() * 0.4
					feedback.ScreenFlash(0.9, WHITE)
					feedback.PlaySound(Sound.Thunder, 0.8, 0.9 + math.random() * 0.3)
					shake = 0.6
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
		elseif mutation == "Delayed" then
			-- A departure board's letters flip, a clock spins out of control, minutes pile up.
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
			while not skipped and os.clock() < untilTime do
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
				feedback.PlaySound(Config.ClickSoundId, 0.15, 1.8)
				task.wait(0.05)
			end
			name.Text = word
			grade.TintColor = WHITE
			play(Sound.Thump, 1, 0.9)
		elseif mutation == "Cancelled" then
			-- A departures board: every flight on it flips to CANCELLED, row by row, then a
			-- band of tape slaps across the screen and the suitcase goes grey.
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
				shake = 0.15
				task.wait(0.09)
			end
			tween(grade, 0.3, { Saturation = -1 })
			local tape = frame(layer, Color3.fromRGB(230, 50, 50), UDim2.new(1.6, 0, 0, 120), UDim2.fromScale(-1.4, 0.5), Vector2.new(0, 0.5), 24)
			tape.Rotation = -12
			text(tape, "CANCELLED  ✕  CANCELLED  ✕  CANCELLED  ✕  CANCELLED", UDim2.fromScale(1, 1), UDim2.new(), 70, WHITE, 25)
			tween(tape, 0.18, { Position = UDim2.fromScale(-0.3, 0.5) }, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
			task.delay(0.18, function()
				shake = 1
				feedback.PlaySound(Sound.Boom, 1, 1)
				feedback.ScreenFlash(0.5, Color3.fromRGB(230, 50, 50))
			end)
			pause(1.6)
			tween(grade, 0.4, { Saturation = 0 })
		elseif mutation == "Red-Eye" then
			-- Black. Silence. A heartbeat. Two red eyes open slowly... then madness.
			local dark = frame(layer, Color3.new(0, 0, 0), UDim2.fromScale(1, 1), UDim2.new(), nil, 21)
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
			play(Sound.Scare, 1, 1)
			play(AllConfig.Queue.TakenSoundId, 0.8, 1.1)
			local crazyUntil = os.clock() + 1.8
			local extra: { Frame } = {}
			local title = text(layer, "RED-EYE", UDim2.new(1, 0, 0, 140), UDim2.fromScale(0, 0.68), 130, Color3.fromRGB(255, 40, 40), 30)
			while not skipped and os.clock() < crazyUntil do
				dark.BackgroundColor3 = if math.random() < 0.3 then Color3.fromRGB(120, 0, 0) else Color3.new(0, 0, 0)
				for _, eye in eyes do
					eye.Size = UDim2.fromOffset(120 * fit, if math.random() < 0.3 then 4 else 46 * fit)
				end
				if #extra < 40 then
					for _, eye in eyePair(math.random(), math.random(), math.random(20, 60), 22) do
						tween(eye, 0.15, { Size = UDim2.fromOffset(eye.Size.X.Offset, eye.Size.X.Offset * 0.4) })
						table.insert(extra, eye)
					end
				end
				title.Rotation = (math.random() - 0.5) * 10
				title.Position = UDim2.new((math.random() - 0.5) * 0.03, 0, 0.68, 0)
				shake = 0.8
				task.wait(0.04)
			end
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
			slam(feedback, layer, "MUTATION: " .. string.upper(mutation), 0.3, 64, tint, fit)
			local odds = text(layer, "1 IN 1", UDim2.new(1, 0, 0, 60), UDim2.fromScale(0, 0.42), 54, WHITE, 30)
			countUp(feedback, odds, "1 IN ", oneIn(mutationChance(mutation, gate)), 0.9)
			pause(0.9)
		end
		layer:Destroy()
		grade.TintColor, grade.Saturation = WHITE, 0
	end

	-- 5. The burst, and the ghost: snap wide, then push in.
	inward.Rate = 0
	black.BackgroundTransparency = 1
	if not skipped then
		cut("Close")
		caseShake = 0.4
		play(Sound.Riser, 0.8, 1.2)
		pause(0.7)
	end
	skipped = true
	cut("Wide", "Reveal", 6)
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
				Velocity = away * math.random(14, 26) + Vector3.new(0, math.random(6, 14), 0),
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
	feedback.Celebrate(rarity, nil)
	feedback.PlaySound(Sound.Boom, 1, 1)
	feedback.ScreenFlash(0.8, color:Lerp(WHITE, 0.6))
	shake = 0.8 + rank * 0.08
	local outward = emitter(ColorSequence.new(color, WHITE))
	outward.Speed = NumberRange.new(14, 30)
	outward.SpreadAngle = Vector2.new(180, 180)
	outward.Lifetime = NumberRange.new(0.8, 1.8)
	outward.Drag = 2
	outward.Acceleration = Vector3.new(0, -6, 0)
	outward.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.7), NumberSequenceKeypoint.new(1, 0) })
	outward:Emit(100 + rank * 70)
	local aura = emitter(ColorSequence.new(color, WHITE))
	aura.Speed = NumberRange.new(1, 3)
	aura.SpreadAngle = Vector2.new(180, 180)
	aura.Lifetime = NumberRange.new(1.5, 2.5)
	aura.Acceleration = Vector3.new(0, 2, 0)
	aura.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.3, 0.3), NumberSequenceKeypoint.new(1, 0) })
	aura.Rate = 10 + rank * 6
	for i = 0, math.ceil(rank / 2) do
		task.delay(i * 0.18, function()
			if temp.Parent then
				local ring = part(temp, "Shock", Vector3.new(0.1, 2, 2), CFrame.new(STAGE + Vector3.new(0, 0.5, 0)) * CFrame.Angles(0, 0, math.pi / 2), color, Enum.Material.Neon)
				ring.Shape = Enum.PartType.Cylinder
				tween(ring, 1.2, { Size = Vector3.new(0.1, 30 + rank * 6, 30 + rank * 6), Transparency = 1 })
			end
		end)
	end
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
			confetti:Emit(20 + rank * 8)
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
		local born = os.clock()
		local grown = false
		local turn = RunService.RenderStepped:Connect(function()
			local t = os.clock() - born
			-- It pops out a little bigger than it is, then settles.
			if not grown then
				local grow = math.min(1, t / 0.45)
				local pop = 1 + math.sin(grow * math.pi) * 0.15
				ghost:ScaleTo(full * math.max(0.1, grow) * pop)
				grown = grow >= 1
			end
			ghost:PivotTo(CFrame.new(stand) * CFrame.Angles(0, math.rad(180) + math.sin(t * 0.8) * 0.55, 0))
		end)
		table.insert(cleanup, function()
			turn:Disconnect()
		end)
	end
	-- Its name, what it makes, and the odds of this very ghost.
	local name = text(gui, string.upper(tostring(data.type or "")), UDim2.new(1, 0, 0, 96), UDim2.fromScale(0, 0.1), 88, color:Lerp(WHITE, 0.15), 30)
	local line = string.upper(rarity) .. (if mutation ~= "None" then ` · {string.upper(mutation)}` else "") .. (if isNew then " · NEW!" else "")
	local sub = text(gui, line, UDim2.new(1, 0, 0, 50), UDim2.fromScale(0, 0.21), 42, if isNew then GOLD else WHITE, 30)
	local rate = text(gui, if data.rate then Economy.FormatRate(data.rate) else "", UDim2.new(1, 0, 0, 44), UDim2.fromScale(0, 0.27), 38, Color3.fromRGB(115, 239, 80), 30)
	for _, label in { name, sub, rate } do
		local pop = Instance.new("UIScale")
		pop.Scale = 0.2
		pop.Parent = label
		tween(pop, 0.5, { Scale = fit }, Enum.EasingStyle.Back)
	end
	task.wait(0.7)
	local odds = text(gui, "1 IN 1", UDim2.new(1, 0, 0, 50), UDim2.fromScale(0, 0.7), 44, GOLD, 30)
	scaled(odds)
	countUp(feedback, odds, "ONE IN ", oneIn(ghostChance(data)), 1 + rank * 0.15)
	if stored then
		local note = text(gui, "NO ROOM IN YOUR SPACE · SENT TO STORAGE", UDim2.new(1, 0, 0, 40), UDim2.fromScale(0, 0.76), 32, GOLD, 30)
		scaled(note)
	end
	-- It stays until the player is done looking.
	local hint = text(gui, if UserInputService.TouchEnabled then "TAP TO CONTINUE" else "CLICK TO CONTINUE", UDim2.new(1, 0, 0, 36), UDim2.fromScale(0, 0.82), 30, WHITE, 30)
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
