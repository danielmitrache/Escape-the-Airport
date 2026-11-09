--!strict
-- Native, soft VFX. No translucent body shells or additional collision geometry.
local Aura = {}
local WHITE = Color3.new(1, 1, 1)
local function fade(a: number, b: number): NumberSequence
	return NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.18, a), NumberSequenceKeypoint.new(0.65, b), NumberSequenceKeypoint.new(1, 1) })
end

function Aura.Build(model: Model, rank: number, glow: Color3)
	local root = model.PrimaryPart :: BasePart
	model:SetAttribute("AuraVersion", 1)
	model:SetAttribute("AuraColor", glow)
	local function anchor(name: string, position: Vector3): Attachment
		local a = Instance.new("Attachment")
		a.Name, a.Position, a.Parent = name, position, root
		return a
	end
	local function emitter(parent: Instance, name: string, texture: string, rate: number, size: number, transparency: NumberSequence): ParticleEmitter
		local e = Instance.new("ParticleEmitter")
		e.Name, e.Texture = name, "rbxasset://textures/particles/" .. texture .. "_main.dds"
		e.Color = ColorSequence.new(glow:Lerp(WHITE, 0.55), glow)
		e.LightEmission, e.LightInfluence, e.Rate = 0.85, 0, rate
		e.Lifetime, e.Speed = NumberRange.new(1.2, 2), NumberRange.new(0.35, 0.75)
		e.SpreadAngle, e.Rotation, e.RotSpeed = Vector2.new(35, 35), NumberRange.new(-180, 180), NumberRange.new(-25, 25)
		e.Size = NumberSequence.new({NumberSequenceKeypoint.new(0, size * 0.25), NumberSequenceKeypoint.new(0.4, size), NumberSequenceKeypoint.new(1, size * 0.6)})
		e.Transparency, e.LockedToPart, e.Parent = transparency, true, parent
		e:SetAttribute("GhostAura", true)
		return e
	end
	local feet = anchor("AuraMistSource", Vector3.new(0, -1.65, 0))
	local mist = emitter(feet, "EtherealMist", "smoke", 3 + rank, 0.9 + rank * 0.14, fade(0.78, 0.9))
	mist.Speed, mist.Acceleration = NumberRange.new(0.2, 0.5), Vector3.new(0, 0.35, 0)
	if rank >= 2 then
		local sparks = emitter(root, "SoulStardust", "sparkles", 2 + rank * 2, 0.10 + rank * 0.018, fade(0.12, 0.48))
		sparks.Acceleration, sparks.SpreadAngle = Vector3.new(0, 0.65, 0), Vector2.new(160, 160)
	end
	-- Each higher tier gains orbiting souls; these also seed rising wisps and persistent comet tails.
	local souls = if rank >= 3 then rank - 2 else 0
	for i = 1, souls do
		local a = anchor("SoulOrbit" .. i, Vector3.zero)
		a:SetAttribute("AuraOrbit", true)
		a:SetAttribute("Phase", (i - 1) * math.pi * 2 / souls)
		a:SetAttribute("Radius", 1.25 + rank * 0.12)
		a:SetAttribute("Height", -0.45 + (i % 3) * 0.6)
		a:SetAttribute("Speed", (if i % 2 == 0 then -1 else 1) * (0.32 + rank * 0.025))
		emitter(a, "SoulWisp", "smoke", 1 + rank * 0.35, 0.32 + rank * 0.025, fade(0.38, 0.78))
		if rank >= 4 then
			local tail = anchor("SoulTail" .. i, Vector3.zero)
			tail:SetAttribute("AuraTailOf", a.Name)
			local trail = Instance.new("Trail")
			trail.Name, trail.Attachment0, trail.Attachment1 = "SoulComet", a, tail
			trail.Lifetime, trail.MinLength, trail.FaceCamera = 0.45 + rank * 0.06, 0.02, true
			trail.Color, trail.LightEmission, trail.LightInfluence = ColorSequence.new(WHITE:Lerp(glow, 0.5), glow), 1, 0
			trail.Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 1)})
			trail.WidthScale, trail.Parent = NumberSequence.new(1, 0), a
			trail:SetAttribute("GhostAura", true)
		end
	end
	local rings = if rank >= 4 then rank - 3 else 0
	model:SetAttribute("AuraRingCount", rings)
	model:SetAttribute("AuraRadius", if rings > 0 then 1.45 + rings * 0.24 else 1)
	for layer = 1, rings do
		local radius = 1.45 + layer * 0.24
		local nodes = {}
		for i = 1, 4 do
			local a = anchor(`Aurora{layer}_{i}`, Vector3.zero)
			a:SetAttribute("AuraRing", layer)
			a:SetAttribute("Phase", (i - 1) * math.pi / 2)
			a:SetAttribute("Radius", radius)
			a:SetAttribute("Speed", (if layer % 2 == 0 then -1 else 1) * (0.15 + layer * 0.045))
			nodes[i] = a
		end
		local secondary = if rank == 6 then Color3.fromRGB(180, 135, 255) elseif rank == 7 then Color3.fromRGB(174, 170, 255) else glow:Lerp(WHITE, 0.55)
		for i = 1, 4 do
			local b = Instance.new("Beam")
			b.Name, b.Attachment0, b.Attachment1 = "AuroraRibbon", nodes[i], nodes[i % 4 + 1]
			b.CurveSize0, b.CurveSize1 = radius * 0.55228475, radius * 0.55228475
			b.Width0, b.Width1 = 0.50 + layer * 0.10, 0.50 + layer * 0.10
			b.Color, b.Transparency = ColorSequence.new(glow, secondary), NumberSequence.new(0.50 + layer * 0.025)
			b.FaceCamera, b.LightEmission, b.LightInfluence, b.Segments = true, 1, 0, 12
			b.Texture, b.TextureLength, b.TextureSpeed = "rbxasset://textures/particles/smoke_main.dds", 0.65, 0.12
			b:SetAttribute("GhostAura", true)
			b:SetAttribute("BaseCurve", radius * 0.55228475)
			b:SetAttribute("BaseWidth", b.Width0)
			b.Parent = nodes[i]
			local core = b:Clone()
			core.Name, core.Texture = "AuroraCore", ""
			core.Width0, core.Width1 = 0.035 + layer * 0.008, 0.035 + layer * 0.008
			core.Transparency = NumberSequence.new(0.42)
			core:SetAttribute("BaseWidth", core.Width0)
			core.Parent = nodes[i]
		end
	end
	if rank >= 3 then
		local h = Instance.new("Highlight")
		h.Name, h.FillColor, h.OutlineColor = "EtherealOutline", glow, glow:Lerp(WHITE, 0.4)
		h.FillTransparency, h.OutlineTransparency = 0.98, 0.62 - rank * 0.035
		h.DepthMode, h.Parent = Enum.HighlightDepthMode.Occluded, model
	end
	if rank >= 4 then
		local light = Instance.new("PointLight")
		light.Name, light.Color, light.Range, light.Brightness = "AuraBreath", glow, 4 + rank * 0.4, 0.25 + rank * 0.05
		light:SetAttribute("AuraBrightness", light.Brightness)
		light.Shadows, light.Parent = false, root
	end
end

return Aura
