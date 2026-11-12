--!strict
-- Below: the unclaimed hold, an annex behind a DO NOT ENTER door (a dark wing, like The Cleaner's).
-- A store room, lights long dead, its pallets covered in suitcases that all look alike: same make,
-- same glow. Only one is real; by the door, low on a lit open plinth, the claim sample shows its
-- colours. The others are not bags: take one and it takes you. Two batteries for the torch.
-- Built into ServerStorage/Wings at server start; WingService picks it in the baggage halls and
-- MimicService runs it. Laid out like the other wings: floor top at 0, the way in at the -Z end
-- of the return door, which stands at z = 0 facing in.
local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local Config = (require(ReplicatedStorage.Shared.Config) :: any).MimicHold
local Kit = require(script.Parent.RoomKit)
local P = require(script.Parent.Palette)

local Room = {}
local M = Enum.Material
local AMBER = Color3.fromRGB(255, 175, 65)
local INK = Color3.fromRGB(10, 15, 17)

-- A baggage-service shutter: no crossed tape or DO NOT ENTER sign from the Cleaner.
function Room.StyleDoor(door: Model)
	for _, name in { "Tape1", "Tape2" } do
		local tape = door:FindFirstChild(name)
		if tape then tape:Destroy() end
	end
	for _, part in door:GetChildren() do
		if part:IsA("BasePart") then
			part.Color = if part.Name == "Panel" then Color3.fromRGB(37, 67, 70) else Color3.fromRGB(50, 60, 61)
		end
	end
	local panel = door.PrimaryPart :: BasePart
	local prompt = panel:FindFirstChildOfClass("ProximityPrompt")
	if prompt then
		prompt.ActionText, prompt.ObjectText = "Enter hold", "Unclaimed baggage · timed evacuation"
	end
	local sign = door:FindFirstChild("Sign") :: BasePart?
	if sign then
		sign.Size = Vector3.new(6.2, 1.65, 0.1)
		sign.Color = INK
		local label = sign:FindFirstChildWhichIsA("TextLabel", true)
		if label then
			label.Text, label.TextColor3, label.Font = "UNCLAIMED\nBAGGAGE HOLD", AMBER, Enum.Font.Code
			label.BackgroundTransparency = 1
			label.TextStrokeColor3, label.TextStrokeTransparency = AMBER, 0.55
			local gui = label:FindFirstAncestorWhichIsA("SurfaceGui")
			if gui then
				gui.LightInfluence, gui.Brightness = 0, 3
				local glow = sign:FindFirstChild("SignGlow") :: SurfaceLight?
				if not glow then
					glow = Instance.new("SurfaceLight")
					glow.Name = "SignGlow"
					glow.Parent = sign
				end
				glow.Face, glow.Color = gui.Face, AMBER
				glow.Brightness, glow.Range, glow.Angle = 0.35, 7, 120
			end
		end
	end
	local lamp = door:FindFirstChild("Lamp") :: BasePart?
	if lamp then
		CollectionService:RemoveTag(lamp, "WingLamp")
		lamp.Color = AMBER
		for _, child in lamp:GetDescendants() do
			if child:IsA("Light") then child.Color = AMBER end
		end
	end
	local pivot = door:GetPivot()
	for i = 1, 5 do
		local rib = Instance.new("Part")
		rib.Name = "ShutterRib"
		rib.Size = Vector3.new(6.9, 0.09, 0.08)
		rib.CFrame = pivot * CFrame.new(0, 0.9 + i * 0.72, -1.12)
		rib.Color, rib.Material = Color3.fromRGB(19, 38, 40), M.Metal
		rib.Anchored, rib.CanCollide, rib.CanTouch, rib.CanQuery = true, false, false, false
		rib.Parent = door
	end
	for _, x in { -3.45, 3.45 } do
		local strip = Instance.new("Part")
		strip.Name = "ClaimDoorTrim"
		strip.Size, strip.CFrame = Vector3.new(0.12, 8.5, 0.08), pivot * CFrame.new(x, 4.6, -1.13)
		strip.Color, strip.Material = AMBER, M.Neon
		strip.Anchored, strip.CanCollide, strip.CanTouch, strip.CanQuery = true, false, false, false
		strip.Parent = door
	end
end

local function evacuationDisplay(r: any, at: Vector3, normal: Vector3, suffix: string, height: number?)
	local board = r:Sign(at, normal, Vector2.new(10, height or 5), "", INK, AMBER)
	board.Name = `EvacuationDisplay{suffix}`
	board:SetAttribute("EvacuationDisplay", true)
	for _, old in board:GetChildren() do old:Destroy() end
	local gui = Instance.new("SurfaceGui")
	gui.Name = "EvacuationGui"
	gui.Face, gui.CanvasSize = Enum.NormalId.Front, Vector2.new(800, 400)
	gui.LightInfluence, gui.Brightness = 0, 1.5
	gui.Parent = board
	local function text(name: string, value: string, y: number, height: number, color: Color3)
		local label = Instance.new("TextLabel")
		label.Name, label.Text = name, value
		label.Position, label.Size = UDim2.fromScale(0.04, y), UDim2.fromScale(0.92, height)
		label.BackgroundTransparency, label.TextScaled = 1, true
		label.Font, label.TextColor3 = Enum.Font.Code, color
		label.Parent = gui
		return label
	end
	text("Header", "UNCLAIMED HOLD / AIR PURGE", 0.04, 0.1, Color3.fromRGB(140, 163, 160))
	text("Title", "EVACUATE IN", 0.19, 0.16, AMBER)
	text("Countdown", string.format("%02d:%02d", math.floor(Config.Seconds / 60), Config.Seconds % 60), 0.36, 0.4, AMBER)
	text("Status", "MATCH YOUR BAG. LEAVE BEFORE 00:00.", 0.82, 0.11, AMBER)
	local track = Instance.new("Frame")
	track.Name, track.Position, track.Size = "Track", UDim2.fromScale(0.04, 0.96), UDim2.fromScale(0.92, 0.015)
	track.BorderSizePixel, track.BackgroundColor3 = 0, Color3.fromRGB(39, 45, 43)
	track.Parent = gui
	local fill = Instance.new("Frame")
	fill.Name, fill.Size = "Remaining", UDim2.fromScale(1, 1)
	fill.BorderSizePixel, fill.BackgroundColor3 = 0, AMBER
	fill.Parent = track
	local light = Instance.new("PointLight")
	light.Name, light.Color, light.Range, light.Brightness = "EvacuationLight", AMBER, 12, 0.7
	light.Parent = board
end

function Room.Build(): Model
	local r = Kit.new("Wing_Mimic", "Wing", 1, nil, 1)
	local model = r.Model :: Model
	model:SetAttribute("Dark", true)
	model:SetAttribute("Mimic", true)
	model:SetAttribute("MuteSuitcases", true)
	-- A wing, not a room: the wing parts come from an existing wing.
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
	for _, name in { "HidingSpots" } do
		local f = Instance.new("Folder")
		f.Name = name
		f.Parent = model
	end

	local W, L, H = 16, 46, 14
	local hold = Instance.new("Folder")
	hold.Name = "Hold"
	hold.Parent = model

	local floor = r:Box(Vector3.new(-W, -1, 1.5), Vector3.new(W, 0, -L), P.Floor, M.Concrete, { Variant = "PH_DamagedConcrete" })
	floor.Name = "Floor"
	r:Box(Vector3.new(-W - 1, H, 1.5), Vector3.new(W + 1, H + 1, -L), P.Ceiling, M.Concrete, { Variant = "PH_ConcreteWall" })
	-- The wall the return door stands against.
	r:Wall(-W - 1, 1, W + 1, 1, 0, H, 1, P.Wall, M.Brick, { Variant = "PH_FactoryWall" })
	r:Wall(-W - 1, -L - 0.5, W + 1, -L - 0.5, 0, H, 1, P.Wall, M.Brick, { Variant = "PH_FactoryWall" })
	r:Wall(-W - 0.5, 1.5, -W - 0.5, -L, 0, H, 1, P.Wall, M.Brick, { Variant = "PH_FactoryWall" })
	r:Wall(W + 0.5, 1.5, W + 0.5, -L, 0, H, 1, P.Wall, M.Brick, { Variant = "PH_FactoryWall" })
	-- Readable on arrival and while heading back to the only way out.
	evacuationDisplay(r, Vector3.new(0, 10, -L + 0.15), Vector3.zAxis, "Far")
	evacuationDisplay(r, Vector3.new(0, 11.7, 0.35), -Vector3.zAxis, "Exit", 3.6)
	for z = -10, -40, -10 do
		r:Part(Vector3.new(1, 0.25, 6), Vector3.new(0, H - 0.3, z), Color3.fromRGB(70, 74, 74), M.SmoothPlastic, { Collide = false, Name = "DeadTube" }, r.Decor)
	end
	-- Puddles and a dripping pipe, like the other wings.
	r:Pipe(Vector3.new(-W + 0.8, H - 1, -2), Vector3.new(-W + 0.8, H - 1, -L + 1), 0.4, P.PipeA)

	-- The claim sample on an open, lit plinth: nothing obscures its shell and trim colours.
	local cx, cz = 8, -5
	r:Box(Vector3.new(cx - 2.5, 0, cz + 2), Vector3.new(cx + 2.5, 0.6, cz - 2), P.Steel, M.Metal, { Variant = "PH_MetalPlate" })
	local sample = r:Part(Vector3.new(0.5, 0.5, 0.5), Vector3.new(cx, 0.85, cz), P.Dark, M.SmoothPlastic, { Collide = false, Transparency = 1, Name = "SampleSpot" }, hold)
	sample:SetAttribute("Sample", true)
	r:Glow(Vector3.new(cx, 2.8, cz), Color3.fromRGB(120, 255, 150), 1.2, 8, Vector3.new(0.3, 0.1, 0.3))
	r:Sign(Vector3.new(cx, 4.6, cz - 2.2), Vector3.new(0, 0, -1), Vector2.new(6, 1.6), "CLAIM ONLY YOUR BAG\nTHE OTHERS ARE NOT BAGS", P.Hazard, P.Dark)

	-- Pallets in the dark, bag slots on them, well apart so one prompt shows at a time.
	local pallets = {
		Vector3.new(-9, 0, -12), Vector3.new(5, 0, -15), Vector3.new(-6, 0, -24),
		Vector3.new(9, 0, -27), Vector3.new(-10, 0, -36), Vector3.new(4, 0, -39),
	}
	local slot = 0
	for _, at in pallets do
		r:Box(at + Vector3.new(-3, 0, -2), at + Vector3.new(3, 0.5, 2), P.Crate, M.WoodPlanks, { Name = "Pallet" })
		for _, dx in { -1.8, 1.8 } do
			slot += 1
			local s = r:Part(Vector3.new(0.4, 0.4, 0.4), at + Vector3.new(dx, 0.7, 0), P.Dark, M.SmoothPlastic, { Collide = false, Transparency = 1, Name = "BagSlot" }, hold)
			s:SetAttribute("Slot", slot)
			s:SetAttribute("Yaw", (slot * 37) % 360)
		end
	end
	for k = 0, 9 do
		r:Part(Vector3.new(0.6, 0.03, 0.35), CFrame.new(-12 + (k * 7.3) % 24, 0.02, -8 - (k * 11.3) % 34) * CFrame.Angles(0, k, 0), P.SignText, M.SmoothPlastic, { Collide = false }, r.Decor)
	end

	-- Two batteries (wing items: Kind = Battery), the master key spot, a bench, path points.
	r:Box(Vector3.new(-15, 0, -19), Vector3.new(-12.5, 2.4, -21.5), P.Crate, M.WoodPlanks, {})
	r:Spawn("Item_1", Vector3.new(-13.75, 2.4 + 1.2, -20.25), 0, { Kind = "Battery" })
	r:Box(Vector3.new(12.5, 0, -40), Vector3.new(15, 2.4, -42.5), P.Crate, M.WoodPlanks, {})
	r:Spawn("Item_2", Vector3.new(13.75, 2.4 + 1.2, -41.25), 0, { Kind = "Battery" })
	r:Box(Vector3.new(W - 2.4, 0, -44), Vector3.new(W - 0.6, 7, -45.8), P.Locker, M.Metal, { Variant = "PH_BluePlate" })
	r:Spawn("MasterKey", Vector3.new(W - 1.5, 0.05, -44.9))
	-- Unused by this wing (it has no single prize bag) but every wing carries one.
	r:Spawn("Suitcase", Vector3.new(0, 0.05, -44))
	r:Seat(CFrame.new(-W + 1.8, 0, -6) * CFrame.Angles(0, math.rad(-90), 0), P.Seat, M.Fabric)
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

	-- Into the wings folder, replacing an older build.
	local wings = ServerStorage:WaitForChild("Wings") :: Folder
	local old = wings:FindFirstChild(model.Name)
	if old then
		old:Destroy()
	end
	model.Parent = wings
	return model
end

return Room
