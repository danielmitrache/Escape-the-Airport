--!strict
-- Below: the drop shaft. Bags fall down a caged chute in the middle, and a ramp winds down the walls
-- round it, three flights, to the floor 24 studs below where the fallen bags pile up. The rail has a
-- gap at the second corner: jump onto the heap and skip the last flight, if you dare.
-- The exit is at the bottom, in the right wall.
local Kit = require(script.Parent.RoomKit)
local P = require(script.Parent.Palette)

local Room = {}
local M = Enum.Material

function Room.Build(): Model
	local r = Kit.new("ChuteShaft", "Shaft", 14, 25, 3)
	r.Model:SetAttribute("Districts", "2")
	r.Model:SetAttribute("Unique", true)
	r.Model:SetAttribute("HasExitDoor", true)
	local W, L, TOP, BOTTOM = 16, 32, 14, -24
	local R = 6 -- ramp width
	local LEDGE = 12 -- the entry ledge is deep, so the opened door leaf never blocks the way right

	-- Shell: walls from the bottom to the top, ceiling, bottom floor.
	r:Box(Vector3.new(-W, BOTTOM - 1, 0), Vector3.new(W, BOTTOM, -L), P.Floor, M.Concrete, { Variant = "PH_DamagedConcrete" })
	r:Box(Vector3.new(-W - 1, TOP, 0), Vector3.new(W + 1, TOP + 1, -L), P.Ceiling, M.Concrete, { Variant = "PH_ConcreteWall" })
	r:Wall(-W - 1, -0.5, W + 1, -0.5, BOTTOM, -BOTTOM, 1, P.Wall, M.Concrete, { Variant = "PH_ConcreteWall" })
	r:Wall(-W - 1, -0.5, W + 1, -0.5, 0, TOP, 1, P.Wall, M.Concrete, { Variant = "PH_ConcreteWall" }, { { W + 1, 12, 12 } })
	r:Wall(-W - 1, -L + 0.5, W + 1, -L + 0.5, BOTTOM, TOP - BOTTOM, 1, P.Wall, M.Concrete, { Variant = "PH_ConcreteWall" })
	r:Wall(-W - 0.5, 0, -W - 0.5, -L, BOTTOM, TOP - BOTTOM, 1, P.Wall, M.Concrete, { Variant = "PH_ConcreteWall" })
	r:Wall(W + 0.5, 0, W + 0.5, -L, BOTTOM, TOP - BOTTOM, 1, P.Wall, M.Concrete, { Variant = "PH_ConcreteWall" }, { { 16, 12, 12 } })

	-- The way down. The entry ledge, then three sloping flights with landings at the corners.
	local function slab(a: Vector3, b: Vector3)
		r:Box(a, b, P.Steel, M.DiamondPlate, {})
	end
	local function ramp(from: Vector3, to: Vector3, width: number)
		-- A sloped walkway between two floor points (centre line), `width` wide.
		local a, b = from - Vector3.new(0, 0.5, 0), to - Vector3.new(0, 0.5, 0)
		local cf = CFrame.lookAt((a + b) / 2, b)
		r:Part(Vector3.new(width, 1, (b - a).Magnitude + 0.4), cf, P.Steel, M.DiamondPlate, { Name = "Ramp" })
	end
	slab(Vector3.new(-8, -1, 0), Vector3.new(W, 0, -LEDGE)) -- entry ledge, to the right wall
	ramp(Vector3.new(W - R / 2, 0, -LEDGE), Vector3.new(W - R / 2, -8, -L + R), R)    -- 1: down the right wall
	slab(Vector3.new(W - R, -9, -L + R), Vector3.new(W, -8, -L))                 -- corner landing
	ramp(Vector3.new(W - R, -8, -L + R / 2), Vector3.new(-W + R, -16, -L + R / 2), R) -- 2: along the back
	slab(Vector3.new(-W, -17, -L + R), Vector3.new(-W + R, -16, -L))             -- corner landing
	ramp(Vector3.new(-W + R / 2, -16, -L + R), Vector3.new(-W + R / 2, BOTTOM, -R - 4), R) -- 3: up the left wall
	-- Hazard edges along the inner side of every flight, and rails.
	local railY = 3.4
	r:Rail(Vector3.new(-8, railY, -LEDGE), Vector3.new(W - R, railY, -LEDGE), P.Rail)
	r:Rail(Vector3.new(W - R, railY, -LEDGE), Vector3.new(W - R, -8 + railY, -L + R), P.Rail)
	r:Rail(Vector3.new(W - R, -8 + railY, -L + R), Vector3.new(-W + R + 6, -16 + railY + 1.5, -L + R), P.Rail)
	-- The gap: the last 6 studs of rail on the back flight are missing, over the heap of bags.
	r:Rail(Vector3.new(-W + R, -16 + railY, -L + R), Vector3.new(-W + R, BOTTOM + railY, -R - 4), P.Rail)
	r:Rail(Vector3.new(-8, railY, -1), Vector3.new(-8, railY, -LEDGE), P.Rail)

	-- The chute: a caged column in the middle, bags tumbling down it.
	local cx, cz = 0, -L / 2
	for _, c in { { -3, -3 }, { 3, -3 }, { -3, 3 }, { 3, 3 } } do
		r:Part(Vector3.new(0.5, TOP - BOTTOM, 0.5), Vector3.new(cx + c[1], (TOP + BOTTOM) / 2, cz + c[2]), P.Steel, M.Metal, {})
	end
	for y = BOTTOM + 4, TOP - 2, 6 do
		for _, side in { -3, 3 } do
			r:Box(Vector3.new(cx - 3, y, cz + side - 0.1), Vector3.new(cx + 3, y + 0.3, cz + side + 0.1), P.Rail, M.Metal, { Collide = false }, r.Decor)
			r:Box(Vector3.new(cx + side - 0.1, y, cz - 3), Vector3.new(cx + side + 0.1, y + 0.3, cz + 3), P.Rail, M.Metal, { Collide = false }, r.Decor)
		end
	end
	local chute = r:Part(Vector3.new(5, TOP - BOTTOM - 4, 5), Vector3.new(cx, (TOP + BOTTOM) / 2, cz), P.Dark, M.SmoothPlastic,
		{ Collide = false, Transparency = 1, Name = "Chute" }, r.Decor)
	chute:SetAttribute("BeltDirection", Vector3.new(0, -1, 0))
	chute:SetAttribute("BeltSpeed", 16)
	for k = 0, 4 do
		r:Rider(chute, -14 + k * 7, k + 5, true)
	end
	-- The hopper mouth at the top and the heap where they land.
	r:Box(Vector3.new(cx - 4, TOP - 2, cz - 4), Vector3.new(cx + 4, TOP, cz + 4), P.Dark, M.Metal, { Collide = false }, r.Decor)
	for k = 0, 7 do
		local a = k * 0.8
		r:Luggage(CFrame.new(cx + math.cos(a) * (2.5 + k * 0.7), BOTTOM + 0.9, cz - 8 + math.sin(a) * 2.5) * CFrame.Angles(0, a, 0), k + 1)
	end
	r:Box(Vector3.new(-W + R, BOTTOM, -L + 2), Vector3.new(-2, BOTTOM + 3, -L + R + 6), P.Crate, M.WoodPlanks, { Name = "Heap" })
	for k = 0, 5 do
		r:Luggage(CFrame.new(-W + R + 1.5 + k * 1.6, BOTTOM + 3.9, -L + 4 + (k % 2) * 3) * CFrame.Angles(0, k, 0), k + 11)
	end

	-- Light: a work lamp at each corner, a beacon in the chute, the bottom lit dimly.
	r:Lamp(Vector3.new(0, TOP - 0.3, -3), Vector3.new(6, 0.3, 1.2), P.Fluorescent, 1.2, 20)
	r:Glow(Vector3.new(W - 0.5, -3, -L + 2), P.Sodium, 2, 24, Vector3.new(0.8, 0.5, 0.8))
	r:Glow(Vector3.new(-W + 0.5, -11, -L + 2), P.Sodium, 2, 24, Vector3.new(0.8, 0.5, 0.8))
	r:Glow(Vector3.new(-W + 0.5, BOTTOM + 8, -10), P.Sodium, 2, 24, Vector3.new(0.8, 0.5, 0.8))
	r:Glow(Vector3.new(cx, TOP - 3, cz), P.Beacon, 2.5, 30, Vector3.new(0.8, 0.8, 0.8), Enum.PartType.Ball, 2.5)
	r:Lamp(Vector3.new(8, BOTTOM + 13, -10), Vector3.new(1.6, 0.4, 1.6), P.Sodium, 1.6, 22)
	r:Sign(Vector3.new(W - 0.15, 4, -3), Vector3.new(-1, 0, 0), Vector2.new(5, 1.4), "DROP SHAFT 3 · KEEP CLEAR", P.Hazard, P.Dark)
	r:Sign(Vector3.new(W - 0.15, BOTTOM + 13.4, -16), Vector3.new(-1, 0, 0), Vector2.new(5, 1.2), "WAY OUT  →", P.SignDark, P.Sodium)

	-- Bottom: bench, lockers, a battery on the heap.
	r:Seat(CFrame.new(10, BOTTOM, -3) * CFrame.Angles(0, 0, 0), P.Seat, M.Fabric)
	r:Seat(CFrame.new(7.5, BOTTOM, -3), P.Seat, M.Fabric)
	for i = 0, 2 do
		r:Box(Vector3.new(-W + 0.6 + i * 2, BOTTOM, -1.2), Vector3.new(-W + 2.5 + i * 2, BOTTOM + 7, -2.8), P.Locker, M.Metal, { Variant = "PH_BluePlate" })
	end
	r:Hidden("Item_3", Vector3.new(-W + 3.5, BOTTOM + 0.4, -2))
	r:Item("Item_1", Vector3.new(-8, BOTTOM + 3, -L + 5))
	r:Item("Item_2", Vector3.new(W - 3, -8, -L + 3))
	r:Box(Vector3.new(-W, -16 + 2, -L), Vector3.new(-W + 0.8, -16 + 5, -L + 2.5), P.Locker, M.Metal, { Variant = "PH_BluePlate" })
	r:Hidden("Item_4", Vector3.new(-W + 0.4, -16 + 2.4, -L + 1.25))

	r:Spawn("Entity_1", Vector3.new(4, BOTTOM, -8))
	r:Spawn("Queue_1", Vector3.new(8, BOTTOM, -12))
	r:Spawn("Queue_2", Vector3.new(8, BOTTOM, -20))
	r:Spawn("Prop_Boxes_1", Vector3.new(6, BOTTOM, -26))
	r:Spawn("Prop_Trash_2", Vector3.new(-5, 0, -10))
	r:Spawn("ExitDoor", Vector3.new(-2, BOTTOM, -1), 0)

	-- Pizza boxes (a slice in some of them).
	r:Spawn("Prop_Pizza_7", Vector3.new(4, -24, -4))
	r:Spawn("Prop_Pizza_8", Vector3.new(11, 0, -9))

	r:Exit(Vector3.new(W + 1, BOTTOM, -16), Vector3.new(1, 0, 0))
	return r:Finish()
end

return Room
