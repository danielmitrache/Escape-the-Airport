--!strict
-- Ambience, client only: neon flicker, rain and thunder. Nothing here affects gameplay.
-- Panels and strikes are derived from positions and server time, so every client sees the same thing.

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = (require(Shared:WaitForChild("Config") :: ModuleScript) :: any).Atmosphere

local LIGHT_TAG = "CeilingLight"
local WINDOW_TAG = "RainWindow"
local LIGHT_WAIT_SECONDS = 5
local DEAD_COLOR = Color3.fromRGB(70, 74, 74)
local FLASH_COLOR = Color3.fromRGB(150, 165, 200)

type Flicker = {
	panel: BasePart,
	light: SurfaceLight,
	material: Enum.Material,
	color: Color3,
	rng: Random,
	nextChange: number,
	stepsLeft: number,
}

local AtmosphereController = {}

local flickers: { [BasePart]: Flicker } = {}
local windows: { [BasePart]: boolean } = {}
local baseOutdoorAmbient: Color3

local function setPanelLit(panel: BasePart, light: SurfaceLight, material: Enum.Material, color: Color3, lit: boolean)
	light.Enabled = lit
	panel.Material = if lit then material else Enum.Material.SmoothPlastic
	panel.Color = if lit then color else DEAD_COLOR
end

local function randomFromPosition(position: Vector3): Random
	local x = math.floor(position.X * 10 + 0.5)
	local y = math.floor(position.Y * 10 + 0.5)
	local z = math.floor(position.Z * 10 + 0.5)
	return Random.new((x * 73856 + y * 19349 + z * 83492) % 2147483647)
end

local function registerPanel(panel: BasePart)
	local light = panel:WaitForChild("Light", LIGHT_WAIT_SECONDS) :: SurfaceLight?
	if not light or not panel:IsDescendantOf(workspace) then
		return
	end
	local rng = randomFromPosition(panel.Position)
	local roll = rng:NextNumber()
	if roll < Config.DeadChance then
		setPanelLit(panel, light, panel.Material, panel.Color, false)
	elseif roll < Config.DeadChance + Config.FlickerChance then
		flickers[panel] = {
			panel = panel,
			light = light,
			material = panel.Material,
			color = panel.Color,
			rng = rng,
			nextChange = os.clock() + rng:NextNumber(0, Config.FlickerRestMax),
			stepsLeft = 0,
		}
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
	local lit = flicker.stepsLeft % 2 == 0
	setPanelLit(flicker.panel, flicker.light, flicker.material, flicker.color, lit)
	if flicker.stepsLeft == 0 then
		flicker.nextChange = now + rng:NextNumber(Config.FlickerRestMin, Config.FlickerRestMax)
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

local function makeGlobalSound(name: string, soundId: string, volume: number, looped: boolean): Sound
	local sound = Instance.new("Sound")
	sound.Name = name
	sound.SoundId = soundId
	sound.Volume = volume
	sound.Looped = looped
	sound.Parent = SoundService
	return sound
end

local function setWindowFlash(on: boolean)
	for window in windows do
		local light = window:FindFirstChild("LightningLight") :: SurfaceLight?
		if light then
			light.Enabled = on
		end
	end
	Lighting.OutdoorAmbient = if on then FLASH_COLOR else baseOutdoorAmbient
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

function AtmosphereController.Start()
	baseOutdoorAmbient = Lighting.OutdoorAmbient

	watchTag(LIGHT_TAG, registerPanel, function(panel: BasePart)
		flickers[panel] = nil
	end)
	watchTag(WINDOW_TAG, registerWindow, function(window: BasePart)
		windows[window] = nil
	end)

	makeGlobalSound("RainBackground", Config.RainSoundId, Config.RainBackgroundVolume, true):Play()
	makeGlobalSound("NeonBuzz", Config.BuzzSoundId, Config.BuzzVolume, true):Play()

	local thunders: { Sound } = {}
	for i, soundId in Config.ThunderSoundIds do
		thunders[i] = makeGlobalSound(`Thunder{i}`, soundId, Config.ThunderVolume, false)
	end
	task.spawn(runThunder, thunders)

	task.spawn(function()
		while true do
			task.wait(Config.FlickerTick)
			local now = os.clock()
			for _, flicker in flickers do
				stepFlicker(flicker, now)
			end
		end
	end)
end

return AtmosphereController
