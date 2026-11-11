--!strict
-- Below: unclaimed baggage. Tall racks of bags nobody came back for on the left, a closed claims
-- counter by the door, the way on straight ahead in the far wall. Along the right wall, a balcony
-- where the best of the unclaimed bags were put aside: worth the detour. Two ways up to it:
-- * the stairs from a clear landing by the entrance, up along the right wall;
-- * the heap of bags and crates in the middle: a quick climb, jumping from crate to crate.
local Kit = require(script.Parent.RoomKit)
local P = require(script.Parent.Palette)

local Room = {}
local M = Enum.Material

local BAG_COLORS = { P.PipeB, P.Locker, P.Crate, P.CartRoof, P.Vending, P.Seat, P.Rail }

-- A cheap bag for shelves and heaps: a box and a handle. Never in the way.
local function bag(r: any, cf: CFrame, size: Vector3, k: number)
	r:Part(size, cf, BAG_COLORS[k % #BAG_COLORS + 1], M.Leather, { Variant = "PH_Leather", Name = "Bag", Collide = false, Shadow = true }, r.Decor)
	r:Part(Vector3.new(size.X * 0.4, 0.15, 0.25), cf * CFrame.new(0, size.Y / 2 + 0.08, 0), P.Dark, M.Plastic, { Collide = false }, r.Decor)
end

function Room.Build(): Model
	local r = Kit.new("LuggageVault", "Vault", 13, 25, 3)
	r.Model:SetAttribute("Districts", "2")
	r.Model:SetAttribute("Unique", true)
	r.Model:SetAttribute("HasExitDoor", false)
	local W, L, H, MEZ = 18, 54, 22, 8
	local BX = 9 -- the balcony's inner edge; it runs from here to the right wall
	local rng = Random.new(7)

	-- Shell.
	r:Box(Vector3.new(-W, -1, 0), Vector3.new(W, 0, -L), P.Floor, M.Concrete, { Variant = "PH_DamagedConcrete" })
	r:Box(Vector3.new(-W - 1, H, 0), Vector3.new(W + 1, H + 1, -L), P.Ceiling, M.Concrete, { Variant = "PH_ConcreteWall" })
	r:Wall(-W - 1, -0.5, W + 1, -0.5, 0, H, 1, P.Wall, M.Concrete, { Variant = "PH_ConcreteWall" }, { { W + 1, 12, 12 } })
	r:Wall(-W - 1, -L + 0.5, W + 1, -L + 0.5, 0, H, 1, P.Wall, M.Brick, { Variant = "PH_FactoryWall" }, { { W + 1, 12, 12 } })
	r:Wall(-W - 0.5, 0, -W - 0.5, -L, 0, H, 1, P.Wall, M.Brick, { Variant = "PH_FactoryWall" })
	r:Wall(W + 0.5, 0, W + 0.5, -L, 0, H, 1, P.Wall, M.Brick, { Variant = "PH_FactoryWall" })

	-- Two long racks on the left, full of bags.
	for _, x in { -14.5, -6.5 } do
		r:Shelf(Vector3.new(x - 1.6, 0, -8), Vector3.new(x + 1.6, 0, -44), 11, 4, P.Steel)
		for level = 0, 3 do
			local y = 0.3 + (11 - 0.6) * level / 4
			local z = -9
			while z > -43 do
				local w = rng:NextNumber(1.6, 3)
				if rng:NextNumber() < 0.82 then
					local h = rng:NextNumber(1, 1.9)
					bag(r, CFrame.new(x, y + 0.05 + h / 2, z - w / 2) * CFrame.Angles(0, rng:NextNumber(-0.15, 0.15), 0), Vector3.new(2.6, h, w - 0.2), level * 7 + math.floor(-z))
				end
				z -= w
			end
		end
	end
	r:Sign(Vector3.new(-10.5, 12.5, -8), Vector3.new(0, 0, 1), Vector2.new(5, 1), "UNCLAIMED · A–K", P.SignDark, P.SignText)

	-- The balcony along the right wall, on posts, its inner edge railed except where the heap meets it.
	r:Box(Vector3.new(BX, MEZ - 1, -16), Vector3.new(W, MEZ, -50), P.Steel, M.DiamondPlate, {})
	for z = -18, -48, -6 do
		r:Part(Vector3.new(0.6, MEZ - 1, 0.6), Vector3.new(BX + 0.5, (MEZ - 1) / 2, z), P.Steel, M.Metal, {})
	end
	r:Rail(Vector3.new(BX, MEZ + 3.4, -16), Vector3.new(BX, MEZ + 3.4, -28), P.Rail)
	r:Rail(Vector3.new(BX, MEZ + 3.4, -35), Vector3.new(BX, MEZ + 3.4, -50), P.Rail)
	r:Rail(Vector3.new(BX, MEZ + 3.4, -50), Vector3.new(W, MEZ + 3.4, -50), P.Rail)
	r:Lamp(Vector3.new(13.5, H - 0.3, -40), Vector3.new(2, 0.4, 2), P.Sodium, 1.6, 24)
	r:Sign(Vector3.new(W - 0.15, MEZ + 6, -32), Vector3.new(-1, 0, 0), Vector2.new(6, 1.2), "HELD FOR COLLECTION", P.SignDark, P.Sodium)
	-- Up there: a cabinet of valuables (card spot) and the best of the bags.
	r:Item("Item_3", Vector3.new(15, MEZ, -46))
	r:Item("Item_6", Vector3.new(14, MEZ, -24))
	r:Box(Vector3.new(W - 0.8, MEZ, -36), Vector3.new(W, MEZ + 5, -39), P.Locker, M.Metal, { Variant = "PH_BluePlate" })
	r:Hidden("Item_5", Vector3.new(W - 0.4, MEZ + 0.4, -37.5))
	for k = 0, 3 do
		r:Luggage(CFrame.new(W - 1.6, MEZ + 0.9, -19 - k * 2.6) * CFrame.Angles(0, math.rad(90), 0), k + 5)
	end

	-- The stairs: from a clear landing by the entrance (z -1..-6 left open, so you walk onto the
	-- first step rather than into it), up along the right wall onto the balcony.
	local steps = 16
	for i = 0, steps - 1 do
		local z0 = -6 - i * (10 / steps)
		local top = (i + 1) * MEZ / steps
		r:Box(Vector3.new(W - 4.5, 0, z0), Vector3.new(W, top, z0 - 10 / steps), P.Step, M.Concrete, { Variant = "PH_ConcreteFloor" })
		r:Box(Vector3.new(W - 4.5, top, z0 - 0.08), Vector3.new(W, top + 0.03, z0 - 0.3), P.Hazard, M.SmoothPlastic, { Collide = false })
	end
	r:Rail(Vector3.new(W - 4.5, 3.4, -6), Vector3.new(W - 4.5, MEZ + 3.4, -16), P.Rail)
	r:Glow(Vector3.new(W - 0.5, 9, -8), P.Sodium, 1.6, 20, Vector3.new(0.8, 0.5, 0.8))

	-- The heap: crates and bags in steps, a climb up to the balcony edge (x 9, z -28..-35).
	local climb = {
		{ Vector3.new(-1, 0, -24), Vector3.new(4, 2, -29) },
		{ Vector3.new(1, 0, -28.5), Vector3.new(6, 3.8, -33) },
		{ Vector3.new(4, 0, -32.5), Vector3.new(8, 5.6, -37) },
		{ Vector3.new(5.5, 0, -28), Vector3.new(BX, 7, -32.5) },
	}
	for i, c in climb do
		r:Box(c[1], c[2], P.Crate, M.WoodPlanks, { Name = "Heap" })
		-- Bags on the floor beside the heap and on its outer corners: resting, out of the way.
		local size = Vector3.new(rng:NextNumber(1.8, 2.6), rng:NextNumber(1, 1.6), rng:NextNumber(1.2, 1.8))
		bag(r, CFrame.new(c[1].X - size.X / 2 - 0.3, size.Y / 2, (c[1].Z + c[2].Z) / 2) * CFrame.Angles(0, rng:NextNumber(-0.5, 0.5), 0), size, i * 4)
		bag(r, CFrame.new(c[1].X + 0.9, c[2].Y + 0.5, c[2].Z + 0.8) * CFrame.Angles(0, rng:NextNumber(-0.5, 0.5), 0), Vector3.new(1.6, 1, 1.2), i * 4 + 1)
	end
	for k = 0, 2 do
		r:Luggage(CFrame.new(-2 + k * 2.6, 0.9, -21) * CFrame.Angles(0, math.rad(k * 50), 0), k + 2)
	end
	r:Lamp(Vector3.new(3, H - 0.3, -30), Vector3.new(1.6, 0.4, 1.6), P.Sodium, 1.4, 26)
	r:Item("Item_1", Vector3.new(-10.5, 0, -42.5))

	-- The claims counter by the entrance, on the left, closed for good.
	r:Box(Vector3.new(-14, 0, -2.5), Vector3.new(-7, 3.4, -4.5), P.Steel, M.Metal, { Variant = "PH_MetalPlate" })
	r:Box(Vector3.new(-14, 3.4, -2.3), Vector3.new(-7, 3.6, -4.7), P.Crate, M.WoodPlanks, {})
	r:Sign(Vector3.new(-10.6, 7.5, -1.15), Vector3.new(0, 0, -1), Vector2.new(6, 1.4), "LOST PROPERTY · CLOSED", P.SignDark, P.Sodium)
	r:Item("Item_2", Vector3.new(-12.5, 3.6, -3.5))
	r:Hidden("Item_4", Vector3.new(-8, 0.6, -3.5))
	r:Part(Vector3.new(0.8, 0.4, 0.8), Vector3.new(-9, 3.8, -3.5), Color3.fromRGB(190, 160, 70), M.Metal, { Collide = false, Shape = Enum.PartType.Ball, Name = "Bell" }, r.Decor)
	r:Seat(CFrame.new(-11, 0, -6.6) * CFrame.Angles(0, math.pi, 0), P.Seat, M.Fabric)
	r:Seat(CFrame.new(-8.5, 0, -6.6) * CFrame.Angles(0, math.pi, 0), P.Seat, M.Fabric)
	r:Lamp(Vector3.new(-9.5, H - 0.3, -6), Vector3.new(4, 0.25, 1), P.Fluorescent, 1.2, 26)
	r:Lamp(Vector3.new(0, H - 0.3, -50), Vector3.new(4, 0.25, 1), P.Sodium, 1.4, 26)
	r:Sign(Vector3.new(0, 13.4, -L + 1.15), Vector3.new(0, 0, 1), Vector2.new(6, 1.2), "CHUTES  ·  B4", P.SignDark, P.SignText)

	r:Spawn("Entity_1", Vector3.new(-2, 0, -34))
	r:Spawn("Queue_1", Vector3.new(-1, 0, -12))
	r:Spawn("Queue_2", Vector3.new(-1, 0, -46))
	r:Spawn("Prop_Boxes_1", Vector3.new(4, 0, -44))
	r:Spawn("Prop_Papers_2", Vector3.new(2, 0, -10))

	-- Pizza boxes (a slice in some of them).
	r:Spawn("Prop_Pizza_7", Vector3.new(-2, 0, -15))
	r:Spawn("Prop_Pizza_8", Vector3.new(14, 8, -30))

	-- A side door to a dark annex (WingService decides if there is one).
	r:Spawn("WingDoor", Vector3.new(-18, 0, -48.5), math.rad(-90))

	r:Exit(Vector3.new(0, 0, -L), Vector3.new(0, 0, -1))
	return r:Finish()
end

return Room
