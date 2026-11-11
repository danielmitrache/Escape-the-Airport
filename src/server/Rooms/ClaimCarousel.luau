--!strict
-- Below: baggage claim 4, out of service. An oval carousel round a steel island in the middle of a
-- low hall, fed by a chute from the ceiling, a curtain of rubber flaps where it swallows what nobody
-- took. At the control post by the door, someone can start it again.
--
-- The risk (CarouselService): once started, bags drop onto the belt one after another, each rarer
-- than the last, but only one rides at a time: the next one sends it through the flaps. Each drop
-- kills one of the lamps over the belt and makes the Malaise climb faster. Take a bag and it stops.
-- Wait for the fifth, the best, and do not take it in time: it is swallowed and the hall goes dark.
local Kit = require(script.Parent.RoomKit)
local P = require(script.Parent.Palette)

local Room = {}
local M = Enum.Material

-- The loop, in room space: two straights along Z at x = +-R joined by half circles.
Room.Center = Vector3.new(0, 0, -27)
Room.Half = 10 -- half the straights' length
Room.Radius = 6
Room.BeltTop = 1.4
-- The round ends sit this much lower than the straights: equal tops fought (z-fighting) where they overlap.
Room.EndDrop = 0.15
Room.Lamps = 5

-- A point and heading on the loop at distance s along it (room space, belt top).
function Room.PathAt(s: number): (Vector3, Vector3)
	local R, H, c = Room.Radius, Room.Half, Room.Center
	local arc = math.pi * R
	local total = 4 * H + 2 * arc
	s = s % total
	if s < 2 * H then
		-- Right straight, going -Z.
		return Vector3.new(c.X + R, Room.BeltTop, c.Z + H - s), Vector3.new(0, 0, -1)
	end
	s -= 2 * H
	if s < arc then
		local a = s / R
		return Vector3.new(c.X + R * math.cos(a), Room.BeltTop - Room.EndDrop, c.Z - H - R * math.sin(a)), Vector3.new(-math.sin(a), 0, -math.cos(a))
	end
	s -= arc
	if s < 2 * H then
		return Vector3.new(c.X - R, Room.BeltTop, c.Z - H + s), Vector3.new(0, 0, 1)
	end
	s -= 2 * H
	local a = s / R
	return Vector3.new(c.X - R * math.cos(a), Room.BeltTop - Room.EndDrop, c.Z + H + R * math.sin(a)), Vector3.new(math.sin(a), 0, math.cos(a))
end

function Room.Length(): number
	return 4 * Room.Half + 2 * math.pi * Room.Radius
end

function Room.Build(): Model
	local r = Kit.new("ClaimCarousel", "Carousel", 13, 25, 3)
	r.Model:SetAttribute("Districts", "2")
	r.Model:SetAttribute("Unique", true)
	r.Model:SetAttribute("HasExitDoor", false)
	r.Model:SetAttribute("Carousel", true)
	-- A rare room: in one run of ten, a tenth likelier for every run without it (RoomService).
	r.Model:SetAttribute("RareChance", 0.1)
	r.Model:SetAttribute("RarePity", 0.1)
	r.Model:SetAttribute("OwnLights", true)
	local W, L, H = 20, 54, 17
	local c = Room.Center

	-- Shell: a low hall, tiled floor gone grey, panelled ceiling.
	r:Box(Vector3.new(-W, -1, 0), Vector3.new(W, 0, -L), P.Floor, M.Concrete, { Variant = "PH_LightConcreteFloor" })
	r:Box(Vector3.new(-W - 1, H, 0), Vector3.new(W + 1, H + 1, -L), P.Ceiling, M.Concrete, {})
	r:Wall(-W - 1, -0.5, W + 1, -0.5, 0, H, 1, P.WallPaint, M.Plaster, { Variant = "PH_GreyPlaster" }, { { W + 1, 12, 12 } })
	r:Wall(-W - 1, -L + 0.5, W + 1, -L + 0.5, 0, H, 1, P.WallPaint, M.Plaster, { Variant = "PH_GreyPlaster" }, { { W + 1, 12, 12 } })
	r:Wall(-W - 0.5, 0, -W - 0.5, -L, 0, H, 1, P.WallPaint, M.Plaster, { Variant = "PH_GreyPlaster" })
	r:Wall(W + 0.5, 0, W + 0.5, -L, 0, H, 1, P.WallPaint, M.Plaster, { Variant = "PH_GreyPlaster" })
	r:Box(Vector3.new(-W, 0, -0.9), Vector3.new(W, 1, -1.05), P.Steel, M.Metal, { Collide = false })

	-- The carousel: two straight belts and two round ends, a steel island in the middle. The ends are
	-- whole discs of belt, a hair lower than the straights so their tops never fight where they meet;
	-- the island covers the discs' middles, the rim runs round the outside in exact segments.
	local R, Hf, top = Room.Radius, Room.Half, Room.BeltTop
	local inner, outer = R - 1.6, R + 1.6
	for _, side in { -1, 1 } do
		r:Box(Vector3.new(c.X + side * inner, 0, c.Z + Hf), Vector3.new(c.X + side * outer, top, c.Z - Hf), P.Belt, M.Rubber, { Name = "CarouselBelt" })
		-- Slat seams across the straights, just proud of the belt.
		for z = c.Z + Hf - 0.8, c.Z - Hf + 0.8, -1.6 do
			r:Box(Vector3.new(c.X + side * inner, top, z - 0.05), Vector3.new(c.X + side * outer, top + 0.02, z + 0.05), P.Dark, M.SmoothPlastic, { Collide = false }, r.Decor)
		end
		r:Box(Vector3.new(c.X + side * outer, 0, c.Z + Hf), Vector3.new(c.X + side * (outer + 0.35), top + 0.3, c.Z - Hf), P.Steel, M.Metal, { Name = "CarouselRim" })
	end
	for _, z in { c.Z + Hf, c.Z - Hf } do
		local away = if z < c.Z then -1 else 1
		local endTop = top - Room.EndDrop
		local disc = r:Part(Vector3.new(endTop, outer * 2, outer * 2), CFrame.new(c.X, endTop / 2, z) * CFrame.Angles(0, 0, math.rad(90)), P.Belt, M.Rubber,
			{ Shape = Enum.PartType.Cylinder, Name = "CarouselEnd" })
		disc.TopSurface = Enum.SurfaceType.Smooth
		-- Radial seams over the round end, and the rim in segments round its outer half.
		local segments = 16
		for k = 0, segments do
			local a = math.pi * k / segments
			local dir = Vector3.new(math.cos(a), 0, away * math.sin(a))
			local mid = Vector3.new(c.X, endTop + 0.012, z) + dir * (inner + outer) / 2
			r:Part(Vector3.new(0.1, 0.02, outer - inner), CFrame.lookAt(mid, mid + dir), P.Dark, M.SmoothPlastic, { Collide = false }, r.Decor)
			if k < segments then
				local a2 = math.pi * (k + 1) / segments
				local p1 = Vector3.new(c.X, 0, z) + Vector3.new(math.cos(a), 0, away * math.sin(a)) * (outer + 0.17)
				local p2 = Vector3.new(c.X, 0, z) + Vector3.new(math.cos(a2), 0, away * math.sin(a2)) * (outer + 0.17)
				local chord = (p2 - p1).Magnitude
				r:Part(Vector3.new(0.35, top + 0.3, chord), CFrame.lookAt((p1 + p2) / 2 + Vector3.new(0, (top + 0.3) / 2, 0), (p1 + p2) / 2 + Vector3.new(0, (top + 0.3) / 2, 0) + (p2 - p1)),
					P.Steel, M.Metal, { Name = "CarouselRim" })
			end
		end
	end
	-- The island: a box over the straights' inner edges and a drum at each end.
	r:Box(Vector3.new(c.X - inner, 0, c.Z + Hf), Vector3.new(c.X + inner, 2.6, c.Z - Hf), P.Steel, M.Metal, { Variant = "PH_MetalPlate", Name = "Island" })
	for _, z in { c.Z + Hf, c.Z - Hf } do
		-- A little taller than the island box: equal tops fought where the drum overlaps it.
		r:Part(Vector3.new(2.8, inner * 2, inner * 2), CFrame.new(c.X, 1.4, z) * CFrame.Angles(0, 0, math.rad(90)), P.Steel, M.Metal, { Shape = Enum.PartType.Cylinder, Name = "IslandEnd" })
	end
	-- The chute that feeds the right straight, and the curtain of flaps on the left one where the
	-- bag that nobody took disappears.
	local drop = Room.PathAt(Room.Half)
	r:Part(Vector3.new(4, 0.4, 7), CFrame.new(drop.X + 3.5, 6.5, drop.Z) * CFrame.Angles(0, 0, math.rad(-38)), P.Steel, M.Metal, { Collide = false, Name = "Chute" }, r.Decor)
	r:Box(Vector3.new(drop.X + 5.5, 8.4, drop.Z - 2.5), Vector3.new(drop.X + 8.5, H, drop.Z + 2.5), P.Steel, M.Metal, { Collide = false }, r.Decor)
	r:Glow(Vector3.new(drop.X + 1.6, 6, drop.Z + 2.6), P.Beacon, 1.6, 16, Vector3.new(0.5, 0.5, 0.5), Enum.PartType.Ball, 2.8)
	local flaps = Room.PathAt(Room.Half * 2 + math.pi * Room.Radius + Room.Half)
	r:Box(Vector3.new(flaps.X - 2, 4, flaps.Z - 2.2), Vector3.new(flaps.X + 2, 5.4, flaps.Z + 2.2), P.Steel, M.Metal, { Collide = false }, r.Decor)
	for _, side in { -1, 1 } do
		r:Box(Vector3.new(flaps.X + side * 1.8, top, flaps.Z - 2.2), Vector3.new(flaps.X + side * 2.1, 4, flaps.Z + 2.2), P.Steel, M.Metal, { Collide = false }, r.Decor)
	end
	for k = -3, 3 do
		r:Part(Vector3.new(3.4, 2.5, 0.08), Vector3.new(flaps.X, top + 1.3, flaps.Z + k * 0.6), P.Belt, M.Rubber, { Collide = false, Name = "Flap" }, r.Decor)
	end
	-- The status board over the island, facing the door: what is riding, how rare, how long it has.
	local status = r:Sign(Vector3.new(c.X, 10, c.Z + 1), Vector3.new(0, 0, 1), Vector2.new(13, 2.6), "CAROUSEL 4  ·  OUT OF SERVICE", P.SignDark, P.Sodium)
	status.Name = "CarouselBoard"
	status.Parent = r.Geometry
	r:Part(Vector3.new(0.2, H - 11.3, 0.2), Vector3.new(c.X - 5, (H + 11.3) / 2, c.Z + 1), P.Dark, M.Metal, { Collide = false }, r.Decor)
	r:Part(Vector3.new(0.2, H - 11.3, 0.2), Vector3.new(c.X + 5, (H + 11.3) / 2, c.Z + 1), P.Dark, M.Metal, { Collide = false }, r.Decor)

	-- Five lamps hung over the belt: the carousel kills one with every bag (CarouselService).
	local total = Room.Length()
	for i = 1, Room.Lamps do
		local at = Room.PathAt((i - 0.5) * total / Room.Lamps)
		local lamp = r:Glow(Vector3.new(at.X, H - 4, at.Z), P.Sodium, 2.2, 20, Vector3.new(1.6, 0.5, 1.6))
		lamp.Name = `CarouselLamp{i}`
		r:Part(Vector3.new(0.15, 4, 0.15), Vector3.new(at.X, H - 2, at.Z), P.Dark, M.Metal, { Collide = false }, r.Decor)
	end
	r:Lamp(Vector3.new(0, H - 0.3, -6), Vector3.new(6, 0.25, 1.2), P.Fluorescent, 1.2, 24)

	-- The control post by the door: the console that starts it, and the board over it.
	local post = r:Box(Vector3.new(11, 0, -9), Vector3.new(14, 3.6, -11.5), P.Steel, M.Metal, { Variant = "PH_MetalPlate" })
	post.Name = "CarouselPost"
	local screen = r:Part(Vector3.new(2.6, 1.2, 0.2), CFrame.new(12.5, 3.2, -8.85) * CFrame.Angles(math.rad(-15), math.pi, 0), P.Screen, M.Neon, { Collide = false, Name = "CarouselScreen" })
	r:Label(screen, "CAROUSEL 4 · OFF", P.Emergency, Enum.NormalId.Back)
	-- (The card hides in a bin by the benches, well away from the post's own prompt.)
	r:Box(Vector3.new(-18.6, 0, -42), Vector3.new(-16.8, 2.6, -43.8), P.Steel, M.Metal, { Name = "Bin" })
	r:Hidden("Item_3", Vector3.new(-17.7, 0.3, -42.9))
	-- Hung over the way in, facing whoever walks in: this room is a find.
	r:Sign(Vector3.new(0, 14, -6), Vector3.new(0, 0, 1), Vector2.new(11, 1.8), "RARE ROOM  ·  FOUND IN 1 OF 10 RUNS", P.SignDark, P.Beacon)
	-- The rules, plainly, on a panel standing on the post.
	r:Part(Vector3.new(0.2, 2.4, 0.2), Vector3.new(12.5, 4.8, -10.8), P.Dark, M.Metal, { Collide = false }, r.Decor)
	r:Sign(Vector3.new(12.5, 7.4, -10.6), Vector3.new(0, 0, 1), Vector2.new(5.4, 3.2),
		"START THE CAROUSEL\nBags drop one by one, each RARER\nOnly ONE rides: the next pushes it out\nTake it before the next drop!",
		P.Hazard, P.Dark)

	-- Benches facing the carousel, a trolley, items.
	for _, z in { -18, -27, -36 } do
		r:Seat(CFrame.new(-W + 2, 0, z) * CFrame.Angles(0, math.rad(-90), 0), P.Seat, M.Fabric)
		r:Seat(CFrame.new(-W + 2, 0, z - 2.5) * CFrame.Angles(0, math.rad(-90), 0), P.Seat, M.Fabric)
	end
	r:Box(Vector3.new(14, 0.6, -38), Vector3.new(17, 1, -43), P.Steel, M.DiamondPlate, {})
	r:Luggage(CFrame.new(15.5, 1.9, -39.5) * CFrame.Angles(0, 0.4, 0), 2)
	r:Item("Item_1", Vector3.new(15.5, 1, -42))
	r:Box(Vector3.new(-17, 0, -46), Vector3.new(-14, 2, -49), P.Crate, M.WoodPlanks, {})
	r:Item("Item_2", Vector3.new(-15.5, 2, -47.5))

	r:Spawn("Entity_1", Vector3.new(0, 0, -47))
	r:Spawn("Queue_1", Vector3.new(-3, 0, -48))
	r:Spawn("Queue_2", Vector3.new(14, 0, -24))
	r:Spawn("Prop_Trash_1", Vector3.new(16, 0, -16))
	r:Spawn("Prop_Papers_2", Vector3.new(-12, 0, -40))
	r:Spawn("Prop_Pizza_3", Vector3.new(-13, 0, -22))
	r:Spawn("Prop_Pizza_4", Vector3.new(16, 0, -30))

	r:Exit(Vector3.new(0, 0, -L), Vector3.new(0, 0, -1))
	return r:Finish()
end

return Room
