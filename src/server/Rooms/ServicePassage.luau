--!strict
-- Below: a cramped service passage between the halls. Pipe bundles down both walls and ducts hung
-- low overhead leave a narrow way through; halfway, a recess with a fire hose cabinet and a fuse
-- box. A plain room between the big ones: short, close, a little claustrophobic.
local Kit = require(script.Parent.RoomKit)
local P = require(script.Parent.Palette)

local Room = {}
local M = Enum.Material

function Room.Build(): Model
	local r = Kit.new("ServicePassage", "Corridor", 12, 25, 2)
	r.Model:SetAttribute("Districts", "2")
	r.Model:SetAttribute("HasExitDoor", false)
	local W, L, H = 7, 46, 13

	r:Box(Vector3.new(-W, -1, 0), Vector3.new(W, 0, -L), P.Floor, M.Concrete, { Variant = "PH_DamagedConcrete" })
	r:Box(Vector3.new(-W - 1, H, 0), Vector3.new(W + 1, H + 1, -L), P.Ceiling, M.Concrete, { Variant = "PH_ConcreteWall" })
	r:Wall(-W - 1, -0.5, W + 1, -0.5, 0, H, 1, P.Wall, M.Concrete, { Variant = "PH_ConcreteWall" }, { { W + 1, 12, 12 } })
	r:Wall(-W - 1, -L + 0.5, W + 1, -L + 0.5, 0, H, 1, P.Wall, M.Concrete, { Variant = "PH_ConcreteWall" }, { { W + 1, 12, 12 } })
	r:Wall(W + 0.5, 0, W + 0.5, -L, 0, H, 1, P.Wall, M.Concrete, { Variant = "PH_ConcreteWall" })
	-- The left wall opens into a recess halfway.
	r:Wall(-W - 0.5, 0, -W - 0.5, -L, 0, H, 1, P.Wall, M.Concrete, { Variant = "PH_ConcreteWall" }, { { 23, 6, 9 } })

	-- Pipe bundles along both walls, on brackets, narrowing the way. Everything starts 8 studs in:
	-- the previous room's door swings open into the first 6.
	for i, y in { 1.2, 2.3, 3.4 } do
		r:Pipe(Vector3.new(W - 0.8, y, -8), Vector3.new(W - 0.8, y, -L + 2), 0.5, if i == 2 then P.PipeB else P.PipeA).CanCollide = true
		r:Pipe(Vector3.new(W - 1.9, y + 0.6, -8), Vector3.new(W - 1.9, y + 0.6, -L + 2), 0.35, P.Steel)
	end
	for _, y in { 7.5, 8.6 } do
		r:Pipe(Vector3.new(-W + 0.8, y, -8), Vector3.new(-W + 0.8, y, -L + 2), 0.45, P.PipeA)
	end
	for z = -10, -L + 4, -6 do
		r:Box(Vector3.new(W - 2.6, 0.5, z - 0.15), Vector3.new(W, 4.2, z + 0.15), P.Dark, M.Metal, { Collide = false }, r.Decor)
	end
	-- Ducts hung low overhead: the ceiling feels like it is right there.
	r:Box(Vector3.new(-3, 9.6, -8), Vector3.new(1.5, 11.6, -L + 2), P.Steel, M.Metal, { Variant = "PH_MetalPlate" })
	for z = -10, -L + 3, -7 do
		r:Box(Vector3.new(-3.2, 9.4, z - 0.2), Vector3.new(1.7, 9.6, z + 0.2), P.Dark, M.Metal, { Collide = false }, r.Decor)
	end
	-- Wall lamps in cages, alternating sides; two of them dead.
	for i, z in { -10, -16, -22, -30, -38 } do
		if i ~= 2 and i ~= 4 then
			r:Lamp(Vector3.new(if i % 2 == 0 then W - 0.4 else -W + 0.4, 8.2, z), Vector3.new(0.4, 1.4, 2), P.Sodium, 1.4, 18)
		end
	end
	-- Hazard floor stripes and a grate in the floor.
	r:Box(Vector3.new(-W + 0.8, 0, -1), Vector3.new(-W + 1.1, 0.02, -L + 1), P.Hazard, M.SmoothPlastic, { Collide = false })
	r:Box(Vector3.new(W - 3, 0, -1), Vector3.new(W - 2.7, 0.02, -L + 1), P.Hazard, M.SmoothPlastic, { Collide = false })
	r:Box(Vector3.new(-1.5, 0, -32), Vector3.new(1.5, 0.03, -35), P.Dark, M.DiamondPlate, { Collide = false })

	-- The recess: fire hose cabinet, fuse box (card spot), a fold seat and a crate.
	local z0, z1 = -20, -26
	r:Box(Vector3.new(-W - 5, -1, z0), Vector3.new(-W - 1, 0, z1), P.Floor, M.Concrete, { Variant = "PH_ConcreteFloor" })
	r:Box(Vector3.new(-W - 5.5, 9, z0), Vector3.new(-W - 1, 9.5, z1), P.Ceiling, M.Concrete, {})
	r:Wall(-W - 5.5, z0, -W - 5.5, z1, 0, 9, 1, P.WallPaint, M.Plaster, { Variant = "PH_GreyPlaster" })
	r:Wall(-W - 5.5, z0 + 0.5, -W - 1, z0 + 0.5, 0, 9, 1, P.WallPaint, M.Plaster, { Variant = "PH_GreyPlaster" })
	r:Wall(-W - 5.5, z1 - 0.5, -W - 1, z1 - 0.5, 0, 9, 1, P.WallPaint, M.Plaster, { Variant = "PH_GreyPlaster" })
	r:Box(Vector3.new(-W - 5, 3, z0 - 0.2), Vector3.new(-W - 2.6, 6, z0 - 1), Color3.fromRGB(180, 40, 36), M.Metal, {})
	r:Sign(Vector3.new(-W - 3.8, 6.6, z0 - 0.15), Vector3.new(0, 0, -1), Vector2.new(2.4, 0.6), "FIRE HOSE", Color3.fromRGB(180, 40, 36), Color3.fromRGB(240, 240, 240))
	r:Box(Vector3.new(-W - 5, 2, z1 + 0.2), Vector3.new(-W - 3.2, 5.5, z1 + 1), P.Locker, M.Metal, { Variant = "PH_BluePlate" })
	r:Hidden("Item_2", Vector3.new(-W - 4.1, 2.4, z1 + 0.6))
	r:Seat(CFrame.new(-W - 4, 0, -23) * CFrame.Angles(0, math.rad(-90), 0), P.Seat, M.Fabric)
	r:Lamp(Vector3.new(-W - 3, 8.8, -23), Vector3.new(1.5, 0.2, 1), P.Fluorescent, 0.9, 12)
	r:Box(Vector3.new(-W - 2.5, 0, -24.4), Vector3.new(-W - 1.2, 1.4, -25.6), P.Crate, M.WoodPlanks, {})
	r:Item("Item_1", Vector3.new(-W - 1.85, 1.4, -25))

	-- A trolley of bags parked against the right-hand pipes, near the far end.
	r:Box(Vector3.new(0.5, 0.6, -36), Vector3.new(3.5, 1, -41), P.Steel, M.DiamondPlate, {})
	for _, c in { { 0.7, -36.2 }, { 3.3, -36.2 }, { 0.7, -40.8 }, { 3.3, -40.8 } } do
		r:Part(Vector3.new(0.4, 0.6, 0.6), Vector3.new(c[1], 0.3, c[2]), P.Dark, M.Rubber, { Collide = false })
	end
	r:Luggage(CFrame.new(2, 1.9, -37.4) * CFrame.Angles(0, math.rad(90), 0), 6)
	r:Luggage(CFrame.new(2, 1.9, -39.7) * CFrame.Angles(0, math.rad(80), 0), 3)
	r:Item("Item_3", Vector3.new(2, 1, -40.6))
	r:Sign(Vector3.new(-W + 0.15, 5, -10), Vector3.new(1, 0, 0), Vector2.new(4, 1), "SERVICE · B3", P.SignDark, P.Sodium)

	r:Spawn("Entity_1", Vector3.new(0, 0, -16))
	r:Spawn("Queue_1", Vector3.new(-2, 0, -30))
	r:Spawn("Queue_2", Vector3.new(-2, 0, -12))
	r:Spawn("Prop_Trash_1", Vector3.new(-4.5, 0, -8))

	-- Pizza boxes (a slice in some of them).
	r:Spawn("Prop_Pizza_7", Vector3.new(-10, 0, -21.5))
	r:Spawn("Prop_Pizza_8", Vector3.new(3, 0, -20))

	r:Exit(Vector3.new(0, 0, -L), Vector3.new(0, 0, -1))
	return r:Finish()
end

return Room
