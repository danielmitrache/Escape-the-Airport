--!strict
-- Below: a bend in the tug tunnels, turning left. A guard post in the outer corner with its window
-- onto both legs, a convex mirror over the corner so you can see what waits round it, a barrier
-- arm left up, and a row of staff lockers.
local Kit = require(script.Parent.RoomKit)
local P = require(script.Parent.Palette)
local Tunnel = require(script.Parent.TugTunnel)

local Room = {}
local M = Enum.Material

function Room.Build(): Model
	local r = Kit.new("TunnelBend", "Corner", 12, 25, 3)
	r.Model:SetAttribute("Districts", "2")
	r.Model:SetAttribute("HasExitDoor", false)
	local H = 15
	-- Leg A runs -Z (x -10..10, z 0..-34); leg B runs -X (x -44..-10, z -14..-34).
	r:Box(Vector3.new(-10, -1, 0), Vector3.new(10, 0, -34), P.Floor, M.Concrete, { Variant = "PH_DamagedConcrete" })
	r:Box(Vector3.new(-44, -1, -14), Vector3.new(-10, 0, -34), P.Floor, M.Concrete, { Variant = "PH_DamagedConcrete" })
	r:Box(Vector3.new(-11, H, 0), Vector3.new(11, H + 1, -35), P.Ceiling, M.Concrete, { Variant = "PH_ConcreteWall" })
	r:Box(Vector3.new(-44, H, -13), Vector3.new(-11, H + 1, -35), P.Ceiling, M.Concrete, { Variant = "PH_ConcreteWall" })
	r:Wall(-11, -0.5, 11, -0.5, 0, H, 1, P.Wall, M.Concrete, { Variant = "PH_ConcreteWall" }, { { 11, 12, 12 } })
	r:Wall(10.5, 0, 10.5, -35, 0, H, 1, P.Wall, M.Brick, { Variant = "PH_FactoryWall" })
	r:Wall(11, -34.5, -44, -34.5, 0, H, 1, P.Wall, M.Brick, { Variant = "PH_FactoryWall" })
	r:Wall(-10.5, 0, -10.5, -14, 0, H, 1, P.Wall, M.Brick, { Variant = "PH_FactoryWall" })
	r:Wall(-10, -13.5, -44, -13.5, 0, H, 1, P.Wall, M.Brick, { Variant = "PH_FactoryWall" })
	r:Wall(-43.5, -13, -43.5, -35, 0, H, 1, P.Wall, M.Concrete, { Variant = "PH_ConcreteWall" }, { { 11, 12, 12 } })

	-- Kerb walkway round the outside of the bend.
	r:Box(Vector3.new(5, 0, -8), Vector3.new(10, 0.8, -34), P.Step, M.Concrete, { Variant = "PH_ConcreteFloor" })
	r:Box(Vector3.new(-43, 0, -29), Vector3.new(5, 0.8, -34), P.Step, M.Concrete, { Variant = "PH_ConcreteFloor" })
	r:Box(Vector3.new(4.9, 0, -8), Vector3.new(5.1, 0.85, -29), P.Hazard, M.SmoothPlastic, {})
	r:Box(Vector3.new(-43, 0, -28.9), Vector3.new(5.1, 0.85, -29.1), P.Hazard, M.SmoothPlastic, {})
	-- Lane line following the bend.
	for z = -3, -24, -6 do
		r:Box(Vector3.new(-2.65, 0, z), Vector3.new(-2.35, 0.02, z - 3), P.Hazard, M.SmoothPlastic, { Collide = false })
	end
	for x = -8, -40, -6 do
		r:Box(Vector3.new(x, 0, -21.35), Vector3.new(x - 3, 0.02, -21.65), P.Hazard, M.SmoothPlastic, { Collide = false })
	end

	-- Guard post in the outer corner, raised on the kerb: windows onto both legs, a door from leg A.
	r:Box(Vector3.new(1, 0, -24), Vector3.new(10, 0.8, -34), P.Step, M.Concrete, { Variant = "PH_ConcreteFloor" })
	r:Wall(1.2, -24, 1.2, -34, 0.8, 8.2, 0.4, P.WallPaint, M.Plaster, { Variant = "PH_GreyPlaster" }, { { 5, 6, 3.6, 2.4 } })
	r:Wall(1, -24.2, 10, -24.2, 0.8, 8.2, 0.4, P.WallPaint, M.Plaster, { Variant = "PH_GreyPlaster" }, { { 3.5, 4, 3.6, 2.4 }, { 7.6, 2.6, 6.6 } })
	r:Box(Vector3.new(1, 9, -24), Vector3.new(10, 9.4, -34), P.Ceiling, M.Concrete, {})
	r:Part(Vector3.new(0.15, 3.6, 6), Vector3.new(1.2, 5, -29), P.Glass, M.Glass, { Transparency = 0.7 })
	r:Part(Vector3.new(4, 3.6, 0.15), Vector3.new(4.5, 5, -24.2), P.Glass, M.Glass, { Transparency = 0.7 })
	r:Box(Vector3.new(1.4, 0.8, -31.6), Vector3.new(4, 3.8, -33.6), P.Steel, M.Metal, { Variant = "PH_MetalPlate" })
	local monitor = r:Part(Vector3.new(1.6, 1.1, 0.2), CFrame.new(2.7, 4.6, -32.6) * CFrame.Angles(0, math.rad(-90), 0), P.Screen, M.Neon, { Collide = false }, r.Decor)
	r:Label(monitor, "CAM 7\n· · ·", P.Fluorescent, Enum.NormalId.Front)
	r:Seat(CFrame.new(6, 0.8, -31) * CFrame.Angles(0, math.rad(90), 0), P.Seat, M.Fabric)
	r:Lamp(Vector3.new(6, 8.9, -29), Vector3.new(2.6, 0.2, 1), P.Fluorescent, 1, 12)
	r:Hidden("Item_2", Vector3.new(2.7, 1.2, -32.6))
	r:Item("Item_1", Vector3.new(3.5, 3.8, -32.2))

	-- Convex mirror high in the corner, and its bracket.
	r:Part(Vector3.new(2.4, 2.4, 2.4), Vector3.new(-9.5, 10, -32.8), Color3.fromRGB(190, 200, 205), M.Glass,
		{ Shape = Enum.PartType.Ball, Collide = false, Reflectance = 0.6, Name = "Mirror" }, r.Decor)
	r:Part(Vector3.new(0.3, 0.3, 1.6), Vector3.new(-9.5, 10, -33.7), P.Steel, M.Metal, { Collide = false }, r.Decor)

	-- Barrier arm up at the start of leg B, striped.
	r:Box(Vector3.new(-12, 0, -30.5), Vector3.new(-13, 4, -31.5), P.Hazard, M.Metal, {})
	local arm = r:Part(Vector3.new(0.5, 11, 0.5), CFrame.new(-12.5, 9.2, -26) * CFrame.Angles(math.rad(65), 0, 0), P.SignText, M.Metal, { Collide = false }, r.Decor)
	arm.Name = "BarrierArm"

	-- Lockers along leg B's inner wall.
	for i = 0, 4 do
		r:Box(Vector3.new(-16 - i * 2.1, 0, -14), Vector3.new(-18 - i * 2.1, 7, -15.8), P.Locker, M.Metal, { Variant = "PH_BluePlate" })
	end
	r:Hidden("Item_3", Vector3.new(-21.2, 0.4, -14.9))
	r:Seat(CFrame.new(-30, 0, -15.5), P.Seat, M.Fabric)
	r:Seat(CFrame.new(-32.5, 0, -15.5), P.Seat, M.Fabric)

	-- A tug parked in leg A, against the wall.
	Tunnel.Tug(r, Vector3.new(-6, 0, -24), 1, 7)

	-- Pipes round the bend, lamps.
	r:Pipe(Vector3.new(9.4, H - 1, -1), Vector3.new(9.4, H - 1, -33.4), 0.4, P.PipeA)
	r:Pipe(Vector3.new(9.4, H - 1, -33.4), Vector3.new(-43, H - 1, -33.4), 0.4, P.PipeA)
	for _, at in { Vector3.new(-1, H - 0.3, -10), Vector3.new(-2, H - 0.3, -24), Vector3.new(-20, H - 0.3, -24), Vector3.new(-36, H - 0.3, -24) } do
		r:Lamp(at, Vector3.new(1.4, 0.35, 2.6), P.Sodium, 1.5, 24)
	end
	r:Sign(Vector3.new(-30, 9, -33.85), Vector3.new(0, 0, 1), Vector2.new(7, 1.4), "<  TUG ROUTE  ·  CHUTES", P.SignDark, P.Sodium)

	r:Spawn("Entity_1", Vector3.new(-2, 0, -20))
	r:Spawn("Queue_1", Vector3.new(-38, 0, -22))
	r:Spawn("Queue_2", Vector3.new(-30, 0, -22))
	r:Spawn("Prop_Cone_1", Vector3.new(-6, 0, -28))
	r:Spawn("Prop_Boxes_2", Vector3.new(7, 0.8, -16))
	r:Spawn("ExitDoor", Vector3.new(10, 0.8, -12), math.rad(90))

	-- Pizza boxes (a slice in some of them).
	r:Spawn("Prop_Pizza_7", Vector3.new(8, 0.8, -26.5))
	r:Spawn("Prop_Pizza_8", Vector3.new(-26, 0, -17))

	-- A side door to a dark annex (WingService decides if there is one).
	r:Spawn("WingDoor", Vector3.new(-38.5, 0, -14), 0)

	r:Exit(Vector3.new(-44, 0, -24), Vector3.new(-1, 0, 0))
	return r:Finish()
end

return Room
