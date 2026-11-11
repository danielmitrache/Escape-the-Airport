--!strict
-- Ambience, client only: neon flicker, rain and thunder. Nothing here affects gameplay.
-- Panels and strikes are derived from positions and server time, so every client sees the same thing.

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = (require(Shared:WaitForChild("Config") :: ModuleScript) :: any).Atmosphere
local HangarConfig = (require(Shared:WaitForChild("Config") :: ModuleScript) :: any).Hangar
local Perks = require(Shared:WaitForChild("Perks") :: ModuleScript) :: any

-- NIGHT VISION GOGGLES: where it would go black, a dim green world instead, graded green.
local NIGHT_AMBIENT = Color3.fromRGB(95, 160, 95)
local NIGHT_BRIGHTNESS = 1.2
local nightGrade: ColorCorrectionEffect? = nil
local function setNightVision(on: boolean, fadeSeconds: number)
	if not nightGrade then
		local effect = Instance.new("ColorCorrectionEffect")
		effect.Name = "NightVision"
		effect.TintColor = Color3.fromRGB(150, 255, 150)
		effect.Saturation = -0.6
		effect.Contrast = 0.15
		effect.Brightness = 0.05
		effect.Enabled = false
		effect.Parent = game:GetService("Lighting")
		nightGrade = effect
	end
	local effect = nightGrade :: ColorCorrectionEffect
	if effect.Enabled ~= on then
		effect.Enabled = on
	end
end
local RunUtil = require(Shared:WaitForChild("RunUtil") :: ModuleScript) :: any
local DistrictLook = require(Shared:WaitForChild("DistrictLook") :: ModuleScript) :: any

local LIGHT_TAG = "CeilingLight"
local WINDOW_TAG = "RainWindow"
local WING_LAMP_TAG = "WingLamp"
local LIGHT_WAIT_SECONDS = 5
local BLACK = Color3.new(0, 0, 0)
local DEAD_COLOR = Color3.fromRGB(70, 74, 74)

type Panel = {
	panel: BasePart,
	light: Light,
	material: Enum.Material,
	color: Color3,
	lit: boolean,
	-- The neon still looks on, but the light it casts is off.
	suppressed: boolean,
	-- Off until the first room of a new run powers up.
	held: boolean,
}

type Bounds = { center: CFrame, half: Vector3 }

type Flicker = {
	panel: Panel,
	rng: Random,
	restMin: number,
	restMax: number,
	nextChange: number,
	stepsLeft: number,
}

local AtmosphereController = {}

-- Panels that work; the ones that were dead from the start are not in here.
local panels: { [BasePart]: Panel } = {}
local flickers: { [BasePart]: Flicker } = {}
local windows: { [BasePart]: boolean } = {}
local darkRooms: { [Instance]: Bounds } = {}
local currentDarkRoom: Bounds? = nil
local baseBrightness: number
local baseAmbient: Color3
local baseOutdoorAmbient: Color3
local baseAtmosphere = { density = 0, haze = 0 }
local baseGrading = { saturation = 0, contrast = 0, tint = Color3.new(1, 1, 1) }
local currentLook = DistrictLook[1]
local globalSounds: { Sound } = {}
-- The first room of the local player's new run, kept dark until it powers up.
local heldRoom: Instance? = nil
-- No run: the player is in the hangar.
local inHangar = true
local stutterRng = Random.new()
local waveActive = false
local warningStart: number? = nil
local warningSeconds = 1
local warningRng = Random.new()

local function applyPanel(panel: Panel)
	local on = panel.lit and not waveActive and not panel.held
	panel.light.Enabled = on and not panel.suppressed
	panel.panel.Material = if on then panel.material else Enum.Material.SmoothPlastic
	panel.panel.Color = if on then panel.color else DEAD_COLOR
end

local function setPanelSuppressed(panel: Panel, suppressed: boolean)
	panel.suppressed = suppressed
	applyPanel(panel)
end

local function setPanelLit(panel: Panel, lit: boolean)
	panel.lit = lit
	applyPanel(panel)
end

local function getRoom(part: BasePart): Instance?
	local current: Instance? = part
	while current and current.Parent and current.Parent.Name ~= "Rooms" do
		current = current.Parent
	end
	return if current and current.Parent then current else nil
end

local function randomFromPosition(position: Vector3): Random
	local x = math.floor(position.X * 10 + 0.5)
	local y = math.floor(position.Y * 10 + 0.5)
	local z = math.floor(position.Z * 10 + 0.5)
	return Random.new((x * 73856 + y * 19349 + z * 83492) % 2147483647)
end

local function distanceToBox(bounds: Bounds, position: Vector3): number
	local offset = bounds.center:PointToObjectSpace(position)
	return Vector3.new(
		math.max(math.abs(offset.X) - bounds.half.X, 0),
		math.max(math.abs(offset.Y) - bounds.half.Y, 0),
		math.max(math.abs(offset.Z) - bounds.half.Z, 0)
	).Magnitude
end

-- Panel light passes through walls, so it has to stop while the player stands in a dark room nearby.
local function isLeakingIntoCurrentRoom(part: BasePart): boolean
	return currentDarkRoom ~= nil and distanceToBox(currentDarkRoom, part.Position) <= Config.DarkLeakDistance
end

local function registerPanel(part: BasePart)
	local light = part:WaitForChild("Light", LIGHT_WAIT_SECONDS) :: SurfaceLight?
	if not light or not part:IsDescendantOf(workspace) then
		return
	end
	local panel: Panel = {
		panel = part,
		light = light,
		material = part.Material,
		color = part.Color,
		lit = true,
		suppressed = false,
		held = heldRoom ~= nil and part:IsDescendantOf(heldRoom),
	}
	local rng = randomFromPosition(part.Position)
	local roll = rng:NextNumber()
	local room = getRoom(part)
	if roll < Config.DeadChance or (room and room:GetAttribute("Dark") == true) then
		setPanelLit(panel, false)
		return
	end
	panels[part] = panel
	setPanelSuppressed(panel, isLeakingIntoCurrentRoom(part))
	if roll < Config.DeadChance + Config.FlickerChance then
		flickers[part] = {
			panel = panel,
			rng = rng,
			restMin = Config.FlickerRestMin,
			restMax = Config.FlickerRestMax,
			nextChange = os.clock() + rng:NextNumber(0, Config.FlickerRestMax),
			stepsLeft = 0,
		}
	end
end

-- The lamp over a wing's door always flickers, to draw the eye. It isn't a ceiling panel,
-- so power cuts and the announcement's warning leave it alone.
local function registerWingLamp(part: BasePart)
	local light = part:WaitForChild("Light", LIGHT_WAIT_SECONDS) :: Light?
	if not light or not part:IsDescendantOf(workspace) then
		return
	end
	flickers[part] = {
		panel = {
			panel = part,
			light = light,
			material = part.Material,
			color = part.Color,
			lit = true,
			suppressed = false,
		},
		rng = randomFromPosition(part.Position),
		restMin = Config.WingLampRestMin,
		restMax = Config.WingLampRestMax,
		nextChange = os.clock() + Config.WingLampRestMin,
		stepsLeft = 0,
	}
end

local function markDark(room: Instance)
	if darkRooms[room] then
		return
	end
	local center, size = (room :: Model):GetBoundingBox()
	darkRooms[room] = { center = center, half = size / 2 }
end

local function cutPower(room: Instance)
	local roomPanels: { Panel } = {}
	for part, panel in panels do
		if part:IsDescendantOf(room) then
			flickers[part] = nil
			panels[part] = nil
			table.insert(roomPanels, panel)
		end
	end

	local sound = Instance.new("Sound")
	sound.Name = "PowerCut"
	sound.SoundId = Config.PowerCutSoundId
	sound.Volume = Config.PowerCutVolume
	sound.Parent = (room :: Model).PrimaryPart

	-- The further into the run, the quicker: late rooms just go dark as the door opens.
	local index = (room:GetAttribute("RoomIndex") :: number?) or Config.PowerCutFullRoom
	local progress = (index - Config.PowerCutFullRoom) / (Config.PowerCutInstantRoom - Config.PowerCutFullRoom)
	local remaining = 1 - math.clamp(progress, 0, 1)

	-- Uneven steps, scaled so that together they last the chosen time.
	local steps: { number } = {}
	local totalWeight = 0
	if remaining > 0 then
		for i = 1, math.ceil(Config.PowerCutStutters * remaining) * 2 do
			steps[i] = stutterRng:NextNumber(0.5, 1.5)
			totalWeight += steps[i]
		end
	end
	local seconds = stutterRng:NextNumber(Config.PowerCutSecondsMin, Config.PowerCutSecondsMax) * remaining
	local secondsPerWeight = if totalWeight > 0 then seconds / totalWeight else 0

	-- Even count, so the stutter ends on a lit step right before the final cut.
	for step, weight in steps do
		for _, panel in roomPanels do
			setPanelLit(panel, step % 2 == 0)
		end
		task.wait(weight * secondsPerWeight)
	end
	sound:Play()
	for _, panel in roomPanels do
		setPanelLit(panel, false)
	end
	markDark(room)
end

local function watchRoom(room: Instance)
	if room:GetAttribute("Dark") == true then
		markDark(room)
	end
	room:GetAttributeChangedSignal("Dark"):Connect(function()
		if room:GetAttribute("Dark") == true then
			cutPower(room)
		end
	end)
end

-- Ambient light is global, so it only goes black during a wave or for a client whose player stands in a dark room.
-- In the hangar it is the hangar's warm profile instead, and nothing there goes dark.
local function applyLighting(fadeSeconds: number)
	if inHangar then
		setNightVision(false, fadeSeconds)
		TweenService:Create(Lighting, TweenInfo.new(fadeSeconds), {
			Ambient = HangarConfig.Lighting.Ambient,
			OutdoorAmbient = HangarConfig.Lighting.OutdoorAmbient,
			Brightness = HangarConfig.Lighting.Brightness,
		}):Play()
		return
	end
	local black = waveActive or currentDarkRoom ~= nil
	local night = black and Perks.Has(Players.LocalPlayer, "NightVision")
	setNightVision(night, fadeSeconds)
	-- In the dark the haze goes black too: left its colour, unlit rooms read as a flat grey screen.
	local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
	if atmosphere then
		local dark = black and not night
		TweenService:Create(atmosphere, TweenInfo.new(fadeSeconds), {
			Color = if dark then BLACK else currentLook.AtmosphereColor,
			Decay = if dark then BLACK else currentLook.Decay,
		}):Play()
	end
	TweenService:Create(Lighting, TweenInfo.new(fadeSeconds), {
		Ambient = if night then NIGHT_AMBIENT elseif black then BLACK else baseAmbient,
		OutdoorAmbient = if night then NIGHT_AMBIENT elseif black then BLACK else baseOutdoorAmbient,
		Brightness = if night then NIGHT_BRIGHTNESS elseif black then 0 else baseBrightness,
	}):Play()
end

-- Hangar or airport: haze, colour grading and the storm's loudness follow where the player is.
-- In the airport they follow the current district's look (DistrictLook), faded over fadeSeconds.
local function applyLocation(fadeSeconds: number?)
	local seconds = fadeSeconds or 0
	local profile = HangarConfig.Lighting
	local airport = DistrictLook[1]
	local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
	if atmosphere then
		local look = if inHangar then airport else currentLook
		TweenService:Create(atmosphere, TweenInfo.new(seconds), {
			Density = if inHangar then profile.AtmosphereDensity else baseAtmosphere.density,
			Haze = if inHangar then profile.AtmosphereHaze else baseAtmosphere.haze,
			Color = look.AtmosphereColor,
			Decay = look.Decay,
			Offset = look.Offset,
			Glare = look.Glare,
		}):Play()
	end
	local grading = Lighting:FindFirstChild("ColorCorrection") :: ColorCorrectionEffect?
	if grading then
		TweenService:Create(grading, TweenInfo.new(seconds), {
			Saturation = if inHangar then profile.Saturation else baseGrading.saturation,
			Contrast = if inHangar then profile.Contrast else baseGrading.contrast,
			TintColor = if inHangar then profile.TintColor else baseGrading.tint,
		}):Play()
	end
	local bloom = Lighting:FindFirstChildOfClass("BloomEffect")
	if bloom then
		bloom.Intensity = if inHangar then airport.BloomIntensity else currentLook.BloomIntensity
	end
	for _, sound in globalSounds do
		local volume = sound:GetAttribute("BaseVolume") :: number
		if sound.Name == "NeonBuzz" then
			sound.Volume = if inHangar then 0 else volume
		elseif sound.Name == "RainBackground" then
			sound.Volume = if inHangar then HangarConfig.RainVolume else volume * (currentLook.Rain or 1)
		else
			sound.Volume = if inHangar then HangarConfig.ThunderVolume else volume * (currentLook.Rain or 1)
		end
	end
	applyLighting(seconds)
end

local function updateDarkness()
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end

	local found: Bounds? = nil
	for room, bounds in darkRooms do
		-- A run that ended took its rooms with it.
		if not room:IsDescendantOf(workspace) then
			darkRooms[room] = nil
			continue
		end
		if distanceToBox(bounds, root.Position) == 0 then
			found = bounds
			break
		end
	end
	local inside = found ~= nil or waveActive

	local glow = root:FindFirstChild("DarkGlow") :: PointLight?
	if not glow then
		local newGlow = Instance.new("PointLight")
		newGlow.Name = "DarkGlow"
		newGlow.Range = Config.DarkGlowRange
		newGlow.Brightness = Config.DarkGlowBrightness
		newGlow.Color = Config.DarkGlowColor
		newGlow.Shadows = false
		newGlow.Enabled = inside
		newGlow.Parent = root
	elseif glow.Enabled ~= inside then
		glow.Enabled = inside
	end

	if found == currentDarkRoom then
		return
	end
	currentDarkRoom = found
	for part, panel in panels do
		setPanelSuppressed(panel, isLeakingIntoCurrentRoom(part))
	end
	applyLighting(Config.DarkFadeSeconds)
end

-- The announcement's warning: panels stutter more and more often until the wave.
local function stepWarning(now: number)
	if not warningStart then
		return
	end
	local progress = math.clamp((now - warningStart) / warningSeconds, 0, 1)
	local chance = Config.WarningFlickerMin + (Config.WarningFlickerMax - Config.WarningFlickerMin) * progress
	for _, panel in panels do
		if panel.lit then
			if warningRng:NextNumber() < chance then
				setPanelLit(panel, false)
			end
		elseif warningRng:NextNumber() < Config.WarningRecoverChance then
			setPanelLit(panel, true)
		end
	end
end

local function stepFlicker(flicker: Flicker, now: number)
	if now < flicker.nextChange then
		return
	end
	local rng = flicker.rng
	if flicker.stepsLeft == 0 then
		-- Even count, so a burst always ends with the panel lit.
		flicker.stepsLeft = rng:NextInteger(Config.FlickerBurstMin, Config.FlickerBurstMax) * 2
	end
	flicker.stepsLeft -= 1
	setPanelLit(flicker.panel, flicker.stepsLeft % 2 == 0)
	if flicker.stepsLeft == 0 then
		flicker.nextChange = now + rng:NextNumber(flicker.restMin, flicker.restMax)
	else
		flicker.nextChange = now + rng:NextNumber(Config.FlickerStepMin, Config.FlickerStepMax)
	end
end

local function registerWindow(window: BasePart)
	windows[window] = true

	local sound = Instance.new("Sound")
	sound.Name = "Rain"
	sound.SoundId = Config.RainSoundId
	sound.Looped = true
	sound.Volume = Config.RainWindowVolume
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.RollOffMinDistance = Config.RainWindowRollOffMin
	sound.RollOffMaxDistance = Config.RainWindowRollOffMax
	sound.Parent = window
	sound:Play()

	local rain = Instance.new("ParticleEmitter")
	rain.Name = "Rain"
	rain.Rate = Config.RainParticleRate
	rain.Lifetime = NumberRange.new(0.3, 0.7)
	rain.Speed = NumberRange.new(18, 28)
	rain.EmissionDirection = Enum.NormalId.Bottom
	-- Squash stretches along the particle's up axis, so it has to stay world-up to read as rain.
	rain.Orientation = Enum.ParticleOrientation.FacingCameraWorldUp
	rain.Size = NumberSequence.new(0.28)
	rain.Squash = NumberSequence.new(6)
	rain.Transparency = NumberSequence.new(0.2)
	rain.Color = ColorSequence.new(Color3.fromRGB(190, 205, 220))
	rain.LightInfluence = 0
	rain.LightEmission = 0.2
	-- Keeps the streaks in front of the glass they spawn inside.
	rain.ZOffset = 0.5
	rain.Parent = window
end

-- Arriving in a run: the first room stays dark behind the black screen, then its lights come on
-- with a clunk and a hum, each panel stuttering a little before it holds.
local function powerUp(run: Instance)
	local rooms = run:WaitForChild("Rooms", 5)
	local first = rooms and rooms:WaitForChild("Room_1", 5)
	if not first then
		return
	end
	heldRoom = first
	for _, panel in panels do
		if panel.panel:IsDescendantOf(first) then
			panel.held = true
			applyPanel(panel)
		end
	end
	local player = Players.LocalPlayer
	local deadline = os.clock() + 5
	while player:GetAttribute("ExitBlackout") == true and os.clock() < deadline do
		task.wait(0.05)
	end
	task.wait(Config.PowerUpDelay)
	if heldRoom ~= first then
		return
	end
	heldRoom = nil
	for _, id in Config.PowerUpSoundIds do
		local sound = Instance.new("Sound")
		sound.SoundId = id
		sound.Volume = Config.PowerUpVolume
		sound.Parent = SoundService
		sound.Ended:Connect(function()
			sound:Destroy()
		end)
		sound:Play()
	end
	local rng = Random.new()
	for _, panel in panels do
		if panel.held then
			task.spawn(function()
				task.wait(rng:NextNumber(0, Config.PowerUpSpread))
				for _ = 1, rng:NextInteger(1, 2) do
					panel.held = false
					applyPanel(panel)
					task.wait(rng:NextNumber(0.04, 0.1))
					panel.held = true
					applyPanel(panel)
					task.wait(rng:NextNumber(0.05, 0.15))
				end
				panel.held = false
				applyPanel(panel)
			end)
		end
	end
end

local function makeGlobalSound(name: string, soundId: string, volume: number, looped: boolean): Sound
	local sound = Instance.new("Sound")
	sound.Name = name
	sound.SoundId = soundId
	sound.Volume = volume
	sound.Looped = looped
	sound:SetAttribute("BaseVolume", volume)
	sound.Parent = SoundService
	table.insert(globalSounds, sound)
	return sound
end

local function setWindowFlash(on: boolean)
	for window in windows do
		local light = window:FindFirstChild("LightningLight") :: SurfaceLight?
		if light then
			light.Enabled = on and not waveActive
		end
	end
end

local function flash()
	setWindowFlash(true)
	task.wait(0.08)
	setWindowFlash(false)
	task.wait(0.1)
	setWindowFlash(true)
	task.wait(0.16)
	setWindowFlash(false)
end

local function runThunder(thunders: { Sound })
	local period: number = Config.ThunderPeriod
	local bucket = math.floor(workspace:GetServerTimeNow() / period)
	while true do
		local rng = Random.new(bucket)
		local untilStrike = (bucket + rng:NextNumber()) * period - workspace:GetServerTimeNow()
		-- This period's strike may already have passed when the client joins.
		if untilStrike > 0 then
			task.wait(untilStrike)
			task.spawn(flash)
			task.wait(rng:NextNumber(Config.ThunderDelayMin, Config.ThunderDelayMax))
			thunders[rng:NextInteger(1, #thunders)]:Play()
		end
		bucket += 1
	end
end

local function watchTag(tag: string, register: (part: BasePart) -> (), unregister: (part: BasePart) -> ())
	local function added(instance: Instance)
		if instance:IsA("BasePart") then
			task.spawn(register, instance)
		end
	end
	CollectionService:GetInstanceAddedSignal(tag):Connect(added)
	CollectionService:GetInstanceRemovedSignal(tag):Connect(function(instance: Instance)
		if instance:IsA("BasePart") then
			unregister(instance)
		end
	end)
	for _, instance in CollectionService:GetTagged(tag) do
		added(instance)
	end
end

function AtmosphereController.SetWarning(on: boolean, seconds: number)
	warningStart = if on then os.clock() else nil
	warningSeconds = seconds
	if not on then
		for _, panel in panels do
			setPanelLit(panel, true)
		end
	end
end

function AtmosphereController.SetWave(on: boolean, fadeSeconds: number)
	waveActive = on
	for _, panel in panels do
		applyPanel(panel)
	end
	applyLighting(fadeSeconds)
end

-- The district the local player is in (DistrictController): its light, haze and grading become the
-- airport's resting values, which dark rooms and the announcement's wave still override.
function AtmosphereController.SetDistrictLook(look: any, fadeSeconds: number)
	currentLook = look
	baseBrightness, baseAmbient, baseOutdoorAmbient = look.Brightness, look.Ambient, look.OutdoorAmbient
	baseAtmosphere = { density = look.Density, haze = look.Haze }
	baseGrading = { saturation = look.Saturation, contrast = look.Contrast, tint = look.Tint }
	for window in windows do
		local light = window:FindFirstChild("LightningLight") :: SurfaceLight?
		if light then
			light.Color = look.Lightning.Colors[1]
		end
	end
	if not inHangar then
		applyLocation(fadeSeconds)
	end
end

function AtmosphereController.Start()
	-- NIGHT VISION bought (or granted) while already in the dark takes effect at once.
	Players.LocalPlayer:GetAttributeChangedSignal("Pass_NightVision"):Connect(function()
		applyLighting(0.3)
	end)
	baseBrightness = Lighting.Brightness
	baseAmbient = Lighting.Ambient
	baseOutdoorAmbient = Lighting.OutdoorAmbient
	local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
	if atmosphere then
		baseAtmosphere = { density = atmosphere.Density, haze = atmosphere.Haze }
	end
	local grading = Lighting:FindFirstChildOfClass("ColorCorrectionEffect")
	if grading then
		baseGrading = { saturation = grading.Saturation, contrast = grading.Contrast, tint = grading.TintColor }
	end

	-- Every run's rooms; a whole run going away is caught in updateDarkness.
	RunUtil.WatchRunChild("Rooms", function(roomsFolder: Instance)
		roomsFolder.ChildAdded:Connect(watchRoom)
		roomsFolder.ChildRemoved:Connect(function(room: Instance)
			darkRooms[room] = nil
		end)
		for _, room in roomsFolder:GetChildren() do
			watchRoom(room)
		end
	end)

	-- Dark wings are always dark. The server gives their bounds, as their parts arrive later.
	local function watchWing(wing: Instance)
		local center = wing:GetAttribute("BoundsCenter") :: Vector3?
		local size = wing:GetAttribute("BoundsSize") :: Vector3?
		if center and size then
			darkRooms[wing] = { center = CFrame.new(center), half = size / 2 }
		end
	end
	RunUtil.WatchRunChild("Wings", function(wingsFolder: Instance)
		wingsFolder.ChildAdded:Connect(watchWing)
		wingsFolder.ChildRemoved:Connect(function(wing: Instance)
			darkRooms[wing] = nil
		end)
		for _, wing in wingsFolder:GetChildren() do
			watchWing(wing)
		end
	end)

	task.spawn(function()
		while true do
			task.wait(Config.DarkCheckInterval)
			updateDarkness()
		end
	end)

	watchTag(LIGHT_TAG, registerPanel, function(panel: BasePart)
		panels[panel] = nil
		flickers[panel] = nil
	end)
	watchTag(WINDOW_TAG, registerWindow, function(window: BasePart)
		windows[window] = nil
	end)
	watchTag(WING_LAMP_TAG, registerWingLamp, function(lamp: BasePart)
		flickers[lamp] = nil
	end)

	makeGlobalSound("RainBackground", Config.RainSoundId, Config.RainBackgroundVolume, true):Play()
	makeGlobalSound("NeonBuzz", Config.BuzzSoundId, Config.BuzzVolume, true):Play()

	local thunders: { Sound } = {}
	for i, soundId in Config.ThunderSoundIds do
		thunders[i] = makeGlobalSound(`Thunder{i}`, soundId, Config.ThunderVolume, false)
	end
	task.spawn(runThunder, thunders)

	RunUtil.WatchMyRun(function(run: Instance?)
		local fromHangar = inHangar
		inHangar = run == nil
		applyLocation()
		if run and fromHangar then
			task.spawn(powerUp, run)
		end
	end)

	task.spawn(function()
		while true do
			task.wait(Config.FlickerTick)
			local now = os.clock()
			for _, flicker in flickers do
				stepFlicker(flicker, now)
			end
			stepWarning(now)
		end
	end)
end

return AtmosphereController
