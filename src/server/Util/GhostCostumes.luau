--!strict
-- Fully dressed Roblox passengers. Solid body colors form the clothing; raised details
-- have a real clearance instead of transparent, almost-coplanar shells over the same surface.
local Rig = require(script.Parent.GhostRig)
local C = {}
local WHITE = Color3.fromRGB(237, 239, 245)
local INK = Color3.fromRGB(25, 30, 49)
local NAVY = Color3.fromRGB(34, 48, 83)
local GOLD = Color3.fromRGB(255, 200, 65)
local TEAL = Color3.fromRGB(32, 151, 151)
local RED = Color3.fromRGB(229, 58, 82)
local A = CFrame.Angles
local CF = CFrame.new
local V = Vector3.new

function C.Build(model: Model, ghostType: string, glow: Color3)
	local folder = Instance.new("Folder")
	folder.Name, folder.Parent = "Costume", model
	local function body(name: string): BasePart return model:FindFirstChild(name) :: BasePart end
	local function piece(name: string, on: string, size: Vector3, offset: CFrame, color: Color3, material: Enum.Material?, shape: Enum.PartType?): Part
		local anchor = body(on)
		local p = Rig.Part(folder, name, size, anchor.CFrame * offset, color, material, if material == Enum.Material.Glass then 0.18 else 0.025)
		if shape then p.Shape = shape end
		Rig.Weld(anchor, p)
		if string.find(name, "Broom") then p:SetAttribute("GroundProp", true) end
		return p
	end
	local function uniform(shirt: Color3, pants: Color3, cuffs: Color3?)
		for _, name in { "UpperTorso", "LowerTorso", "LeftUpperArm", "RightUpperArm", "LeftLowerArm", "RightLowerArm" } do
			body(name).Color, body(name).Transparency = shirt, 0.07
		end
		for _, name in { "LeftUpperLeg", "RightUpperLeg", "LeftLowerLeg", "RightLowerLeg", "LeftFoot", "RightFoot" } do
			body(name).Color, body(name).Transparency = pants, 0.12
		end
		if cuffs then
			for _, side in { "Left", "Right" } do
				piece(side .. "Cuff", side .. "LowerArm", V(0.70, 0.15, 0.88), CF(0, -0.27, 0), cuffs)
			end
		end
	end
	local function buttons(color: Color3, count: number)
		for i = 1, count do piece(`Button{i}`, "UpperTorso", V(0.10, 0.10, 0.09), CF(0, 0.42 - i * 0.23, -0.585), color, Enum.Material.Metal, Enum.PartType.Ball) end
	end
	local function cap(color: Color3, band: Color3)
		piece("CapCrown", "Head", V(0.32, 1.52, 1.52), CF(0, 0.72, 0) * A(0, 0, math.pi / 2), color, nil, Enum.PartType.Cylinder)
		piece("CapBand", "Head", V(0.15, 1.59, 1.59), CF(0, 0.58, 0) * A(0, 0, math.pi / 2), band, nil, Enum.PartType.Cylinder)
		piece("CapVisor", "Head", V(1.47, 0.11, 0.75), CF(0, 0.50, -0.55), INK)
		piece("CapCrest", "Head", V(0.28, 0.18, 0.09), CF(0, 0.68, -0.80), GOLD, Enum.Material.Metal)
	end
	local function lapels(color: Color3)
		for _, side in { -1, 1 } do
			piece("Lapel", "UpperTorso", V(0.20, 0.92, 0.10), CF(side * 0.50, 0.10, -0.59) * A(0, 0, side * -0.18), color)
		end
	end
	local function epaulettes(color: Color3)
		for _, side in { "Left", "Right" } do
			piece(side .. "Epaulette", side .. "UpperArm", V(0.72, 0.17, 0.96), CF(0, 0.51, 0), color, Enum.Material.Metal)
			for i = 1, 3 do piece(side .. `RankStripe{i}`, side .. "UpperArm", V(0.63, 0.065, 0.07), CF(0, 0.66, -0.27 + (i - 1) * 0.25), INK) end
		end
	end
	local function case(on: string, color: Color3)
		piece("Suitcase", on, V(0.54, 1.15, 1.35), CF(0, -0.63, 0), color)
		piece("CaseHandle", on, V(0.13, 0.27, 0.60), CF(0, 0.05, 0), GOLD, Enum.Material.Metal)
		for _, side in { -1, 1 } do piece("CaseTrim", on, V(0.61, 0.11, 1.42), CF(0, -0.63 + side * 0.40, 0), GOLD, Enum.Material.Metal) end
	end
	if ghostType == "The Napper" then
		uniform(Color3.fromRGB(116, 98, 185), Color3.fromRGB(66, 61, 111), WHITE)
		buttons(WHITE, 3)
		piece("PillowBack", "UpperTorso", V(1.15, 0.35, 0.42), CF(0, 0.65, 0.46), Color3.fromRGB(170, 187, 255), Enum.Material.Fabric)
		for _, side in { -1, 1 } do piece("PillowWing", "UpperTorso", V(0.33, 0.34, 0.85), CF(side * 0.57, 0.63, 0.12), Color3.fromRGB(170, 187, 255), Enum.Material.Fabric) end
		piece("SleepMask", "Head", V(1.02, 0.32, 0.16), CF(0, 0.12, -0.71), Color3.fromRGB(42, 42, 89), Enum.Material.Fabric)
		for _, side in { -1, 1 } do piece("StitchedEye", "Head", V(0.24, 0.035, 0.035), CF(side * 0.25, 0.13, -0.85), WHITE) end
		piece("Nightcap", "Head", V(1.15, 0.36, 1.13), CF(0, 0.67, 0) * A(0, 0, -0.13), Color3.fromRGB(111, 84, 178), Enum.Material.Fabric)
		piece("NightcapPom", "Head", V(0.30, 0.30, 0.30), CF(0.66, 0.66, 0), WHITE, nil, Enum.PartType.Ball)
	elseif ghostType == "Backpacker" then
		uniform(Color3.fromRGB(93, 128, 91), Color3.fromRGB(121, 99, 71), Color3.fromRGB(191, 164, 105))
		piece("Pack", "UpperTorso", V(1.65, 1.90, 0.86), CF(0, -0.15, 0.99), Color3.fromRGB(48, 78, 69), Enum.Material.Fabric)
		piece("PackPocket", "UpperTorso", V(1.12, 0.68, 0.24), CF(0, -0.51, 1.56), Color3.fromRGB(88, 113, 75), Enum.Material.Fabric)
		piece("RolledMat", "UpperTorso", V(1.95, 0.47, 0.47), CF(0, 0.88, 0.99), Color3.fromRGB(221, 165, 87), Enum.Material.Fabric, Enum.PartType.Cylinder)
		for _, side in { -1, 1 } do piece("PackStrap", "UpperTorso", V(0.17, 1.20, 0.10), CF(side * 0.66, 0, -0.59), Color3.fromRGB(48, 78, 69)) end
		cap(Color3.fromRGB(186, 158, 98), Color3.fromRGB(95, 73, 48))
		piece("Map", "LeftHand", V(0.55, 0.70, 0.07), CF(0, 0.12, -0.45) * A(-0.25, 0, 0), Color3.fromRGB(240, 225, 168))
	elseif ghostType == "Lost Kid" then
		uniform(Color3.fromRGB(46, 137, 208), Color3.fromRGB(44, 67, 109), Color3.fromRGB(255, 205, 64))
		piece("HoodPocket", "UpperTorso", V(1.05, 0.37, 0.14), CF(0, -0.35, -0.60), Color3.fromRGB(39, 105, 170))
		piece("Cap", "Head", V(1.43, 0.32, 1.39), CF(0, 0.66, 0), Color3.fromRGB(255, 205, 64))
		piece("CapPeak", "Head", V(1.13, 0.10, 0.65), CF(0, 0.48, -0.65), RED)
		piece("BalloonString", "RightHand", V(0.045, 2.35, 0.045), CF(0, 1.15, 0), WHITE)
		piece("Balloon", "RightHand", V(1.1, 1.36, 1.05), CF(0, 3.0, 0), RED, nil, Enum.PartType.Ball)
		for _, side in { -1, 1 } do piece("BalloonEye", "RightHand", V(0.09, 0.17, 0.06), CF(side * 0.20, 3.05, -0.49), WHITE) end
	elseif ghostType == "Businessman" then
		uniform(NAVY, Color3.fromRGB(35, 40, 61), WHITE)
		lapels(Color3.fromRGB(83, 103, 139))
		piece("ShirtFront", "UpperTorso", V(0.61, 1.02, 0.08), CF(0, 0.12, -0.58), WHITE)
		piece("Tie", "UpperTorso", V(0.20, 0.79, 0.08), CF(0, 0.01, -0.70), RED)
		piece("Hair", "Head", V(1.32, 0.26, 1.28), CF(0, 0.63, 0.02), Color3.fromRGB(56, 44, 50))
		piece("Watch", "LeftLowerArm", V(0.32, 0.30, 0.12), CF(0, -0.17, -0.54), GOLD, Enum.Material.Metal)
		case("LeftHand", Color3.fromRGB(72, 53, 46))
	elseif ghostType == "The Surfer" then
		uniform(Color3.fromRGB(237, 100, 103), Color3.fromRGB(38, 150, 178), Color3.fromRGB(249, 222, 108))
		piece("Surfboard", "UpperTorso", V(1.50, 4.80, 0.30), CF(0, 0.55, 0.96) * A(0, 0, -0.19), Color3.fromRGB(47, 216, 233), nil, Enum.PartType.Ball)
		piece("BoardStripe", "UpperTorso", V(0.20, 3.90, 0.035), CF(0, 0.55, 1.15) * A(0, 0, -0.19), Color3.fromRGB(255, 233, 148))
		piece("Hair", "Head", V(1.34, 0.35, 1.29), CF(0, 0.64, 0.03), Color3.fromRGB(245, 214, 116))
		for i = 1, 7 do
			local angle = (i - 1) * math.pi / 6
			piece(`LeiFlower{i}`, "UpperTorso", V(0.24, 0.24, 0.17), CF(math.cos(angle) * 0.58, 0.55 - math.sin(angle) * 0.50, -0.64), if i % 2 == 0 then WHITE else Color3.fromRGB(255, 208, 72), nil, Enum.PartType.Ball)
		end
	elseif ghostType == "Influencer" then
		uniform(Color3.fromRGB(202, 58, 164), Color3.fromRGB(60, 42, 97), Color3.fromRGB(126, 242, 246))
		piece("BobHairBack", "Head", V(1.45, 1.18, 0.44), CF(0, 0.09, 0.63), Color3.fromRGB(247, 116, 195))
		piece("HairTop", "Head", V(1.55, 0.27, 1.30), CF(0, 0.68, 0.07), Color3.fromRGB(247, 116, 195))
		for _, side in { -1, 1 } do
			piece("HairLock", "Head", V(0.20, 1.1, 0.66), CF(side * 0.72, 0.02, 0.12), Color3.fromRGB(247, 116, 195))
			piece("SunglassLens", "Head", V(0.45, 0.30, 0.12), CF(side * 0.28, 0.12, -0.73), Color3.fromRGB(72, 231, 235), Enum.Material.Glass)
		end
		piece("GlassesBridge", "Head", V(0.19, 0.075, 0.08), CF(0, 0.14, -0.77), WHITE)
		local phoneFrame = CF(0, 0.28, -0.15) * A(-1.70, 0, 0)
		piece("Phone", "RightHand", V(0.48, 0.83, 0.16), phoneFrame, INK)
		piece("PhoneScreen", "RightHand", V(0.37, 0.61, 0.035), phoneFrame * CF(0, 0, -0.105), Color3.fromRGB(91, 250, 255), Enum.Material.Neon)
		piece("RingLightGrip", "LeftHand", V(0.10, 1.10, 0.10), CF(0, 0.45, 0), INK)
		for i = 1, 12 do
			local t = i * math.pi / 6
			piece(`RingLight{i}`, "LeftHand", V(0.26, 0.11, 0.12), CF(math.cos(t) * 0.47, 1.31 + math.sin(t) * 0.47, 0) * A(0, 0, t + math.pi / 2), WHITE, Enum.Material.Neon)
		end
	elseif ghostType == "Flight Attendant" then
		uniform(Color3.fromRGB(62, 77, 159), NAVY, WHITE)
		lapels(Color3.fromRGB(163, 184, 255))
		buttons(GOLD, 3)
		cap(Color3.fromRGB(65, 78, 169), RED)
		piece("ScarfKnot", "UpperTorso", V(0.56, 0.27, 0.20), CF(0, 0.59, -0.65), RED, Enum.Material.Fabric)
		piece("ScarfTail", "UpperTorso", V(0.29, 0.79, 0.12), CF(0.38, 0.26, -0.69) * A(0, 0, -0.35), RED, Enum.Material.Fabric)
		case("LeftHand", Color3.fromRGB(97, 122, 213))
	elseif ghostType == "Pilot" then
		uniform(NAVY, INK, WHITE)
		cap(NAVY, GOLD)
		lapels(WHITE)
		buttons(GOLD, 4)
		epaulettes(GOLD)
		for _, side in { -1, 1 } do
			piece("CaptainWing", "UpperTorso", V(0.44, 0.12, 0.10), CF(side * 0.24, 0.33, -0.67) * A(0, 0, side * 0.13), GOLD, Enum.Material.Metal)
			piece("CapeWing", "UpperTorso", V(0.90, 2.15, 0.15), CF(side * 0.78, -0.32, 0.78) * A(0, side * 0.20, side * -0.10), Color3.fromRGB(60, 103, 167), Enum.Material.Fabric)
			piece("CapeGoldEdge", "UpperTorso", V(0.13, 2.15, 0.10), CF(side * 1.20, -0.32, 0.82) * A(0, 0, side * -0.10), GOLD, Enum.Material.Metal)
		end
	elseif ghostType == "The DJ" then
		uniform(Color3.fromRGB(91, 41, 153), Color3.fromRGB(32, 35, 72), Color3.fromRGB(53, 235, 248))
		lapels(Color3.fromRGB(198, 102, 255))
		piece("HeadphoneBand", "Head", V(1.60, 0.16, 0.30), CF(0, 0.72, 0), INK)
		for _, side in { -1, 1 } do
			piece("HeadphoneCup", "Head", V(0.31, 0.78, 0.75), CF(side * 0.79, 0.08, 0), INK)
			piece("HeadphoneGlow", "Head", V(0.08, 0.52, 0.51), CF(side * 1.0, 0.08, 0), glow, Enum.Material.Neon)
		end
		for i = 1, 5 do piece(`JacketEQ{i}`, "UpperTorso", V(0.13, 0.18 + i * 0.10, 0.08), CF(-0.4 + (i - 1) * 0.20, 0, -0.59), if i % 2 == 0 then Color3.fromRGB(58, 245, 252) else glow, Enum.Material.Neon) end
	elseif ghostType == "The Cleaner" then
		uniform(Color3.fromRGB(34, 109, 113), Color3.fromRGB(30, 58, 72), GOLD)
		cap(TEAL, GOLD)
		lapels(Color3.fromRGB(116, 245, 222))
		buttons(GOLD, 4)
		epaulettes(Color3.fromRGB(81, 188, 170))
		piece("PowerPack", "UpperTorso", V(1.55, 1.80, 0.68), CF(0, 0.10, 0.93), INK, Enum.Material.Metal)
		for _, side in { -1, 1 } do
			piece("SpectralTank", "UpperTorso", V(1.55, 0.47, 0.47), CF(side * 0.56, 0.15, 1.25) * A(0, 0, math.pi / 2), glow, Enum.Material.Neon, Enum.PartType.Cylinder)
			piece("CoatTail", "UpperTorso", V(0.67, 1.18, 0.15), CF(side * 0.56, -1.05, 0.64) * A(0, 0, side * -0.13), TEAL, Enum.Material.Fabric)
		end
		piece("BroomHandle", "RightHand", V(0.15, 4.40, 0.15), CF(0, 0.55, 0), GOLD, Enum.Material.Metal)
		piece("BroomHead", "RightHand", V(1.52, 0.39, 0.66), CF(0, -1.70, 0), INK)
		for i = 1, 7 do piece(`BroomBristle{i}`, "RightHand", V(0.13, 0.38, 0.49), CF(-0.63 + (i - 1) * 0.21, -1.99, 0), glow, Enum.Material.Neon) end
		piece("BroomCore", "RightHand", V(0.27, 0.70, 0.27), CF(0, 0.60, 0), glow, Enum.Material.Neon, Enum.PartType.Cylinder)
	elseif ghostType == "Final Call" then
		uniform(Color3.fromRGB(58, 48, 88), Color3.fromRGB(28, 33, 54), GOLD)
		cap(Color3.fromRGB(83, 63, 42), GOLD)
		lapels(GOLD)
		buttons(Color3.fromRGB(137, 88, 33), 4)
		epaulettes(GOLD)
		for _, side in { -1, 1 } do
			piece("LongCoat", "UpperTorso", V(0.81, 1.62, 0.19), CF(side * 0.57, -1.17, 0.74) * A(0, 0, side * -0.14), Color3.fromRGB(101, 65, 116), Enum.Material.Fabric)
			for i = 1, 3 do
				local mantle = CF(side * (0.95 + i * 0.43), 0.25 - i * 0.28, 0.97 + i * 0.05) * A(0, 0, side * -0.12)
				piece("ClockMantle", "UpperTorso", V(0.40, 1.55, 0.16), mantle, Color3.fromRGB(74, 51, 107), Enum.Material.Fabric)
				piece("ClockMantleGoldEdge", "UpperTorso", V(0.075, 1.42, 0.07), mantle * CF(side * 0.14, 0, -0.14), GOLD, Enum.Material.Metal)
			end
		end
		piece("BoardingScroll", "RightHand", V(0.72, 1.1, 0.10), CF(0, 0.43, -0.52), Color3.fromRGB(255, 235, 169))
		for i = 1, 4 do piece(`ScrollLine{i}`, "RightHand", V(0.51, 0.045, 0.03), CF(0, 0.75 - i * 0.15, -0.62), Color3.fromRGB(157, 91, 25)) end
	elseif ghostType == "Still Waiting" then
		uniform(Color3.fromRGB(29, 59, 71), Color3.fromRGB(31, 44, 62), GOLD)
		lapels(Color3.fromRGB(69, 235, 186))
		buttons(GOLD, 4)
		epaulettes(GOLD)
		piece("CrownBand", "Head", V(0.18, 1.59, 1.59), CF(0, 0.70, 0) * A(0, 0, math.pi / 2), GOLD, Enum.Material.Metal, Enum.PartType.Cylinder)
		for i = 1, 7 do
			local t = (i - 1) * math.pi * 2 / 7
			piece(`CrownSpire{i}`, "Head", V(0.13, if i % 2 == 0 then 0.42 else 0.65, 0.13), CF(math.cos(t) * 0.65, 1.05, math.sin(t) * 0.65), if i % 2 == 0 then GOLD else glow, Enum.Material.Neon)
		end
		piece("ThroneTrunk", "HumanoidRootPart", V(3.30, 0.72, 2.25), CF(0, -1.92, 0.20), Color3.fromRGB(42, 59, 74), Enum.Material.Leather)
		piece("ThroneSeat", "HumanoidRootPart", V(3.12, 0.28, 2.20), CF(0, -1.38, 0.05), Color3.fromRGB(35, 119, 102), Enum.Material.Fabric)
		piece("ThroneBack", "HumanoidRootPart", V(3.03, 2.70, 0.27), CF(0, 0.10, 1.08), Color3.fromRGB(31, 78, 81), Enum.Material.Fabric)
		for _, side in { -1, 1 } do
			piece("ThronePillar", "HumanoidRootPart", V(0.24, 3.50, 0.34), CF(side * 1.52, -0.14, 1.08), GOLD, Enum.Material.Metal)
			piece("ThroneArm", "HumanoidRootPart", V(0.28, 0.30, 2.15), CF(side * 1.46, -0.24, 0), GOLD, Enum.Material.Metal)
			piece("TrunkBuckle", "HumanoidRootPart", V(0.29, 0.39, 0.11), CF(side * 0.92, -1.89, -0.99), GOLD, Enum.Material.Metal)
		end
		piece("ThroneCrest", "HumanoidRootPart", V(3.34, 0.28, 0.35), CF(0, 1.64, 1.08), GOLD, Enum.Material.Metal)
	end
end

return C
