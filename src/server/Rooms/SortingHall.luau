--!strict
-- Below: the sorting hall. Four belts run across the hall, wall to wall, carrying bags in the dark.
-- Two ways through:
-- * The floor: lit, short. Hop onto each belt and off again while it drags you sideways.
-- * The catwalk: a truss ladder by the control booth up to a walkway along the left wall, high over
--   the belts, unlit. Longer, but a suitcase waits on its platform and a fuse box hides a card.
--   Stairs bring it back down by the exit.
local Kit = require(script.Parent.RoomKit)
local P = require(script.Parent.Palette)

local Room = {}
local M = Enum.Material

function Room.Build(): Model
	local r = Kit.new("SortingHall", "Sorting", 12, 25, 4)
	r.Model:SetAttribute("Districts", "2")
	r.Model:SetAttribute("HasExitDoor", true)
	r.Model:SetAttribute("Unique", true)
	local W, L, H = 22, 72, 26
	local CAT_Y, CAT_X0, CAT_X1 = 12, -W, -16.5

	-- Shell.
	r:Box(Vector3.new(-W, -1, 0), Vector3.new(W, 0, -L), P.Floor, M.Concrete, { Variant = "PH_DamagedConcrete" })
	r:Box(Vector3.new(-W - 1, H, 0), Vector3.new(W + 1, H + 1, -L), P.Ceiling, M.Concrete, { Variant = "PH_ConcreteWall" })
	r:Wall(-W - 1, -0.5, W + 1, -0.5, 0, H, 1, P.Wall, M.Concrete, { Variant = "PH_ConcreteWall" }, { { W + 1, 12, 12 } })
	r:Wall(-W - 1, -L + 0.5, W + 1, -L + 0.5, 0, H, 1, P.Wall, M.Concrete, { Variant = "PH_ConcreteWall" }, { { W + 1, 12, 12 } })
	r:Wall(W + 0.5, 0, W + 0.5, -L, 0, H, 1, P.Wall, M.Brick, { Variant = "PH_FactoryWall" })
	r:Wall(-W - 0.5, 0, -W - 0.5, -L, 0, H, 1, P.Wall, M.Brick, { Variant = "PH_FactoryWall" })
	-- Steel roof trusses and hanging sodium lamps over the belts.
	for z = -8, -L + 6, -12 do
		r:Box(Vector3.new(-W, H - 2, z - 0.5), Vector3.new(W, H - 1.2, z + 0.5), P.Steel, M.Metal, { Collide = false, Variant = "PH_MetalPlate" }, r.Decor)
	end

	-- The belts: z bands, alternating direction, each fed by a chute in one wall and swallowed by the other.
	local belts = {}
	for i = 0, 3 do
		local z0 = -14 - i * 10
		local dir = if i % 2 == 0 then Vector3.new(1, 0, 0) else Vector3.new(-1, 0, 0)
		local belt = r:Belt(Vector3.new(-W, 1.6, z0), Vector3.new(W, 2.4, z0 - 6), dir, 9, P.Belt, P.Steel)
		belt.Name = `Belt{i + 1}`
		table.insert(belts, belt)
		-- Legs and the frame under the belt.
		r:Box(Vector3.new(-W, 0, z0 - 0.4), Vector3.new(W, 1.6, z0 - 5.6), P.Dark, M.Metal, { Variant = "PH_MetalPlate" })
		-- Chevrons on the frame show which way it runs.
		for x = -W + 4, W - 4, 6 do
			local at = Vector3.new(x, 1.2, z0 + 0.45)
			local chevron = r:Part(Vector3.new(0.8, 0.22, 0.05), CFrame.new(at) * CFrame.Angles(0, 0, if dir.X > 0 then math.rad(-35) else math.rad(35)),
				P.Hazard, M.SmoothPlastic, { Collide = false, Shadow = false, Name = "Chevron" }, r.Decor)
			chevron.Transparency = 0.2
		end
		-- The wall mouths the belt comes out of and goes into: dark hatches with rubber flaps.
		for _, side in { -1, 1 } do
			r:Box(Vector3.new(side * (W - 0.05), 1.6, z0 + 0.4), Vector3.new(side * (W + 0.4), 6, z0 - 6.4), P.Dark, M.Metal, { Collide = false }, r.Decor)
			for k = 0, 5 do
				r:Box(Vector3.new(side * (W - 0.2), 2.6, z0 - 0.2 - k), Vector3.new(side * (W - 0.4), 5.6, z0 - 0.95 - k), P.Belt, M.Rubber, { Collide = false }, r.Decor)
			end
			r:Glow(Vector3.new(side * (W - 0.5), 7, z0 - 3), P.Beacon, 1.6, 16, Vector3.new(0.5, 0.5, 0.5), Enum.PartType.Ball, 2 + i * 0.4)
		end
		-- Bags riding it.
		for k = 0, 3 do
			r:Rider(belt, -W + 5 + k * 11 + i * 3, i * 4 + k)
		end
		-- A sodium lamp hanging over each belt.
		r:Lamp(Vector3.new(4, H - 6, z0 - 3), Vector3.new(3, 0.4, 3), P.Sodium, 2.2, 30, 110)
		r:Part(Vector3.new(0.2, 5, 0.2), Vector3.new(4, H - 3.5, z0 - 3), P.Dark, M.Metal, { Collide = false }, r.Decor)
	end
	-- Painted walkways between the belts.
	for i = 0, 4 do
		local z = -10 - i * 10
		r:Box(Vector3.new(-W + 6, 0, z + 0.2), Vector3.new(W - 1, 0.02, z - 0.2), P.Hazard, M.SmoothPlastic, { Collide = false })
	end

	-- The control booth, right of the entrance: windows, desk, monitors, two chairs.
	local bx0, bz0, bz1 = 11, -1, -11
	r:Wall(bx0, bz0, bx0, bz1, 0, 9, 0.6, P.WallPaint, M.Plaster, { Variant = "PH_GreyPlaster" }, { { 5.5, 5, 4, 3.5 } })
	r:Wall(bx0, bz1, W, bz1, 0, 9, 0.6, P.WallPaint, M.Plaster, { Variant = "PH_GreyPlaster" }, { { 4, 3.5, 7.5 }, { 8.5, 3, 4, 3.5 } })
	r:Box(Vector3.new(bx0, 9, bz0), Vector3.new(W, 9.4, bz1), P.Ceiling, M.Concrete, {})
	r:Part(Vector3.new(0.2, 4, 5), Vector3.new(bx0, 5.5, -6.5), P.Glass, M.Glass, { Transparency = 0.7 })
	r:Part(Vector3.new(3, 4, 0.2), Vector3.new(19.5, 5.5, bz1), P.Glass, M.Glass, { Transparency = 0.7 })
	r:Box(Vector3.new(12, 0, -2.4), Vector3.new(20, 3, -4.2), P.Steel, M.Metal, { Variant = "PH_MetalPlate" })
	for k, x in { 13.5, 16, 18.5 } do
		local screen = r:Part(Vector3.new(1.8, 1.2, 0.2), CFrame.new(x, 3.8, -3.6) * CFrame.Angles(math.rad(-10), math.pi, 0), P.Screen, M.Neon, { Collide = false }, r.Decor)
		screen.Transparency = 0.15
		r:Label(screen, if k == 2 then "JAM\nBELT 3" else "B2 · OK", if k == 2 then P.Emergency else P.Fluorescent, Enum.NormalId.Back)
	end
	r:Seat(CFrame.new(14.5, 0, -6.2), P.Seat, M.Fabric)
	r:Seat(CFrame.new(17.5, 0, -6.2), P.Seat, M.Fabric)
	r:Lamp(Vector3.new(16.5, 8.9, -6.5), Vector3.new(3, 0.2, 1), P.Fluorescent, 1.1, 14)
	r:Item("Item_2", Vector3.new(19, 3, -3.3))
	r:Hidden("Item_4", Vector3.new(12.6, 0.3, -3.3))

	-- The catwalk: ladder up beside the entrance, walkway along the left wall over the belts.
	r:Ladder(Vector3.new(CAT_X1 + 1, 0, -6), CAT_Y + 0.4)
	r:Box(Vector3.new(CAT_X0, CAT_Y - 0.4, -4), Vector3.new(CAT_X1, CAT_Y, -52), P.Steel, M.DiamondPlate, {})
	r:Rail(Vector3.new(CAT_X1, CAT_Y + 3.4, -8), Vector3.new(CAT_X1, CAT_Y + 3.4, -52), P.Rail)
	r:Rail(Vector3.new(CAT_X0 + 3, CAT_Y + 3.4, -4), Vector3.new(CAT_X1, CAT_Y + 3.4, -4), P.Rail)
	for z = -10, -50, -11 do
		r:Part(Vector3.new(0.3, H - CAT_Y - 1, 0.3), Vector3.new(CAT_X1 - 0.3, (H + CAT_Y) / 2, z), P.Steel, M.Metal, { Collide = false }, r.Decor)
	end
	-- Midway, a platform jutting over belt 2 with a bag left on it, and the fuse box.
	r:Box(Vector3.new(CAT_X1, CAT_Y - 0.4, -27), Vector3.new(CAT_X1 + 5, CAT_Y, -33), P.Steel, M.DiamondPlate, {})
	r:Rail(Vector3.new(CAT_X1 + 5, CAT_Y + 3.4, -27), Vector3.new(CAT_X1 + 5, CAT_Y + 3.4, -33), P.Rail)
	r:Item("Item_1", Vector3.new(CAT_X1 + 3, CAT_Y, -30))
	r:Box(Vector3.new(-W, CAT_Y + 2, -40), Vector3.new(-W + 0.8, CAT_Y + 5, -42.5), P.Locker, M.Metal, { Variant = "PH_BluePlate" })
	r:Sign(Vector3.new(-W + 0.85, CAT_Y + 4.2, -41.25), Vector3.new(1, 0, 0), Vector2.new(1.8, 0.6), "FUSES", P.Hazard, P.Dark)
	r:Hidden("Item_5", Vector3.new(-W + 0.4, CAT_Y + 2.4, -41.25))
	-- Down at the far end: stairs along the left wall back to the floor.
	r:Stairs(CAT_X0, CAT_X1, -52, -66, CAT_Y, 0, P.Step, P.Hazard)
	r:Rail(Vector3.new(CAT_X1, CAT_Y + 3.4, -52), Vector3.new(CAT_X1, 3.4, -66), P.Rail)

	-- The far end: a scanner arch over the last stretch, bag carts, a bench, the exit.
	r:Box(Vector3.new(-6, 0, -61), Vector3.new(-5, 9, -63), P.Steel, M.Metal, { Variant = "PH_MetalPlate" })
	r:Box(Vector3.new(5, 0, -61), Vector3.new(6, 9, -63), P.Steel, M.Metal, { Variant = "PH_MetalPlate" })
	r:Box(Vector3.new(-6, 9, -61), Vector3.new(6, 10.5, -63), P.Steel, M.Metal, { Variant = "PH_MetalPlate" })
	r:Part(Vector3.new(10, 0.25, 0.25), Vector3.new(0, 8.7, -60.9), P.Emergency, M.Neon, { Collide = false }, r.Decor)
	r:Sign(Vector3.new(0, 9.75, -60.85), Vector3.new(0, 0, 1), Vector2.new(8, 1.2), "SCAN · SORT · DEPART", P.SignDark, P.Sodium)
	for k = 0, 2 do
		r:Box(Vector3.new(10, 0.6, -56 - k * 5), Vector3.new(15, 1, -59.5 - k * 5), P.Steel, M.DiamondPlate, {})
		r:Luggage(CFrame.new(12.5, 2, -57.8 - k * 5) * CFrame.Angles(0, math.rad(k * 60), 0), k + 9)
	end
	r:Item("Item_3", Vector3.new(14, 1, -68.4))
	r:Seat(CFrame.new(6.5, 0, -69) * CFrame.Angles(0, math.pi, 0), P.Seat, M.Fabric)
	r:Seat(CFrame.new(9, 0, -69) * CFrame.Angles(0, math.pi, 0), P.Seat, M.Fabric)
	r:Lamp(Vector3.new(0, H - 0.3, -66), Vector3.new(6, 0.3, 1.2), P.Sodium, 1.8, 30)
	r:Sign(Vector3.new(0, 13.4, -L + 1.15), Vector3.new(0, 0, 1), Vector2.new(6, 1.2), "BAGGAGE  →  CLAIM", P.SignDark, P.SignText)

	r:Spawn("Entity_1", Vector3.new(0, 0, -50))
	r:Spawn("Queue_1", Vector3.new(-3, 0, -66))
	r:Spawn("Queue_2", Vector3.new(-3, 0, -58))
	r:Spawn("Queue_3", Vector3.new(-3, 0, -10))
	r:Spawn("Prop_Boxes_1", Vector3.new(-10, 0, -8))
	r:Spawn("Prop_Cone_2", Vector3.new(6, 0, -9))
	r:Spawn("Prop_Trash_3", Vector3.new(-12, 0, -65))
	r:Spawn("ExitDoor", Vector3.new(W, 0, -56), math.rad(90))

	-- Pizza boxes (a slice in some of them).
	r:Spawn("Prop_Pizza_7", Vector3.new(19, 0, -8.5))
	r:Spawn("Prop_Pizza_8", Vector3.new(-8, 0, -68))

	-- A side door to a dark annex (WingService decides if there is one).
	r:Spawn("WingDoor", Vector3.new(22, 0, -58), math.rad(90))

	r:Exit(Vector3.new(0, 0, -L), Vector3.new(0, 0, -1))
	return r:Finish()
end

return Room
