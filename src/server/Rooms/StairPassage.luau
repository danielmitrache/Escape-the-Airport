--!strict
-- Below: a stair passage, one level further down. A short landing, a long flight down between
-- bare concrete walls with a handrail on each side, a landing at the bottom with a vending machine
-- that still hums. A plain room that keeps the descent going.
local Kit = require(script.Parent.RoomKit)
local P = require(script.Parent.Palette)

local Room = {}
local M = Enum.Material

function Room.Build(): Model
	local r = Kit.new("StairPassage", "Stairs", 12, 25, 3)
	r.Model:SetAttribute("Districts", "2")
	r.Model:SetAttribute("HasExitDoor", false)
	local W, L, H, DROP = 7, 44, 14, 8

	-- Floors: the top landing, the flight, the bottom landing.
	r:Box(Vector3.new(-W, -1, 0), Vector3.new(W, 0, -8), P.Floor, M.Concrete, { Variant = "PH_ConcreteFloor" })
	r:Stairs(-W, W, -8, -24, 0, -DROP, P.Step, P.Hazard)
	r:Box(Vector3.new(-W, -DROP - 1, -24), Vector3.new(W, -DROP, -L), P.Floor, M.Concrete, { Variant = "PH_DamagedConcrete" })
	-- Walls step down with the floor; the ceiling stays level, so the space grows taller as you go.
	r:Box(Vector3.new(-W - 1, H, 0), Vector3.new(W + 1, H + 1, -L), P.Ceiling, M.Concrete, { Variant = "PH_ConcreteWall" })
	r:Wall(-W - 1, -0.5, W + 1, -0.5, 0, H, 1, P.Wall, M.Concrete, { Variant = "PH_ConcreteWall" }, { { W + 1, 12, 12 } })
	r:Wall(-W - 1, -L + 0.5, W + 1, -L + 0.5, -DROP, H + DROP, 1, P.Wall, M.Concrete, { Variant = "PH_ConcreteWall" }, { { W + 1, 12, 12 } })
	r:Wall(W + 0.5, 0, W + 0.5, -L, -DROP - 1, H + DROP + 1, 1, P.Wall, M.Brick, { Variant = "PH_FactoryWall" })
	r:Wall(-W - 0.5, 0, -W - 0.5, -L, -DROP - 1, H + DROP + 1, 1, P.Wall, M.Brick, { Variant = "PH_FactoryWall" })

	-- Handrails on both walls down the flight.
	for _, x in { -W + 0.4, W - 0.4 } do
		r:Part(Vector3.new(0.25, 0.25, 18.5), CFrame.lookAt(Vector3.new(x, 3, -7.5), Vector3.new(x, 3 - DROP, -24.5)) * CFrame.new(0, 0, -9.25),
			P.Rail, M.Metal, { Collide = false, Name = "Handrail" })
	end
	-- Light: a tube at the top, a sodium lamp over the flight, a red lamp at the bottom.
	r:Lamp(Vector3.new(0, H - 0.3, -4), Vector3.new(6, 0.25, 1), P.Fluorescent, 1.2, 22)
	r:Lamp(Vector3.new(0, H - 0.3, -18), Vector3.new(1.6, 0.4, 1.6), P.Sodium, 2, 30)
	r:Glow(Vector3.new(W - 0.5, -DROP + 7, -36), P.Emergency, 1.2, 16, Vector3.new(0.6, 0.6, 0.6), Enum.PartType.Ball)
	r:Lamp(Vector3.new(0, H - 0.3, -36), Vector3.new(1.6, 0.4, 1.6), P.Sodium, 1.6, 30)
	r:Sign(Vector3.new(W - 0.15, 6, -4), Vector3.new(-1, 0, 0), Vector2.new(3.6, 1.2), "↓  B4", P.SignDark, P.Sodium)

	-- Bottom landing: vending machine, a bench, a bin (card spot), a cart.
	local y = -DROP
	r:Box(Vector3.new(-W + 0.2, y, -38), Vector3.new(-W + 2.6, y + 6.5, -40.6), P.Vending, M.SmoothPlastic, { Name = "Vending" })
	r:Box(Vector3.new(-W + 2.6, y + 2.2, -38.4), Vector3.new(-W + 2.75, y + 6, -40.2), P.Fluorescent, M.Neon, { Collide = false, Transparency = 0.35 }, r.Decor)
	r:Seat(CFrame.new(W - 1.4, y, -32) * CFrame.Angles(0, math.rad(90), 0), P.Seat, M.Fabric)
	r:Seat(CFrame.new(W - 1.4, y, -34.5) * CFrame.Angles(0, math.rad(90), 0), P.Seat, M.Fabric)
	r:Box(Vector3.new(W - 2, y, -40), Vector3.new(W - 0.4, y + 2.6, -41.6), P.Steel, M.Metal, { Name = "Bin" })
	r:Hidden("Item_2", Vector3.new(W - 1.2, y + 0.3, -40.8))
	r:Item("Item_1", Vector3.new(-W + 3.4, y, -42.5))
	r:Item("Item_3", Vector3.new(5.5, 0, -7.4))
	r:Luggage(CFrame.new(-4, y + 0.9, -27) * CFrame.Angles(0, math.rad(30), 0), 2)

	r:Spawn("Entity_1", Vector3.new(0, y, -34))
	r:Spawn("Queue_1", Vector3.new(-2, y, -38))
	r:Spawn("Queue_2", Vector3.new(-2, y, -30))
	r:Spawn("Prop_Papers_1", Vector3.new(2, y, -28))

	-- Pizza boxes (a slice in some of them).
	r:Spawn("Prop_Pizza_7", Vector3.new(3, -8, -40))
	r:Spawn("Prop_Pizza_8", Vector3.new(-4, -8, -30))

	-- A side door to a dark annex (WingService decides if there is one).
	r:Spawn("WingDoor", Vector3.new(-7, -8, -32), math.rad(-90))

	r:Exit(Vector3.new(0, y, -L), Vector3.new(0, 0, -1))
	return r:Finish()
end

return Room
