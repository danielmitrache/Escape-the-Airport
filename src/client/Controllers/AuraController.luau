--!strict
-- Hangar auras: every player's character glows in the lobby according to how deep they have been
-- (BestGate on the Player, kept by the server). Tiers follow the terminal unlocks and wear their colour:
--   1 (gate 20+)  sparkles rising around the whole body
--   2 (gate 35+)  + two orbs circling the waist with comet trails, and a ring rippling across the floor
--   3 (gate 60+)  + flames rising up the body and a third orb
--   4 (gate 90+)  + a blue holographic crown of jagged shards that shimmers and flickers
-- Purely local and cheap: built by each client for the characters near its camera, a handful of
-- particles and small parts each, no lights; hidden in runs, far away, and for unloaded players.
-- So a busy lobby stays readable and phones stay smooth, an aura is shown in one of two modes:
--   full  everything above, for your own aura and the Config.Aura.FullAuras nearest others;
--   lite  only the rising sparkles (and the crown), for everyone else in range, and for your own aura
--         while an interaction prompt is on screen, so nothing sits over what you are about to press.
-- On phones and at low graphics quality every aura emits half the particles and orbs leave no trail.
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local AllConfig = require(game.ReplicatedStorage.Shared.Config) :: any
local Config = AllConfig.Aura
local Departures = AllConfig.Terminals.Departures

local SPARKLES = "rbxasset://textures/particles/sparkles_main.dds"
local RING = "rbxasset://textures/particles/explosion01_shockwave_main.dds"
local FIRE = "rbxasset://textures/particles/fire_main.dds"

type Visual = { part: BasePart, transparency: number }
type Orb = { weld: Weld, phase: number }
type Mode = "off" | "lite" | "full"
type Aura = {
	character: Model, tier: number, mode: Mode, low: boolean,
	parts: { Instance }, emitters: { ParticleEmitter }, core: { [ParticleEmitter]: boolean }, rates: { [ParticleEmitter]: number },
	trails: { Trail }, visuals: { Visual }, extras: { [BasePart]: boolean },
	orbs: { Orb }, feet: BasePart?, crown: Weld?, crownBase: CFrame?, crownParts: { BasePart }, dim: number,
}

local AuraController = {}
local auras: { [Player]: Aura } = {}

-- The tier a record earns and its colour (the terminal it unlocked).
local function tierOf(best: number): (number, Color3?)
	local tier, color = 0, nil
	for _, departure in Departures do
		if departure.UnlockGate > 0 and best >= departure.UnlockGate then
			tier += 1
			color = departure.Color
		end
	end
	return tier, color
end

local function newPart(aura: Aura, name: string, size: Vector3, color: Color3, material: Enum.Material, transparency: number): Part
	local p = Instance.new("Part")
	p.Name, p.Size, p.Color, p.Material = name, size, color, material
	p.Transparency = transparency
	p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow, p.Massless = false, false, false, false, true
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	table.insert(aura.parts, p)
	if transparency < 1 then table.insert(aura.visuals, { part = p, transparency = transparency }) end
	return p
end

-- Rigidly attached to `to` at `offset` (a Weld, so the offset can be animated through C0).
local function attach(p: BasePart, to: BasePart, offset: CFrame, parent: Instance): Weld
	p.CFrame = to.CFrame * offset
	local weld = Instance.new("Weld")
	weld.Part0, weld.Part1, weld.C0 = to, p, offset
	weld.Parent = p
	p.Parent = parent
	return weld
end

local function emitter(aura: Aura, parent: Instance, texture: string, color: Color3): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	-- Mostly colour, a little additive glow: pure additive light washes out on the hangar's pale floor.
	e.Texture, e.Color, e.LightEmission, e.LightInfluence, e.Brightness = texture, ColorSequence.new(color), 0.2, 0, 3
	e.Enabled = false
	e.Parent = parent
	table.insert(aura.emitters, e)
	return e
end

-- Sets an emitter's rate and remembers it, so it can be scaled down on low-end devices. Core
-- emitters (the sparkles) keep running in lite mode.
local function rate(aura: Aura, e: ParticleEmitter, perSecond: number, core: boolean?)
	e.Rate = perSecond
	aura.rates[e] = perSecond
	if core then aura.core[e] = true end
end

-- One jagged spike: two wedges back to back make a thin isosceles shard, its tip straight up in `at`'s
-- frame and its face across `at`'s X axis.
local function shard(aura: Aura, at: CFrame, hub: BasePart, height: number, width: number, depth: number, color: Color3, material: Enum.Material, parent: Instance)
	for _, side in { -1, 1 } do
		local half = newPart(aura, "CrownShard", Vector3.new(depth, height, width / 2), color, material, 0)
		half.Shape = Enum.PartType.Wedge
		-- A wedge's tall edge is on its back (+Z): turn the second half round so the tall edges meet.
		local turn = if side < 0 then CFrame.identity else CFrame.Angles(0, math.pi, 0)
		attach(half, hub, at * CFrame.Angles(0, math.pi / 2, 0) * turn * CFrame.new(0, height / 2, -width / 4), parent)
	end
end

local HOLO = Color3.fromRGB(25, 120, 255)
local HOLO_CORE = Color3.fromRGB(90, 185, 255)

local function buildCrown(aura: Aura, head: BasePart, character: Model)
	-- A holographic crown: a band ringed with tall, uneven shards leaning outwards, projected in blue.
	-- ForceField parts shimmer like a hologram; bright cores sit in every shard, sparks drift up, and
	-- the whole crown fades a little now and then like a projection (animate).
	local model = Instance.new("Model")
	model.Name = "AuraCrown"
	local before = #aura.parts
	local hub = newPart(aura, "CrownHub", Vector3.new(0.2, 0.2, 0.2), HOLO, Enum.Material.SmoothPlastic, 1)
	local base = CFrame.new(0, head.Size.Y / 2 + 0.45, 0)
	aura.crown = attach(hub, head, base, model)
	aura.crownBase = base
	-- Heights from the front round: an even big / small rhythm, the brow's point the tallest.
	local heights = { 1.8, 0.85, 1.3, 0.85, 1.3, 0.85, 1.3, 0.85, 1.3, 0.85 }
	local radius, count = 0.78, #heights
	for i, height in heights do
		local a = ((i - 1) / count) * math.pi * 2
		local around = CFrame.Angles(0, a, 0) * CFrame.new(0, 0, -radius)
		-- The band: a projected plate under every shard, and a bright line along its top.
		local plate = newPart(aura, "CrownBand", Vector3.new(0.66, 0.3, 0.1), HOLO, Enum.Material.ForceField, 0)
		attach(plate, hub, CFrame.Angles(0, a + math.pi / count, 0) * CFrame.new(0, 0, -radius * 0.95), model)
		local seam = newPart(aura, "CrownSeam", Vector3.new(0.66, 0.05, 0.04), HOLO_CORE, Enum.Material.Neon, 0.2)
		attach(seam, hub, CFrame.Angles(0, a + math.pi / count, 0) * CFrame.new(0, 0.15, -radius * 0.95 - 0.06), model)
		-- Every shard leans out by the same angle (a rotation about the tangent).
		local lean = around * CFrame.Angles(-math.rad(16), 0, 0) * CFrame.new(0, 0.1, 0)
		shard(aura, lean, hub, height, 0.34, 0.08, HOLO, Enum.Material.ForceField, model)
		-- A bright core in every shard, shorter and slimmer, just in front: the ForceField alone is too
		-- faint for a short shard to read.
		shard(aura, lean * CFrame.new(0, 0.06, -0.05), hub, height * 0.7, 0.12, 0.04, HOLO_CORE, Enum.Material.Neon, model)
	end
	-- Glitch sparks drifting up through the crown.
	local sparks = emitter(aura, hub, SPARKLES, HOLO_CORE)
	sparks.EmissionDirection, sparks.Speed = Enum.NormalId.Top, NumberRange.new(0.8, 1.6)
	sparks.SpreadAngle, sparks.LightEmission = Vector2.new(40, 40), 0.6
	rate(aura, sparks, 6)
	sparks.Lifetime = NumberRange.new(0.6, 1)
	sparks.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.7), NumberSequenceKeypoint.new(1, 0) })
	sparks.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) })
	aura.crownParts = {}
	for i = before + 1, #aura.parts do
		local part = aura.parts[i]
		if part:IsA("BasePart") and part.Transparency < 1 then table.insert(aura.crownParts, part) end
	end
	model.Parent = character
	table.insert(aura.parts, model)
end

local function destroy(aura: Aura)
	for _, p in aura.parts do p:Destroy() end
end

local function build(character: Model, tier: number, color: Color3): Aura?
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not root or not humanoid then return nil end
	-- Ground level under the root, for R15 and R6 alike.
	local down = humanoid.HipHeight + root.Size.Y / 2
	local light = color:Lerp(Color3.new(1, 1, 1), 0.3)
	local aura: Aura = { character = character, tier = tier, mode = "off", low = false, parts = {}, emitters = {},
		core = {}, rates = {}, trails = {}, visuals = {}, extras = {}, orbs = {}, feet = nil, crown = nil,
		crownBase = nil, crownParts = {}, dim = 0 }

	-- 1: sparkles rising all around the body. The feet host only carries the floor ripples (tier 2+).
	local feet = newPart(aura, "AuraFeet", Vector3.new(0.4, 0.1, 0.4), color, Enum.Material.SmoothPlastic, 1)
	attach(feet, root, CFrame.new(0, -down + 0.1, 0), character)
	aura.feet = feet
	local column = newPart(aura, "AuraColumn", Vector3.new(3.2, 5, 3.2), color, Enum.Material.SmoothPlastic, 1)
	attach(column, root, CFrame.new(0, -down + 2.5, 0), character)
	local sparkles = emitter(aura, column, SPARKLES, light)
	sparkles.Shape, sparkles.ShapeStyle = Enum.ParticleEmitterShape.Box, Enum.ParticleEmitterShapeStyle.Volume
	sparkles.EmissionDirection = Enum.NormalId.Top
	rate(aura, sparkles, Config.MoteRate[tier] or Config.MoteRate[#Config.MoteRate], true)
	sparkles.Lifetime, sparkles.Speed = NumberRange.new(1, 1.6), NumberRange.new(1.5, 3)
	sparkles.RotSpeed, sparkles.Rotation = NumberRange.new(-120, 120), NumberRange.new(0, 360)
	-- The star fills only the middle of the sparkle texture, so the particle is much larger than it looks.
	sparkles.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(0.3, 1.5), NumberSequenceKeypoint.new(1, 0) })
	sparkles.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 0.6) })

	if tier >= 2 then
		-- 2: rings rippling out across the floor; each stays where it was made, so they trail behind a
		-- moving player.
		local ring = emitter(aura, feet, RING, color)
		ring.Orientation = Enum.ParticleOrientation.VelocityPerpendicular
		ring.EmissionDirection, ring.Speed = Enum.NormalId.Top, NumberRange.new(0.01)
		rate(aura, ring, 1.2)
		ring.Lifetime, ring.LockedToPart = NumberRange.new(1.3), false
		ring.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 2.5), NumberSequenceKeypoint.new(1, 7) })
		ring.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) })
		-- ...and orbs circling the waist, each with a comet trail.
		local count = if tier >= 3 then 3 else 2
		for i = 1, count do
			local orb = newPart(aura, "AuraOrb", Vector3.new(0.5, 0.5, 0.5), color, Enum.Material.Neon, 0)
			orb.Shape = Enum.PartType.Ball
			aura.extras[orb] = true
			local weld = attach(orb, root, CFrame.new(2, 0, 0), character)
			local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
			a0.Position, a1.Position = Vector3.new(0, 0.18, 0), Vector3.new(0, -0.18, 0)
			a0.Parent, a1.Parent = orb, orb
			local trail = Instance.new("Trail")
			trail.Attachment0, trail.Attachment1 = a0, a1
			trail.Color, trail.LightEmission, trail.LightInfluence = ColorSequence.new(color), 0.4, 0
			trail.Lifetime, trail.MinLength, trail.FaceCamera = 0.45, 0.05, true
			trail.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) })
			trail.WidthScale = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0.1) })
			trail.Enabled = false
			trail.Parent = orb
			table.insert(aura.trails, trail)
			table.insert(aura.orbs, { weld = weld, phase = (i - 1) / count * math.pi * 2 })
		end
	end
	if tier >= 3 then
		-- 3: flames licking up the body.
		local body = newPart(aura, "AuraBody", Vector3.new(2.4, 3.6, 1.6), color, Enum.Material.SmoothPlastic, 1)
		attach(body, root, CFrame.new(0, -down + 1.6, 0), character)
		local flames = emitter(aura, body, FIRE, color)
		flames.Shape, flames.ShapeStyle = Enum.ParticleEmitterShape.Box, Enum.ParticleEmitterShapeStyle.Volume
		flames.EmissionDirection, flames.LightEmission = Enum.NormalId.Top, 0.5
		rate(aura, flames, 9)
		flames.Lifetime, flames.Speed = NumberRange.new(0.5, 0.8), NumberRange.new(3, 5)
		flames.RotSpeed, flames.Rotation = NumberRange.new(-60, 60), NumberRange.new(0, 360)
		flames.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.3), NumberSequenceKeypoint.new(1, 0.2) })
		flames.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.45), NumberSequenceKeypoint.new(1, 1) })
	end
	if tier >= 4 then
		-- 4: a crown.
		local head = character:FindFirstChild("Head") :: BasePart?
		if head then buildCrown(aura, head, character) end
	end
	return aura
end

local function setMode(aura: Aura, mode: Mode, low: boolean)
	if aura.mode == mode and aura.low == low then return end
	aura.mode, aura.low = mode, low
	for _, e in aura.emitters do
		local on = mode == "full" or (mode == "lite" and aura.core[e] == true)
		e.Rate = (aura.rates[e] or e.Rate) * (if low then Config.LowRateScale else 1)
		if e.Enabled ~= on then
			e.Enabled = on
			if not on then e:Clear() end
		end
	end
	for _, t in aura.trails do
		local on = mode == "full" and not low
		if t.Enabled ~= on then
			t.Enabled = on
			if not on then t:Clear() end
		end
	end
	for _, v in aura.visuals do
		local shown = mode == "full" or (mode == "lite" and not aura.extras[v.part])
		v.part.Transparency = if shown then v.transparency else 1
	end
end

-- Phones and low graphics settings get the lighter version of every aura.
local function lowEnd(): boolean
	if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then return true end
	local ok, level = pcall(function()
		return UserSettings():GetService("UserGameSettings").SavedQualityLevel
	end)
	return ok and level ~= Enum.SavedQualitySetting.Automatic and level.Value <= Config.LowQualityLevel
end

local promptsShown = 0

local function refresh()
	local camera = workspace.CurrentCamera
	local eye = camera and camera.CFrame.Position
	local me = Players.LocalPlayer
	local low = lowEnd()
	-- Others in range, nearest first: only the first FullAuras get the whole effect.
	local nearby: { { player: Player, distance: number } } = {}
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local tier, color = tierOf((player:GetAttribute("BestGate") :: number?) or 0)
		local aura = auras[player]
		-- Rebuilt on a new character or a new tier.
		if aura and (aura.character ~= character or aura.tier ~= tier or (aura.feet and not aura.feet.Parent)) then
			destroy(aura)
			auras[player], aura = nil, nil
		end
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local distance = if root and eye then (root.Position - eye).Magnitude else math.huge
		local wanted = character ~= nil and root ~= nil and tier > 0 and color ~= nil
			and player:GetAttribute("RunId") == nil and player:GetAttribute("DataLoaded") == true
			and humanoid ~= nil and humanoid.Health > 0 and distance <= Config.CullDistance
		if wanted and not aura then
			aura = build(character :: Model, tier, color :: Color3)
			auras[player] = aura
		end
		if aura then
			if not wanted then
				setMode(aura, "off", low)
			elseif player == me then
				setMode(aura, if promptsShown > 0 then "lite" else "full", low)
			else
				table.insert(nearby, { player = player, distance = distance })
			end
		end
	end
	table.sort(nearby, function(a, b) return a.distance < b.distance end)
	for i, entry in nearby do
		local aura = auras[entry.player]
		if aura then setMode(aura, if i <= Config.FullAuras then "full" else "lite", low) end
	end
end

-- Motion for the auras that are on: orbs circle, the crown floats and turns slowly.
local function animate()
	local t = os.clock()
	for _, aura in auras do
		if aura.mode == "off" then continue end
		if aura.mode == "full" then
			for _, orb in aura.orbs do
				local a = t * 2.2 + orb.phase
				orb.weld.C0 = CFrame.new(math.cos(a) * 2.1, math.sin(t * 1.7 + orb.phase) * 0.45 - 0.3, math.sin(a) * 2.1)
			end
		end
		if aura.crown and aura.crownBase then
			aura.crown.C0 = aura.crownBase * CFrame.new(0, math.sin(t * 1.6) * 0.06, 0) * CFrame.Angles(0, t * 0.5, 0)
			-- Every few seconds the projection fades a little and comes back, slowly (no blinking).
			local phase = (t * 0.2) % 1
			local dim = if phase > 0.75 then math.sin((phase - 0.75) / 0.25 * math.pi) * 0.45 else 0
			if math.abs(dim - aura.dim) > 0.02 or (dim == 0 and aura.dim ~= 0) then
				aura.dim = dim
				for _, part in aura.crownParts do part.LocalTransparencyModifier = dim end
			end
		end
	end
end

function AuraController.Start()
	-- An interaction prompt on screen (door, kiosk, counter): your own aura steps back.
	ProximityPromptService.PromptShown:Connect(function() promptsShown += 1 end)
	ProximityPromptService.PromptHidden:Connect(function() promptsShown = math.max(0, promptsShown - 1) end)
	Players.PlayerRemoving:Connect(function(player)
		local aura = auras[player]
		if aura then destroy(aura) end
		auras[player] = nil
	end)
	local elapsed = 0
	RunService.RenderStepped:Connect(function(dt)
		animate()
		elapsed += dt
		if elapsed < Config.Refresh then return end
		elapsed = 0
		refresh()
	end)
end

return AuraController
