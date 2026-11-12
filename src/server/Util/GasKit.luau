--!strict
-- The ward's purge gas, as parts: ceiling vents with a downward jet and a room-filling fog volume.
-- Shared by PurgeService (rooms) and the Sealed Lab wing (Rooms/SealedLab, LabService). Everything
-- is built switched off; turning the emitters on (and playing the sounds) is the purge.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = (require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config") :: ModuleScript) :: any).Purge

local GasKit = {}

-- A dull grey-ochre, dark enough to vanish into an unlit room: the flashlight finds it. (A pale green
-- read as "underwater", which Daniel already rejected for the fog.)
GasKit.Color = Color3.fromRGB(140, 136, 114)
local STEEL = Color3.fromRGB(86, 96, 100)
local SMOKE = "rbxasset://textures/particles/smoke_main.dds"

local function part(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material): Part
	local p = Instance.new("Part")
	p.Name, p.Size, p.CFrame, p.Color, p.Material = name, size, cf, color, material
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

-- A ceiling vent at `at` (its face, pointing down): grille, slats, collar, a hazard stripe, and a
-- jet emitter named "Jet" pointing down.
function GasKit.Vent(folder: Instance, at: CFrame): BasePart
	local grille = part(folder, "PurgeVent", Vector3.new(3.2, 0.3, 3.2), at, STEEL, Enum.Material.DiamondPlate)
	part(folder, "VentCollar", Vector3.new(3.8, 0.2, 3.8), at * CFrame.new(0, 0.2, 0), Color3.fromRGB(60, 66, 70), Enum.Material.Metal)
	for i = -2, 2 do
		part(folder, "VentSlat", Vector3.new(0.12, 0.25, 2.8), at * CFrame.new(i * 0.55, -0.2, 0), Color3.fromRGB(30, 34, 36), Enum.Material.Metal)
	end
	part(folder, "VentStripe", Vector3.new(3.9, 0.05, 0.25), at * CFrame.new(0, -0.18, 1.75), Color3.fromRGB(240, 196, 60), Enum.Material.SmoothPlastic)
	local nozzle = Instance.new("Attachment")
	nozzle.Name = "Nozzle"
	nozzle.CFrame = CFrame.new(0, -0.3, 0) * CFrame.Angles(math.pi, 0, 0) -- emits along its +Y: down
	nozzle.Parent = grille
	local jet = Instance.new("ParticleEmitter")
	jet.Name = "Jet"
	jet.Texture = SMOKE
	jet.Color = ColorSequence.new(GasKit.Color)
	jet.LightInfluence = 1
	jet.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.5), NumberSequenceKeypoint.new(1, 9) })
	jet.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.3),
		NumberSequenceKeypoint.new(0.7, 0.5),
		NumberSequenceKeypoint.new(1, 1),
	})
	jet.Lifetime = NumberRange.new(1.6, 2.4)
	jet.Speed = NumberRange.new(9, 14)
	jet.Drag = 2.5
	jet.SpreadAngle = Vector2.new(22, 22)
	jet.EmissionDirection = Enum.NormalId.Top
	jet.RotSpeed = NumberRange.new(-40, 40)
	jet.Rate = 28
	jet.Enabled = false
	jet.Parent = nozzle
	return grille
end

-- The fog itself: big, slow, light-dependent puffs born anywhere in a box (centre `cf`, `size`). Lit
-- only by the flashlight once the place is dark, so it reads as a wall of grey in front of the beam.
-- Its hiss ("PurgeHiss") reaches about the box's length.
function GasKit.Fog(folder: Instance, cf: CFrame, size: Vector3): BasePart
	local volume = part(folder, "PurgeFog", size, cf, GasKit.Color, Enum.Material.SmoothPlastic)
	volume.Transparency = 1
	local fog = Instance.new("ParticleEmitter")
	fog.Name = "Fog"
	fog.Texture = SMOKE
	fog.Color = ColorSequence.new(GasKit.Color)
	fog.LightInfluence = 1
	fog.Shape = Enum.ParticleEmitterShape.Box
	fog.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	fog.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 11), NumberSequenceKeypoint.new(1, 17) })
	fog.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.15, Config.FogTransparency),
		NumberSequenceKeypoint.new(0.85, Config.FogTransparency),
		NumberSequenceKeypoint.new(1, 1),
	})
	fog.Lifetime = NumberRange.new(9, 13)
	fog.Speed = NumberRange.new(0.2, 0.7)
	fog.SpreadAngle = Vector2.new(180, 180)
	fog.RotSpeed = NumberRange.new(-8, 8)
	fog.Rotation = NumberRange.new(0, 360)
	fog.Rate = math.clamp(size.X * size.Y * size.Z / Config.FogVolumePerParticle, 10, Config.FogMaxRate)
	fog:SetAttribute("FullRate", fog.Rate)
	fog.Enabled = false
	fog.Parent = volume
	local hiss = Instance.new("Sound")
	hiss.Name = "PurgeHiss"
	hiss.SoundId = Config.LoopSoundId
	hiss.Looped, hiss.Volume = true, Config.LoopVolume
	hiss.RollOffMinDistance, hiss.RollOffMaxDistance = 12, math.max(size.X, size.Z)
	hiss.Parent = volume
	return volume
end

-- The burst you hear when the vents open (played by whoever starts the purge).
function GasKit.Burst(parent: Instance): Sound
	local burst = Instance.new("Sound")
	burst.Name = "PurgeBurst"
	burst.SoundId = Config.BurstSoundId
	burst.Volume, burst.RollOffMinDistance, burst.RollOffMaxDistance = Config.BurstVolume, 20, 160
	burst.Parent = parent
	return burst
end

-- Switches a gas folder on: every emitter starts and every sound plays; the jets ease off after
-- Config.JetSeconds while the fog stays.
function GasKit.Start(folder: Instance)
	for _, d in folder:GetDescendants() do
		if d:IsA("ParticleEmitter") then
			d.Enabled = true
		elseif d:IsA("Sound") then
			d:Play()
		end
	end
	task.delay(Config.JetSeconds, function()
		for _, d in folder:GetDescendants() do
			if d:IsA("ParticleEmitter") and d.Name == "Jet" then
				d.Rate = Config.JetIdleRate
			end
		end
	end)
end

return GasKit
