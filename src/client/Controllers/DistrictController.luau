--!strict
-- The district the local player is in, client only: hands its look to AtmosphereController, fills
-- the air around the camera with what drifts there (dust, steam, rising paper, sparks) and runs its
-- coloured storm. The district follows the board: the gate the player is heading through.
-- Nothing here affects gameplay. Design: vault revamp-run-uri.md ("The Holding").

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AtmosphereConfig = (require(Shared:WaitForChild("Config") :: ModuleScript) :: any).Atmosphere
local DistrictLook = require(Shared:WaitForChild("DistrictLook") :: ModuleScript) :: any
local Revamp = require(Shared:WaitForChild("RunRevamp") :: ModuleScript) :: any
local RunUtil = require(Shared:WaitForChild("RunUtil") :: ModuleScript) :: any
local Atmosphere = require(script.Parent:WaitForChild("AtmosphereController") :: ModuleScript) :: any

local FADE_SECONDS = 4
-- The box around the camera that motes are born in.
local AIR_SIZE = Vector3.new(56, 26, 56)

local DistrictController = {}

local tier = 0
local runVersion = 0
local air: Part? = nil
local emitters: { ParticleEmitter } = {}
local flashGrade: ColorCorrectionEffect
local flashLight: PointLight? = nil
local thunders: { Sound } = {}

local function setMotes(motes: { any })
	for _, emitter in emitters do
		emitter.Enabled = false
		task.delay(14, function()
			emitter:Destroy()
		end)
	end
	table.clear(emitters)
	local part = air
	if not part then
		return
	end
	for _, m in motes do
		local emitter = Instance.new("ParticleEmitter")
		emitter.Texture = m.Texture
		emitter.Rate = m.Rate
		emitter.Color = m.Color
		emitter.Size = m.Size
		emitter.Lifetime = m.Lifetime
		emitter.Speed = m.Speed
		emitter.SpreadAngle = Vector2.new(180, 180)
		emitter.Acceleration = m.Acceleration
		emitter.LightEmission = m.LightEmission
		emitter.LightInfluence = if m.LightEmission > 0.5 then 0 else 0.6
		emitter.Transparency = m.Transparency
		emitter.Shape = Enum.ParticleEmitterShape.Box
		emitter.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
		emitter.Orientation = Enum.ParticleOrientation.FacingCamera
		if m.Squash then
			emitter.Squash = m.Squash
		end
		if m.RotSpeed then
			emitter.RotSpeed = m.RotSpeed
			emitter.Rotation = NumberRange.new(0, 360)
		end
		emitter.Parent = part
		table.insert(emitters, emitter)
	end
end

local function ensureAir()
	if air then
		return
	end
	local part = Instance.new("Part")
	part.Name = "DistrictAir"
	part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch = true, false, false, false
	part.Transparency = 1
	part.Size = AIR_SIZE
	part.Parent = workspace.CurrentCamera
	local light = Instance.new("PointLight")
	light.Name = "StormFlash"
	light.Range = 60
	light.Brightness = 0
	light.Shadows = true
	light.Parent = part
	flashLight = light
	air = part
end

-- The district's background: its loops fade in over the old ones, which fade out and go.
local loops: { Sound } = {}
local function setAmbience(ambience: any?, fadeSeconds: number)
	for _, sound in loops do
		local fade = TweenService:Create(sound, TweenInfo.new(math.max(fadeSeconds, 0.5)), { Volume = 0 })
		fade.Completed:Connect(function()
			sound:Destroy()
		end)
		fade:Play()
	end
	table.clear(loops)
	if not ambience then
		return
	end
	for _, loop in ambience.Loops do
		local sound = Instance.new("Sound")
		sound.Name = "DistrictLoop"
		sound.SoundId = loop.Id
		sound.Looped = true
		sound.Volume = 0
		sound.PlaybackSpeed = loop.Speed or 1
		-- Muffled: heard through walls, from another floor (the ward's lobby music).
		if loop.Muffled then
			local eq = Instance.new("EqualizerSoundEffect")
			eq.HighGain, eq.MidGain, eq.LowGain = -30, -8, 0
			eq.Parent = sound
			local reverb = Instance.new("ReverbSoundEffect")
			reverb.DecayTime, reverb.WetLevel, reverb.DryLevel = 2.5, -6, -4
			reverb.Parent = sound
		end
		sound.Parent = SoundService
		sound:Play()
		TweenService:Create(sound, TweenInfo.new(math.max(fadeSeconds, 1.5)), { Volume = loop.Volume }):Play()
		table.insert(loops, sound)
	end
end

-- Now and then a distant clank or a drip, somewhere around the player in the dark.
local function runOneShots()
	local rng = Random.new()
	while true do
		local look = DistrictLook[tier]
		local shots = look and look.Ambience and look.Ambience.OneShots
		if not shots or not air then
			task.wait(2)
			continue
		end
		task.wait(rng:NextNumber(shots.Every[1], shots.Every[2]))
		local current = DistrictLook[tier]
		if current ~= look or not air then
			continue
		end
		local holder = Instance.new("Attachment")
		local angle = rng:NextNumber() * math.pi * 2
		holder.WorldPosition = workspace.CurrentCamera.CFrame.Position + Vector3.new(math.cos(angle) * 30, rng:NextNumber(-6, 10), math.sin(angle) * 30)
		holder.Parent = workspace.Terrain
		local sound = Instance.new("Sound")
		sound.SoundId = shots.Ids[rng:NextInteger(1, #shots.Ids)]
		sound.Volume = shots.Volume * rng:NextNumber(0.6, 1)
		sound.PlaybackSpeed = rng:NextNumber(0.75, 1.05)
		sound.RollOffMinDistance = 10
		sound.RollOffMaxDistance = 90
		sound.Parent = holder
		sound.Ended:Connect(function()
			holder:Destroy()
		end)
		sound:Play()
		task.delay(12, function()
			if holder.Parent then
				holder:Destroy()
			end
		end)
	end
end

local function setTier(newTier: number, fadeSeconds: number)
	if newTier == tier then
		return
	end
	tier = newTier
	local look = DistrictLook[newTier] or DistrictLook[1]
	Atmosphere.SetDistrictLook(look, fadeSeconds)
	setAmbience(if newTier > 0 then look.Ambience else nil, fadeSeconds)
	-- Below district 1 the run is underground: the tarmac outside the terminal's windows would
	-- only cut through the stairwells and halls, so it is hidden here.
	local run = RunUtil.GetMyRun()
	local exterior = run and run:FindFirstChild("Exterior")
	if exterior then
		for _, part in exterior:GetChildren() do
			if part:IsA("BasePart") and part.Name == "Tarmac" then
				part.LocalTransparencyModifier = if newTier >= 2 then 1 else 0
			end
		end
	end
	setMotes(if newTier > 0 then look.Motes else {})
end

-- Cracks in the walls flare with the strike, near the player only.
local function flareCracks(strength: number)
	local camera = workspace.CurrentCamera.CFrame.Position
	for _, light in CollectionService:GetTagged("RiftCrack") do
		local holder = light.Parent
		if light:IsA("PointLight") and holder and holder:IsA("BasePart") and (holder.Position - camera).Magnitude < 90 then
			local base = (light:GetAttribute("BaseBrightness") :: number?) or 1
			light.Brightness = base + strength * 12
			light.Range = 22
			TweenService:Create(light, TweenInfo.new(0.9, Enum.EasingStyle.Quad), { Brightness = base, Range = 12 }):Play()
		end
	end
end

-- One strike: the screen tints to the strike's colour and a light near the player throws it across
-- the room, twice, then thunder rolls in. Deeper districts strike harder and rumble lower.
local function strike(look: any, rng: Random)
	local color = look.Lightning.Colors[rng:NextInteger(1, #look.Lightning.Colors)]
	local strength = look.Lightning.Strength
	flashGrade.TintColor = Color3.new(1, 1, 1):Lerp(color, 0.6)
	local light = flashLight
	if light then
		light.Color = color
	end
	flareCracks(strength)
	for pulse = 1, 2 do
		local power = if pulse == 1 then strength else strength * 0.7
		flashGrade.Enabled = true
		flashGrade.Brightness = power * 0.35
		if light then
			light.Brightness = power * 9
		end
		TweenService:Create(flashGrade, TweenInfo.new(0.22), { Brightness = 0 }):Play()
		if light then
			TweenService:Create(light, TweenInfo.new(0.26), { Brightness = 0 }):Play()
		end
		task.wait(rng:NextNumber(0.1, 0.22))
	end
	task.wait(0.3)
	flashGrade.Enabled = false
	if #thunders > 0 then
		task.wait(rng:NextNumber(0.2, 1.4))
		local sound = thunders[rng:NextInteger(1, #thunders)]
		sound.PlaybackSpeed = 1 - (tier - 1) * 0.07
		sound.Volume = AtmosphereConfig.ThunderVolume * (0.6 + strength)
		sound:Play()
	end
end

-- The main terminal keeps AtmosphereController's rare white storm; from district 2 the storm has
-- its own colour and gets more frequent with depth.
local function runStorm()
	local rng = Random.new()
	while true do
		local look = DistrictLook[tier]
		if tier >= 2 and look then
			local period = look.Lightning.Period
			task.wait(rng:NextNumber(period * 0.5, period * 1.5))
			if tier >= 2 and DistrictLook[tier] == look then
				strike(look, rng)
			end
		else
			task.wait(1)
		end
	end
end

local function watchRun(run: Instance?)
	runVersion += 1
	local mine = runVersion
	if not run then
		setTier(0, 0)
		local part = air
		if part then
			part.Parent = nil
		end
		return
	end
	ensureAir()
	task.spawn(function()
		local exterior = run:WaitForChild("Exterior", 10)
		if exterior then
			local function apply(part: Instance)
				if part:IsA("BasePart") and part.Name == "Tarmac" then
					part.LocalTransparencyModifier = if tier >= 2 then 1 else 0
				end
			end
			exterior.ChildAdded:Connect(apply)
			-- The folder can arrive after the tier was set, already holding its tarmac (ChildAdded
			-- does not fire for those): they were left showing, a black floor across the room.
			for _, part in exterior:GetChildren() do
				apply(part)
			end
		end
	end)
	local state = run:WaitForChild("State", 10)
	if not state or mine ~= runVersion then
		return
	end
	local function refresh(fadeSeconds: number)
		if mine ~= runVersion then
			return
		end
		-- The local player's own depth: in a group, someone behind is still in the sector they are in.
		local viewPlayer = Players.LocalPlayer
		local id = viewPlayer:GetAttribute("SpectateTarget")
		if viewPlayer:GetAttribute("Spectating") == true and typeof(id) == "number" then
			local target = Players:GetPlayerByUserId(id)
			if target and target:GetAttribute("RunId") == viewPlayer:GetAttribute("RunId") then viewPlayer = target end
		end
		local gate = (viewPlayer:GetAttribute("ReachedGate") :: number?) or (state:GetAttribute("Gate") :: number?)
			or (state:GetAttribute("StartGate") :: number?) or 1
		setTier(Revamp.DistrictIndex(gate), fadeSeconds)
	end
	state:GetAttributeChangedSignal("Gate"):Connect(function()
		refresh(FADE_SECONDS)
	end)
	local reached: RBXScriptConnection
	reached = Players.LocalPlayer:GetAttributeChangedSignal("ReachedGate"):Connect(function()
		if mine ~= runVersion then
			reached:Disconnect()
			return
		end
		refresh(FADE_SECONDS)
	end)
	-- Follow the selected teammate's sector without changing the spectator's earned progress.
	task.spawn(function()
		local wasSpectating = false
		while mine == runVersion do
			local spectating = Players.LocalPlayer:GetAttribute("Spectating") == true
			if spectating or wasSpectating then refresh(FADE_SECONDS) end
			wasSpectating = spectating
			task.wait(0.2)
		end
	end)
	-- Arriving: the black screen hides the switch.
	refresh(0)
end

function DistrictController.Start()
	flashGrade = Instance.new("ColorCorrectionEffect")
	flashGrade.Name = "StormFlash"
	flashGrade.Enabled = false
	flashGrade.Parent = Lighting
	for i, id in AtmosphereConfig.ThunderSoundIds do
		local sound = Instance.new("Sound")
		sound.Name = `DistrictThunder{i}`
		sound.SoundId = id
		sound.Parent = SoundService
		thunders[i] = sound
	end
	RunUtil.WatchMyRun(watchRun)
	RunService.RenderStepped:Connect(function()
		local part = air
		if part and tier > 0 then
			if part.Parent ~= workspace.CurrentCamera then
				part.Parent = workspace.CurrentCamera
			end
			part.CFrame = CFrame.new(workspace.CurrentCamera.CFrame.Position)
		end
	end)
	task.spawn(runStorm)
	task.spawn(runOneShots)
	-- Emergency beacons breathe; each at its own speed so a pair never quite syncs.
	task.spawn(function()
		while true do
			local now = os.clock()
			for _, light in CollectionService:GetTagged("DistrictPulse") do
				if light:IsA("Light") then
					local base = (light:GetAttribute("BaseBrightness") :: number?) or 1
					local speed = (light:GetAttribute("PulseSpeed") :: number?) or 2
					light.Brightness = base * (0.25 + 0.75 * math.abs(math.sin(now * speed)))
				end
			end
			task.wait(0.05)
		end
	end)
end

return DistrictController
