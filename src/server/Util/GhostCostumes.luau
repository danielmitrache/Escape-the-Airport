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
	elseif ghostType == "The Shopper" then
		uniform(Color3.fromRGB(236, 104, 150), Color3.fromRGB(232, 218, 192), WHITE)
		local hair = Color3.fromRGB(250, 214, 118)
		piece("Hair", "Head", V(1.40, 0.30, 1.34), CF(0, 0.66, 0.03), hair)
		piece("HairBack", "Head", V(1.40, 0.95, 0.30), CF(0, 0.15, 0.69), hair)
		piece("HairBun", "Head", V(0.58, 0.58, 0.58), CF(0, 0.98, 0.38), hair, nil, Enum.PartType.Ball)
		for _, side in { -1, 1 } do piece("HairSide", "Head", V(0.20, 0.95, 1.05), CF(side * 0.72, 0.18, 0.12), hair) end
		-- Sunglasses pushed up into the hair, a string of pearls and gold earrings.
		for _, side in { -1, 1 } do
			piece("ShadeLens", "Head", V(0.42, 0.24, 0.08), CF(side * 0.27, 0.45, -0.70), INK)
			piece("Earring", "Head", V(0.14, 0.14, 0.14), CF(side * 0.70, -0.18, 0), GOLD, Enum.Material.Metal, Enum.PartType.Ball)
		end
		piece("ShadeBridge", "Head", V(0.16, 0.06, 0.07), CF(0, 0.47, -0.72), GOLD, Enum.Material.Metal)
		for i = 1, 7 do
			local t = (i - 4) * 0.36
			piece(`Pearl{i}`, "UpperTorso", V(0.13, 0.13, 0.13), CF(math.sin(t) * 0.48, 0.58 - math.cos(t) * 0.22, -0.56), WHITE, Enum.Material.Glass, Enum.PartType.Ball)
		end
		piece("Belt", "LowerTorso", V(1.80, 0.16, 0.98), CF(0, 0.26, 0), GOLD, Enum.Material.Metal)
		-- A shopping bag in each hand, rope handles and a band with the shop's colour.
		for _, bag in { { "Left", -1, Color3.fromRGB(255, 196, 64), Color3.fromRGB(39, 41, 60) }, { "Right", 1, Color3.fromRGB(255, 124, 178), WHITE } } do
			local hand, side, color, band = bag[1] :: string, bag[2] :: number, bag[3] :: Color3, bag[4] :: Color3
			-- Broad side to the front, held a little out from the leg.
			local at = CF(side * 0.20, -0.95, 0)
			piece(hand .. "Bag", hand .. "Hand", V(1.05, 1.10, 0.42), at, color, Enum.Material.Fabric)
			piece(hand .. "BagBand", hand .. "Hand", V(1.09, 0.24, 0.46), at * CF(0, 0.28, 0), band)
			piece(hand .. "BagLogo", hand .. "Hand", V(0.36, 0.36, 0.05), at * CF(0, -0.15, -0.24), band, nil, Enum.PartType.Ball)
			piece(hand .. "BagTissue", hand .. "Hand", V(0.80, 0.30, 0.28), at * CF(0, 0.62, 0) * A(0, 0, side * 0.2), WHITE, Enum.Material.Fabric)
			for _, x in { -0.30, 0.30 } do piece(hand .. "BagRope", hand .. "Hand", V(0.06, 0.45, 0.06), at * CF(x, 0.75, 0), band) end
		end
	elseif ghostType == "Plane Spotter" then
		local anorak, dark = Color3.fromRGB(78, 122, 76), Color3.fromRGB(52, 86, 54)
		uniform(anorak, Color3.fromRGB(152, 136, 98), dark)
		piece("HoodTop", "Head", V(1.46, 0.32, 1.40), CF(0, 0.66, 0.06), anorak, Enum.Material.Fabric)
		piece("HoodBack", "Head", V(1.46, 1.05, 0.34), CF(0, 0.10, 0.72), anorak, Enum.Material.Fabric)
		for _, side in { -1, 1 } do piece("HoodSide", "Head", V(0.16, 0.95, 1.10), CF(side * 0.72, 0.15, 0.12), anorak, Enum.Material.Fabric) end
		piece("Zip", "UpperTorso", V(0.07, 1.18, 0.07), CF(0, 0.02, -0.54), Color3.fromRGB(190, 195, 200), Enum.Material.Metal)
		for _, side in { -1, 1 } do
			piece("ChestPocket", "UpperTorso", V(0.44, 0.34, 0.09), CF(side * 0.52, 0.12, -0.55), dark, Enum.Material.Fabric)
			piece("PocketFlap", "UpperTorso", V(0.48, 0.10, 0.12), CF(side * 0.52, 0.31, -0.57), dark, Enum.Material.Fabric)
			-- Round glasses.
			piece("GlassRim", "Head", V(0.10, 0.34, 0.34), CF(side * 0.27, 0.12, -0.68) * A(0, math.pi / 2, 0), INK, nil, Enum.PartType.Cylinder)
		end
		piece("GlassBridge", "Head", V(0.16, 0.05, 0.06), CF(0, 0.15, -0.70), INK)
		-- Binoculars on a strap round the neck.
		for _, side in { -1, 1 } do
			piece("BinocularBarrel", "UpperTorso", V(0.52, 0.30, 0.30), CF(side * 0.17, -0.22, -0.78) * A(0, math.pi / 2, 0), INK, Enum.Material.Metal, Enum.PartType.Cylinder)
			piece("BinocularLens", "UpperTorso", V(0.06, 0.24, 0.24), CF(side * 0.17, -0.22, -1.05) * A(0, math.pi / 2, 0), Color3.fromRGB(120, 210, 255), Enum.Material.Neon, Enum.PartType.Cylinder)
			piece("BinocularStrap", "UpperTorso", V(0.08, 0.95, 0.06), CF(side * 0.30, 0.25, -0.58) * A(0, 0, side * 0.35), Color3.fromRGB(120, 70, 40))
		end
		piece("BinocularHinge", "UpperTorso", V(0.16, 0.14, 0.40), CF(0, -0.22, -0.78), Color3.fromRGB(60, 64, 76), Enum.Material.Metal)
		-- The logbook and its pen.
		piece("Logbook", "LeftHand", V(0.62, 0.78, 0.10), CF(0, 0.16, -0.46) * A(-0.35, 0, 0), Color3.fromRGB(250, 214, 80))
		for i = 1, 4 do piece(`LogLine{i}`, "LeftHand", V(0.44, 0.04, 0.03), CF(0, 0.40 - i * 0.12, -0.52 - i * 0.04) * A(-0.35, 0, 0), INK) end
		piece("Pen", "RightHand", V(0.07, 0.52, 0.07), CF(0, 0.20, -0.32) * A(-0.6, 0, 0), RED)
	elseif ghostType == "Baggage Handler" then
		local orange, silver = Color3.fromRGB(255, 128, 34), Color3.fromRGB(222, 232, 238)
		uniform(orange, Color3.fromRGB(38, 48, 80), Color3.fromRGB(60, 62, 72))
		for _, name in { "LeftHand", "RightHand" } do body(name).Color, body(name).Transparency = Color3.fromRGB(86, 88, 96), 0 end
		-- Reflective bands round the vest and over the shoulders.
		for _, y in { -0.22, 0.18 } do piece("ReflectiveBand", "UpperTorso", V(2.08, 0.13, 1.08), CF(0, y, 0), silver, Enum.Material.Neon) end
		for _, side in { -1, 1 } do piece("ReflectiveBrace", "UpperTorso", V(0.14, 1.34, 1.08), CF(side * 0.48, 0, 0), silver, Enum.Material.Neon) end
		piece("Beanie", "Head", V(1.40, 0.42, 1.36), CF(0, 0.62, 0.02), Color3.fromRGB(46, 50, 66), Enum.Material.Fabric)
		piece("EarDefenderBand", "Head", V(1.62, 0.16, 0.28), CF(0, 0.86, 0), Color3.fromRGB(255, 205, 40))
		for _, side in { -1, 1 } do
			piece("EarDefender", "Head", V(0.34, 0.72, 0.72), CF(side * 0.80, 0.08, 0), Color3.fromRGB(255, 205, 40))
			piece("EarDefenderPad", "Head", V(0.08, 0.50, 0.50), CF(side * 0.99, 0.08, 0), INK)
		end
		-- A battered suitcase up on the right shoulder, covered in stickers.
		local case = CF(0.70, 1.42, 0.42) * A(0, 0.35, -0.10)
		piece("ShoulderCase", "UpperTorso", V(1.55, 0.62, 1.20), case, Color3.fromRGB(118, 78, 52), Enum.Material.Leather)
		piece("CaseStrap", "UpperTorso", V(1.60, 0.66, 0.16), case, Color3.fromRGB(70, 46, 32))
		for i, sticker in { { -0.45, Color3.fromRGB(255, 205, 64) }, { 0.05, Color3.fromRGB(80, 190, 255) }, { 0.45, RED } } do
			piece(`CaseSticker{i}`, "UpperTorso", V(0.32, 0.34, 0.05), case * CF(sticker[1] :: number, 0, -0.63) * A(0, 0, i * 0.3), sticker[2] :: Color3)
		end
		piece("RadioClip", "LowerTorso", V(0.24, 0.40, 0.16), CF(0.72, 0.15, -0.50), INK)
	elseif ghostType == "Security Guard" then
		uniform(Color3.fromRGB(150, 182, 222), Color3.fromRGB(34, 44, 74), NAVY)
		cap(NAVY, Color3.fromRGB(250, 210, 60))
		piece("VestFront", "UpperTorso", V(1.66, 1.06, 0.12), CF(0, 0.02, -0.56), INK)
		local back = piece("VestBack", "UpperTorso", V(1.70, 1.06, 0.12), CF(0, 0.02, 0.56), INK)
		local label = Instance.new("SurfaceGui")
		label.Name, label.Face, label.CanvasSize, label.LightInfluence = "VestLabel", Enum.NormalId.Back, Vector2.new(340, 210), 0
		label.Parent = back
		local text = Instance.new("TextLabel")
		text.Size, text.Position, text.BackgroundTransparency = UDim2.fromScale(1, 0.4), UDim2.fromScale(0, 0.1), 1
		text.Font, text.TextScaled, text.Text, text.TextColor3 = Enum.Font.FredokaOne, true, "SECURITY", Color3.fromRGB(255, 214, 60)
		text.Parent = label
		piece("Badge", "UpperTorso", V(0.26, 0.32, 0.06), CF(-0.45, 0.30, -0.65), GOLD, Enum.Material.Metal)
		piece("Radio", "UpperTorso", V(0.24, 0.40, 0.18), CF(0.50, 0.30, -0.70), Color3.fromRGB(40, 44, 52))
		piece("RadioAntenna", "UpperTorso", V(0.05, 0.40, 0.05), CF(0.58, 0.68, -0.70), INK)
		piece("RadioLed", "UpperTorso", V(0.07, 0.07, 0.05), CF(0.45, 0.43, -0.80), RED, Enum.Material.Neon, Enum.PartType.Ball)
		piece("DutyBelt", "LowerTorso", V(1.82, 0.20, 1.00), CF(0, 0.26, 0), INK, Enum.Material.Leather)
		for _, x in { -0.62, -0.20, 0.62 } do piece("BeltPouch", "LowerTorso", V(0.30, 0.34, 0.18), CF(x, 0.18, -0.55), Color3.fromRGB(40, 44, 52)) end
		piece("BeltBuckle", "LowerTorso", V(0.24, 0.16, 0.06), CF(0.20, 0.26, -0.53), GOLD, Enum.Material.Metal)
		-- The wand, its paddle ringed in green.
		piece("WandGrip", "RightHand", V(0.20, 0.55, 0.20), CF(0, -0.10, 0), INK)
		local paddle = CF(0, -0.85, 0)
		piece("WandPaddle", "RightHand", V(0.16, 1.00, 0.60), paddle, Color3.fromRGB(70, 76, 88))
		piece("WandRing", "RightHand", V(0.20, 0.80, 0.42), paddle, Color3.fromRGB(90, 255, 140), Enum.Material.Neon)
		piece("WandFace", "RightHand", V(0.24, 0.62, 0.30), paddle, Color3.fromRGB(70, 76, 88))
		-- A grey scanner tray with somebody's keys in it.
		-- The arm is held out in front, so the tray is turned to lie flat in front of the hand.
		local tray = CF(0, -0.45, -0.10) * A(-math.pi / 2, 0, 0)
		piece("Tray", "LeftHand", V(1.20, 0.12, 0.80), tray, Color3.fromRGB(150, 156, 166))
		for _, side in { -1, 1 } do
			piece("TrayLip", "LeftHand", V(1.20, 0.22, 0.08), tray * CF(0, 0.12, side * 0.40), Color3.fromRGB(150, 156, 166))
			piece("TrayLip", "LeftHand", V(0.08, 0.22, 0.80), tray * CF(side * 0.60, 0.12, 0), Color3.fromRGB(150, 156, 166))
		end
		piece("TrayKeys", "LeftHand", V(0.30, 0.06, 0.18), tray * CF(0.20, 0.10, 0), GOLD, Enum.Material.Metal)
		piece("TrayPhone", "LeftHand", V(0.25, 0.05, 0.40), tray * CF(-0.25, 0.10, 0), INK)
	elseif ghostType == "Sky Chef" then
		uniform(Color3.fromRGB(242, 242, 236), Color3.fromRGB(58, 60, 72), RED)
		piece("Toque", "Head", V(0.95, 1.18, 1.18), CF(0, 1.06, 0) * A(0, 0, math.pi / 2), WHITE, Enum.Material.Fabric, Enum.PartType.Cylinder)
		piece("ToquePuff", "Head", V(1.60, 0.85, 1.60), CF(0, 1.62, 0), WHITE, Enum.Material.Fabric, Enum.PartType.Ball)
		piece("ToqueBand", "Head", V(0.22, 1.36, 1.36), CF(0, 0.62, 0) * A(0, 0, math.pi / 2), Color3.fromRGB(222, 222, 216), Enum.Material.Fabric, Enum.PartType.Cylinder)
		for _, side in { -1, 1 } do
			piece("Moustache", "Head", V(0.34, 0.11, 0.08), CF(side * 0.17, -0.08, -0.68) * A(0, 0, side * -0.30), Color3.fromRGB(60, 44, 36))
			for i = 1, 3 do piece("JacketButton", "UpperTorso", V(0.10, 0.10, 0.08), CF(side * 0.32, 0.45 - i * 0.28, -0.55), INK, nil, Enum.PartType.Ball) end
		end
		piece("Neckerchief", "UpperTorso", V(0.58, 0.26, 0.20), CF(0, 0.58, -0.62), RED, Enum.Material.Fabric)
		piece("Apron", "LowerTorso", V(1.55, 1.40, 0.08), CF(0, -0.42, -0.53), WHITE, Enum.Material.Fabric)
		piece("ApronPocket", "LowerTorso", V(0.70, 0.36, 0.06), CF(0, -0.30, -0.60), Color3.fromRGB(222, 222, 216), Enum.Material.Fabric)
		piece("ApronTie", "LowerTorso", V(1.82, 0.14, 1.02), CF(0, 0.22, 0), Color3.fromRGB(222, 222, 216), Enum.Material.Fabric)
		-- The meal tray, up on one palm: a silver tray, a cloche and the meal boxes beside it.
		local tray = CF(0, 0.32, 0)
		piece("ServingTray", "LeftHand", V(1.80, 0.10, 1.25), tray, Color3.fromRGB(205, 212, 222), Enum.Material.Metal)
		piece("TrayRim", "LeftHand", V(1.90, 0.06, 1.35), tray * CF(0, -0.07, 0), GOLD, Enum.Material.Metal)
		piece("Cloche", "LeftHand", V(0.95, 0.78, 0.80), tray * CF(-0.20, 0.38, 0), Color3.fromRGB(225, 230, 238), Enum.Material.Metal, Enum.PartType.Ball)
		piece("ClocheKnob", "LeftHand", V(0.16, 0.16, 0.16), tray * CF(-0.20, 0.80, 0), GOLD, Enum.Material.Metal, Enum.PartType.Ball)
		piece("MealBox", "LeftHand", V(0.42, 0.20, 0.55), tray * CF(0.55, 0.14, 0.18), Color3.fromRGB(230, 230, 240))
		piece("MealFoil", "LeftHand", V(0.38, 0.04, 0.50), tray * CF(0.55, 0.26, 0.18), Color3.fromRGB(196, 204, 214), Enum.Material.Foil)
		piece("Ladle", "RightHand", V(0.08, 0.95, 0.08), CF(0, 0.10, 0), Color3.fromRGB(200, 205, 214), Enum.Material.Metal)
		piece("LadleBowl", "RightHand", V(0.36, 0.30, 0.36), CF(0, 0.62, -0.10), Color3.fromRGB(200, 205, 214), Enum.Material.Metal, Enum.PartType.Ball)
	elseif ghostType == "Air Traffic Controller" then
		uniform(Color3.fromRGB(228, 234, 240), Color3.fromRGB(48, 54, 70), Color3.fromRGB(110, 220, 140))
		piece("Tie", "UpperTorso", V(0.20, 0.80, 0.08), CF(0, 0.02, -0.56), Color3.fromRGB(32, 110, 70))
		piece("Hair", "Head", V(1.34, 0.26, 1.30), CF(0, 0.64, 0.03), Color3.fromRGB(70, 56, 44))
		-- Headset: band, one cup, and a microphone on a boom to the mouth.
		piece("HeadsetBand", "Head", V(1.56, 0.12, 0.24), CF(0, 0.80, 0), INK)
		piece("HeadsetCup", "Head", V(0.30, 0.62, 0.62), CF(-0.78, 0.06, 0), INK)
		piece("HeadsetCupLight", "Head", V(0.06, 0.36, 0.36), CF(-0.95, 0.06, 0), Color3.fromRGB(110, 255, 160), Enum.Material.Neon)
		piece("MicBoom", "Head", V(0.06, 0.06, 0.62), CF(-0.62, -0.22, -0.40) * A(0, -0.55, 0), INK)
		piece("MicTip", "Head", V(0.16, 0.16, 0.16), CF(-0.40, -0.26, -0.72), INK, nil, Enum.PartType.Ball)
		piece("Lanyard", "UpperTorso", V(0.06, 0.80, 0.06), CF(0.30, 0.22, -0.54) * A(0, 0, -0.25), Color3.fromRGB(32, 110, 70))
		piece("IdCard", "UpperTorso", V(0.32, 0.42, 0.05), CF(0.42, -0.25, -0.57), WHITE)
		piece("IdPhoto", "UpperTorso", V(0.16, 0.18, 0.03), CF(0.42, -0.18, -0.61), Color3.fromRGB(110, 220, 140))
		-- The light wands, one in each hand.
		for _, side in { "Left", "Right" } do
			piece(side .. "WandGrip", side .. "Hand", V(0.22, 0.40, 0.22), CF(0, -0.05, 0), INK)
			piece(side .. "Wand", side .. "Hand", V(0.20, 1.55, 0.20), CF(0, -0.98, 0), Color3.fromRGB(255, 132, 40), Enum.Material.Neon)
			piece(side .. "WandTip", side .. "Hand", V(0.24, 0.12, 0.24), CF(0, -1.80, 0), Color3.fromRGB(255, 220, 160), Enum.Material.Neon)
		end
	elseif ghostType == "Lost Property" then
		local coat = Color3.fromRGB(128, 96, 64)
		uniform(Color3.fromRGB(150, 112, 72), Color3.fromRGB(88, 70, 54), Color3.fromRGB(205, 172, 112))
		-- An old trench coat and a fedora.
		for _, side in { -1, 1 } do
			piece("CoatTail", "UpperTorso", V(0.80, 1.60, 0.16), CF(side * 0.56, -1.12, 0.58) * A(0, 0, side * -0.12), coat, Enum.Material.Fabric)
			piece("CoatLapel", "UpperTorso", V(0.24, 1.00, 0.10), CF(side * 0.48, 0.12, -0.58) * A(0, 0, side * -0.20), coat, Enum.Material.Fabric)
		end
		piece("CoatBelt", "LowerTorso", V(1.82, 0.20, 1.00), CF(0, 0.26, 0), Color3.fromRGB(96, 70, 46), Enum.Material.Leather)
		piece("FedoraBrim", "Head", V(0.10, 2.00, 2.00), CF(0, 0.62, 0) * A(0, 0, math.pi / 2), Color3.fromRGB(80, 64, 50), Enum.Material.Fabric, Enum.PartType.Cylinder)
		piece("FedoraCrown", "Head", V(0.62, 1.32, 1.32), CF(0, 0.94, 0) * A(0, 0, math.pi / 2), Color3.fromRGB(80, 64, 50), Enum.Material.Fabric, Enum.PartType.Cylinder)
		piece("FedoraBand", "Head", V(0.14, 1.38, 1.38), CF(0, 0.74, 0) * A(0, 0, math.pi / 2), Color3.fromRGB(150, 40, 46), Enum.Material.Fabric, Enum.PartType.Cylinder)
		piece("Scarf", "UpperTorso", V(1.30, 0.28, 1.12), CF(0, 0.62, 0), Color3.fromRGB(176, 66, 60), Enum.Material.Fabric)
		piece("ScarfEnd", "UpperTorso", V(0.30, 0.90, 0.10), CF(-0.32, 0.10, -0.64) * A(0, 0, 0.15), Color3.fromRGB(176, 66, 60), Enum.Material.Fabric)
		-- Luggage tags everywhere, on little strings.
		local tags = {
			{ "UpperTorso", CF(0.55, -0.20, -0.58) * A(0, 0, 0.30) }, { "UpperTorso", CF(-0.62, -0.35, -0.58) * A(0, 0, -0.40) },
			{ "UpperTorso", CF(0.35, 0.10, 0.58) * A(0, 0, -0.25) }, { "UpperTorso", CF(-0.40, -0.30, 0.58) * A(0, 0, 0.35) },
			{ "LeftUpperArm", CF(-0.36, 0, -0.10) * A(0, math.pi / 2, 0.30) }, { "RightUpperArm", CF(0.36, -0.10, 0) * A(0, -math.pi / 2, -0.30) },
			{ "LowerTorso", CF(0.55, -0.15, -0.50) * A(0, 0, 0.45) }, { "LeftLowerArm", CF(0, -0.10, -0.42) * A(0, 0, -0.30) },
		}
		for i, tag in tags do
			local color = ({ Color3.fromRGB(250, 235, 196), Color3.fromRGB(255, 170, 70), Color3.fromRGB(110, 176, 230) })[i % 3 + 1]
			local spot = tag[2] :: CFrame
			piece(`LostTag{i}`, tag[1] :: string, V(0.26, 0.40, 0.04), spot, color)
			piece(`LostTagHole{i}`, tag[1] :: string, V(0.07, 0.07, 0.05), spot * CF(0, 0.13, -0.01), INK, nil, Enum.PartType.Ball)
			piece(`LostTagString{i}`, tag[1] :: string, V(0.03, 0.22, 0.03), spot * CF(0, 0.29, 0), WHITE)
		end
		-- A closed black umbrella, used as a walking stick.
		piece("UmbrellaShaft", "RightHand", V(0.08, 2.30, 0.08), CF(0, -1.05, 0), Color3.fromRGB(60, 50, 44), Enum.Material.Wood)
		piece("UmbrellaCanopy", "RightHand", V(0.40, 1.50, 0.40), CF(0, -1.25, 0), INK, Enum.Material.Fabric, Enum.PartType.Ball)
		piece("UmbrellaHook", "RightHand", V(0.30, 0.10, 0.10), CF(0.10, 0.18, 0), Color3.fromRGB(60, 50, 44), Enum.Material.Wood)
	elseif ghostType == "Jet Lag" then
		local robe = Color3.fromRGB(118, 106, 198)
		uniform(robe, Color3.fromRGB(86, 78, 150), WHITE)
		for _, name in { "LeftFoot", "RightFoot" } do body(name).Color = WHITE end
		for _, side in { -1, 1 } do
			piece("RobeCollar", "UpperTorso", V(0.30, 1.10, 0.14), CF(side * 0.40, 0.10, -0.57) * A(0, 0, side * -0.26), Color3.fromRGB(232, 228, 255), Enum.Material.Fabric)
			piece("Slipper", side < 0 and "LeftFoot" or "RightFoot", V(0.30, 0.30, 0.30), CF(0, 0.12, -0.58), Color3.fromRGB(255, 190, 220), Enum.Material.Fabric, Enum.PartType.Ball)
			-- Half-shut eyelids.
			piece("Eyelid", "Head", V(0.26, 0.12, 0.08), CF(side * 0.23, 0.22, -0.68), Color3.fromRGB(70, 60, 130))
			piece("EyeBag", "Head", V(0.22, 0.05, 0.06), CF(side * 0.23, 0.0, -0.67), Color3.fromRGB(150, 130, 200))
		end
		piece("RobeSash", "LowerTorso", V(1.82, 0.20, 1.00), CF(0, 0.24, 0), Color3.fromRGB(232, 228, 255), Enum.Material.Fabric)
		piece("SashKnot", "LowerTorso", V(0.30, 0.26, 0.20), CF(0.40, 0.22, -0.56), Color3.fromRGB(232, 228, 255), Enum.Material.Fabric)
		piece("SashTail", "LowerTorso", V(0.14, 0.60, 0.08), CF(0.50, -0.14, -0.58) * A(0, 0, 0.2), Color3.fromRGB(232, 228, 255), Enum.Material.Fabric)
		-- The travel pillow round the neck and the eye mask pushed up.
		for i = 1, 5 do
			local t = (i - 3) * 0.55
			piece(`NeckPillow{i}`, "UpperTorso", V(0.44, 0.40, 0.44), CF(math.sin(t) * 0.62, 0.72, math.cos(t) * 0.42), Color3.fromRGB(190, 176, 255), Enum.Material.Fabric, Enum.PartType.Ball)
		end
		piece("EyeMask", "Head", V(1.36, 0.28, 1.36), CF(0, 0.48, 0), Color3.fromRGB(42, 40, 90), Enum.Material.Fabric)
		for i = 1, 6 do
			local t = i * math.pi / 3
			piece(`HairSpike{i}`, "Head", V(0.18, 0.38, 0.18), CF(math.cos(t) * 0.40, 0.75, math.sin(t) * 0.40) * A(math.sin(t) * 0.5, 0, -math.cos(t) * 0.5), Color3.fromRGB(70, 56, 60))
		end
		-- Coffee, very large.
		local cup = CF(0, 0.25, -0.30)
		piece("CoffeeCup", "RightHand", V(0.52, 0.34, 0.34), cup * A(0, 0, math.pi / 2), WHITE, nil, Enum.PartType.Cylinder)
		piece("CoffeeSleeve", "RightHand", V(0.24, 0.38, 0.38), cup * A(0, 0, math.pi / 2), Color3.fromRGB(150, 100, 60), nil, Enum.PartType.Cylinder)
		piece("CoffeeLid", "RightHand", V(0.08, 0.38, 0.38), cup * CF(0, 0.29, 0) * A(0, 0, math.pi / 2), Color3.fromRGB(70, 56, 50), nil, Enum.PartType.Cylinder)
	elseif ghostType == "Flight 404" then
		local leather = Color3.fromRGB(104, 70, 46)
		uniform(Color3.fromRGB(40, 54, 88), INK, GOLD)
		cap(INK, GOLD)
		lapels(Color3.fromRGB(196, 170, 120))
		buttons(GOLD, 4)
		epaulettes(GOLD)
		-- 1962: leather flight jacket collar, goggles up on the cap, a long white scarf.
		piece("FurCollar", "UpperTorso", V(2.06, 0.32, 1.10), CF(0, 0.62, 0), Color3.fromRGB(226, 210, 180), Enum.Material.Fabric)
		for _, side in { -1, 1 } do
			piece("JacketPanel", "UpperTorso", V(0.30, 1.20, 0.10), CF(side * 0.85, -0.02, -0.56), leather, Enum.Material.Leather)
			piece("GoggleLens", "Head", V(0.10, 0.36, 0.36), CF(side * 0.30, 0.90, -0.62) * A(0, math.pi / 2, 0), Color3.fromRGB(110, 230, 255), Enum.Material.Neon, Enum.PartType.Cylinder)
		end
		piece("GoggleStrap", "Head", V(1.60, 0.12, 1.60), CF(0, 0.88, 0), leather, Enum.Material.Leather)
		piece("ScarfWrap", "UpperTorso", V(1.30, 0.26, 1.14), CF(0, 0.66, 0.02), WHITE, Enum.Material.Fabric)
		for i = 1, 3 do piece(`ScarfTail{i}`, "UpperTorso", V(0.32, 0.30, 0.70), CF(-0.30 - i * 0.10, 0.62 - i * 0.12, 0.80 + i * 0.55) * A(-0.30, 0.25, 0), WHITE, Enum.Material.Fabric) end
		local tag = piece("FlightTag", "UpperTorso", V(0.54, 0.24, 0.06), CF(0.42, 0.30, -0.65), INK)
		local surface = Instance.new("SurfaceGui")
		surface.Name, surface.Face, surface.CanvasSize, surface.LightInfluence = "FlightNumber", Enum.NormalId.Front, Vector2.new(200, 90), 0
		surface.Parent = tag
		local text = Instance.new("TextLabel")
		text.Size, text.BackgroundTransparency, text.Font, text.TextScaled = UDim2.fromScale(1, 1), 1, Enum.Font.FredokaOne, true
		text.Text, text.TextColor3, text.Parent = "404", Color3.fromRGB(110, 230, 255), surface
		-- Swept wings and a tail fin on the back, half of them flickering out of this world.
		for _, side in { -1, 1 } do
			piece("BackWing", "UpperTorso", V(2.60, 0.14, 0.86), CF(side * 1.55, 0.05, 0.85) * A(0, side * 0.30, side * 0.12), Color3.fromRGB(196, 206, 222), Enum.Material.Metal)
			piece("WingTip", "UpperTorso", V(0.40, 0.16, 0.70), CF(side * 2.80, 0.22, 1.24) * A(0, side * 0.30, side * 0.12), Color3.fromRGB(110, 230, 255), Enum.Material.Neon)
		end
		piece("TailFin", "UpperTorso", V(0.14, 1.50, 0.95), CF(0, 0.80, 1.05) * A(-0.30, 0, 0), Color3.fromRGB(196, 206, 222), Enum.Material.Metal)
		piece("TailStripe", "UpperTorso", V(0.18, 0.28, 0.98), CF(0, 1.05, 1.15) * A(-0.30, 0, 0), RED)
	elseif ghostType == "The Carousel" then
		uniform(Color3.fromRGB(70, 72, 90), Color3.fromRGB(40, 42, 54), GOLD)
		lapels(Color3.fromRGB(255, 170, 60))
		buttons(GOLD, 4)
		epaulettes(Color3.fromRGB(255, 170, 60))
		-- A crown of tiny suitcases, round and round the head.
		piece("CrownBand", "Head", V(0.20, 1.60, 1.60), CF(0, 0.66, 0) * A(0, 0, math.pi / 2), Color3.fromRGB(150, 156, 170), Enum.Material.Metal, Enum.PartType.Cylinder)
		local colors = { RED, Color3.fromRGB(80, 190, 255), GOLD, Color3.fromRGB(120, 220, 130), Color3.fromRGB(200, 120, 255), Color3.fromRGB(255, 150, 60) }
		for i = 1, 6 do
			local t = i * math.pi / 3
			piece(`CrownCase{i}`, "Head", V(0.36, 0.30, 0.14), CF(math.cos(t) * 0.72, 0.92, math.sin(t) * 0.72) * A(0, -t + math.pi / 2, 0), colors[i])
		end
		piece("Bowtie", "UpperTorso", V(0.50, 0.22, 0.12), CF(0, 0.56, -0.58), Color3.fromRGB(255, 170, 60))
	elseif ghostType == "The Gamer" then
		local hoodie, pink, lime = Color3.fromRGB(66, 58, 118), Color3.fromRGB(255, 140, 200), Color3.fromRGB(110, 255, 140)
		uniform(hoodie, Color3.fromRGB(44, 46, 58), lime)
		piece("HoodBack", "Head", V(1.46, 1.00, 0.32), CF(0, 0.05, 0.72), hoodie, Enum.Material.Fabric)
		piece("Hair", "Head", V(1.36, 0.30, 1.32), CF(0, 0.64, 0.02), Color3.fromRGB(60, 40, 70))
		piece("HoodiePocket", "UpperTorso", V(1.10, 0.42, 0.12), CF(0, -0.34, -0.56), Color3.fromRGB(56, 48, 102), Enum.Material.Fabric)
		for _, side in { -1, 1 } do
			piece("Drawstring", "UpperTorso", V(0.06, 0.55, 0.06), CF(side * 0.20, 0.30, -0.56), WHITE)
			-- Cat-ear headphones.
			piece("HeadphoneCup", "Head", V(0.30, 0.70, 0.70), CF(side * 0.79, 0.05, 0), pink)
			piece("HeadphoneLight", "Head", V(0.07, 0.40, 0.40), CF(side * 0.97, 0.05, 0), lime, Enum.Material.Neon)
			piece("CatEar", "Head", V(0.34, 0.34, 0.16), CF(side * 0.45, 0.98, 0) * A(0, 0, math.pi / 4), pink)
			piece("CatEarInner", "Head", V(0.20, 0.20, 0.06), CF(side * 0.45, 0.98, -0.10) * A(0, 0, math.pi / 4), WHITE)
		end
		piece("HeadphoneBand", "Head", V(1.62, 0.16, 0.28), CF(0, 0.80, 0), pink)
		-- The handheld console, held up in front of the face, its screen towards it.
		local console = CF(0, -0.15, -1.45) * A(-0.75, 0, 0)
		piece("Console", "UpperTorso", V(1.40, 0.62, 0.18), console, INK)
		piece("ConsoleScreen", "UpperTorso", V(0.66, 0.44, 0.04), console * CF(0, 0.02, 0.10), Color3.fromRGB(90, 230, 255), Enum.Material.Neon)
		for i, b in { { -0.50, 0.08, RED }, { -0.42, -0.10, GOLD }, { 0.45, 0.10, lime }, { 0.52, -0.06, Color3.fromRGB(80, 160, 255) } } do
			piece(`ConsoleButton{i}`, "UpperTorso", V(0.10, 0.10, 0.06), console * CF(b[1] :: number, b[2] :: number, 0.10), b[3] :: Color3, nil, Enum.PartType.Ball)
		end
		for i = 1, 4 do piece(`ChargeCable{i}`, "UpperTorso", V(0.05, 0.32, 0.05), console * CF(0.45 - i * 0.04, -0.45 - i * 0.28, 0) * A(0, 0, i * 0.18), WHITE) end
	elseif ghostType == "Duty Free Clerk" then
		uniform(Color3.fromRGB(36, 36, 44), Color3.fromRGB(30, 30, 38), GOLD)
		lapels(GOLD)
		piece("Blouse", "UpperTorso", V(0.56, 1.00, 0.08), CF(0, 0.10, -0.56), WHITE)
		piece("NeckBow", "UpperTorso", V(0.46, 0.20, 0.14), CF(0, 0.55, -0.62), Color3.fromRGB(200, 40, 70), Enum.Material.Fabric)
		piece("NameBadge", "UpperTorso", V(0.36, 0.18, 0.05), CF(-0.48, 0.30, -0.62), GOLD, Enum.Material.Metal)
		local hair = Color3.fromRGB(40, 30, 34)
		piece("SleekHair", "Head", V(1.38, 0.30, 1.34), CF(0, 0.65, 0.02), hair)
		piece("HairBack", "Head", V(1.38, 0.90, 0.30), CF(0, 0.18, 0.70), hair)
		piece("Ponytail", "Head", V(0.42, 0.80, 0.42), CF(0, 0.05, 0.98), hair, nil, Enum.PartType.Ball)
		piece("Lips", "Head", V(0.26, 0.07, 0.05), CF(0, -0.20, -0.67), Color3.fromRGB(200, 40, 70))
		-- The perfume she sprays: a glass bottle, a gold cap and the bulb.
		-- The arm is held out, so the bottle is turned to stand upright in front of the hand.
		local bottle = CF(0, -0.40, -0.30) * A(-math.pi / 2, 0, 0)
		piece("PerfumeBottle", "RightHand", V(0.40, 0.55, 0.30), bottle, Color3.fromRGB(255, 150, 200), Enum.Material.Glass)
		piece("PerfumeCap", "RightHand", V(0.20, 0.18, 0.20), bottle * CF(0, 0.36, 0), GOLD, Enum.Material.Metal)
		piece("PerfumeNozzle", "RightHand", V(0.06, 0.06, 0.20), bottle * CF(0, 0.40, -0.16), GOLD, Enum.Material.Metal)
		piece("PerfumeBulb", "RightHand", V(0.30, 0.30, 0.30), bottle * CF(0.36, 0.10, 0), Color3.fromRGB(230, 60, 120), nil, Enum.PartType.Ball)
		-- A tray of samples, held flat in front.
		local tray = CF(0, -0.45, -0.10) * A(-math.pi / 2, 0, 0)
		piece("SampleTray", "LeftHand", V(1.10, 0.08, 0.70), tray, GOLD, Enum.Material.Metal)
		for i, color in { Color3.fromRGB(255, 150, 200), Color3.fromRGB(150, 210, 255), Color3.fromRGB(255, 220, 120), Color3.fromRGB(180, 255, 180) } do
			piece(`SampleVial{i}`, "LeftHand", V(0.28, 0.16, 0.16), tray * CF(-0.42 + (i - 1) * 0.28, 0.18, 0) * A(0, 0, math.pi / 2), color, Enum.Material.Glass, Enum.PartType.Cylinder)
		end
	elseif ghostType == "The Honeymooners" then
		-- The bride is the ghost; the groom, holding her hand, is part of its spectacle (GhostEffects).
		uniform(WHITE, WHITE, Color3.fromRGB(255, 220, 230))
		piece("Skirt", "LowerTorso", V(2.30, 1.70, 1.70), CF(0, -1.05, 0), WHITE, Enum.Material.Fabric)
		piece("SkirtHem", "LowerTorso", V(2.50, 0.30, 1.90), CF(0, -1.80, 0), Color3.fromRGB(255, 230, 238), Enum.Material.Fabric)
		piece("Sash", "LowerTorso", V(1.80, 0.20, 1.00), CF(0, 0.24, 0), Color3.fromRGB(255, 170, 200), Enum.Material.Fabric)
		local hair = Color3.fromRGB(120, 80, 50)
		piece("Hair", "Head", V(1.38, 0.30, 1.34), CF(0, 0.65, 0.02), hair)
		piece("HairBack", "Head", V(1.38, 1.05, 0.30), CF(0, 0.10, 0.70), hair)
		piece("Veil", "Head", V(1.60, 2.40, 0.10), CF(0, -0.45, 0.92) * A(-0.12, 0, 0), Color3.fromRGB(250, 248, 255), Enum.Material.Glass)
		piece("Tiara", "Head", V(1.20, 0.16, 0.20), CF(0, 0.82, -0.30), GOLD, Enum.Material.Metal)
		for i = 1, 3 do piece(`TiaraGem{i}`, "Head", V(0.12, 0.12, 0.10), CF(-0.30 + (i - 1) * 0.30, 0.95, -0.38), Color3.fromRGB(150, 220, 255), Enum.Material.Neon, Enum.PartType.Ball) end
		-- A bouquet in the free hand.
		for i, color in { Color3.fromRGB(255, 120, 160), Color3.fromRGB(255, 200, 220), WHITE, Color3.fromRGB(255, 160, 190), Color3.fromRGB(255, 220, 120) } do
			local t = i * math.pi * 2 / 5
			piece(`BouquetFlower{i}`, "LeftHand", V(0.30, 0.30, 0.30), CF(math.cos(t) * 0.22, -0.55, -0.15 + math.sin(t) * 0.22), color, nil, Enum.PartType.Ball)
		end
		piece("BouquetStems", "LeftHand", V(0.18, 0.55, 0.18), CF(0, -0.15, -0.15), Color3.fromRGB(80, 150, 80))
		piece("Ring", "RightHand", V(0.10, 0.16, 0.16), CF(0.30, 0.05, -0.20) * A(0, math.pi / 2, 0), GOLD, Enum.Material.Metal, Enum.PartType.Cylinder)
	elseif ghostType == "Customs Officer" then
		uniform(Color3.fromRGB(50, 70, 110), Color3.fromRGB(30, 40, 62), GOLD)
		cap(Color3.fromRGB(40, 56, 92), GOLD)
		epaulettes(GOLD)
		buttons(GOLD, 4)
		piece("ChestBadge", "UpperTorso", V(0.30, 0.34, 0.06), CF(-0.48, 0.28, -0.56), GOLD, Enum.Material.Metal)
		piece("Sash", "UpperTorso", V(0.24, 1.70, 0.08), CF(0.05, 0.02, -0.55) * A(0, 0, 0.62), Color3.fromRGB(200, 50, 60))
		piece("DutyBelt", "LowerTorso", V(1.82, 0.20, 1.00), CF(0, 0.26, 0), INK, Enum.Material.Leather)
		piece("BeltBuckle", "LowerTorso", V(0.30, 0.18, 0.06), CF(0, 0.26, -0.53), GOLD, Enum.Material.Metal)
		-- A monocle, on a fine gold chain.
		piece("Monocle", "Head", V(0.06, 0.36, 0.36), CF(0.23, 0.12, -0.70) * A(0, math.pi / 2, 0), GOLD, Enum.Material.Metal, Enum.PartType.Cylinder)
		piece("MonocleChain", "Head", V(0.03, 0.55, 0.03), CF(0.42, -0.18, -0.66) * A(0, 0, 0.35), GOLD, Enum.Material.Metal)
		piece("Moustache", "Head", V(0.60, 0.10, 0.08), CF(0, -0.08, -0.68), Color3.fromRGB(70, 56, 46))
		-- The great rubber stamp.
		piece("StampKnob", "RightHand", V(0.36, 0.36, 0.36), CF(0, 0.05, 0), Color3.fromRGB(120, 72, 40), Enum.Material.Wood, Enum.PartType.Ball)
		piece("StampHandle", "RightHand", V(0.55, 0.20, 0.20), CF(0, -0.35, 0) * A(0, 0, math.pi / 2), Color3.fromRGB(120, 72, 40), Enum.Material.Wood, Enum.PartType.Cylinder)
		piece("StampBlock", "RightHand", V(0.80, 0.30, 0.60), CF(0, -0.72, 0), Color3.fromRGB(200, 40, 50))
		piece("StampPad", "RightHand", V(0.74, 0.06, 0.54), CF(0, -0.90, 0), INK)
		-- An open passport, held flat in front.
		local book = CF(0, -0.45, -0.10) * A(-math.pi / 2, 0, 0)
		for _, side in { -1, 1 } do
			piece("PassportCover", "LeftHand", V(0.50, 0.06, 0.72), book * CF(side * 0.27, 0, 0) * A(0, 0, side * -0.12), Color3.fromRGB(130, 30, 40))
			piece("PassportPage", "LeftHand", V(0.44, 0.04, 0.64), book * CF(side * 0.25, 0.05, 0) * A(0, 0, side * -0.12), Color3.fromRGB(250, 244, 226))
		end
		piece("PassportPhoto", "LeftHand", V(0.16, 0.03, 0.20), book * CF(-0.30, 0.08, -0.10), Color3.fromRGB(120, 160, 200))
	elseif ghostType == "The Night Shift" then
		local navy, orange = Color3.fromRGB(44, 62, 98), Color3.fromRGB(255, 170, 40)
		uniform(navy, navy, orange)
		piece("Bib", "UpperTorso", V(1.40, 0.80, 0.10), CF(0, -0.10, -0.55), navy, Enum.Material.Fabric)
		piece("BibPocket", "UpperTorso", V(0.60, 0.36, 0.06), CF(0, -0.05, -0.62), Color3.fromRGB(36, 52, 84), Enum.Material.Fabric)
		for _, side in { -1, 1 } do
			piece("OverallStrap", "UpperTorso", V(0.20, 1.34, 1.08), CF(side * 0.48, 0, 0), Color3.fromRGB(36, 52, 84), Enum.Material.Fabric)
			piece("StrapButton", "UpperTorso", V(0.12, 0.12, 0.08), CF(side * 0.48, 0.25, -0.58), GOLD, Enum.Material.Metal, Enum.PartType.Ball)
			piece("KneeStripe", side < 0 and "LeftLowerLeg" or "RightLowerLeg", V(0.78, 0.12, 0.84), CF(0, 0.20, 0), orange, Enum.Material.Neon)
		end
		piece("Beanie", "Head", V(1.40, 0.40, 1.36), CF(0, 0.62, 0.02), Color3.fromRGB(70, 44, 40), Enum.Material.Fabric)
		piece("LampBand", "Head", V(1.42, 0.16, 1.38), CF(0, 0.42, 0), INK)
		piece("LampHousing", "Head", V(0.40, 0.30, 0.20), CF(0, 0.42, -0.72), Color3.fromRGB(90, 96, 108))
		local lens = piece("LampLens", "Head", V(0.06, 0.22, 0.22), CF(0, 0.42, -0.83) * A(0, math.pi / 2, 0), Color3.fromRGB(255, 240, 170), Enum.Material.Neon, Enum.PartType.Cylinder)
		local beam = Instance.new("SpotLight")
		beam.Name, beam.Face, beam.Color, beam.Range, beam.Brightness, beam.Angle, beam.Shadows = "Headlamp", Enum.NormalId.Left, Color3.fromRGB(255, 235, 170), 16, 2, 40, false
		beam.Parent = lens
		piece("Stubble", "Head", V(0.80, 0.20, 0.05), CF(0, -0.22, -0.66), Color3.fromRGB(150, 120, 100))
		-- The tool belt, a ring of keys and a hammer hanging off it.
		piece("ToolBelt", "LowerTorso", V(1.84, 0.22, 1.02), CF(0, 0.26, 0), Color3.fromRGB(120, 80, 46), Enum.Material.Leather)
		for _, x in { -0.65, 0.65 } do piece("BeltPouch", "LowerTorso", V(0.40, 0.42, 0.22), CF(x, 0.05, -0.55), Color3.fromRGB(140, 94, 56), Enum.Material.Leather) end
		piece("KeyRing", "LowerTorso", V(0.06, 0.30, 0.30), CF(0.95, 0.10, 0) * A(0, 0, 0), GOLD, Enum.Material.Metal, Enum.PartType.Cylinder)
		for i = 1, 4 do piece(`Key{i}`, "LowerTorso", V(0.05, 0.28, 0.08), CF(0.97, -0.12, -0.12 + i * 0.06) * A(i * 0.25 - 0.6, 0, 0), GOLD, Enum.Material.Metal) end
		piece("HangingHammerHandle", "LowerTorso", V(0.10, 0.70, 0.10), CF(-0.95, -0.20, 0), Color3.fromRGB(120, 72, 40), Enum.Material.Wood)
		piece("HangingHammerHead", "LowerTorso", V(0.16, 0.16, 0.42), CF(-0.95, 0.15, 0), Color3.fromRGB(90, 96, 108), Enum.Material.Metal)
		-- The red toolbox and the wrench.
		piece("Toolbox", "LeftHand", V(0.50, 0.70, 1.30), CF(0, -0.75, 0), Color3.fromRGB(200, 40, 40), Enum.Material.Metal)
		piece("ToolboxHandle", "LeftHand", V(0.12, 0.16, 0.70), CF(0, -0.32, 0), INK)
		piece("ToolboxLatch", "LeftHand", V(0.54, 0.12, 0.16), CF(0, -0.55, -0.40), GOLD, Enum.Material.Metal)
		piece("WrenchHandle", "RightHand", V(0.14, 1.10, 0.08), CF(0, -0.45, 0), Color3.fromRGB(176, 184, 196), Enum.Material.Metal)
		piece("Wrench", "RightHand", V(0.36, 0.28, 0.08), CF(0, -1.05, 0), Color3.fromRGB(176, 184, 196), Enum.Material.Metal)
	elseif ghostType == "The Tower" then
		local concrete, glass = Color3.fromRGB(150, 156, 170), Color3.fromRGB(110, 230, 255)
		uniform(concrete, Color3.fromRGB(110, 116, 130), Color3.fromRGB(230, 60, 60))
		for _, y in { -0.20, 0.25 } do piece("TowerBand", "UpperTorso", V(2.08, 0.10, 1.08), CF(0, y, 0), Color3.fromRGB(230, 60, 60)) end
		-- Slit windows down the shaft, lit from inside.
		for i, y in { 0.48, 0.02, -0.42 } do
			for _, x in { -0.45, 0.45 } do piece(`ShaftWindow{i}`, "UpperTorso", V(0.20, 0.26, 0.06), CF(x, y, -0.53), Color3.fromRGB(255, 230, 150), Enum.Material.Neon) end
		end
		piece("DoorWay", "LowerTorso", V(0.50, 0.56, 0.06), CF(0, -0.05, -0.49), INK)
		-- The cab round the head: glass panels (an open one in front, for the face), a roof and a sill.
		piece("CabSill", "Head", V(0.20, 2.40, 2.40) , CF(0, -0.72, 0) * A(0, 0, math.pi / 2), Color3.fromRGB(70, 74, 86), Enum.Material.Metal, Enum.PartType.Cylinder)
		piece("CabRoof", "Head", V(0.26, 2.50, 2.50), CF(0, 0.82, 0) * A(0, 0, math.pi / 2), Color3.fromRGB(70, 74, 86), Enum.Material.Metal, Enum.PartType.Cylinder)
		for i = 1, 8 do
			local t = i * math.pi / 4
			local at = CF(math.sin(t) * 1.08, 0.05, -math.cos(t) * 1.08) * A(0, -t, 0)
			piece(`CabMullion{i}`, "Head", V(0.10, 1.45, 0.10), at * CF(0.44, 0, 0), INK)
			if i ~= 8 then piece(`CabWindow{i}`, "Head", V(0.82, 1.30, 0.06), at, glass, Enum.Material.Glass) end
		end
		piece("AntennaMast", "Head", V(0.10, 1.40, 0.10), CF(0, 1.62, 0), Color3.fromRGB(200, 205, 214), Enum.Material.Metal)
		for i = 1, 2 do piece(`AntennaBar{i}`, "Head", V(0.70 - i * 0.2, 0.05, 0.05), CF(0, 1.30 + i * 0.30, 0), Color3.fromRGB(200, 205, 214), Enum.Material.Metal) end
		piece("AntennaLight", "Head", V(0.20, 0.20, 0.20), CF(0, 2.36, 0), RED, Enum.Material.Neon, Enum.PartType.Ball)
		-- A balcony rail round the shoulders.
		for i = 1, 10 do
			local t = i * math.pi / 5
			piece(`BalconyRail{i}`, "UpperTorso", V(0.70, 0.08, 0.08), CF(math.sin(t) * 1.30, 0.75, -math.cos(t) * 0.85) * A(0, -t, 0), Color3.fromRGB(200, 205, 214), Enum.Material.Metal)
		end
	elseif ghostType == "The Last Bus" then
		-- The driver at the wheel, inside the front of an apron bus (the bus is welded to the root).
		uniform(Color3.fromRGB(60, 90, 70), Color3.fromRGB(40, 50, 44), GOLD)
		cap(Color3.fromRGB(50, 76, 60), GOLD)
		buttons(GOLD, 3)
		piece("Tie", "UpperTorso", V(0.20, 0.70, 0.08), CF(0, 0.05, -0.56), Color3.fromRGB(230, 170, 50))
		local paint, trim, window = Color3.fromRGB(240, 196, 60), Color3.fromRGB(50, 54, 64), Color3.fromRGB(150, 220, 255)
		local root = "HumanoidRootPart"
		piece("BusFloor", root, V(4.40, 0.50, 7.60), CF(0, -2.75, 2.00), trim)
		piece("BusDash", root, V(4.40, 1.60, 0.30), CF(0, -1.70, -1.70), paint)
		piece("BusRoof", root, V(4.60, 0.30, 7.80), CF(0, 3.30, 2.00), paint)
		piece("BusRoofStripe", root, V(4.62, 0.12, 7.82), CF(0, 3.05, 2.00), Color3.fromRGB(229, 58, 82))
		for _, side in { -1, 1 } do
			piece("BusPillar", root, V(0.30, 4.80, 0.30), CF(side * 2.10, 0.30, -1.70), paint)
			piece("BusSideLow", root, V(0.25, 1.80, 7.60), CF(side * 2.20, -1.60, 2.00), paint)
			piece("BusSideStripe", root, V(0.28, 0.20, 7.62), CF(side * 2.20, -0.80, 2.00), Color3.fromRGB(229, 58, 82))
			for w = 1, 3 do piece("BusWindowPillar", root, V(0.22, 3.60, 0.22), CF(side * 2.20, 1.10, 0.20 + w * 1.70), paint) end
			piece("Headlight", root, V(0.50, 0.50, 0.12), CF(side * 1.50, -1.55, -1.88), Color3.fromRGB(255, 245, 200), Enum.Material.Neon, Enum.PartType.Ball)
			piece("Indicator", root, V(0.30, 0.18, 0.10), CF(side * 1.70, -2.10, -1.88), Color3.fromRGB(255, 160, 40), Enum.Material.Neon)
		end
		piece("Bumper", root, V(4.50, 0.32, 0.30), CF(0, -2.40, -1.90), trim)
		piece("BackWall", root, V(4.40, 4.60, 0.25), CF(0, 0.40, 5.80), paint)
		piece("BackWindow", root, V(3.40, 1.60, 0.06), CF(0, 1.20, 5.66), window, Enum.Material.Glass)
		local board = piece("DestinationBoard", root, V(3.00, 0.55, 0.14), CF(0, 2.85, -1.80), INK)
		local surface = Instance.new("SurfaceGui")
		surface.Name, surface.Face, surface.CanvasSize, surface.LightInfluence = "Destination", Enum.NormalId.Front, Vector2.new(400, 70), 0
		surface.Parent = board
		local text = Instance.new("TextLabel")
		text.Size, text.BackgroundTransparency, text.Font, text.TextScaled = UDim2.fromScale(1, 1), 1, Enum.Font.FredokaOne, true
		text.Text, text.TextColor3, text.Parent = "LAST BUS · GATE ?", Color3.fromRGB(255, 170, 40), surface
		-- The wheel, in both hands.
		local wheel = CF(0, -0.55, -1.05) * A(-0.65, 0, 0)
		for i = 1, 12 do
			local t = i * math.pi / 6
			piece(`SteeringRim{i}`, "UpperTorso", V(0.32, 0.11, 0.11), wheel * CF(math.cos(t) * 0.58, math.sin(t) * 0.58, 0) * A(0, 0, t + math.pi / 2), INK)
		end
		for _, t in { 0, math.pi * 2 / 3, math.pi * 4 / 3 } do
			piece("SteeringSpoke", "UpperTorso", V(0.55, 0.07, 0.07), wheel * CF(math.cos(t) * 0.28, math.sin(t) * 0.28, 0) * A(0, 0, t), Color3.fromRGB(90, 96, 108), Enum.Material.Metal)
		end
		piece("SteeringHub", "UpperTorso", V(0.24, 0.24, 0.16), wheel, GOLD, Enum.Material.Metal, Enum.PartType.Ball)
		piece("SteeringColumn", "UpperTorso", V(0.14, 0.14, 0.90), wheel * CF(0, 0, -0.45), INK)
		-- The column goes down into a console on the dashboard, so the wheel is not floating.
		piece("SteeringConsole", root, V(0.70, 0.56, 0.42), CF(0, -0.66, -1.70), trim)
		piece("SteeringConsoleTop", root, V(0.50, 0.06, 0.30), CF(0, -0.36, -1.70), Color3.fromRGB(90, 96, 108), Enum.Material.Metal)
	end
end

return C
