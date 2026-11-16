--!strict
-- Below: a grated catwalk across a dark hall. The floor is twenty studs down: belts standing still,
-- bags piled where they stopped, a single beacon turning. The walkway is narrow and railed, with a
-- platform halfway where a maintenance cage hangs off the side. A plain room with some vertigo.
local Kit = require(script.Parent.RoomKit)
local P = require(script.Parent.Palette)

local Room = {}
local M = Enum.Material

function Room.Build(): Model
	local r = Kit.new("CatwalkCrossing", "Catwalk", 12, 25, 3)
	r.Model:SetAttribute("Districts", "2")
	r.Model:SetAttribute("HasExitDoor", true)
	local W, L, H, DEEP = 16, 52, 16, -20
	local CW = 3.5 -- half width of the catwalk

	-- Shell, from the deep floor up.
	r:Box(Vector3.new(-W, DEEP - 1, 0), Vector3.new(W, DEEP, -L), P.Dark, M.Concrete, { Variant = "PH_DamagedConcrete" })
	r:Box(Vector3.new(-W - 1, H, 0), Vector3.new(W + 1, H + 1, -L), P.Ceiling, M.Concrete, { Variant = "PH_ConcreteWall" })
	r:Wall(-W - 1, -0.5, W + 1, -0.5, DEEP, -DEEP, 1, P.Wall, M.Concrete, { Variant = "PH_ConcreteWall" })
	r:Wall(-W - 1, -0.5, W + 1, -0.5, 0, H, 1, P.Wall, M.Concrete, { Variant = "PH_ConcreteWall" }, { { W + 1, 12, 12 } })
	r:Wall(-W - 1, -L + 0.5, W + 1, -L + 0.5, DEEP, -DEEP, 1, P.Wall, M.Concrete, { Variant = "PH_ConcreteWall" })
	r:Wall(-W - 1, -L + 0.5, W + 1, -L + 0.5, 0, H, 1, P.Wall, M.Concrete, { Variant = "PH_ConcreteWall" }, { { W + 1, 12, 12 } })
	r:Wall(-W - 0.5, 0, -W - 0.5, -L, DEEP, H - DEEP, 1, P.Wall, M.Brick, { Variant = "PH_FactoryWall" })
	r:Wall(W + 0.5, 0, W + 0.5, -L, DEEP, H - DEEP, 1, P.Wall, M.Brick, { Variant = "PH_FactoryWall" })

	-- Ledges at each end, the catwalk between them, and the halfway platform.
	r:Box(Vector3.new(-W, -1, 0), Vector3.new(W, 0, -9), P.Floor, M.Concrete, { Variant = "PH_ConcreteFloor" })
	r:Box(Vector3.new(-W, -1, -L + 8), Vector3.new(W, 0, -L), P.Floor, M.Concrete, { Variant = "PH_ConcreteFloor" })
	r:Box(Vector3.new(-CW, -0.4, -9), Vector3.new(CW, 0, -L + 8), P.Steel, M.DiamondPlate, { Name = "Catwalk" })
	r:Box(Vector3.new(CW, -0.4, -21), Vector3.new(CW + 6, 0, -29), P.Steel, M.DiamondPlate, {})
	for _, side in { -1, 1 } do
		r:Rail(Vector3.new(side * CW, 3.4, -9), Vector3.new(side * CW, 3.4, if side == 1 then -21 else -L + 8), P.Rail)
	end
	r:Rail(Vector3.new(CW, 3.4, -29), Vector3.new(CW, 3.4, -L + 8), P.Rail)
	r:Rail(Vector3.new(CW + 6, 3.4, -21), Vector3.new(CW + 6, 3.4, -29), P.Rail)
	r:Rail(Vector3.new(CW, 3.4, -21), Vector3.new(CW + 6, 3.4, -21), P.Rail)
	-- The back of the platform: a gap in the rail where the ladder comes up from the floor below.
	r:Rail(Vector3.new(CW, 3.4, -29), Vector3.new(5.3, 3.4, -29), P.Rail)
	r:Rail(Vector3.new(7.7, 3.4, -29), Vector3.new(CW + 6, 3.4, -29), P.Rail)
	for _, z in { -9, -L + 8 } do
		for _, side in { -1, 1 } do
			r:Rail(Vector3.new(side * W, 3.4, z), Vector3.new(side * CW, 3.4, z), P.Rail)
		end
	end
	-- Hangers from the ceiling and cross braces under the walkway.
	for z = -10, -L + 10, -8 do
		for _, side in { -1, 1 } do
			r:Part(Vector3.new(0.25, H, 0.25), Vector3.new(side * (CW - 0.2), H / 2, z), P.Steel, M.Metal, { Collide = false }, r.Decor)
		end
		r:Box(Vector3.new(-CW, -1, z - 0.2), Vector3.new(CW, -0.4, z + 0.2), P.Steel, M.Metal, { Collide = false }, r.Decor)
	end
	-- The maintenance cage on the platform: a box of mesh, a toolbox, the card in a fuse box.
	r:Box(Vector3.new(CW + 5.4, 0, -22), Vector3.new(CW + 6, 7, -28), P.Steel, M.Metal, { Collide = false, Transparency = 0.5 }, r.Decor)
	r:Box(Vector3.new(CW + 3, 0, -26.5), Vector3.new(CW + 5, 1.2, -27.8), P.Emergency, M.Metal, {})
	r:Item("Item_1", Vector3.new(CW + 4, 1.2, -27.15))
	r:Box(Vector3.new(CW + 1, 2, -21.4), Vector3.new(CW + 3, 5, -22.2), P.Locker, M.Metal, { Variant = "PH_BluePlate" })
	r:Hidden("Item_2", Vector3.new(CW + 2, 2.4, -21.8))
	r:Seat(CFrame.new(CW + 3, 0, -24.5) * CFrame.Angles(0, math.rad(90), 0), P.Seat, M.Fabric)

	-- Down below: belts stopped, bags heaped, one beacon turning. Whoever jumps (or falls) finds a
	-- crate and a toolbox worth a look, and a ladder back up to the platform.
	for _, x in { -11, 11 } do
		r:Box(Vector3.new(x - 3, DEEP, -4), Vector3.new(x + 3, DEEP + 2.5, -L + 4), P.Belt, M.Rubber, {})
		for k = 0, 4 do
			r:Luggage(CFrame.new(x + ((k % 2) * 2 - 1), DEEP + 3.4, -8 - k * 9) * CFrame.Angles(0, k, 0), k + (if x > 0 then 3 else 0))
		end
	end
	for k = 0, 5 do
		r:Luggage(CFrame.new(-2 + (k % 3) * 2.2, DEEP + 0.9, -30 - math.floor(k / 3) * 3) * CFrame.Angles(0, k * 0.9, 0), k + 7)
	end
	r:Glow(Vector3.new(0, DEEP + 4, -34), P.Beacon, 3, 34, Vector3.new(0.8, 0.8, 0.8), Enum.PartType.Ball, 1.8)
	r:Glow(Vector3.new(-W + 1, DEEP + 3, -14), P.Emergency, 2, 22, Vector3.new(0.7, 0.7, 0.7), Enum.PartType.Ball)
	r:Ladder(Vector3.new(6.5, DEEP, -30), -DEEP)
	-- The task lamp sits above and in front of the notice so it lights the lettering.
	r:Glow(Vector3.new(8.2, DEEP + 8.25, -30), P.Sodium, 2, 20, Vector3.new(0.8, 0.5, 0.8))
	-- End-to-end contacts: neither the truss nor the lamp is penetrated by its bracket.
	r:Box(Vector3.new(7.5, DEEP + 8.19, -30.08), Vector3.new(7.8, DEEP + 8.31, -29.92),
		P.Steel, M.Metal, {Name = "LadderLampBracket", Collide = false}, r.Decor)
	-- Mount on the ladder's side at reading height from the raised right belt.
	-- Keep the sign and its two brackets outside the climbing face.
	local ladderSign = r:Sign(Vector3.new(7.7, DEEP + 7.2, -30), Vector3.new(1, 0, 0), Vector2.new(1.8, 0.7), "↑ LADDER", P.Hazard, P.Dark)
	ladderSign.Name = "LadderSign"
	for _, height in {6.95, 7.45} do
		r:Box(Vector3.new(7.5, DEEP + height - 0.05, -30.85), Vector3.new(7.6, DEEP + height + 0.05, -29.15),
			P.Steel, M.Metal, {Name = "LadderSignBracket", Collide = false}, r.Decor)
	end
	r:Box(Vector3.new(-6, DEEP, -40), Vector3.new(-3, DEEP + 2, -43), P.Crate, M.WoodPlanks, {})
	r:Item("Item_4", Vector3.new(-4.5, DEEP + 2, -41.5))
	r:Box(Vector3.new(1, DEEP, -12), Vector3.new(3, DEEP + 1.2, -13.4), P.Emergency, M.Metal, { Name = "Toolbox" })
	r:Hidden("Item_5", Vector3.new(2, DEEP + 0.4, -12.7))

	-- Light above the walkway: sparse, sodium.
	r:Lamp(Vector3.new(0, H - 0.3, -3), Vector3.new(6, 0.3, 1.2), P.Sodium, 1.6, 24)
	r:Lamp(Vector3.new(4, H - 0.3, -25), Vector3.new(1.6, 0.4, 1.6), P.Sodium, 1.8, 28)
	r:Lamp(Vector3.new(0, H - 0.3, -L + 4), Vector3.new(6, 0.3, 1.2), P.Sodium, 1.6, 24)
	r:Sign(Vector3.new(0, 13, -1.15), Vector3.new(0, 0, -1), Vector2.new(7, 1.2), "CATWALK 4  ·  ONE AT A TIME", P.Hazard, P.Dark)

	-- The far ledge: a bench, a box with a battery, the side EXIT.
	r:Seat(CFrame.new(-W + 2, 0, -L + 4) * CFrame.Angles(0, math.rad(-90), 0), P.Seat, M.Fabric)
	r:Seat(CFrame.new(-W + 2, 0, -L + 6.5) * CFrame.Angles(0, math.rad(-90), 0), P.Seat, M.Fabric)
	r:Box(Vector3.new(8, 0, -L + 2), Vector3.new(11, 2, -L + 5), P.Crate, M.WoodPlanks, {})
	r:Item("Item_3", Vector3.new(9.5, 2, -L + 3.5))
	r:Spawn("Entity_1", Vector3.new(0, 0, -L + 4))
	r:Spawn("Queue_1", Vector3.new(-2, 0, -L + 3))
	r:Spawn("ExitDoor", Vector3.new(W, 0, -L + 4), math.rad(90))

	-- Pizza boxes (a slice in some of them).
	r:Spawn("Prop_Pizza_7", Vector3.new(-8, 0, -48))
	r:Spawn("Prop_Pizza_8", Vector3.new(8, 0, -24))

	-- A side door to a dark annex (WingService decides if there is one).
	r:Spawn("WingDoor", Vector3.new(0, -20, -51), math.pi)

	r:Exit(Vector3.new(0, 0, -L), Vector3.new(0, 0, -1))
	return r:Finish()
end

return Room
