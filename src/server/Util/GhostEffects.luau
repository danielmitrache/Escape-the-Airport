--!strict
-- Rarity changes the silhouette, not just the particle count. All hero geometry also survives in ViewportFrames.
local Rig = require(script.Parent.GhostRig)
local E = {}
local CF, V, A = CFrame.new, Vector3.new, CFrame.Angles
local INK, GOLD = Color3.fromRGB(25, 33, 55), Color3.fromRGB(255, 203, 70)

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
	end
	-- The legs dissolve; skin and clothes above remain readable rather than see-through stacked planes.
	for _, side in { "Left", "Right" } do
		(model:FindFirstChild(side .. "LowerLeg") :: BasePart).Transparency = 0.43
		(model:FindFirstChild(side .. "Foot") :: BasePart).Transparency = 0.70
	end
	require(script.Parent.GhostAura).Build(model, rank, glow)
end

return E
