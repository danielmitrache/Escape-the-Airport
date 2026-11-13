--!strict
-- THE SEALED LAB: the Inspection Ward's wing, behind a DECON LAB door (WingService picks it in the
-- ward, next to The Cleaner's wings). A dead decontamination lab, white tile gone grey, specimen
-- shelves, and a sealed glass case at the back with a suitcase in it. Step in and the door seals,
-- the vents purge (the same gas as THE PURGE). By the door, a console: a START button, a blue lamp
-- and a Morse chart for A, B and C. The button makes the lamp blink the three letters once, in some
-- order; three valves, A, B and C, stand round the room. Turn them in that order: the fans clear the
-- gas, the case opens, the door unseals.
-- Built into ServerStorage/Wings at server start; LabService runs it. Laid out like the other wings
-- (MimicWing): floor top at 0, the return door at z = 0 facing in, the room towards -Z.
local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local Config = (require(ReplicatedStorage.Shared.Config) :: any).Lab
local Kit = require(script.Parent.RoomKit)
local GasKit = require(script.Parent.Parent.Util.GasKit)

local Room = {}
local M = Enum.Material
local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end
local TILE = rgb(196, 206, 202)
local TILE_DIRTY = rgb(150, 160, 156)
local ENAMEL = rgb(118, 168, 150)
local STEEL = rgb(150, 158, 162)
local INK = rgb(12, 18, 20)
local BLUE = rgb(70, 150, 255)
local MINT = rgb(150, 245, 210)

-- Morse for the chart (the client blinks from the same table: LabController).
local MORSE: { [string]: string } = {
	A = ".-", B = "-...", C = "-.-.",
}
Room.Morse = MORSE

-- The door: white decon shutter, blue trim, DECON LAB sign.
function Room.StyleDoor(door: Model)
	for _, name in { "Tape1", "Tape2" } do
		local tape = door:FindFirstChild(name)
		if tape then tape:Destroy() end
	end
	for _, part in door:GetChildren() do
		if part:IsA("BasePart") then
			part.Color = if part.Name == "Panel" then rgb(210, 220, 218) else rgb(150, 162, 160)
		end
	end
	local panel = door.PrimaryPart :: BasePart
	local prompt = panel:FindFirstChildOfClass("ProximityPrompt")
	if prompt then
		prompt.ActionText, prompt.ObjectText = "Enter lab", "Sealed specimens · gas purge"
	end
	local sign = door:FindFirstChild("Sign") :: BasePart?
	if sign then
		sign.Size = Vector3.new(6.2, 1.65, 0.1)
		sign.Color = INK
		local label = sign:FindFirstChildWhichIsA("TextLabel", true)
		if label then
			label.Text, label.TextColor3, label.Font = "DECON LAB\nSEALED SPECIMENS", BLUE, Enum.Font.Code
			label.BackgroundTransparency = 1
			local gui = label:FindFirstAncestorWhichIsA("SurfaceGui")
			if gui then
				gui.LightInfluence, gui.Brightness = 0, 3
				-- The sign was resized: its canvas follows (no stretched text).
				if gui.SizingMode == Enum.SurfaceGuiSizingMode.FixedSize then
					gui.CanvasSize = Vector2.new(620, 165)
				end
			end
		end
	end
	local lamp = door:FindFirstChild("Lamp") :: BasePart?
	if lamp then
		CollectionService:RemoveTag(lamp, "WingLamp")
		lamp.Color = BLUE
		for _, child in lamp:GetDescendants() do
			if child:IsA("Light") then child.Color = BLUE end
		end
	end
	local pivot = door:GetPivot()
	for _, x in { -3.45, 3.45 } do
		local strip = Instance.new("Part")
		strip.Name = "LabDoorTrim"
		strip.Size, strip.CFrame = Vector3.new(0.12, 8.5, 0.08), pivot * CFrame.new(x, 4.6, -1.13)
		strip.Color, strip.Material = BLUE, M.Neon
		strip.Anchored, strip.CanCollide, strip.CanTouch, strip.CanQuery = true, false, false, false
		strip.Parent = door
	end
end

-- A board with text lines (left-aligned, monospace), drawn on the part's Front face.
local function board(r: any, name: string, at: Vector3, normal: Vector3, size: Vector2, lines: { { any } }, parent: Instance?): BasePart
	local p = r:Part(Vector3.new(size.X, size.Y, 0.2), CFrame.lookAt(at, at + normal), INK, M.SmoothPlastic, { Collide = false, Name = name }, parent or r.Decor)
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.new(size.X * 100, size.Y * 100)
	gui.LightInfluence, gui.Brightness = 0, 2.4
	gui.Parent = p
	local y = 0.04
	for i, line in lines do
		local label = Instance.new("TextLabel")
		label.Name = `Line{i}`
		label.BackgroundTransparency = 1
		label.Position, label.Size = UDim2.fromScale(0.05, y), UDim2.fromScale(0.9, line[3])
		label.Text, label.TextColor3, label.Font = line[1], line[2], Enum.Font.Code
		label.TextScaled, label.TextXAlignment = true, Enum.TextXAlignment.Left
		label.Parent = gui
		y += line[3] + 0.015
	end
	return p
end

-- A valve station against a wall: riser pipe, a red hand wheel facing into the room, a letter plate
-- above it and a state lamp. LabService gives each one its letter and its prompt.
local function valve(r: any, folder: Instance, slot: number, at: Vector3, normal: Vector3)
	local face = CFrame.lookAt(at, at + normal)
	r:Part(Vector3.new(0.7, 13, 0.7), face * CFrame.new(0, 2.5, 0.5), rgb(92, 104, 108), M.Metal, { Collide = false, Name = "Riser", Shape = nil }, r.Decor)
	r:Part(Vector3.new(1.2, 1.2, 0.9), face * CFrame.new(0, 0, 0.2), rgb(70, 80, 84), M.Metal, { Collide = false, Name = "ValveBody" }, r.Decor)
	local wheel = r:Part(Vector3.new(0.25, 2.4, 2.4), face * CFrame.new(0, 0, -0.45) * CFrame.Angles(0, math.rad(90), 0), rgb(196, 44, 38), M.Metal,
		{ Collide = false, Name = "ValveWheel", Shape = Enum.PartType.Cylinder }, folder)
	wheel:SetAttribute("Slot", slot)
	for k = 0, 2 do
		r:Part(Vector3.new(0.18, 2.2, 0.18), face * CFrame.new(0, 0, -0.5) * CFrame.Angles(0, 0, math.rad(k * 60)), rgb(150, 30, 28), M.Metal,
			{ Collide = false, Name = "Spoke" }, r.Decor)
	end
	local plate = r:Part(Vector3.new(1.6, 1.6, 0.12), face * CFrame.new(0, 2.4, -0.1), rgb(236, 240, 238), M.SmoothPlastic, { Collide = false, Name = "ValvePlate" }, folder)
	plate:SetAttribute("Slot", slot)
	local gui = Instance.new("SurfaceGui")
	gui.Face, gui.SizingMode, gui.CanvasSize = Enum.NormalId.Front, Enum.SurfaceGuiSizingMode.FixedSize, Vector2.new(160, 160)
	gui.LightInfluence, gui.Brightness = 0.2, 1.4
	gui.Parent = plate
	local letter = Instance.new("TextLabel")
	letter.Name = "Letter"
	letter.BackgroundTransparency, letter.Size = 1, UDim2.fromScale(1, 1)
	letter.Text, letter.TextScaled, letter.Font, letter.TextColor3 = "?", true, Enum.Font.GothamBlack, INK
	letter.Parent = gui
	local lamp = r:Part(Vector3.new(0.5, 0.5, 0.5), face * CFrame.new(1.2, 2.4, -0.1), rgb(240, 170, 60), M.Neon,
		{ Collide = false, Name = "ValveLamp", Shape = Enum.PartType.Ball }, folder)
	lamp:SetAttribute("Slot", slot)
end

-- An extraction fan in the ceiling: a spinning rotor (LabController turns it once vented).
local function fan(r: any, at: Vector3, stage: number)
	r:Part(Vector3.new(4.4, 0.3, 4.4), at + Vector3.new(0, 0.35, 0), rgb(60, 66, 70), M.Metal, { Collide = false, Name = "FanHousing" }, r.Decor)
	local rotor = Instance.new("Model")
	rotor.Name = "LabFan"
	local hub = r:Part(Vector3.new(0.6, 0.3, 0.6), at, rgb(40, 44, 46), M.Metal, { Collide = false, Name = "Spindle", Shape = Enum.PartType.Cylinder }, rotor)
	hub.CFrame = CFrame.new(at) * CFrame.Angles(0, 0, math.rad(90))
	for k = 0, 3 do
		r:Part(Vector3.new(0.6, 0.08, 1.9), CFrame.new(at) * CFrame.Angles(0, math.rad(k * 90), math.rad(12)) * CFrame.new(0, 0, -1.1), rgb(90, 98, 102), M.Metal,
			{ Collide = false, Name = "Blade" }, rotor)
	end
	rotor.PrimaryPart = hub
	rotor:SetAttribute("Stage", stage)
	rotor.Parent = r.Decor
	CollectionService:AddTag(rotor, "LabFan")
end

function Room.Build(): Model
	local r = Kit.new("Wing_Lab", "Wing", 1, nil, 1)
	local model = r.Model :: Model
	model:SetAttribute("Dark", true)
	model:SetAttribute("Lab", true)
	for _, name in { "RoomType", "MinIndex", "Weight", "HasExitDoor" } do
		model:SetAttribute(name, nil)
	end
	local source = ServerStorage:WaitForChild("Wings"):WaitForChild("Wing_A") :: Model
	;(model.PrimaryPart :: BasePart):Destroy()
	local entry = (source:FindFirstChild("Entry") :: BasePart):Clone()
	entry.Parent = model
	model.PrimaryPart = entry
	local back = (source:FindFirstChild("ReturnDoor") :: Model):Clone()
	back.Parent = model
	local hiding = Instance.new("Folder")
	hiding.Name = "HidingSpots"
	hiding.Parent = model
	local lab = Instance.new("Folder")
	lab.Name = "Lab"
	lab.Parent = model

	local W, L, H = 16, 48, 14
	local floor = r:Box(Vector3.new(-W, -1, 1.5), Vector3.new(W, 0, -L), TILE_DIRTY, M.Slate, {})
	floor.Name = "Floor"
	r:Box(Vector3.new(-W - 1, H, 1.5), Vector3.new(W + 1, H + 1, -L), rgb(170, 178, 176), M.SmoothPlastic, {})
	r:Wall(-W - 1, 1, W + 1, 1, 0, H, 1, TILE, M.SmoothPlastic, {})
	r:Wall(-W - 1, -L - 0.5, W + 1, -L - 0.5, 0, H, 1, TILE, M.SmoothPlastic, {})
	r:Wall(-W - 0.5, 1.5, -W - 0.5, -L, 0, H, 1, TILE, M.SmoothPlastic, {})
	r:Wall(W + 0.5, 1.5, W + 0.5, -L, 0, H, 1, TILE, M.SmoothPlastic, {})
	-- A mint enamel band round the room at hand height, and a drain channel down the middle.
	for _, side in { -1, 1 } do
		r:Part(Vector3.new(0.1, 1.2, L), Vector3.new(side * (W - 0.05), 3.4, -L / 2), ENAMEL, M.SmoothPlastic, { Collide = false, Name = "EnamelBand" }, r.Decor)
	end
	r:Part(Vector3.new(1.2, 0.05, L - 6), Vector3.new(0, 0.03, -L / 2 - 2), rgb(60, 66, 66), M.DiamondPlate, { Collide = false, Name = "Drain" }, r.Decor)

	-- The sequence console on the left wall by the door: the chart, the lamp beside it, the START
	-- button under the lamp. Everything needed to read the code is in one place.
	local chartLines: { { any } } = {
		{ "VENT CODE", MINT, 0.14 },
		{ "·  short     —  long", rgb(150, 170, 165), 0.09 },
	}
	for _, letter in Config.Letters do
		local code = string.gsub(string.gsub(MORSE[letter], "%.", "· "), "%-", "— ")
		table.insert(chartLines, { `{letter}    {code}`, rgb(230, 236, 232), 0.2 })
	end
	board(r, "MorseChart", Vector3.new(-W + 0.12, 7, -7), Vector3.xAxis, Vector2.new(5, 5), chartLines, lab)
	r:Part(Vector3.new(0.5, 6.2, 3.2), Vector3.new(-W + 0.25, 5, -11.6), rgb(40, 46, 50), M.Metal, { Collide = false, Name = "ConsolePanel" }, r.Decor)
	local beacon = r:Part(Vector3.new(1.3, 1.3, 1.3), Vector3.new(-W + 0.9, 6.9, -11.6), rgb(20, 34, 54), M.SmoothPlastic,
		{ Collide = false, Name = "MorseBeacon", Shape = Enum.PartType.Ball }, lab)
	local glow = Instance.new("PointLight")
	glow.Name, glow.Color, glow.Range, glow.Brightness, glow.Shadows = "Light", BLUE, 30, 2.6, false
	glow.Enabled = false
	glow.Parent = beacon
	local tone = Instance.new("Sound")
	tone.Name, tone.SoundId, tone.Volume, tone.Looped = "Tone", "rbxassetid://80768358891915", 0.35, true
	tone.RollOffMaxDistance = 60
	tone.Parent = beacon
	CollectionService:AddTag(beacon, "MorseBeacon")
	local button = r:Part(Vector3.new(0.5, 1.1, 1.1), Vector3.new(-W + 0.7, 3.9, -11.6), rgb(210, 50, 40), M.SmoothPlastic,
		{ Collide = false, Name = "StartButton", Shape = Enum.PartType.Cylinder }, lab)
	board(r, "ButtonLabel", Vector3.new(-W + 0.52, 2.7, -11.6), Vector3.xAxis, Vector2.new(2.6, 0.7), {
		{ "START", rgb(240, 240, 235), 0.9 },
	}, lab)
	button:SetAttribute("StartButton", true)
	-- The status board over the return door.
	board(r, "LabStatus", Vector3.new(0, 11.4, 0.35), -Vector3.zAxis, Vector2.new(10, 2.2), {
		{ "DOOR SEALED · GAS PURGE", rgb(240, 170, 60), 0.42 },
		{ "PRESS START · TURN A, B, C IN THE LIGHT'S ORDER", rgb(200, 210, 205), 0.4 },
	}, lab)

	-- Three valve stations round the walls.
	local stations = {
		{ Vector3.new(W - 0.6, 3.6, -14), -Vector3.xAxis },
		{ Vector3.new(-W + 0.6, 3.6, -32), Vector3.xAxis },
		{ Vector3.new(W - 0.6, 3.6, -30), -Vector3.xAxis },
	}
	for i, s in stations do
		valve(r, lab, i, s[1], s[2])
	end

	-- The sealed case at the back: plinth, glass, a front pane LabService lifts.
	local cz = -40
	r:Box(Vector3.new(-2.6, 0, cz + 2.6), Vector3.new(2.6, 1, cz - 2.6), STEEL, M.Metal, { Name = "CasePlinth" })
	for _, x in { -2.5, 2.5 } do
		r:Part(Vector3.new(0.12, 4, 5), Vector3.new(x, 3, cz), rgb(180, 220, 230), M.Glass, { Transparency = 0.6, Name = "CaseGlass" }, r.Geometry)
	end
	r:Part(Vector3.new(5, 4, 0.12), Vector3.new(0, 3, cz - 2.5), rgb(180, 220, 230), M.Glass, { Transparency = 0.6, Name = "CaseGlass" }, r.Geometry)
	r:Part(Vector3.new(5.2, 0.2, 5.2), Vector3.new(0, 5.1, cz), STEEL, M.Metal, { Name = "CaseLid" }, r.Geometry)
	r:Part(Vector3.new(5, 4, 0.12), Vector3.new(0, 3, cz + 2.5), rgb(180, 220, 230), M.Glass, { Transparency = 0.6, Name = "CaseFront" }, lab)
	r:Glow(Vector3.new(0, 4.8, cz), MINT, 0.8, 7, Vector3.new(0.3, 0.1, 0.3))
	r:Spawn("Suitcase", Vector3.new(0, 1.05, cz))

	-- Ceiling: three gas vents and three extraction fans, and the fog volume (all off until the purge).
	local gas = Instance.new("Folder")
	gas.Name = "PurgeVents"
	gas.Parent = model
	local first: BasePart? = nil
	for i, z in { -10, -24, -38 } do
		local grille = GasKit.Vent(gas, CFrame.new(if i % 2 == 0 then 7 else -7, H - 0.16, z))
		first = first or grille
		fan(r, Vector3.new(if i % 2 == 0 then -7 else 7, H - 0.5, z - 4), i)
	end
	GasKit.Fog(gas, CFrame.new(0, 6, -L / 2), Vector3.new(2 * W - 2, 12, L - 2))
	GasKit.Burst(first :: BasePart)

	-- Specimen shelves along the walls, dead strip lights, a bench, the usual wing points.
	r:Shelf(Vector3.new(-W + 0.4, 0, -21), Vector3.new(-W + 2.2, 0, -27), 7, 4, STEEL)
	r:Shelf(Vector3.new(W - 2.2, 0, -19), Vector3.new(W - 0.4, 0, -25), 7, 4, STEEL)
	for k = 0, 11 do
		local x = if k % 2 == 0 then -W + 1.3 else W - 1.3
		local z = -21.6 - (k % 6) * 0.95 + (if k % 2 == 0 then 0 else 2)
		r:Part(Vector3.new(0.5, 0.8, 0.5), Vector3.new(x, 1.75 + (k % 3) * 1.6, z), rgb(160, 200, 170), M.Glass,
			{ Collide = false, Transparency = 0.35, Name = "SpecimenJar", Shape = Enum.PartType.Cylinder }, r.Decor)
	end
	for z = -8, -44, -12 do
		r:Part(Vector3.new(1, 0.25, 6), Vector3.new(0, H - 0.3, z), rgb(70, 74, 74), M.SmoothPlastic, { Collide = false, Name = "DeadTube" }, r.Decor)
	end
	r:Box(Vector3.new(6, 0, -5), Vector3.new(9, 2.6, -8), STEEL, M.Metal, { Name = "Cart" })
	r:Spawn("Item_1", Vector3.new(7.5, 2.6 + 1.2, -6.5), 0, { Kind = "Battery" })
	r:Box(Vector3.new(-9, 0, -42), Vector3.new(-6, 2.6, -45), STEEL, M.Metal, { Name = "Cart" })
	r:Spawn("Item_2", Vector3.new(-7.5, 2.6 + 1.2, -43.5), 0, { Kind = "Pizza" })
	r:Box(Vector3.new(W - 2.4, 0, -44), Vector3.new(W - 0.6, 7, -45.8), rgb(120, 150, 140), M.Metal, {})
	r:Spawn("MasterKey", Vector3.new(W - 1.5, 0.05, -44.9))
	r:Seat(CFrame.new(-W + 1.8, 0, -4) * CFrame.Angles(0, math.rad(-90), 0), rgb(70, 90, 86), M.Fabric)
	for i, z in { -8, -20, -32, -44 } do
		r:Spawn(`Path_{i}`, Vector3.new(0, 0, z))
	end

	-- The kit puts points relative to a room entrance (y 6, z 0); a wing's are relative to its pivot.
	local pivot = model:GetPivot()
	for _, a in r.Spawns:GetChildren() do
		if a:IsA("Attachment") then
			a.CFrame = pivot:ToObjectSpace(CFrame.new(0, 6, 0) * a.CFrame)
		end
	end

	local wings = ServerStorage:WaitForChild("Wings") :: Folder
	local old = wings:FindFirstChild(model.Name)
	if old then
		old:Destroy()
	end
	model.Parent = wings
	return model
end

return Room
