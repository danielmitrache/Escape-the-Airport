--!strict
-- Below: a narrow staff corridor that turns right. A noticeboard of shift rotas nobody took down,
-- a row of lockers, a mop sink in an alcove, a cracked mirror. A plain room, tight and close.
local Kit = require(script.Parent.RoomKit)
local P = require(script.Parent.Palette)

local Room = {}
local M = Enum.Material

function Room.Build(): Model
	local r = Kit.new("ServiceBend", "Corner", 12, 25, 3)
	r.Model:SetAttribute("Districts", "2")
	r.Model:SetAttribute("HasExitDoor", true)
	local H = 13
	-- Leg A runs -Z (x -7..7, z 0..-26); leg B runs +X (x 7..36, z -12..-26).
	r:Box(Vector3.new(-7, -1, 0), Vector3.new(7, 0, -26), P.Floor, M.Concrete, { Variant = "PH_LightConcreteFloor" })
	r:Box(Vector3.new(7, -1, -12), Vector3.new(36, 0, -26), P.Floor, M.Concrete, { Variant = "PH_LightConcreteFloor" })
	r:Box(Vector3.new(-8, H, 0), Vector3.new(8, H + 1, -27), P.Ceiling, M.Concrete, {})
	r:Box(Vector3.new(8, H, -11), Vector3.new(36, H + 1, -27), P.Ceiling, M.Concrete, {})
	local PAINT = { Variant = "PH_GreyPlaster" }
	r:Wall(-8, -0.5, 8, -0.5, 0, H, 1, P.WallPaint, M.Plaster, PAINT, { { 8, 12, 12 } })
	r:Wall(-7.5, 0, -7.5, -27, 0, H, 1, P.WallPaint, M.Plaster, PAINT)
	r:Wall(-8, -26.5, 36, -26.5, 0, H, 1, P.WallPaint, M.Plaster, PAINT)
	r:Wall(7.5, 0, 7.5, -12, 0, H, 1, P.WallPaint, M.Plaster, PAINT)
	r:Wall(7, -11.5, 36, -11.5, 0, H, 1, P.WallPaint, M.Plaster, PAINT)
	r:Wall(35.5, -11, 35.5, -27, 0, H, 1, P.Wall, M.Concrete, { Variant = "PH_ConcreteWall" }, { { 8, 12, 12 } })
	-- A painted dado band and a hazard stripe at the bend.
	for _, seg in { { -7, -7, 0, -26 }, { -7, 36, -26, -26 } } do
		r:Box(Vector3.new(seg[1] + (if seg[1] == seg[2] then 0 else 0), 0, seg[3]), Vector3.new(seg[2] + (if seg[1] == seg[2] then 0.12 else 0), 3, seg[4] + (if seg[3] == seg[4] then 0.12 else 0)), P.Locker, M.SmoothPlastic, { Collide = false })
	end
	r:Box(Vector3.new(-7, 0, -12), Vector3.new(7, 0.02, -12.3), P.Hazard, M.SmoothPlastic, { Collide = false })

	-- Lockers along leg A's right wall; one hides the card.
	for i = 0, 1 do
		local z = -7.5 - i * 2
		r:Box(Vector3.new(7, 0, z), Vector3.new(5.2, 7, z - 1.9), P.Locker, M.Metal, { Variant = "PH_BluePlate" })
		r:Box(Vector3.new(5.15, 5, z - 0.4), Vector3.new(5.2, 5.4, z - 1.5), P.Dark, M.Metal, { Collide = false })
	end
	r:Hidden("Item_2", Vector3.new(6.1, 0.4, -9.5))
	r:Seat(CFrame.new(-5.6, 0, -9) * CFrame.Angles(0, math.rad(-90), 0), P.Seat, M.Fabric)
	r:Seat(CFrame.new(-5.6, 0, -11.5) * CFrame.Angles(0, math.rad(-90), 0), P.Seat, M.Fabric)
	-- Noticeboard with shift rotas.
	local board = r:Sign(Vector3.new(-6.85, 6, -16), Vector3.new(1, 0, 0), Vector2.new(5, 3), "", P.Crate, P.Dark)
	board.Material = M.Fabric
	for k = 0, 5 do
		r:Part(Vector3.new(0.05, 0.9, 0.7), CFrame.new(-6.7, 5 + (k % 2) * 1.2, -14.3 - math.floor(k / 2) * 1.4) * CFrame.Angles(0, 0, math.rad((k % 3 - 1) * 6)),
			P.SignText, M.SmoothPlastic, { Collide = false }, r.Decor)
	end
	-- Leg B: a mop sink in an alcove of pipes, a cracked mirror, a trolley of bags.
	r:Box(Vector3.new(14, 0, -24.6), Vector3.new(18, 2.6, -26), P.SignText, M.Marble, {})
	r:Pipe(Vector3.new(15, 2.6, -25.8), Vector3.new(15, 4.2, -25.8), 0.12, P.Steel)
	r:Part(Vector3.new(3, 4, 0.1), Vector3.new(16, 6.5, -25.9), Color3.fromRGB(170, 180, 185), M.Glass, { Collide = false, Reflectance = 0.5, Name = "Mirror" }, r.Decor)
	r:Part(Vector3.new(0.06, 3.6, 0.12), CFrame.new(16.2, 6.5, -25.84) * CFrame.Angles(0, 0, math.rad(28)), P.Dark, M.SmoothPlastic, { Collide = false }, r.Decor)
	r:Item("Item_1", Vector3.new(17, 2.6, -25.3))
	r:Box(Vector3.new(24, 0.6, -13), Vector3.new(29, 1, -16), P.Steel, M.DiamondPlate, {})
	r:Luggage(CFrame.new(25.4, 1.9, -14.5) * CFrame.Angles(0, 0.3, 0), 4)
	r:Luggage(CFrame.new(27.8, 1.9, -14.5) * CFrame.Angles(0, -0.2, 0), 1)
	r:Item("Item_3", Vector3.new(28.4, 1, -15.4))
	r:Hidden("Item_4", Vector3.new(15, 0.3, -25.3))

	-- Light: tubes, one flickers on its own (client), one dead.
	r:Lamp(Vector3.new(0, H - 0.3, -6), Vector3.new(1, 0.25, 5), P.Fluorescent, 1.2, 18)
	r:Lamp(Vector3.new(0, H - 0.3, -19), Vector3.new(1, 0.25, 5), P.Fluorescent, 1.2, 18)
	r:Lamp(Vector3.new(22, H - 0.3, -19), Vector3.new(5, 0.25, 1), P.Sodium, 1.4, 18)
	r:Part(Vector3.new(5, 0.25, 1), Vector3.new(31, H - 0.3, -19), Color3.fromRGB(70, 74, 74), M.SmoothPlastic, { Collide = false, Name = "DeadTube" }, r.Decor)
	r:Sign(Vector3.new(35, 12.4, -18), Vector3.new(-1, 0, 0), Vector2.new(5, 1), "STAFF  ·  B3", P.SignDark, P.Sodium)

	r:Spawn("Entity_1", Vector3.new(0, 0, -18))
	r:Spawn("Queue_1", Vector3.new(30, 0, -21))
	r:Spawn("Queue_2", Vector3.new(22, 0, -21))
	r:Spawn("Prop_Trash_1", Vector3.new(-4, 0, -22))
	r:Spawn("ExitDoor", Vector3.new(9, 0, -26), math.pi)

	-- Pizza boxes (a slice in some of them).
	r:Spawn("Prop_Pizza_7", Vector3.new(24, 0, -24))
	r:Spawn("Prop_Pizza_8", Vector3.new(-5, 0, -20))

	-- A side door to a dark annex (WingService decides if there is one).
	r:Spawn("WingDoor", Vector3.new(28, 0, -26), math.pi)

	r:Exit(Vector3.new(36, 0, -19), Vector3.new(1, 0, 0))
	return r:Finish()
end

return Room
