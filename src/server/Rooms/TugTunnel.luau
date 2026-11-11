--!strict
-- Below: the service tunnel the baggage tugs run through. Low ceiling, a raised walkway on one side,
-- a tug left with its train of carts, still loaded. Halfway along, a break nook off the left wall:
-- seats, a vending machine and lockers. The district's corridor: the generator uses it to approach
-- the big rooms, so it is straight and has an EXIT spot.
local Kit = require(script.Parent.RoomKit)
local P = require(script.Parent.Palette)

local Room = {}

local M = Enum.Material

-- A baggage tug with its train of carts, pointing -Z, its front at `front`.
function Room.Tug(r: any, front: Vector3, carts: number, seed: number)
	local x, y, z = front.X, front.Y, front.Z
	-- Tractor: chassis, cab roof on posts, seat, beacon.
	r:Box(Vector3.new(x - 2.2, y + 0.8, z), Vector3.new(x + 2.2, y + 2.8, z + 6), P.TugBody, M.Metal, { Variant = "PH_MetalPlate" })
	r:Box(Vector3.new(x - 2.2, y + 2.8, z + 3.5), Vector3.new(x + 2.2, y + 3.2, z + 6), P.Dark, M.Metal, {})
	for _, px in { -2, 2 } do
		r:Part(Vector3.new(0.25, 3.6, 0.25), Vector3.new(x + px, y + 4.6, z + 3.8), P.Dark, M.Metal, { Collide = false })
	end
	r:Box(Vector3.new(x - 2.3, y + 6.4, z + 3.4), Vector3.new(x + 2.3, y + 6.7, z + 6.2), P.TugBody, M.Metal, {})
	r:Glow(Vector3.new(x, y + 7, z + 4.8), P.Beacon, 1.2, 14, Vector3.new(0.6, 0.5, 0.6), Enum.PartType.Ball, 3)
	for _, wx in { -2.3, 2.3 } do
		for _, wz in { 1.2, 4.8 } do
			local wheel = r:Part(Vector3.new(0.8, 1.8, 1.8), CFrame.new(x + wx, y + 0.9, z + wz), P.Dark, M.Rubber, { Shape = Enum.PartType.Cylinder })
			wheel.Name = "Wheel"
		end
	end
	-- Carts: open frames with bags.
	for c = 1, carts do
		local cz = z + 6 + 1.2 + (c - 1) * 7.6
		r:Part(Vector3.new(0.3, 0.3, 1.2), Vector3.new(x, y + 1.1, cz - 0.6), P.Dark, M.Metal, { Collide = false })
		r:Box(Vector3.new(x - 2.4, y + 0.9, cz), Vector3.new(x + 2.4, y + 1.3, cz + 6.4), P.Steel, M.DiamondPlate, {})
		for _, side in { -2.35, 2.35 } do
			r:Box(Vector3.new(x + side - 0.08, y + 1.3, cz), Vector3.new(x + side + 0.08, y + 4.4, cz + 6.4), P.Steel, M.Metal, { Collide = false, Transparency = 0.15 })
		end
		r:Box(Vector3.new(x - 2.4, y + 4.3, cz), Vector3.new(x + 2.4, y + 4.5, cz + 6.4), P.CartRoof, M.Fabric, {})
		for _, wz in { 0.8, 5.6 } do
			for _, wx in { -2, 2 } do
				r:Part(Vector3.new(0.6, 1, 1), CFrame.new(x + wx, y + 0.5, cz + wz), P.Dark, M.Rubber, { Shape = Enum.PartType.Cylinder })
			end
		end
		for k = 0, 2 do
			r:Luggage(CFrame.new(x + (k - 1) * 1.3, y + 2.3, cz + 1.4 + k * 1.9) * CFrame.Angles(0, math.rad((seed + c * 3 + k) * 47), 0), seed + c * 3 + k)
		end
	end
end

function Room.Build(): Model
	local r = Kit.new("TugTunnel", "Corridor", 12, 25, 3)
	r.Model:SetAttribute("Districts", "2")
	r.Model:SetAttribute("HasExitDoor", true)
	local W, L, H = 10, 64, 15

	-- Shell.
	r:Box(Vector3.new(-W, -1, 0), Vector3.new(W, 0, -L), P.Floor, M.Concrete, { Variant = "PH_DamagedConcrete" })
	r:Box(Vector3.new(-W - 1, H, 0), Vector3.new(W + 1, H + 1, -L), P.Ceiling, M.Concrete, { Variant = "PH_ConcreteWall" })
	r:Wall(-W - 1, -0.5, W + 1, -0.5, 0, H, 1, P.Wall, M.Concrete, { Variant = "PH_ConcreteWall" }, { { W + 1, 12, 12 } })
	r:Wall(-W - 1, -L + 0.5, W + 1, -L + 0.5, 0, H, 1, P.Wall, M.Concrete, { Variant = "PH_ConcreteWall" }, { { W + 1, 12, 12 } })
	r:Wall(W + 0.5, 0, W + 0.5, -L, 0, H, 1, P.Wall, M.Brick, { Variant = "PH_FactoryWall" })
	-- Left wall with the opening to the break nook.
	r:Wall(-W - 0.5, 0, -W - 0.5, -L, 0, H, 1, P.Wall, M.Brick, { Variant = "PH_FactoryWall" }, { { 42, 12, 9 } })

	-- Raised walkway on the right, its kerb painted.
	r:Box(Vector3.new(4.5, 0, -8), Vector3.new(W, 0.8, -L), P.Step, M.Concrete, { Variant = "PH_ConcreteFloor" })
	r:Box(Vector3.new(4.4, 0, -8), Vector3.new(4.6, 0.85, -L), P.Hazard, M.SmoothPlastic, {})
	for z = -11, -L + 4, -9 do
		r:Part(Vector3.new(2.8, 0.7, 0.7), Vector3.new(4.9, 2.2, z), P.Hazard, M.Metal, { Shape = Enum.PartType.Cylinder }).CFrame =
			CFrame.new(4.9, 2.2, z) * CFrame.Angles(0, 0, math.rad(90))
	end
	-- Lane markings on the tug lane.
	for z = -3, -L + 3, -6 do
		r:Box(Vector3.new(-0.15, 0, z), Vector3.new(0.15, 0.02, z - 3), P.Hazard, M.SmoothPlastic, { Collide = false })
	end
	r:Box(Vector3.new(-W + 0.6, 0, -2), Vector3.new(-W + 0.8, 0.02, -L + 2), P.SignText, M.SmoothPlastic, { Collide = false })

	-- The parked tug and its carts, nose towards the exit.
	Room.Tug(r, Vector3.new(-3.5, 0, -50), 3, 1)
	-- Pipes along the right wall and a cable tray over the lane.
	r:Pipe(Vector3.new(W - 0.6, H - 1, -1), Vector3.new(W - 0.6, H - 1, -L + 1), 0.4, P.PipeA)
	r:Pipe(Vector3.new(W - 1.6, H - 1.3, -1), Vector3.new(W - 1.6, H - 1.3, -L + 1), 0.3, P.PipeB)
	r:Box(Vector3.new(-3, H - 1.6, -1), Vector3.new(1, H - 1.4, -L + 1), P.Steel, M.Metal, { Collide = false }, r.Decor)
	-- Sodium lamps in cages down the middle; one is dead.
	for i, z in { -8, -22, -36, -50, -60 } do
		if i ~= 3 then
			r:Lamp(Vector3.new(-1, H - 0.3, z), Vector3.new(1.4, 0.35, 2.6), P.Sodium, 1.5, 24)
		end
		r:Box(Vector3.new(-2, H - 0.8, z - 1.8), Vector3.new(0, H - 0.1, z + 1.8), P.Steel, M.Metal, { Collide = false, Transparency = 0.35 }, r.Decor)
	end
	-- Signs.
	r:Sign(Vector3.new(W - 0.1, 7, -12), Vector3.new(-1, 0, 0), Vector2.new(7, 1.6), "TUG ROUTE  B2  ·  SORTING >", P.SignDark, P.Sodium)
	r:Sign(Vector3.new(W - 0.1, 3.2, -30), Vector3.new(-1, 0, 0), Vector2.new(4, 1.2), "WALK ON THE KERB", P.Hazard, P.Dark)
	r:Sign(Vector3.new(0, 12.4, -L + 1.15), Vector3.new(0, 0, 1), Vector2.new(6, 1.2), "SORTING HALL", P.SignDark, P.SignText)

	-- The break nook: x -16..-10, z -36..-48.
	local n0, n1 = -36, -48
	r:Box(Vector3.new(-17, -1, n0), Vector3.new(-W - 1, 0, n1), P.Floor, M.Concrete, { Variant = "PH_LightConcreteFloor" })
	r:Box(Vector3.new(-17.5, 9.5, n0 + 0.5), Vector3.new(-W - 1, 10.5, n1 - 0.5), P.Ceiling, M.Concrete, {})
	r:Wall(-17.5, n0 + 0.5, -17.5, n1 - 0.5, 0, 9.5, 1, P.WallPaint, M.Plaster, { Variant = "PH_GreyPlaster" })
	r:Wall(-17.5, n0, -W - 1, n0, 0, 9.5, 1, P.WallPaint, M.Plaster, { Variant = "PH_GreyPlaster" })
	r:Wall(-17.5, n1, -W - 1, n1, 0, 9.5, 1, P.WallPaint, M.Plaster, { Variant = "PH_GreyPlaster" })
	r:Lamp(Vector3.new(-14, 9.3, -42.5), Vector3.new(4, 0.2, 1), P.Fluorescent, 1.2, 18)
	-- A bench along the back wall.
	for i = 0, 2 do
		r:Seat(CFrame.new(-16.2, 0, -38.5 - i * 2.5) * CFrame.Angles(0, math.rad(-90), 0), P.Seat, M.Fabric)
	end
	-- Vending machine, its light still on.
	local vend = r:Box(Vector3.new(-16.8, 0, -45.2), Vector3.new(-14.4, 6.5, -47.8), P.Vending, M.SmoothPlastic, {})
	vend.Name = "Vending"
	local glass = r:Box(Vector3.new(-14.45, 2.2, -45.6), Vector3.new(-14.3, 6, -47.4), P.Fluorescent, M.Neon, { Collide = false, Transparency = 0.35 }, r.Decor)
	glass.Name = "VendingGlow"
	r:Item("Item_1", Vector3.new(-13.2, 0, -46.6))
	-- Lockers on the near wall of the nook; the keycard is in one of them.
	for i = 0, 2 do
		local x = -16.6 + i * 2
		r:Box(Vector3.new(x, 0, n0 - 0.1), Vector3.new(x + 1.9, 7, n0 - 1.7), P.Locker, M.Metal, { Variant = "PH_BluePlate" })
	end
	r:Hidden("Item_2", Vector3.new(-13.6, 0.4, -37.2))
	-- A table with a dropped tray, a second card spot under the bench.
	r:Box(Vector3.new(-13.4, 0, -40.5), Vector3.new(-11.6, 2.6, -43.5), P.Crate, M.WoodPlanks, {})
	r:Item("Item_3", Vector3.new(-12.5, 2.6, -42))
	r:Hidden("Item_4", Vector3.new(-16.2, 0.3, -41.6))

	-- On the walkway: bags fallen off a cart, a cone.
	r:Luggage(CFrame.new(7, 1.6, -26) * CFrame.Angles(0, math.rad(30), math.rad(90)), 4)
	r:Item("Item_5", Vector3.new(7.5, 0.8, -40))
	r:Spawn("Prop_Cone_1", Vector3.new(6.5, 0.8, -18))
	r:Spawn("Prop_Boxes_2", Vector3.new(-7, 0, -10))
	r:Spawn("Prop_Trash_3", Vector3.new(8, 0.8, -55))
	r:Spawn("Entity_1", Vector3.new(0, 0, -30))
	r:Spawn("Queue_1", Vector3.new(-2, 0, -58))
	r:Spawn("Queue_2", Vector3.new(-2, 0, -54))
	r:Spawn("Queue_3", Vector3.new(-2, 0, -46))
	r:Spawn("ExitDoor", Vector3.new(W, 0.8, -24), math.rad(90))
	r:Spawn("WingDoor", Vector3.new(-W, 0, -16), math.rad(-90))

	-- Pizza boxes (a slice in some of them).
	r:Spawn("Prop_Pizza_7", Vector3.new(-12, 0, -46.5))
	r:Spawn("Prop_Pizza_8", Vector3.new(7, 0.8, -32))

	r:Exit(Vector3.new(0, 0, -L), Vector3.new(0, 0, -1))
	return r:Finish()
end

return Room
