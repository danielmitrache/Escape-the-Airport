--!strict
-- Helpers for the hand-built room templates in this folder. Each room module's Build() makes one
-- template and puts it in ServerStorage/Rooms; RoomService builds them all at server start, so the
-- rooms are versioned with the code and never depend on a saved place. Preview one in Studio (Edit)
-- by requiring its module and calling Build().
--
-- Conventions the generator relies on (RoomService, KeycardService, SuitcaseService, ...):
-- * Floor top is y = 0. The Entrance is a 12x12 doorway centred at (0, 6, 0), facing -Z (into the
--   room); it is the PrimaryPart, and Spawns attachments are relative to it.
-- * The Exit is a 12x12 doorway whose LookVector points onwards; the Door model sits in it. It may be
--   at another height: the next room continues from there.
-- * Item_* points are 1.2 studs above the surface they belong to; Hidden ones are where a keycard
--   hides. Prop_*, Queue_*, ExitDoor, WingDoor and Entity_* sit on the floor.
-- * Every room has Seats (The Announcement) and at least one Hidden point (STAFF ONLY doors).
local CollectionService = game:GetService("CollectionService")
local ServerStorage = game:GetService("ServerStorage")

local Kit = {}
Kit.__index = Kit

local ENTRANCE_Y = 6
local ITEM_HEIGHT = 1.2
local DOOR_SOURCE = "CornerLeft"

local function folder(parent: Instance, name: string): Folder
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = parent
	return f
end

function Kit.new(name: string, roomType: string, minIndex: number, maxIndex: number?, weight: number?): any
	local model = Instance.new("Model")
	model.Name = name
	model:SetAttribute("RoomType", roomType)
	model:SetAttribute("MinIndex", minIndex)
	if maxIndex then
		model:SetAttribute("MaxIndex", maxIndex)
	end
	model:SetAttribute("Weight", weight or 3)
	model:SetAttribute("Dark", false)
	model:SetAttribute("HasExitDoor", false)
	local self = setmetatable({
		Model = model,
		Geometry = folder(model, "Geometry"),
		Decor = folder(model, "Decor"),
		Seats = folder(model, "Seats"),
		Spawns = folder(model, "Spawns"),
	}, Kit)
	local source = ServerStorage:WaitForChild("Rooms"):WaitForChild(DOOR_SOURCE) :: Model
	local entrance = (source:FindFirstChild("Entrance") :: BasePart):Clone()
	entrance.CFrame = CFrame.new(0, ENTRANCE_Y, 0)
	entrance.Parent = model
	model.PrimaryPart = entrance
	return self
end

export type PartOptions = {
	Variant: string?,
	Collide: boolean?,
	Shadow: boolean?,
	Transparency: number?,
	Shape: Enum.PartType?,
	Class: string?,
	Name: string?,
	Reflectance: number?,
}

-- A part in the given folder (Geometry by default). Collides and casts shadows unless told not to.
function Kit.Part(self: any, size: Vector3, cf: CFrame | Vector3, color: Color3, material: Enum.Material, options: PartOptions?, parent: Instance?): BasePart
	local o: PartOptions = options or {}
	local p = Instance.new((o.Class or "Part") :: string) :: BasePart
	p.Name = o.Name or "Part"
	p.Size = size
	p.CFrame = if typeof(cf) == "Vector3" then CFrame.new(cf) else cf
	p.Color = color
	p.Material = material
	if o.Variant then
		p.MaterialVariant = o.Variant
	end
	p.Anchored = true
	local collide = if o.Collide == nil then true else o.Collide
	p.CanCollide = collide
	p.CanQuery = collide
	p.CanTouch = false
	p.CastShadow = if o.Shadow == nil then collide else o.Shadow
	p.Transparency = o.Transparency or 0
	p.Reflectance = o.Reflectance or 0
	if o.Shape and p:IsA("Part") then
		p.Shape = o.Shape
	end
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.Parent = parent or self.Geometry
	return p
end

-- A box between two corners (any order): floors, walls, slabs, furniture.
function Kit.Box(self: any, a: Vector3, b: Vector3, color: Color3, material: Enum.Material, options: PartOptions?, parent: Instance?): BasePart
	local low = Vector3.new(math.min(a.X, b.X), math.min(a.Y, b.Y), math.min(a.Z, b.Z))
	local high = Vector3.new(math.max(a.X, b.X), math.max(a.Y, b.Y), math.max(a.Z, b.Z))
	return self:Part(high - low, (low + high) / 2, color, material, options, parent)
end

-- A straight wall from (x1, z1) to (x2, z2), standing on y0, with optional openings cut out:
-- each { centre along the wall from its start, width, height, bottom? }.
function Kit.Wall(self: any, x1: number, z1: number, x2: number, z2: number, y0: number, height: number, thickness: number,
	color: Color3, material: Enum.Material, options: PartOptions?, openings: { { number } }?)
	local from, to = Vector3.new(x1, y0, z1), Vector3.new(x2, y0, z2)
	local length = (to - from).Magnitude
	local base = CFrame.lookAt(from, to)
	local function segment(s: number, e: number, bottom: number, top: number)
		if e - s <= 0.01 or top - bottom <= 0.01 then
			return
		end
		local cf = base * CFrame.new(0, (bottom + top) / 2, -(s + e) / 2)
		self:Part(Vector3.new(thickness, top - bottom, e - s), cf, color, material, options)
	end
	local cuts = openings or {}
	table.sort(cuts, function(a, b)
		return a[1] < b[1]
	end)
	local cursor = 0
	for _, cut in cuts do
		local c, w, h, bottom = cut[1], cut[2], cut[3], cut[4] or 0
		segment(cursor, c - w / 2, 0, height)
		segment(c - w / 2, c + w / 2, 0, bottom)
		segment(c - w / 2, c + w / 2, bottom + h, height)
		cursor = c + w / 2
	end
	segment(cursor, length, 0, height)
end

-- A flight of steps from (x0..x1) at zStart/yStart to zEnd/yEnd, with yellow nosing.
function Kit.Stairs(self: any, x0: number, x1: number, zStart: number, zEnd: number, yStart: number, yEnd: number, color: Color3, nosing: Color3?)
	local steps = math.max(2, math.floor(math.abs(yEnd - yStart) / 0.5 + 0.5))
	local run = (zEnd - zStart) / steps
	local rise = (yEnd - yStart) / steps
	for i = 0, steps - 1 do
		local top = yStart + rise * (if rise < 0 then i + 1 else i + 1)
		local z0 = zStart + run * i
		self:Box(Vector3.new(x0, math.min(top, yStart, yEnd) - 0.6, z0), Vector3.new(x1, top, z0 + run), color, Enum.Material.Concrete, { Variant = "PH_ConcreteFloor" })
		if nosing then
			local edge = z0 + run * 0.94
			self:Box(Vector3.new(x0, top, edge - 0.12), Vector3.new(x1, top + 0.03, edge + 0.12), nosing, Enum.Material.SmoothPlastic, { Collide = false })
		end
	end
end

-- A handrail between two points at hand height, with posts and an invisible guard below it.
function Kit.Rail(self: any, a: Vector3, b: Vector3, color: Color3)
	local len = (b - a).Magnitude
	self:Part(Vector3.new(0.25, 0.25, len), CFrame.lookAt((a + b) / 2, b), color, Enum.Material.Metal, { Collide = false, Name = "Rail" })
	self:Part(Vector3.new(0.15, 0.15, len), CFrame.lookAt((a + b) / 2 - Vector3.new(0, 1.5, 0), b - Vector3.new(0, 1.5, 0)), color, Enum.Material.Metal, { Collide = false, Name = "Rail" })
	local posts = math.max(1, math.floor(len / 3))
	for i = 0, posts do
		local p = a + (b - a) * (i / posts)
		self:Part(Vector3.new(0.2, 3.2, 0.2), p - Vector3.new(0, 1.6, 0), color, Enum.Material.Metal, { Collide = false })
	end
	self:Part(Vector3.new(0.3, 3.4, len), CFrame.lookAt((a + b) / 2 - Vector3.new(0, 1.7, 0), b - Vector3.new(0, 1.7, 0)), color, Enum.Material.Metal,
		{ Transparency = 1, Shadow = false, Name = "RailGuard" })
end

-- A climbable truss ladder from the floor up to `height`.
function Kit.Ladder(self: any, base: Vector3, height: number, yaw: number?): BasePart
	local truss = self:Part(Vector3.new(2, height, 2), CFrame.new(base + Vector3.new(0, height / 2, 0)) * CFrame.Angles(0, yaw or 0, 0),
		Color3.fromRGB(196, 152, 38), Enum.Material.Metal, { Class = "TrussPart", Name = "Ladder" })
	return truss
end

-- A conveyor: a belt top that carries whoever stands on it at `speed` studs/s along `direction`.
-- Tagged ConveyorBelt so the client scrolls its texture to match.
function Kit.Belt(self: any, a: Vector3, b: Vector3, direction: Vector3, speed: number, color: Color3, frame: Color3): BasePart
	local belt = self:Box(a, b, color, Enum.Material.Rubber, { Name = "Belt" })
	belt.AssemblyLinearVelocity = direction.Unit * speed
	belt:SetAttribute("BeltSpeed", speed)
	belt:SetAttribute("BeltDirection", direction.Unit)
	CollectionService:AddTag(belt, "ConveyorBelt")
	local low = Vector3.new(math.min(a.X, b.X), math.min(a.Y, b.Y), math.min(a.Z, b.Z))
	local high = Vector3.new(math.max(a.X, b.X), math.max(a.Y, b.Y), math.max(a.Z, b.Z))
	-- Side rails along the run.
	local along = if math.abs(direction.X) > math.abs(direction.Z) then "X" else "Z"
	for _, side in { 0, 1 } do
		if along == "Z" then
			local x = if side == 0 then low.X - 0.2 else high.X + 0.2
			self:Box(Vector3.new(x - 0.2, low.Y - 0.6, low.Z), Vector3.new(x + 0.2, high.Y + 0.35, high.Z), frame, Enum.Material.Metal, { Variant = "PH_MetalPlate" })
		else
			local z = if side == 0 then low.Z - 0.2 else high.Z + 0.2
			self:Box(Vector3.new(low.X, low.Y - 0.6, z - 0.2), Vector3.new(high.X, high.Y + 0.35, z + 0.2), frame, Enum.Material.Metal, { Variant = "PH_MetalPlate" })
		end
	end
	return belt
end

-- Steel shelving: a rack with `levels` shelves between two floor corners.
function Kit.Shelf(self: any, a: Vector3, b: Vector3, height: number, levels: number, color: Color3)
	local low = Vector3.new(math.min(a.X, b.X), a.Y, math.min(a.Z, b.Z))
	local high = Vector3.new(math.max(a.X, b.X), a.Y, math.max(a.Z, b.Z))
	for i = 0, levels do
		local y = low.Y + 0.3 + (height - 0.6) * i / levels
		self:Box(Vector3.new(low.X, y - 0.15, low.Z), Vector3.new(high.X, y + 0.05, high.Z), color, Enum.Material.Metal, { Variant = "PH_MetalPlate" })
	end
	for _, x in { low.X + 0.1, high.X - 0.1 } do
		for _, z in { low.Z + 0.1, high.Z - 0.1 } do
			self:Part(Vector3.new(0.2, height, 0.2), Vector3.new(x, low.Y + height / 2, z), color, Enum.Material.Metal, {})
		end
	end
end

-- A pipe run between two points.
function Kit.Pipe(self: any, a: Vector3, b: Vector3, radius: number, color: Color3): BasePart
	local len = (b - a).Magnitude
	return self:Part(Vector3.new(len, radius * 2, radius * 2), CFrame.lookAt((a + b) / 2, b) * CFrame.Angles(0, math.rad(90), 0), color, Enum.Material.Metal,
		{ Shape = Enum.PartType.Cylinder, Collide = false, Name = "Pipe" }, self.Decor)
end

-- A ceiling light panel the client flickers and cuts (CeilingLight tag).
function Kit.Lamp(self: any, position: Vector3, size: Vector3, color: Color3, brightness: number?, range: number?, angle: number?): BasePart
	local p = self:Part(size, position, color, Enum.Material.Neon, { Collide = false, Shadow = false, Name = "CeilingPanel" })
	local light = Instance.new("SurfaceLight")
	light.Name = "Light"
	light.Face = Enum.NormalId.Bottom
	light.Color = color
	light.Brightness = brightness or 1.6
	light.Range = range or 32
	light.Angle = angle or 120
	light.Shadows = true
	light.Parent = p
	CollectionService:AddTag(p, "CeilingLight")
	return p
end

-- A point light that is not a ceiling panel (beacons, work lamps); power cuts leave it alone.
-- Pulse makes it a rotating-beacon style flash on the client (DistrictPulse).
function Kit.Glow(self: any, position: Vector3, color: Color3, brightness: number, range: number, size: Vector3?, shape: Enum.PartType?, pulse: number?): BasePart
	local p = self:Part(size or Vector3.new(0.6, 0.6, 0.6), position, color, Enum.Material.Neon, { Collide = false, Shadow = false, Shape = shape, Name = "Glow" }, self.Decor)
	local light = Instance.new("PointLight")
	light.Color, light.Brightness, light.Range, light.Shadows = color, brightness, range, true
	light.Parent = p
	if pulse then
		light:SetAttribute("BaseBrightness", brightness)
		light:SetAttribute("PulseSpeed", pulse)
		CollectionService:AddTag(light, "DistrictPulse")
	end
	return p
end

-- A Seat (The Announcement needs them) with a backrest and legs; `cf` stands on the floor, facing -Z.
function Kit.Seat(self: any, cf: CFrame, color: Color3, material: Enum.Material?)
	local mat = material or Enum.Material.Fabric
	local seat = Instance.new("Seat")
	seat.Name = "Seat"
	seat.Anchored = true
	seat.Size = Vector3.new(2.2, 0.5, 2.2)
	seat.CFrame = cf * CFrame.new(0, 1.35, 0)
	seat.Color = color
	seat.Material = mat
	seat.TopSurface = Enum.SurfaceType.Smooth
	seat.Parent = self.Seats
	self:Part(Vector3.new(2.2, 2.4, 0.3), cf * CFrame.new(0, 2.6, 1.0), color, mat)
	for _, o in { { -0.9, 0.8 }, { 0.9, 0.8 }, { -0.9, -0.8 }, { 0.9, -0.8 } } do
		self:Part(Vector3.new(0.25, 1.1, 0.25), cf * CFrame.new(o[1], 0.55, o[2]), Color3.fromRGB(40, 40, 44), Enum.Material.Metal, { Collide = false })
	end
end

-- A spawn point at a room-space position (floor top y = 0), turned by yaw.
function Kit.Spawn(self: any, name: string, position: Vector3, yaw: number?, attributes: { [string]: any }?): Attachment
	local a = Instance.new("Attachment")
	a.Name = name
	a.CFrame = CFrame.new(position - Vector3.new(0, ENTRANCE_Y, 0)) * CFrame.Angles(0, yaw or 0, 0)
	for k, v in attributes or {} do
		a:SetAttribute(k, v)
	end
	a.Parent = self.Spawns
	return a
end

-- An item point resting on a surface whose top is at this position.
function Kit.Item(self: any, name: string, surface: Vector3, attributes: { [string]: any }?): Attachment
	return self:Spawn(name, surface + Vector3.new(0, ITEM_HEIGHT, 0), 0, attributes)
end

-- A keycard hiding place: the card lies at `card` (inside a locker, a box, under a seat).
function Kit.Hidden(self: any, name: string, card: Vector3): Attachment
	return self:Spawn(name, card + Vector3.new(0, ITEM_HEIGHT, 0), 0, { Hidden = true, CardDrop = ITEM_HEIGHT })
end

-- The way on: an Exit doorway whose floor centre is `position`, facing `look`, with the shared door.
function Kit.Exit(self: any, position: Vector3, look: Vector3)
	local source = ServerStorage:WaitForChild("Rooms"):WaitForChild(DOOR_SOURCE) :: Model
	local sourceExit = source:FindFirstChild("Exit") :: BasePart
	local exit = sourceExit:Clone()
	local at = position + Vector3.new(0, ENTRANCE_Y, 0)
	exit.CFrame = CFrame.lookAt(at, at + look)
	exit.Parent = self.Model
	local door = (source:FindFirstChild("Door") :: Model):Clone()
	door:PivotTo(exit.CFrame * sourceExit.CFrame:Inverse() * door:GetPivot())
	door.Parent = self.Model
end

-- A copy of one of the game's suitcase models as set dressing (never a pickup). `cf` is its centre.
function Kit.Luggage(self: any, cf: CFrame, index: number?): Model?
	local all = ServerStorage:FindFirstChild("Suitcases")
	if not all then
		return nil
	end
	-- Only the plain models: a rare one's glow would read as real loot lying about.
	local list = {}
	for _, name in { "Common", "Uncommon" } do
		local m = all:FindFirstChild(name)
		if m and m:IsA("Model") then
			table.insert(list, m)
		end
	end
	if #list == 0 then
		return nil
	end
	local k = index or 1
	local m = (list[k % #list + 1] :: Model):Clone()
	-- Give the shell its own colour, so a heap of them is not one bag repeated.
	local body: BasePart? = nil
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") and (not body or d.Size.Magnitude > body.Size.Magnitude) then
			body = d
		end
	end
	local shells = { Color3.fromRGB(92, 52, 34), Color3.fromRGB(46, 46, 52), Color3.fromRGB(120, 34, 40), Color3.fromRGB(40, 70, 96),
		Color3.fromRGB(150, 120, 70), Color3.fromRGB(70, 90, 60), Color3.fromRGB(130, 130, 136) }
	if body then
		body.Color = shells[(k * 3) % #shells + 1]
	end
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored, d.CanTouch, d.CanCollide, d.CanQuery = true, false, true, true
		elseif d:IsA("ProximityPrompt") or d:IsA("Script") or d:IsA("LocalScript") or d:IsA("ParticleEmitter") or d:IsA("Light") or d:IsA("Beam") then
			d:Destroy()
		end
	end
	-- `cf` is where the bag's middle would be for a bag 1.8 tall: its bottom goes 0.9 below it,
	-- measured from the model's real bounding box (the models' pivots are not at their middle).
	m:PivotTo(cf)
	local box, size = m:GetBoundingBox()
	local bottom = box.Position.Y - size.Y / 2
	m:PivotTo(cf + Vector3.new(0, (cf.Position.Y - 0.9) - bottom, 0))
	m.Parent = self.Decor
	return m
end

-- A bag that rides a belt (client: ConveyorController moves it along and wraps it round).
-- `inside` puts it on the belt's axis (a falling chute) instead of on its top face.
function Kit.Rider(self: any, belt: BasePart, offset: number, index: number, inside: boolean?)
	local dir = belt:GetAttribute("BeltDirection") :: Vector3
	local top = if inside then belt.Position else belt.Position + Vector3.new(0, belt.Size.Y / 2 + 0.9, 0)
	local at = top + dir * offset
	local cf = if math.abs(dir.Y) > 0.9
		then CFrame.new(at) * CFrame.Angles(index * 1.3, index * 2.1, index * 0.7)
		else CFrame.lookAt(at, at + dir) * CFrame.Angles(0, math.rad(90), 0)
	local bag = self:Luggage(cf, index)
	if bag then
		bag.Name = "Rider"
		for _, d in bag:GetDescendants() do
			if d:IsA("BasePart") then
				d.CanCollide, d.CanQuery = false, false
			end
		end
		bag:SetAttribute("Belt", belt.Name)
		bag:SetAttribute("Offset", offset)
		CollectionService:AddTag(bag, "BeltRider")
		local link = Instance.new("ObjectValue")
		link.Name = "BeltLink"
		link.Value = belt
		link.Parent = bag
	end
end

-- A label on a part's face.
function Kit.Label(self: any, part: BasePart, text: string, color: Color3, face: Enum.NormalId?, font: Enum.Font?)
	local gui = Instance.new("SurfaceGui")
	gui.Face = face or Enum.NormalId.Front
	-- FixedSize, sized from the face: PixelsPerStud labels did not render on these parts.
	local f = face or Enum.NormalId.Front
	local w, h = part.Size.X, part.Size.Y
	if f == Enum.NormalId.Top or f == Enum.NormalId.Bottom then
		h = part.Size.Z
	elseif f == Enum.NormalId.Left or f == Enum.NormalId.Right then
		w = part.Size.Z
	end
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.new(w * 50, h * 50)
	gui.LightInfluence = 0.4
	gui.MaxDistance = 140
	gui.Parent = part
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = font or Enum.Font.GothamBold
	label.TextScaled = true
	label.TextColor3 = color
	label.Text = text
	label.Parent = gui
end

-- A sign on a wall: `at` is its centre, `normal` the way it faces (out of the wall).
function Kit.Sign(self: any, at: Vector3, normal: Vector3, size: Vector2, text: string, back: Color3, ink: Color3): BasePart
	local p = self:Part(Vector3.new(size.X, size.Y, 0.2), CFrame.lookAt(at, at + normal), back, Enum.Material.SmoothPlastic, { Collide = false }, self.Decor)
	self:Label(p, text, ink, Enum.NormalId.Front)
	return p
end

-- Puts the room in ServerStorage/Rooms, replacing an older build of the same name.
function Kit.Finish(self: any): Model
	local rooms = ServerStorage:WaitForChild("Rooms") :: Folder
	local old = rooms:FindFirstChild(self.Model.Name)
	if old then
		old:Destroy()
	end
	self.Model.Parent = rooms
	return self.Model
end

return Kit
