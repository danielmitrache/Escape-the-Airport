--!strict
-- Room models are authored here so Studio and the live server build the same templates.
local CollectionService = game:GetService("CollectionService")
local Art = require(script.Parent.TerminalArt)

local Templates = {}
local CONCRETE = Color3.fromRGB(120, 128, 130)
local STEEL = Color3.fromRGB(53, 66, 74)
local WALL = Color3.fromRGB(137, 147, 149)
local LIGHT = Color3.fromRGB(198, 226, 233)
local AMBER = Color3.fromRGB(233, 171, 68)
local INK = Color3.fromRGB(19, 28, 35)

local function part(parent: Instance, name: string, size: Vector3, position: Vector3, color: Color3, material: Enum.Material, solid: boolean, variant: string?): BasePart
	local p = Art.Part(parent, name, size, CFrame.new(position), color, material)
	p.CanCollide, p.CanQuery, p.CastShadow = solid, solid, solid
	if variant then p.MaterialVariant = variant end
	return p
end

local function sign(parent: Instance, text: string, position: Vector3, width: number, color: Color3?): TextLabel
	local p = part(parent, "Wayfinding", Vector3.new(width, 2.3, 0.25), position, INK, Enum.Material.Metal, false)
	return Art.Text(p, text, color or LIGHT, "Readout", Enum.NormalId.Back)
end

-- The item services look for named attachments directly in Spawns. Their CFrame is relative to the
-- room's PrimaryPart (the Entrance, at mid-door height), not to the floor, so positions given here
-- in room space are shifted by it; without this every point floated ENTRANCE_HEIGHT studs up.
local ENTRANCE_HEIGHT = 6
local function spawn(spawns: Folder, name: string, position: Vector3, yaw: number?): Attachment
	local attachment = Instance.new("Attachment")
	attachment.Name = name
	attachment.CFrame = CFrame.new(position - Vector3.new(0, ENTRANCE_HEIGHT, 0)) * CFrame.Angles(0, yaw or 0, 0)
	attachment.Parent = spawns
	return attachment
end

local function lamp(parent: Instance, position: Vector3, width: number)
	local p = part(parent, "CeilingPanel", Vector3.new(width, 0.2, 2.2), position, LIGHT, Enum.Material.Neon, false)
	local light = Instance.new("SurfaceLight")
	light.Name, light.Face, light.Angle, light.Range, light.Brightness = "Light", Enum.NormalId.Bottom, 125, 44, 1.8
	light.Parent = p
	CollectionService:AddTag(p, "CeilingLight")
end

local function bench(room: Model, x: number, z: number, y: number?)
	local level = y or 0
	for i = -1, 1 do
		local px = x + i * 2.65
		local seat = Instance.new("Seat")
		seat.Name, seat.Anchored = "Seat", true
		seat.Size, seat.Position = Vector3.new(2.45, 0.55, 2.4), Vector3.new(px, level + 1.35, z)
		seat.Color, seat.Material, seat.Parent = STEEL, Enum.Material.Fabric, room.Seats
		part(room.Geometry, "SeatBack", Vector3.new(2.45, 2.2, 0.38), Vector3.new(px, level + 2.35, z + 1.08), STEEL, Enum.Material.Fabric, true)
	end
	for _, side in {-1, 1} do
		part(room.Geometry, "BenchLeg", Vector3.new(0.55, 1.1, 2), Vector3.new(x + side * 2.7, level + 0.55, z), STEEL, Enum.Material.Metal, true)
	end
end

type Bay = {Width: number, Length: number, X: number?}

local function wall(geometry: Folder, name: string, width: number, x: number, z: number, height: number, thickness: number)
	if width <= 0 then return end
	part(geometry, name, Vector3.new(width, height, thickness), Vector3.new(x, height / 2, z), WALL, Enum.Material.Plaster, true, "PH_PlasteredWall")
end

local function bulkhead(geometry: Folder, z: number, left: number, right: number, height: number)
	wall(geometry, "Bulkhead", -6 - left, (left - 6) / 2, z, height, 1.2)
	wall(geometry, "Bulkhead", right - 6, (right + 6) / 2, z, height, 1.2)
	part(geometry, "BulkheadHeader", Vector3.new(12, height - 12, 1.2), Vector3.new(0, (height + 12) / 2, z), WALL, Enum.Material.Plaster, true, "PH_PlasteredWall")
end

local function shell(source: Model, name: string, minGate: number, maxGate: number, bays: {Bay}, height: number, glass: boolean?): (Model, number)
	local room = Instance.new("Model")
	room.Name = name
	room:SetAttribute("RoomType", name)
	room:SetAttribute("MinIndex", minGate)
	room:SetAttribute("MaxIndex", maxGate)
	room:SetAttribute("Weight", 4)
	room:SetAttribute("Dark", false)
	room:SetAttribute("HasExitDoor", true)
	local geometry = Instance.new("Folder", room)
	geometry.Name = "Geometry"
	local seats = Instance.new("Folder", room)
	seats.Name = "Seats"
	local spawns = Instance.new("Folder", room)
	spawns.Name = "Spawns"
	local depth = 0
	local previousLeft, previousRight = 0, 0
	for i, bay in bays do
		local x = bay.X or 0
		local left, right = x - bay.Width / 2, x + bay.Width / 2
		local z = -depth - bay.Length / 2
		part(geometry, "Floor", Vector3.new(bay.Width, 1.2, bay.Length), Vector3.new(x, -0.6, z), CONCRETE, Enum.Material.Concrete, true, "PH_ConcreteFloor")
		part(geometry, "Ceiling", Vector3.new(bay.Width, 1.2, bay.Length), Vector3.new(x, height + 0.6, z), WALL, Enum.Material.Plaster, true, "PH_CeilingInterior")
		if i == 1 then
			bulkhead(geometry, -0.6, left, right, height)
		else
			wall(geometry, "BayReturn", math.abs(left - previousLeft), (left + previousLeft) / 2, -depth, height, 1)
			wall(geometry, "BayReturn", math.abs(right - previousRight), (right + previousRight) / 2, -depth, height, 1)
		end
		for _, wallX in {left + 0.6, right - 0.6} do
			if glass and i > 1 and i < #bays then
				part(geometry, "Sill", Vector3.new(1.2, 3, bay.Length), Vector3.new(wallX, 1.5, z), WALL, Enum.Material.Concrete, true, "PH_ConcreteWall")
				part(geometry, "Header", Vector3.new(1.2, height - 15, bay.Length), Vector3.new(wallX, (height + 15) / 2, z), WALL, Enum.Material.Plaster, true, "PH_PlasteredWall")
				local pane = part(geometry, "Glass", Vector3.new(0.35, 12, bay.Length), Vector3.new(wallX, 9, z), LIGHT, Enum.Material.Glass, true)
				pane.Transparency = 0.45
				for offset = -bay.Length / 2, bay.Length / 2, 7 do
					part(geometry, "Mullion", Vector3.new(1, 12, 0.45), Vector3.new(wallX, 9, z + offset), STEEL, Enum.Material.Metal, true)
				end
			else
				part(geometry, "Wall", Vector3.new(1.2, height, bay.Length), Vector3.new(wallX, height / 2, z), WALL, Enum.Material.Plaster, true, "PH_PlasteredWall")
			end
			part(geometry, "Skirting", Vector3.new(1.7, 0.85, bay.Length - 0.1), Vector3.new(wallX, 0.42, z), STEEL, Enum.Material.Metal, false)
			local insideX = wallX + (if wallX < x then 0.64 else -0.64)
			part(geometry, "WallBand", Vector3.new(0.12, 0.6, bay.Length - 0.1), Vector3.new(insideX, 2.55, z), STEEL, Enum.Material.Metal, false)
		end
		local fixtures = math.max(1, math.floor(bay.Length / (if bay.Width >= 60 then 17 else 12)))
		for j = 1, fixtures do
			local lampZ = z - bay.Length / 2 + j * bay.Length / (fixtures + 1)
			lamp(geometry, Vector3.new(x, height - 0.25, lampZ), math.min(22, bay.Width - 6))
			if bay.Width >= 60 then
				part(geometry, "RoofTruss", Vector3.new(bay.Width - 2, 1.25, 1.1), Vector3.new(x, height - 1.2, lampZ - 1.6), STEEL, Enum.Material.Metal, false, "PH_MetalPlate")
				for _, side in {-1, 1} do
					local lightX = x + side * 22
					part(geometry, "FixtureRod", Vector3.new(0.28, height - 14.6, 0.28), Vector3.new(lightX, (height + 14.6) / 2, lampZ), STEEL, Enum.Material.Metal, false)
					part(geometry, "FixtureHousing", Vector3.new(9.6, 0.6, 2.8), Vector3.new(lightX, 14.6, lampZ), STEEL, Enum.Material.Metal, false, "PH_MetalPlate")
					lamp(geometry, Vector3.new(lightX, 14.24, lampZ), 9)
				end
			end
		end
		depth += bay.Length
		previousLeft, previousRight = left, right
	end
	bulkhead(geometry, -depth + 0.6, previousLeft, previousRight, height)
	local entrance = (source.PrimaryPart :: BasePart):Clone()
	entrance.CFrame = CFrame.new(0, 6, 0)
	entrance.Parent = room
	room.PrimaryPart = entrance
	local sourceExit = source.Exit :: BasePart
	local exit = sourceExit:Clone()
	exit.CFrame = CFrame.new(0, 6, -depth)
	exit.Parent = room
	local door = (source.Door :: Model):Clone()
	door:PivotTo(exit.CFrame * sourceExit.CFrame:Inverse() * door:GetPivot())
	door.Parent = room
	spawn(spawns, "ExitDoor", Vector3.new(previousLeft + 0.9, 0, -depth + 8), math.pi / 2)
	local card = spawn(spawns, "Item_Search", Vector3.new(previousRight - 4.5, 1.35, -depth + 7))
	card:SetAttribute("Hidden", true)
	card:SetAttribute("CardDrop", 0.85)
	spawn(spawns, "Queue_1", Vector3.new(-3.5, 0, -depth + 8))
	spawn(spawns, "Queue_2", Vector3.new(-3.5, 0, -depth + 12))
	spawn(spawns, "Prop_Pizza_1", Vector3.new(10.5, 0, -8))
	bench(room, -10, -8)
	return room, depth
end

local function bay(width: number, length: number, x: number?): Bay
	return {Width = width, Length = length, X = x}
end

local function island(room: Model, x: number, z: number, length: number)
	part(room.Geometry, "IslandBase", Vector3.new(3, 2.4, length), Vector3.new(x, 1.2, z), STEEL, Enum.Material.Concrete, true, "PH_ConcreteWall")
	local window = part(room.Geometry, "Glass", Vector3.new(0.32, 6.4, length), Vector3.new(x, 5.6, z), LIGHT, Enum.Material.Glass, true)
	window.Transparency = 0.48
	for offset = -length / 2 + 0.5, length / 2, 5 do
		part(room.Geometry, "Mullion", Vector3.new(0.85, 7, 0.45), Vector3.new(x, 5.5, z + offset), STEEL, Enum.Material.Metal, true)
	end
end

local function line(room: Model, x: number, z: number, length: number, color: Color3, width: number?)
	part(room.Geometry, "GuideStripe", Vector3.new(width or 0.22, 0.045, length), Vector3.new(x, 0.023, z), color, Enum.Material.SmoothPlastic, false)
end

local function ramp(room: Model, x: number, startZ: number, endZ: number, startY: number, endY: number)
	local a, b = Vector3.new(x, startY, startZ), Vector3.new(x, endY, endZ)
	local cf = CFrame.lookAt((a + b) / 2, b)
	local slope = part(room.Geometry, "Walkway", Vector3.new(10, 0.7, (a - b).Magnitude + 0.15), a, STEEL, Enum.Material.Metal, true, "PH_MetalPlate")
	slope.CFrame = cf * CFrame.new(0, -0.35, 0)
	for _, side in {-1, 1} do
		local rail = part(room.Geometry, "Rail", Vector3.new(0.3, 2.5, slope.Size.Z), a, STEEL, Enum.Material.Metal, true)
		rail.CFrame = cf * CFrame.new(side * 4.85, 1.25, 0)
	end
end

local function transfer(source: Model): Model
	local room = shell(source, "TransferHall", 11, 25, {bay(32, 12), bay(72, 42, 10), bay(40, 16)}, 25, true)
	island(room, 8, -33, 25)
	sign(room.Geometry, "GATES     <      BAGGAGE CLAIM  >", Vector3.new(2, 10, -15), 32)
	sign(room.Geometry, "LOST LUGGAGE", Vector3.new(31, 6.3, -41), 13, AMBER)
	line(room, -3.5, -33, 42, LIGHT)
	line(room, 19, -33, 36, AMBER)
	spawn(room.Spawns, "Item_Luggage", Vector3.new(33, 1.2, -43))
	bench(room, -17, -36)
	bench(room, 33, -50)
	return room
end

local function mezzanine(source: Model): Model
	local room = shell(source, "SecurityMezzanine", 26, 80, {bay(34, 14), bay(72, 62), bay(40, 14)}, 29, true)
	ramp(room, -15, -19, -39, 0, 7)
	ramp(room, -15, -39, -55, 7, 7)
	ramp(room, -15, -55, -75, 7, 0)
	island(room, 12, -45, 26)
	sign(room.Geometry, "UPPER WALKWAY  <      INSPECTION  >", Vector3.new(0, 11, -16), 38)
	line(room, -9.4, -46, 53, LIGHT)
	line(room, 17.4, -46, 53, AMBER)
	spawn(room.Spawns, "Item_Inspection", Vector3.new(24, 1.2, -49))
	bench(room, 26, -30)
	bench(room, 7, -71)
	return room
end

local function bridge(source: Model): Model
	local room = shell(source, "JetBridge", 51, 119, {bay(32, 14), bay(46, 26, 7), bay(44, 28, -7), bay(34, 14)}, 22, true)
	island(room, 10, -27, 15)
	sign(room.Geometry, "JET BRIDGE      CABIN SERVICE  >", Vector3.new(0, 10, -16), 28, AMBER)
	spawn(room.Spawns, "Item_Cabin", Vector3.new(22, 1.2, -29))
	bench(room, -16, -59)
	return room
end

local function lostProperty(source: Model): Model
	local room = shell(source, "LostProperty", 81, 10000, {bay(34, 12), bay(73, 49, -8), bay(38, 14)}, 27)
	for _, x in {-22, -6, 12} do
		for _, z in {-28, -47} do
			part(room.Geometry, "LuggageRack", Vector3.new(3.8, 7.6, 13), Vector3.new(x, 3.8, z), STEEL, Enum.Material.Metal, true, "PH_MetalPlate")
			for shelf = 1, 3 do
				part(room.Geometry, "ShelfEdge", Vector3.new(4.1, 0.18, 13.2), Vector3.new(x, shelf * 2, z), AMBER, Enum.Material.Metal, false)
			end
		end
	end
	sign(room.Geometry, "LOST PROPERTY     CLAIMS CLOSED", Vector3.new(0, 11, -14), 32)
	spawn(room.Spawns, "Item_Unclaimed", Vector3.new(-34, 1.2, -47))
	bench(room, 19, -54)
	return room
end

local function baggage(source: Model): Model
	local room = shell(source, "BaggageSorting", 20, 20, {bay(34, 12), bay(84, 73), bay(38, 15)}, 28)
	room:SetAttribute("RunChallenge", "BaggageSorting")
	local machines = Instance.new("Folder", room)
	machines.Name = "Challenge"
	sign(machines, "BAGGAGE SORTING", Vector3.new(0, 12.5, -26), 26, AMBER)
	sign(machines, "READ THE BAG TAG. SELECT ITS BELT.", Vector3.new(0, 10.1, -26), 26)
	sign(machines, "WAITING FOR BAG", Vector3.new(0, 7.65, -26), 24, LIGHT).Name = "Status"
	local beltColors = {Color3.fromRGB(96, 198, 215), AMBER, Color3.fromRGB(175, 136, 219)}
	for i, x in {-25, 0, 25} do
		part(machines, `Belt{i}`, Vector3.new(8, 2.2, 49), Vector3.new(x, 1.1, -51), STEEL, Enum.Material.Metal, true, "PH_MetalPlate")
		local accent = beltColors[i]
		for z = -28, -74, -2.5 do
			part(machines, "Roller", Vector3.new(7.9, 0.12, 0.28), Vector3.new(x, 2.28, z), Color3.fromRGB(99, 114, 122), Enum.Material.Metal, false)
		end
		for _, side in {-1, 1} do
			part(machines, "BeltEdge", Vector3.new(0.24, 0.23, 49), Vector3.new(x + side * 4, 2.24, -51), accent, Enum.Material.Metal, false)
			part(machines, "ScannerLeg", Vector3.new(0.54, 3.8, 2.1), Vector3.new(x + side * 3.8, 4.1, -73), STEEL, Enum.Material.Metal, false)
			line(room, x + side * 5.1, -50, 49, accent)
		end
		part(machines, "ScannerHeader", Vector3.new(8.6, 0.85, 2.2), Vector3.new(x, 6.15, -73), STEEL, Enum.Material.Metal, false, "PH_MetalPlate")
		part(machines, `Scanner{i}`, Vector3.new(7.8, 0.2, 0.22), Vector3.new(x, 5.82, -71.85), AMBER, Enum.Material.Neon, false)
		local console = part(machines, `Route{i}`, Vector3.new(2.4, 3.2, 2.4), Vector3.new(x + 6, 1.6, -34), STEEL, Enum.Material.Metal, true)
		local label = string.char(64 + i)
		Art.Text(console, label, accent, "BeltLabel", Enum.NormalId.Back)
		part(machines, "ConsoleTrim", Vector3.new(2.5, 0.22, 2.5), Vector3.new(x + 6, 3.22, -34), accent, Enum.Material.Neon, false)
		sign(machines, `BELT {label}`, Vector3.new(x + 5, 8.2, -33.5), 8.6, accent)
		bench(room, x + 7, -79)
	end
	local bag = part(machines, "TaggedBag", Vector3.new(4.1, 2.3, 3.15), Vector3.new(0, 3.43, -29), Color3.fromRGB(180, 91, 37), Enum.Material.Leather, false, "PH_Leather")
	Art.Text(bag, "TAG", Art.White, "Tag", Enum.NormalId.Back)
	spawn(room.Spawns, "Item_Claim", Vector3.new(-34, 1.2, -72))
	bench(room, -35, -47)
	bench(room, 35, -47)
	return room
end

local function security(source: Model): Model
	local room = shell(source, "SecurityLockdown", 40, 40, {bay(34, 12), bay(88, 80), bay(38, 14)}, 26)
	room:SetAttribute("RunChallenge", "SecurityLockdown")
	local machines = Instance.new("Folder", room)
	machines.Name = "Challenge"
	sign(machines, "SECURITY LOCKDOWN", Vector3.new(0, 14, -16), 33, AMBER)
	sign(machines, "SERVICE ROUTE  <     SCANNER LANES  >", Vector3.new(0, 11, -16), 37)
	for _, x in {-12, 12} do
		part(room.Geometry, "SecurityPartition", Vector3.new(0.8, 15, 55), Vector3.new(x, 7.5, -54), WALL, Enum.Material.Concrete, true, "PH_ConcreteWall")
	end
	for i, shape in {{0, 23.2}, {27.7, 30.6}} do
		local x, width = shape[1], shape[2]
		part(machines, `Shutter{i}`, Vector3.new(width, 10, 0.9), Vector3.new(x, 5, -53), STEEL, Enum.Material.Metal, true, "PH_MetalPlate")
		part(machines, "ShutterMotor", Vector3.new(width + 0.5, 1.1, 2.1), Vector3.new(x, 20, -53), STEEL, Enum.Material.Metal, true)
		part(machines, `Signal{i}`, Vector3.new(width, 0.35, 0.5), Vector3.new(x, 9.9, -52.2), AMBER, Enum.Material.Neon, false)
		sign(machines, "STAND BY", Vector3.new(x, 11.5, -51.9), 12, LIGHT).Name = `LaneStatus{i}`
		part(machines, "ScannerArch", Vector3.new(width + 0.4, 0.85, 1.7), Vector3.new(x, 10.2, -51.4), STEEL, Enum.Material.Metal, false, "PH_MetalPlate")
		for _, side in {-1, 1} do
			local edge = x + side * (width / 2 - 1.6)
			part(machines, "ScannerPost", Vector3.new(0.65, 9.9, 1.2), Vector3.new(edge, 5.15, -51.4), STEEL, Enum.Material.Metal, false)
			line(room, edge, -39, 20, AMBER, 0.3)
		end
	end
	part(room.Geometry, "ServiceBarrier", Vector3.new(19, 9, 1), Vector3.new(-33.9, 4.5, -43), STEEL, Enum.Material.Metal, true, "PH_MetalPlate")
	part(room.Geometry, "ServiceBarrier", Vector3.new(18, 9, 1), Vector3.new(-21, 4.5, -65), STEEL, Enum.Material.Metal, true, "PH_MetalPlate")
	sign(machines, "SERVICE ROUTE", Vector3.new(-29, 6.2, -42.38), 14, LIGHT)
	line(room, -19, -39, 17, LIGHT, 0.3)
	line(room, -35, -64, 19, LIGHT, 0.3)
	local reset = part(machines, "Checkpoint", Vector3.new(3, 3.3, 2.2), Vector3.new(5.5, 1.65, -94), STEEL, Enum.Material.Metal, true)
	Art.Text(reset, "RESET", LIGHT, "Console", Enum.NormalId.Back)
	sign(machines, "RELEASE LOCKDOWN AT THE CONSOLE", Vector3.new(0, 8, -94), 28).Name = "Status"
	spawn(room.Spawns, "Item_Inspection", Vector3.new(36, 1.2, -73))
	for _, x in {-30, 0, 28} do
		bench(room, x, -23)
		bench(room, x, -86)
	end
	return room
end

function Templates.Build(folder: Folder)
	local source = folder:WaitForChild("Corridor_A") :: Model
	for _, build in {transfer, mezzanine, bridge, lostProperty, baggage, security} do
		local room = build(source)
		if folder:FindFirstChild(room.Name) then
			room:Destroy()
		else
			room.Parent = folder
		end
	end
end

return Templates
