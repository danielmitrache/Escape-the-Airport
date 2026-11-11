--!strict
-- Rarity changes the silhouette, not just the particle count. All hero geometry also survives in ViewportFrames.
local Rig = require(script.Parent.GhostRig)
local E = {}
local CF, V, A = CFrame.new, Vector3.new, CFrame.Angles
local INK, GOLD = Color3.fromRGB(25, 33, 55), Color3.fromRGB(255, 203, 70)
local WHITE = Color3.fromRGB(237, 239, 245)

function E.Build(model: Model, ghostType: string, rank: number, glow: Color3)
	local folder = Instance.new("Folder")
	folder.Name, folder.Parent = "Spectacle", model
	local root = model.PrimaryPart :: BasePart
	local function group(name: string, cf: CFrame, motion: string?, speed: number?, radius: number?, phase: number?): BasePart
		local g = Instance.new("Model")
		g.Name, g.Parent = name, folder
		local p = Rig.Part(g, "EffectRoot", V(0.08, 0.08, 0.08), root.CFrame * cf, glow, nil, 1)
		g.PrimaryPart = p
		local motor = Instance.new("Motor6D")
		motor.Name, motor.Part0, motor.Part1, motor.C0, motor.Parent = name .. "Motion", root, p, cf, p
		if motion then
			motor:SetAttribute("GhostMotion", motion)
			motor:SetAttribute("Speed", speed or 1)
			motor:SetAttribute("Radius", radius or 0)
			motor:SetAttribute("Phase", phase or 0)
		end
		return p
	end
	local function piece(g: BasePart, name: string, size: Vector3, cf: CFrame, color: Color3, neon: boolean?, shape: Enum.PartType?)
		local p = Rig.Part(g.Parent :: Instance, name, size, g.CFrame * cf, color, if neon then Enum.Material.Neon else Enum.Material.SmoothPlastic)
		if shape then p.Shape = shape end
		Rig.Weld(g, p)
		return p
	end
	local function ring(g: BasePart, name: string, radius: number, count: number, color: Color3, neon: boolean?, thickness: number?)
		for i = 1, count do
			local t = i * math.pi * 2 / count
			piece(g, name .. i, V(math.pi * 2 * radius / count * 0.86, thickness or 0.09, thickness or 0.09),
				CF(math.cos(t) * radius, math.sin(t) * radius, 0) * A(0, 0, t + math.pi / 2), color, neon)
		end
	end
	local function ticket(g: BasePart, color: Color3)
		piece(g, "BoardingPass", V(0.43, 0.67, 0.07), CF(), color)
		for i = 1, 3 do piece(g, "PassPrint" .. i, V(0.27, 0.045, 0.025), CF(0, 0.20 - i * 0.12, -0.065), INK) end
	end
	-- A type's own particles, from a point on the root (or a part): soft, locked to the ghost.
	local function emit(name: string, at: Vector3 | BasePart, texture: string, color: Color3, rate: number, size: number, rise: number?, spread: number?): ParticleEmitter
		local parent: Instance
		if typeof(at) == "Vector3" then
			local a = Instance.new("Attachment")
			a.Name, a.Position, a.Parent = name .. "Source", at, root
			parent = a
		else
			parent = at
		end
		local e = Instance.new("ParticleEmitter")
		e.Name, e.Texture = name, "rbxasset://textures/particles/" .. texture .. "_main.dds"
		e.Color = ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.4), color)
		e.LightEmission, e.LightInfluence, e.Rate = 0.8, 0, rate
		e.Lifetime, e.Speed = NumberRange.new(1.2, 2.2), NumberRange.new(0.3, 0.8)
		e.SpreadAngle, e.Rotation, e.RotSpeed = Vector2.new(spread or 40, spread or 40), NumberRange.new(-180, 180), NumberRange.new(-40, 40)
		e.Acceleration = Vector3.new(0, rise or 0.6, 0)
		e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, size * 0.3), NumberSequenceKeypoint.new(0.4, size), NumberSequenceKeypoint.new(1, size * 0.5) })
		e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.2, 0.25), NumberSequenceKeypoint.new(0.7, 0.55), NumberSequenceKeypoint.new(1, 1) })
		e.LockedToPart, e.Parent = true, parent
		return e
	end
	local function lightAt(g: BasePart, color: Color3, range: number, brightness: number)
		local l = Instance.new("PointLight")
		l.Color, l.Range, l.Brightness, l.Shadows = color, range, brightness, false
		l:SetAttribute("AuraBrightness", brightness)
		l.Parent = g
	end
	local function sign(g: BasePart, label: string, color: Color3, size: Vector3)
		piece(g, "SignFace", size, CF(), INK)
		local surface = Instance.new("SurfaceGui")
		surface.Name, surface.Face, surface.CanvasSize, surface.LightInfluence = "SignText", Enum.NormalId.Front, Vector2.new(300, 90), 0
		surface.Parent = (g.Parent :: Model):FindFirstChild("SignFace")
		local text = Instance.new("TextLabel")
		text.Size, text.BackgroundTransparency, text.Font, text.TextScaled = UDim2.fromScale(1, 1), 1, Enum.Font.FredokaOne, true
		text.Text, text.TextColor3, text.Parent = label, color, surface
	end
	-- A ring lying flat (a Spin about it turns it round the vertical).
	local FLAT = A(math.pi / 2, 0, 0)
	if ghostType == "Flight Attendant" then
		for i = 1, 2 do ticket(group("FloatingTicket" .. i, CF(0, 0.3, 0), "Orbit", 0.55, 2.15, i * math.pi), Color3.fromRGB(190, 225, 255)) end
	elseif ghostType == "Pilot" then
		local plane = group("CaptainEscort", CF(0, 1.10, 0), "Orbit", 0.45, 1.85)
		piece(plane, "Fuselage", V(0.17, 0.18, 1.05), CF(), Color3.fromRGB(192, 237, 255))
		piece(plane, "Wings", V(1.15, 0.07, 0.32), CF(0, 0, 0.02), glow, true)
		piece(plane, "Tailplane", V(0.52, 0.06, 0.20), CF(0, 0.11, 0.43), GOLD)
		piece(plane, "Tailfin", V(0.07, 0.33, 0.16), CF(0, 0.18, 0.40), GOLD)
	elseif ghostType == "The DJ" then
		local deck = group("SpectralMixDeck", CF(0, -0.32, -1.45), "Bob", 1.4)
		piece(deck, "Deck", V(2.23, 0.18, 0.92), CF(), INK)
		piece(deck, "DeckFront", V(2.10, 0.065, 0.06), CF(0, -0.025, -0.51), glow, true)
		for _, side in { -1, 1 } do
			piece(deck, "Turntable", V(0.08, 0.65, 0.65), CF(side * 0.62, 0.16, 0) * A(0, 0, math.pi / 2), glow, true, Enum.PartType.Cylinder)
			local speaker = group("OrbitSpeaker" .. side, CF(side * 1.63, 0.32, 0.50), "Bob", 1.7, 0, side * 1.6)
			piece(speaker, "Cabinet", V(0.62, 1.08, 0.48), CF(), INK)
			for _, y in { -0.24, 0.24 } do piece(speaker, "Driver", V(0.12, 0.39, 0.39), CF(0, y, -0.32) * A(0, math.pi / 2, 0), glow, true, Enum.PartType.Cylinder) end
		end
		for i = 1, 5 do
			local bar = piece(deck, "Equalizer" .. i, V(0.10, 0.24 + i * 0.08, 0.05), CF(-0.36 + i * 0.12, 0.16, -0.59), Color3.fromRGB(75, 246, 248), true)
			bar:SetAttribute("Equalizer", i)
		end
	elseif ghostType == "The Cleaner" then
		for i = 1, 2 do
			local drone = group("CleaningSprite" .. i, CF(0, 0.75, 0), "Orbit", 0.65, 1.85, i * math.pi)
			piece(drone, "Core", V(0.42, 0.48, 0.42), CF(), glow, true, Enum.PartType.Ball)
			piece(drone, "Brow", V(0.60, 0.12, 0.55), CF(0, 0.19, 0), GOLD)
			piece(drone, "Visor", V(0.29, 0.07, 0.07), CF(0, 0.04, -0.24), INK)
		end
		local seal = group("JanitorSeal", CF(0, 0.48, 1.20), "Spin", 0.20)
		ring(seal, "SealRune", 1.08, 10, GOLD, true, 0.12)
	elseif ghostType == "Final Call" then
		local halo = group("DepartureClock", CF(0, 0.65, 1.12))
		ring(halo, "ClockRim", 1.85, 20, GOLD, true, 0.105)
		for i = 1, 12 do
			local t = i * math.pi / 6
			piece(halo, "HourMark" .. i, V(0.09, 0.23, 0.08), CF(math.sin(t) * 1.57, math.cos(t) * 1.57, -0.04) * A(0, 0, -t), Color3.fromRGB(255, 244, 183), true)
		end
		local minute = group("ClockMinute", CF(0, 0.65, 1.00), "Spin", -0.30)
		piece(minute, "MinuteHand", V(0.09, 1.25, 0.07), CF(0, 0.57, 0), Color3.fromRGB(255, 242, 173), true)
		local hour = group("ClockHour", CF(0, 0.65, 0.90), "Spin", -0.08)
		piece(hour, "HourHand", V(0.14, 0.87, 0.07), CF(0, 0.37, 0), GOLD, true)
		for _, side in { -1, 1 } do
			local board = group("DepartureFragment" .. side, CF(side * 1.81, 0.26, 0.68) * A(0, side * -0.14, side * -0.18), "Bob", 1, 0, side * 1.8)
			piece(board, "Display", V(0.82, 1.61, 0.16), CF(), INK)
			for i = 1, 5 do piece(board, "AmberRow" .. i, V(0.46 + (i % 2) * 0.17, 0.08, 0.05), CF(0, 0.65 - i * 0.22, -0.14), GOLD, true) end
		end
	elseif ghostType == "Still Waiting" then
		local gate = group("GateZeroPortal", CF(0, 0.43, 1.55), "Spin", -0.055)
		ring(gate, "GateMetal", 2.25, 18, GOLD, false, 0.17)
		ring(gate, "GateLight", 2.04, 18, glow, true, 0.085)
		for i = 1, 6 do
			local t = i * math.pi / 3
			local pass = group("AncientPass" .. i, CF(0, 0.63, 0), "Orbit", 0.20, 2.24, t)
			ticket(pass, Color3.fromRGB(255, 223, 133))
		end
		local sign = group("GateZeroSign", CF(0, 2.72, 1.45), "Bob", 0.7)
		piece(sign, "SignFace", V(1.82, 0.51, 0.17), CF(), INK)
		local surface = Instance.new("SurfaceGui")
		surface.Name, surface.Face, surface.CanvasSize, surface.LightInfluence = "GateNumber", Enum.NormalId.Front, Vector2.new(300, 90), 0
		surface.Parent = (sign.Parent :: Model):FindFirstChild("SignFace")
		local text = Instance.new("TextLabel")
		text.Size, text.BackgroundTransparency, text.Font, text.TextScaled = UDim2.fromScale(1, 1), 1, Enum.Font.FredokaOne, true
		text.Text, text.TextColor3, text.Parent = "GATE 0", GOLD, surface
	elseif ghostType == "The Shopper" then
		-- Price tags float round her; a pink cloud of perfume hangs about.
		for i = 1, 3 do
			local tag = group("PriceTag" .. i, CF(0, 0.1 + i * 0.5, 0), "Orbit", 0.45, 1.75, i * 2.1)
			piece(tag, "Tag", V(0.34, 0.48, 0.04), CF(), WHITE)
			piece(tag, "TagPrice", V(0.24, 0.10, 0.03), CF(0, -0.06, -0.03), Color3.fromRGB(229, 58, 82))
			piece(tag, "TagHole", V(0.07, 0.07, 0.05), CF(0, 0.16, 0), INK, false, Enum.PartType.Ball)
			piece(tag, "TagString", V(0.03, 0.30, 0.03), CF(0, 0.38, 0), GOLD)
		end
		emit("PerfumeCloud", V(0, 0.6, 0), "smoke", Color3.fromRGB(255, 150, 205), 3, 0.9, 0.35, 180)
		emit("PriceGlint", V(0, 0.2, 0), "sparkles", GOLD, 2, 0.18, 0.5, 180)
	elseif ghostType == "Plane Spotter" then
		-- The plane it is waiting for, circling high above; a lens ring behind; camera flashes.
		local plane = group("SpottedAirliner", CF(0, 3.0, 0), "Orbit", 0.25, 2.6)
		piece(plane, "Fuselage", V(0.24, 0.26, 1.40), CF(), WHITE)
		piece(plane, "Windows", V(0.25, 0.06, 1.0), CF(0, 0.05, -0.05), Color3.fromRGB(120, 210, 255), true)
		piece(plane, "Wings", V(1.60, 0.06, 0.38), CF(0, -0.04, 0.05), Color3.fromRGB(190, 198, 210))
		piece(plane, "Tailplane", V(0.60, 0.05, 0.20), CF(0, 0.06, 0.60), Color3.fromRGB(190, 198, 210))
		piece(plane, "Tailfin", V(0.06, 0.36, 0.22), CF(0, 0.22, 0.58), Color3.fromRGB(229, 58, 82))
		for _, side in { -1, 1 } do piece(plane, "Engine", V(0.24, 0.12, 0.12), CF(side * 0.42, -0.12, -0.02) * A(0, math.pi / 2, 0), INK, false, Enum.PartType.Cylinder) end
		local lens = group("LensRing", CF(0, 0.60, 1.05), "Spin", 0.3)
		ring(lens, "LensRim", 1.15, 16, Color3.fromRGB(120, 210, 255), true, 0.06)
		emit("CameraFlash", V(0, 0.2, -1.0), "sparkles", Color3.new(1, 1, 1), 1.5, 0.35, 0, 70)
	elseif ghostType == "Baggage Handler" then
		-- An orange beacon turning on the head, sparks off it, and two cones keeping their distance.
		local beacon = group("Beacon", CF(0, 3.0, 0))
		piece(beacon, "BeaconBase", V(0.20, 0.52, 0.52), A(0, 0, math.pi / 2), INK, false, Enum.PartType.Cylinder)
		piece(beacon, "BeaconDome", V(0.42, 0.42, 0.42), CF(0, 0.22, 0), Color3.fromRGB(255, 140, 30), true, Enum.PartType.Ball)
		lightAt(beacon, Color3.fromRGB(255, 150, 50), 8, 1.2)
		local sweep = group("BeaconSweep", CF(0, 3.22, 0) * FLAT, "Spin", 2.4)
		for _, side in { -1, 1 } do piece(sweep, "BeaconBeam", V(0.55, 0.12, 0.06), CF(side * 0.42, 0, 0), Color3.fromRGB(255, 170, 60), true) end
		emit("BeaconSparks", V(0, 3.2, 0), "sparkles", Color3.fromRGB(255, 150, 40), 3, 0.12, -2, 180)
		for i = 1, 2 do
			local cone = group("TrafficCone" .. i, CF(0, -2.4, 0), "Orbit", 0.3, 2.1, i * math.pi)
			piece(cone, "ConeBase", V(0.62, 0.08, 0.62), CF(0, -0.30, 0), Color3.fromRGB(255, 120, 30))
			piece(cone, "ConeLow", V(0.42, 0.25, 0.42), CF(0, -0.15, 0), Color3.fromRGB(255, 120, 30))
			piece(cone, "ConeStripe", V(0.34, 0.14, 0.34), CF(0, 0.04, 0), Color3.fromRGB(240, 240, 240), true)
			piece(cone, "ConeTop", V(0.24, 0.30, 0.24), CF(0, 0.25, 0), Color3.fromRGB(255, 120, 30))
		end
	elseif ghostType == "Security Guard" then
		-- A green scanning ring sweeps up and down the body; a scanned bag circles, its contents showing.
		local scan = group("ScanSweep", CF(0, -0.2, 0) * FLAT, "Lift", 0.9, 1.9)
		ring(scan, "ScanRing", 1.55, 22, Color3.fromRGB(90, 255, 140), true, 0.06)
		local bag = group("ScannedBag", CF(0, 0.3, 0), "Orbit", 0.35, 2.3)
		for _, e in { { V(1.0, 0.06, 0.06), CF(0, 0.35, 0) }, { V(1.0, 0.06, 0.06), CF(0, -0.35, 0) }, { V(0.06, 0.76, 0.06), CF(0.5, 0, 0) }, { V(0.06, 0.76, 0.06), CF(-0.5, 0, 0) } } do
			piece(bag, "BagOutline", e[1] :: Vector3, e[2] :: CFrame, Color3.fromRGB(110, 230, 255), true)
		end
		piece(bag, "BagHandle", V(0.36, 0.06, 0.06), CF(0, 0.48, 0), Color3.fromRGB(110, 230, 255), true)
		piece(bag, "XrayKeys", V(0.20, 0.12, 0.04), CF(-0.22, 0.10, 0), Color3.fromRGB(255, 160, 60), true)
		piece(bag, "XrayBottle", V(0.12, 0.36, 0.04), CF(0.20, -0.04, 0), Color3.fromRGB(90, 255, 140), true)
		piece(bag, "XrayRubberDuck", V(0.18, 0.18, 0.04), CF(-0.15, -0.18, 0), Color3.fromRGB(255, 230, 90), true, Enum.PartType.Ball)
		local wand = model:FindFirstChild("WandRing", true) :: BasePart?
		if wand then emit("AlarmBeep", wand, "sparkles", Color3.fromRGB(255, 60, 60), 3, 0.16, 0.4, 180) end
	elseif ghostType == "Sky Chef" then
		-- Steam off the meal, a warm smell all round, and the cutlery waltzing past.
		local knob = model:FindFirstChild("ClocheKnob", true) :: BasePart?
		if knob then emit("MealSteam", knob, "smoke", Color3.fromRGB(245, 245, 245), 5, 0.6, 1.4, 15) end
		emit("Aroma", V(0, 0.5, 0), "smoke", Color3.fromRGB(255, 205, 110), 2, 1.0, 0.3, 180)
		local silver = Color3.fromRGB(205, 212, 222)
		local fork = group("FlyingFork", CF(0, 0.8, 0), "Orbit", 0.40, 1.95, 0)
		piece(fork, "Handle", V(0.07, 0.62, 0.04), CF(0, -0.22, 0), silver)
		for _, x in { -0.08, 0, 0.08 } do piece(fork, "Tine", V(0.035, 0.24, 0.035), CF(x, 0.20, 0), silver) end
		local knife = group("FlyingKnife", CF(0, 0.3, 0), "Orbit", 0.40, 1.95, math.pi * 2 / 3)
		piece(knife, "Handle", V(0.08, 0.32, 0.05), CF(0, -0.30, 0), INK)
		piece(knife, "Blade", V(0.14, 0.50, 0.03), CF(0, 0.12, 0), silver)
		local spoon = group("FlyingSpoon", CF(0, 1.3, 0), "Orbit", 0.40, 1.95, math.pi * 4 / 3)
		piece(spoon, "Handle", V(0.07, 0.56, 0.04), CF(0, -0.20, 0), silver)
		piece(spoon, "Bowl", V(0.22, 0.28, 0.08), CF(0, 0.20, 0), silver, false, Enum.PartType.Ball)
	elseif ghostType == "Air Traffic Controller" then
		-- A radar scope on the floor: rims, a turning sweep, and blips crawling over it.
		local scope = group("RadarScope", CF(0, -2.75, 0) * FLAT)
		ring(scope, "RadarRim", 2.40, 28, Color3.fromRGB(80, 255, 140), true, 0.07)
		ring(scope, "RadarRange", 1.50, 20, Color3.fromRGB(40, 150, 90), true, 0.04)
		piece(scope, "RadarHub", V(0.20, 0.20, 0.20), CF(), Color3.fromRGB(120, 255, 170), true, Enum.PartType.Ball)
		local sweep = group("RadarSweep", CF(0, -2.73, 0) * FLAT, "Spin", 1.2)
		piece(sweep, "SweepArm", V(2.40, 0.09, 0.03), CF(1.20, 0, 0), Color3.fromRGB(150, 255, 190), true)
		piece(sweep, "SweepAfterglow", V(2.30, 0.06, 0.02), CF(1.15, 0, 0) * A(0, 0, -0.18) * CF(0, -0.10, 0), Color3.fromRGB(40, 150, 90), true)
		for i = 1, 4 do
			local blip = group("RadarBlip" .. i, CF(0, -2.70, 0), "Orbit", 0.12 + i * 0.03, 0.7 + i * 0.38, i * 1.7)
			piece(blip, "Blip", V(0.16, 0.16, 0.16), CF(), Color3.fromRGB(200, 255, 210), true, Enum.PartType.Ball)
		end
		emit("RadarPing", V(0, -2.6, 0), "sparkles", Color3.fromRGB(80, 255, 140), 4, 0.15, 0.3, 180)
	elseif ghostType == "Lost Property" then
		-- Everything nobody came back for, circling slowly in the dust.
		local orbit = { 0.28, 0.34, 0.24, 0.30, 0.26, 0.32 }
		local function item(name: string, height: number, radius: number, i: number): BasePart
			return group(name, CF(0, height, 0), "Orbit", (if i % 2 == 0 then -1 else 1) * orbit[i], radius, i * math.pi / 3)
		end
		local brown = Color3.fromRGB(150, 104, 64)
		local teddy = item("LostTeddy", 0.9, 2.2, 1)
		piece(teddy, "TeddyBody", V(0.50, 0.56, 0.44), CF(), brown, false, Enum.PartType.Ball)
		piece(teddy, "TeddyHead", V(0.42, 0.42, 0.42), CF(0, 0.44, 0), brown, false, Enum.PartType.Ball)
		piece(teddy, "TeddySnout", V(0.16, 0.14, 0.14), CF(0, 0.40, -0.20), Color3.fromRGB(230, 205, 170), false, Enum.PartType.Ball)
		for _, side in { -1, 1 } do piece(teddy, "TeddyEar", V(0.16, 0.16, 0.16), CF(side * 0.17, 0.64, 0), brown, false, Enum.PartType.Ball) end
		local phone = item("LostPhone", 1.8, 2.4, 2)
		piece(phone, "Phone", V(0.30, 0.56, 0.06), CF(), INK)
		piece(phone, "PhoneScreen", V(0.24, 0.44, 0.02), CF(0, 0, -0.04), Color3.fromRGB(120, 200, 255), true)
		local hat = item("LostBeanie", 0.2, 2.0, 3)
		piece(hat, "Beanie", V(0.56, 0.36, 0.56), CF(), Color3.fromRGB(200, 60, 60))
		piece(hat, "BeaniePom", V(0.22, 0.22, 0.22), CF(0, 0.26, 0), WHITE, false, Enum.PartType.Ball)
		local key = item("LostKey", 1.3, 1.9, 4)
		piece(key, "KeyRing", V(0.06, 0.30, 0.30), CF(0, 0.22, 0) * A(0, math.pi / 2, 0), GOLD, false, Enum.PartType.Cylinder)
		piece(key, "KeyShaft", V(0.07, 0.40, 0.05), CF(0, -0.10, 0), GOLD)
		piece(key, "KeyBit", V(0.14, 0.08, 0.05), CF(0.07, -0.24, 0), GOLD)
		local glove = item("LostGlove", 0.5, 2.5, 5)
		piece(glove, "GlovePalm", V(0.36, 0.38, 0.14), CF(), Color3.fromRGB(80, 110, 180))
		for f = 1, 3 do piece(glove, "GloveFinger", V(0.09, 0.22, 0.10), CF(-0.13 + f * 0.09, 0.28, 0), Color3.fromRGB(80, 110, 180)) end
		local shades = item("LostSunglasses", 2.2, 2.1, 6)
		for _, side in { -1, 1 } do piece(shades, "Lens", V(0.26, 0.18, 0.04), CF(side * 0.17, 0, 0), INK) end
		piece(shades, "Bridge", V(0.10, 0.04, 0.04), CF(0, 0.04, 0), GOLD)
		-- Built at the size of the real things, then made larger, so they read from a distance.
		for _, g in { teddy, phone, hat, key, glove, shades } do (g.Parent :: Model):ScaleTo(1.45) end
		emit("OldDust", V(0, 0.2, 0), "smoke", Color3.fromRGB(190, 160, 110), 3, 1.0, 0.15, 180)
		emit("FallingTags", V(0, 2.8, 0), "sparkles", Color3.fromRGB(250, 235, 196), 2, 0.22, -0.8, 120)
	elseif ghostType == "Jet Lag" then
		-- Clocks from every time zone, two afterimages a moment behind, a little moon, and stars.
		for i = 1, 4 do
			local clock = group("TimeZoneClock" .. i, CF(0, 0.2 + (i % 2) * 1.1, 0), "Orbit", (if i % 2 == 0 then -1 else 1) * 0.35, 2.05, i * math.pi / 2)
			piece(clock, "ClockBack", V(0.06, 0.70, 0.70), CF(0, 0, 0.04) * A(0, math.pi / 2, 0), INK, false, Enum.PartType.Cylinder)
			piece(clock, "ClockFace", V(0.06, 0.62, 0.62), A(0, math.pi / 2, 0), WHITE, false, Enum.PartType.Cylinder)
			local hour, minute = i * 1.4, i * 2.3
			piece(clock, "HourHand", V(0.05, 0.18, 0.03), CF(0, 0, -0.06) * A(0, 0, -hour) * CF(0, 0.09, 0), INK)
			piece(clock, "MinuteHand", V(0.04, 0.26, 0.03), CF(0, 0, -0.07) * A(0, 0, -minute) * CF(0, 0.13, 0), Color3.fromRGB(229, 58, 82))
		end
		-- Two afterimages, a step behind on either side: whole, faint silhouettes, a moment late.
		for _, side in { -1, 1 } do
			local echo = group("Afterimage" .. side, CF(side * 1.75, 0.10, 1.35) * A(0, side * -0.25, 0), "Bob", 1.1, 0, side * 1.3)
			local violet = Color3.fromRGB(160, 140, 255)
			local shapes = {
				{ "EchoHead", V(1.05, 1.10, 1.05), CF(0, 1.95, 0), Enum.PartType.Ball }, { "EchoTorso", V(1.80, 1.25, 0.80), CF(0, 0.60, 0) },
				{ "EchoHips", V(1.55, 0.60, 0.75), CF(0, -0.42, 0) }, { "EchoArmL", V(0.55, 1.75, 0.65), CF(-1.25, 0.30, 0) },
				{ "EchoArmR", V(0.55, 1.75, 0.65), CF(1.25, 0.30, 0) }, { "EchoLegL", V(0.62, 1.50, 0.65), CF(-0.45, -1.55, 0) },
				{ "EchoLegR", V(0.62, 1.50, 0.65), CF(0.45, -1.55, 0) },
			}
			for _, shape in shapes do
				local p = piece(echo, shape[1] :: string, shape[2] :: Vector3, shape[3] :: CFrame, violet, true, shape[4] :: Enum.PartType?)
				p.Transparency = 0.8
			end
		end
		local moon = group("SleepyMoon", CF(0, 2.9, 0), "Orbit", 0.18, 2.6, 1)
		piece(moon, "Moon", V(0.58, 0.58, 0.58), CF(), Color3.fromRGB(255, 240, 170), true, Enum.PartType.Ball)
		piece(moon, "MoonShadow", V(0.52, 0.52, 0.52), CF(0.20, 0.06, -0.10), Color3.fromRGB(30, 26, 60), false, Enum.PartType.Ball)
		emit("NightStars", V(0, 1.0, 0), "sparkles", Color3.fromRGB(230, 225, 255), 4, 0.12, 0, 180)
		emit("Snooze", V(0, 2.7, 0), "smoke", Color3.fromRGB(170, 150, 255), 1.5, 0.45, 0.8, 25)
	elseif ghostType == "Flight 404" then
		-- Not quite here: shards of it jitter, scan lines circle, a lost signal turns, 404 floats overhead.
		local cyan = Color3.fromRGB(110, 230, 255)
		local shards = { CF(1.6, 1.2, -0.3), CF(-1.7, 0.4, 0.2), CF(1.2, -1.2, 0.5), CF(-1.1, 2.3, -0.4), CF(0.4, -0.4, -1.4) }
		for i, at in shards do
			local shard = group("GlitchShard" .. i, at, "Jitter", 6 + i, 0.18, i)
			piece(shard, "Shard", V(0.55 - i * 0.05, 0.20 + (i % 2) * 0.15, 0.04), CF(), if i % 2 == 0 then cyan else WHITE, true)
		end
		for i, h in { -1.2, 0.4, 1.9 } do
			local band = group("ScanLine" .. i, CF(0, h, 0), "Orbit", 0.8 * (if i % 2 == 0 then -1 else 1), 1.75, i * 2)
			piece(band, "Line", V(0.95, 0.05, 0.22), CF(), cyan, true)
		end
		local signal = group("LostSignal", CF(0, 0.7, 1.35), "Spin", 0.5)
		for i = 1, 18 do
			if i % 3 ~= 0 then
				local t = i * math.pi * 2 / 18
				piece(signal, "SignalArc" .. i, V(0.50, 0.07, 0.07), CF(math.cos(t) * 1.65, math.sin(t) * 1.65, 0) * A(0, 0, t + math.pi / 2), cyan, true)
			end
		end
		local board = group("Error404", CF(0, 3.15, 0.8), "Jitter", 3, 0.05, 0)
		sign(board, "404", cyan, V(1.40, 0.55, 0.15))
		lightAt(signal, cyan, 9, 0.9)
		emit("Static", V(0, 0.6, 0), "sparkles", cyan, 6, 0.14, 0.2, 180)
		emit("Interference", V(0, 0.2, 0), "smoke", Color3.fromRGB(120, 150, 190), 2, 1.2, 0.3, 180)
	elseif ghostType == "The Carousel" then
		-- A baggage belt round the waist, turning for ever with suitcases riding it; a still rim and a
		-- warm strip of light; the belt's sign overhead; destination stickers flying off.
		local rubber, steel, warm = Color3.fromRGB(45, 46, 56), Color3.fromRGB(176, 184, 196), Color3.fromRGB(255, 170, 60)
		local belt = group("CarouselBelt", CF(0, -0.9, 0) * FLAT, "Spin", 0.35)
		for i = 1, 26 do
			local t = i * math.pi * 2 / 26
			piece(belt, "BeltSlat" .. i, V(math.pi * 2 * 2.3 / 26 * 0.92, 0.70, 0.12), CF(math.cos(t) * 2.3, math.sin(t) * 2.3, 0) * A(0, 0, t + math.pi / 2), rubber)
		end
		local cases = { Color3.fromRGB(229, 58, 82), Color3.fromRGB(80, 190, 255), GOLD, Color3.fromRGB(120, 220, 130), Color3.fromRGB(200, 120, 255), Color3.fromRGB(255, 150, 60), Color3.fromRGB(120, 90, 70) }
		for i, color in cases do
			local t = i * math.pi * 2 / #cases
			local at = CF(math.cos(t) * 2.3, math.sin(t) * 2.3, -0.36) * A(0, 0, t + math.pi / 2)
			piece(belt, "BeltCase" .. i, V(0.70, 0.40, 0.58), at, color)
			piece(belt, "BeltCaseHandle", V(0.30, 0.08, 0.10), at * CF(0, 0, -0.34), INK)
			piece(belt, "BeltCaseSticker", V(0.22, 0.03, 0.22), at * CF(0.15, -0.21, 0), WHITE)
		end
		local rim = group("CarouselRim", CF(0, -0.9, 0) * FLAT)
		ring(rim, "RimSteel", 2.80, 32, steel, false, 0.22)
		ring(rim, "RimLight", 1.82, 26, warm, true, 0.08)
		lightAt(rim, warm, 9, 0.9)
		local sign_ = group("BeltSign", CF(0, 4.15, 0.5), "Bob", 0.7)
		sign(sign_, "BELT 00", warm, V(2.10, 0.55, 0.15))
		for i = 1, 5 do
			local sticker = group("FlyingSticker" .. i, CF(0, -0.4 + i * 0.55, 0), "Orbit", 0.6 + i * 0.05, 3.1, i * 1.25)
			piece(sticker, "Sticker", V(0.34, 0.34, 0.03), A(0, 0, i * 0.4), cases[i], true)
		end
		emit("BeltDust", V(0, -0.9, 0), "sparkles", warm, 3, 0.16, 0.5, 180)
	elseif ghostType == "The Gamer" then
		-- A battery at 1%, pixels of colour orbiting like the game spilled out.
		local battery = group("LowBattery", CF(0, 2.6, 0), "Orbit", 0.35, 1.6)
		piece(battery, "BatteryCase", V(0.34, 0.60, 0.22), CF(), Color3.fromRGB(70, 74, 86))
		piece(battery, "BatteryTip", V(0.14, 0.08, 0.12), CF(0, 0.34, 0), Color3.fromRGB(176, 184, 196))
		piece(battery, "BatteryLevel", V(0.24, 0.08, 0.24), CF(0, -0.22, 0), Color3.fromRGB(255, 50, 60), true)
		local colors = { Color3.fromRGB(110, 255, 140), Color3.fromRGB(255, 140, 200), Color3.fromRGB(90, 230, 255), Color3.fromRGB(255, 220, 90) }
		for i, color in colors do
			local pixel = group("Pixel" .. i, CF(0, -0.6 + i * 0.6, 0), "Orbit", (if i % 2 == 0 then -1 else 1) * 0.6, 1.5, i * 1.6)
			piece(pixel, "PixelCube", V(0.22, 0.22, 0.22), CF(), color, true)
		end
		emit("PixelDust", V(0, 0.4, -1.0), "sparkles", Color3.fromRGB(110, 255, 140), 4, 0.15, 0.3, 180)
	elseif ghostType == "Duty Free Clerk" then
		-- A turning shelf of tiny bottles, gold drops, a mist off the spray.
		local shelf = group("BoutiqueShelf", CF(0, 0.3, 0) * FLAT, "Spin", 0.25)
		local bottles = { Color3.fromRGB(255, 150, 200), Color3.fromRGB(150, 210, 255), Color3.fromRGB(255, 220, 120), Color3.fromRGB(180, 255, 180), Color3.fromRGB(220, 160, 255), Color3.fromRGB(255, 180, 120) }
		for i, color in bottles do
			local t = i * math.pi * 2 / #bottles
			local at = CF(math.cos(t) * 1.75, math.sin(t) * 1.75, 0)
			piece(shelf, "MiniBottle" .. i, V(0.26, 0.26, 0.40), at * CF(0, 0, -0.20), color, true)
			piece(shelf, "MiniCap" .. i, V(0.14, 0.14, 0.14), at * CF(0, 0, -0.47), GOLD)
		end
		local nozzle = model:FindFirstChild("PerfumeNozzle", true) :: BasePart?
		if nozzle then emit("PerfumeMist", nozzle, "smoke", Color3.fromRGB(255, 190, 220), 4, 0.5, 0.2, 25) end
		emit("GoldDrops", V(0, 1.8, 0), "sparkles", GOLD, 3, 0.12, -1, 150)
	elseif ghostType == "The Honeymooners" then
		-- The groom, holding her right hand: a whole figure of its own, gently bobbing beside her.
		local groom = group("Groom", CF(3.40, 0, 0), "Bob", 0.9)
		local tux, skin = Color3.fromRGB(34, 36, 48), Color3.fromRGB(208, 238, 255)
		piece(groom, "GroomHead", V(1.18, 1.28, 1.28), CF(0, 1.95, 0) * A(0, 0, math.pi / 2), skin, false, Enum.PartType.Cylinder)
		for _, side in { -1, 1 } do piece(groom, "GroomEye", V(0.13, 0.19, 0.075), CF(side * 0.23, 2.07, -0.65), glow:Lerp(WHITE, 0.5), true, Enum.PartType.Ball) end
		piece(groom, "GroomSmile", V(0.24, 0.055, 0.05), CF(0, 1.75, -0.65), Color3.fromRGB(34, 38, 64))
		piece(groom, "GroomHair", V(1.32, 0.26, 1.30), CF(0, 2.58, 0.02), Color3.fromRGB(56, 44, 50))
		piece(groom, "TopHatBrim", V(0.08, 1.70, 1.70), CF(0, 2.75, 0) * A(0, 0, math.pi / 2), tux, false, Enum.PartType.Cylinder)
		piece(groom, "TopHat", V(0.90, 1.10, 1.10), CF(0, 3.20, 0) * A(0, 0, math.pi / 2), tux, false, Enum.PartType.Cylinder)
		piece(groom, "TopHatBand", V(0.18, 1.14, 1.14), CF(0, 2.86, 0) * A(0, 0, math.pi / 2), Color3.fromRGB(255, 170, 200), false, Enum.PartType.Cylinder)
		piece(groom, "GroomTorso", V(2.00, 1.30, 1.00), CF(0, 0.60, 0), tux)
		piece(groom, "GroomShirt", V(0.60, 1.00, 0.06), CF(0, 0.70, -0.53), WHITE)
		piece(groom, "GroomBowtie", V(0.48, 0.20, 0.10), CF(0, 1.15, -0.58), INK)
		piece(groom, "Boutonniere", V(0.20, 0.20, 0.10), CF(-0.55, 0.95, -0.55), Color3.fromRGB(255, 120, 160), true, Enum.PartType.Ball)
		piece(groom, "GroomHips", V(1.74, 0.70, 0.92), CF(0, -0.42, 0), tux)
		for _, side in { -1, 1 } do
			piece(groom, "GroomLeg", V(0.76, 1.70, 0.84), CF(side * 0.46, -1.65, 0), tux).Transparency = 0.43
			piece(groom, "GroomFoot", V(0.76, 0.38, 1.06), CF(side * 0.46, -2.70, -0.16), INK).Transparency = 0.70
		end
		piece(groom, "GroomArmOut", V(0.68, 1.75, 0.88), CF(1.40, 0.30, 0), tux)
		-- His left arm reaches across to her hand.
		piece(groom, "GroomArmIn", V(0.68, 1.75, 0.88), CF(-1.25, 0.28, 0) * A(0, 0, -0.24), tux)
		piece(groom, "GroomHand", V(0.63, 0.42, 0.76), CF(-1.45, -0.62, -0.15), skin)
		emit("Petals", V(1.7, 4.0, 0), "sparkles", Color3.fromRGB(255, 150, 190), 6, 0.2, -0.7, 170)
		for i = 1, 2 do
			local heart = group("GoldHeart" .. i, CF(1.7, 1.2 + i * 0.4, 0), "Orbit", 0.4, 3.0, i * math.pi)
			for _, side in { -1, 1 } do piece(heart, "HeartLobe", V(0.30, 0.30, 0.14), CF(side * 0.11, 0.08, 0), GOLD, true, Enum.PartType.Ball) end
			piece(heart, "HeartPoint", V(0.30, 0.30, 0.12), CF(0, -0.08, 0) * A(0, 0, math.pi / 4), GOLD, true)
		end
	elseif ghostType == "Customs Officer" then
		-- Its verdicts float round it, stamped in the air; a red laser fence on the floor.
		for i, verdict in { { "DENIED", Color3.fromRGB(255, 60, 70) }, { "APPROVED", Color3.fromRGB(90, 255, 140) }, { "VOID", GOLD } } do
			local stamp = group("Verdict" .. i, CF(0, 0.6 + i * 0.55, 0), "Orbit", 0.32, 2.3, i * 2.1)
			sign(stamp, verdict[1] :: string, verdict[2] :: Color3, V(1.10, 0.38, 0.06))
		end
		local fence = group("LaserFence", CF(0, -2.75, 0) * FLAT, "Spin", 0.2)
		ring(fence, "Laser", 2.1, 24, Color3.fromRGB(255, 50, 60), true, 0.06)
		for i = 1, 4 do
			local t = i * math.pi / 2
			piece(fence, "LaserPost" .. i, V(0.14, 0.14, 0.60), CF(math.cos(t) * 2.1, math.sin(t) * 2.1, -0.30), Color3.fromRGB(70, 74, 86))
		end
		local stampPad = model:FindFirstChild("StampPad", true) :: BasePart?
		if stampPad then emit("InkSpatter", stampPad, "sparkles", Color3.fromRGB(255, 60, 70), 2, 0.14, -1.5, 90) end
	elseif ghostType == "The Night Shift" then
		-- Its tools keep working on their own; welding sparks; the card it clocked in with, 1979.
		local steel, wood = Color3.fromRGB(176, 184, 196), Color3.fromRGB(150, 96, 52)
		local hammer = group("FlyingHammer", CF(0, 0.6, 0), "Orbit", 0.38, 2.1, 0)
		piece(hammer, "Handle", V(0.10, 0.70, 0.10), CF(0, -0.15, 0), wood)
		piece(hammer, "Head", V(0.18, 0.18, 0.46), CF(0, 0.24, 0), steel)
		local driver = group("FlyingScrewdriver", CF(0, 1.4, 0), "Orbit", 0.38, 2.1, math.pi * 2 / 3)
		piece(driver, "Grip", V(0.18, 0.36, 0.18), CF(0, -0.20, 0), Color3.fromRGB(255, 200, 40))
		piece(driver, "Shaft", V(0.06, 0.50, 0.06), CF(0, 0.22, 0), steel)
		local spanner = group("FlyingSpanner", CF(0, -0.2, 0), "Orbit", 0.38, 2.1, math.pi * 4 / 3)
		piece(spanner, "Bar", V(0.10, 0.70, 0.06), CF(), steel)
		for _, y in { -0.38, 0.38 } do piece(spanner, "Jaw", V(0.26, 0.16, 0.06), CF(0, y, 0), steel) end
		local card = group("TimeCard", CF(0, 3.2, 0.3), "Bob", 0.8)
		sign(card, "IN 1979", GOLD, V(1.30, 0.45, 0.10))
		local wrench = model:FindFirstChild("Wrench", true) :: BasePart?
		if wrench then emit("WeldSparks", wrench, "sparkles", Color3.fromRGB(255, 190, 90), 6, 0.12, -3, 60) end
		lightAt(card, Color3.fromRGB(255, 200, 120), 9, 0.8)
	elseif ghostType == "The Tower" then
		-- An airport beacon turning on top, a searchlight sweeping, and planes coming round to land.
		local beacon = group("TowerBeacon", CF(0, 4.75, 0) * FLAT, "Spin", 1.6)
		for i, color in { Color3.fromRGB(110, 255, 140), WHITE } do
			piece(beacon, "BeaconLamp" .. i, V(0.55, 0.20, 0.20), CF((if i == 1 then -1 else 1) * 0.30, 0, 0), color, true)
		end
		lightAt(beacon, Color3.fromRGB(200, 255, 220), 12, 1)
		local sweep = group("Searchlight", CF(0, 2.95, 0) * FLAT, "Spin", -0.45)
		local light = piece(sweep, "SearchBeam", V(0.35, 6.00, 0.06), CF(0, 4.30, 0), Color3.fromRGB(220, 245, 255), true)
		light.Transparency = 0.75
		for i = 1, 3 do
			local plane = group("Approach" .. i, CF(0, 0.2 + i * 1.1, 0), "Orbit", (if i % 2 == 0 then -1 else 1) * (0.25 + i * 0.06), 2.0 + i * 0.45, i * 2.1)
			piece(plane, "Fuselage", V(0.18, 0.20, 1.00), CF(), WHITE)
			piece(plane, "Wings", V(1.10, 0.05, 0.28), CF(0, -0.02, 0.02), Color3.fromRGB(190, 198, 210))
			piece(plane, "Tailfin", V(0.05, 0.28, 0.18), CF(0, 0.16, 0.42), Color3.fromRGB(229, 58, 82))
			piece(plane, "NavLight", V(0.08, 0.08, 0.08), CF(0.55, -0.02, 0.02), Color3.fromRGB(110, 255, 140), true, Enum.PartType.Ball)
		end
		emit("RadioWaves", V(0, 4.2, 0), "sparkles", Color3.fromRGB(110, 230, 255), 4, 0.16, 0.4, 180)
	elseif ghostType == "The Last Bus" then
		-- Wheels turning on the spot, headlights on, exhaust from the back, a bus stop sign, and the
		-- tickets of the passengers it never took.
		local axle = A(0, math.pi / 2, 0)
		for _, w in { { -2.62, -2.55, -0.60 }, { 2.62, -2.55, -0.60 }, { -2.62, -2.55, 4.60 }, { 2.62, -2.55, 4.60 } } do
			local wheel = group("BusWheel", CF(w[1], w[2], w[3]) * axle, "Spin", 1.8)
			piece(wheel, "Tyre", V(0.50, 1.20, 1.20), axle:Inverse(), INK, false, Enum.PartType.Cylinder)
			piece(wheel, "Hubcap", V(0.64, 0.60, 0.60), axle:Inverse(), Color3.fromRGB(176, 184, 196), false, Enum.PartType.Cylinder)
			piece(wheel, "HubBolt", V(0.70, 0.14, 0.14), CF(0.15, 0, 0) * axle:Inverse(), Color3.fromRGB(90, 96, 108))
		end
		local lights = group("BusLights", CF(0, -1.55, -2.10))
		lightAt(lights, Color3.fromRGB(255, 240, 200), 14, 1.2)
		emit("Exhaust", V(1.6, -2.4, 6.0), "smoke", Color3.fromRGB(150, 150, 160), 4, 0.9, 0.6, 20)
		local stop = group("BusStopSign", CF(-3.4, 1.4, -1.2), "Bob", 0.6)
		piece(stop, "SignPole", V(0.12, 2.40, 0.12), CF(0, -1.10, 0), Color3.fromRGB(176, 184, 196))
		piece(stop, "SignDisc", V(0.08, 1.00, 1.00), CF(0, 0.40, 0) * A(0, math.pi / 2, 0), Color3.fromRGB(229, 58, 82), false, Enum.PartType.Cylinder)
		piece(stop, "SignBar", V(0.80, 0.20, 0.10), CF(0, 0.40, -0.06), WHITE, true)
		for i = 1, 4 do
			local pass = group("UnusedTicket" .. i, CF(0, 0.8, 2.0), "Orbit", 0.22, 3.4, i * math.pi / 2)
			ticket(pass, Color3.fromRGB(255, 223, 133))
		end
		emit("StarDust", V(0, 2.0, 2.0), "sparkles", Color3.fromRGB(255, 220, 140), 4, 0.15, 0.3, 180)
	end
	-- The legs dissolve; skin and clothes above remain readable rather than see-through stacked planes.
	for _, side in { "Left", "Right" } do
		(model:FindFirstChild(side .. "LowerLeg") :: BasePart).Transparency = 0.43
		(model:FindFirstChild(side .. "Foot") :: BasePart).Transparency = 0.70
	end
	require(script.Parent.GhostAura).Build(model, rank, glow)
end

return E
