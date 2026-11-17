--!strict
-- Gate 11: the way down. A staff door off the terminal opens on a service stairwell that drops four
-- flights, 32 studs, into the baggage system: deep enough that the halls below never run into the
-- terminal above. On the first landing a window shows the sorting hall far below: belts in the
-- dark under amber beacons. Under the last flights, a storage space and an unlit nook worth a torch.
local Kit = require(script.Parent.RoomKit)
local P = require(script.Parent.Palette)

local Room = {}
local M = Enum.Material

-- Floor levels: the top landing, the two half landings, the bottom.
local W, TOP = 11, 14
local LEVELS = { 0, -8, -16, -24, -32 }
local BOTTOM = -32

function Room.Build(): Model
	local r = Kit.new("BaggageDescent", "Descent", 11, 11, 1)
	r.Model:SetAttribute("Districts", "2")
	r.Model:SetAttribute("HasExitDoor", false)
	local CONCRETE = { Variant = "PH_ConcreteWall" }

	-- Shell: walls from the bottom to the ceiling.
	r:Box(Vector3.new(-W, BOTTOM - 1, 0), Vector3.new(W, BOTTOM, -47), P.Floor, M.Concrete, { Variant = "PH_DamagedConcrete" })
	r:Box(Vector3.new(-W - 1, TOP, 0), Vector3.new(W + 1, TOP + 1, -47), P.Ceiling, M.Concrete, CONCRETE)
	r:Wall(-W - 1, -0.5, W + 1, -0.5, BOTTOM, -BOTTOM, 1, P.Wall, M.Concrete, CONCRETE)
	r:Wall(-W - 1, -0.5, W + 1, -0.5, 0, TOP, 1, P.Wall, M.Concrete, CONCRETE, { { W + 1, 12, 12 } })
	r:Wall(W + 0.5, 0, W + 0.5, -47, BOTTOM, TOP - BOTTOM, 1, P.Wall, M.Concrete, CONCRETE)
	r:Wall(-W - 0.5, 0, -W - 0.5, -47, BOTTOM, TOP - BOTTOM, 1, P.Wall, M.Concrete, CONCRETE, { { 6, 12, 12 } })
	-- Far wall, with the window onto the hall at the first landing (-8).
	r:Wall(-W - 1, -46.5, W + 1, -46.5, BOTTOM, -7 - BOTTOM, 1, P.Wall, M.Concrete, CONCRETE)
	r:Wall(-W - 1, -46.5, W + 1, -46.5, -7, TOP + 7, 1, P.Wall, M.Concrete, CONCRETE, { { W + 1, 16, 6.5 } })
	local glass = r:Part(Vector3.new(16, 6.5, 0.3), Vector3.new(0, -7 + 3.25, -46.5), P.Glass, M.Glass, { Transparency = 0.86, Name = "Window" })
	glass.Reflectance = 0
	for _, x in { -8, 0, 8 } do
		r:Part(Vector3.new(0.6, 6.5, 0.8), Vector3.new(x, -7 + 3.25, -46.5), P.Steel, M.Metal, { Variant = "PH_MetalPlate" })
	end

	-- Landings: top and the second half landing at the front (z 0..-12), the first and third at the
	-- back (z -32..-46). The bottom floor is the shell's.
	r:Box(Vector3.new(-W, -1, 0), Vector3.new(W, 0, -12), P.Floor, M.Concrete, { Variant = "PH_ConcreteFloor" })
	r:Box(Vector3.new(-W, -9, -32), Vector3.new(W, -8, -46), P.Floor, M.Concrete, { Variant = "PH_DamagedConcrete" })
	r:Box(Vector3.new(-W, -17, 0), Vector3.new(W, -16, -12), P.Floor, M.Concrete, { Variant = "PH_ConcreteFloor" })
	r:Box(Vector3.new(-W, -25, -32), Vector3.new(W, -24, -46), P.Floor, M.Concrete, { Variant = "PH_DamagedConcrete" })

	-- Four flights: down the right side to the back, down the left side to the front, and again.
	local function flight(x0: number, x1: number, zStart: number, zEnd: number, yStart: number, yEnd: number)
		local steps = 16
		local run = (zEnd - zStart) / steps
		local rise = (yEnd - yStart) / steps
		for i = 0, steps - 1 do
			local top = yStart + rise * (i + 1)
			local z0 = zStart + run * i
			r:Box(Vector3.new(x0, top - 0.6, z0), Vector3.new(x1, top, z0 + run), P.Step, M.Concrete, { Variant = "PH_ConcreteFloor" })
			local edge = z0 + run * 0.06
			r:Box(Vector3.new(x0, top, edge - 0.12), Vector3.new(x1, top + 0.03, edge + 0.12), P.Hazard, M.SmoothPlastic, { Collide = false })
		end
		local a = Vector3.new((x0 + x1) / 2, yStart - 0.9, zStart)
		local b = Vector3.new((x0 + x1) / 2, yEnd - 0.9, zEnd)
		r:Part(Vector3.new(math.abs(x1 - x0), 0.6, (a - b).Magnitude), CFrame.lookAt((a + b) / 2, b), P.Wall, M.Concrete, { Variant = "PH_ConcreteWall", Name = "Soffit" })
	end
	flight(1, W, -12, -32, 0, -8)
	flight(-W, -1, -32, -12, -8, -16)
	flight(1, W, -12, -32, -16, -24)
	flight(-W, -1, -32, -12, -24, -32)
	-- The well between the flights: rails all the way down, and across the landing edges.
	for i = 1, 4 do
		local y0, y1 = LEVELS[i], LEVELS[i + 1]
		if i % 2 == 1 then
			r:Rail(Vector3.new(0.9, y0 + 3.4, -12), Vector3.new(0.9, y1 + 3.4, -32), P.Rail)
			r:Rail(Vector3.new(-0.9, y1 + 3.4, -31.9), Vector3.new(0.9, y1 + 3.4, -31.9), P.Rail)
		else
			r:Rail(Vector3.new(-0.9, y0 + 3.4, -32), Vector3.new(-0.9, y1 + 3.4, -12), P.Rail)
			if i < 4 then
				r:Rail(Vector3.new(-0.9, y1 + 3.4, -12.1), Vector3.new(0.9, y1 + 3.4, -12.1), P.Rail)
			end
		end
	end
	r:Rail(Vector3.new(-W, 3.4, -12.1), Vector3.new(0.9, 3.4, -12.1), P.Rail)

	-- Pipes down the right wall and a riser in the far corner, all floors.
	r:Pipe(Vector3.new(W - 0.7, TOP - 1.2, -1), Vector3.new(W - 0.7, TOP - 1.2, -46), 0.35, P.PipeA)
	r:Pipe(Vector3.new(W - 1.6, TOP - 2.2, -1), Vector3.new(W - 1.6, TOP - 2.2, -46), 0.35, P.PipeB)
	r:Pipe(Vector3.new(W - 0.9, BOTTOM, -45.4), Vector3.new(W - 0.9, TOP, -45.4), 0.55, P.PipeA)

	-- Signs on the walls.
	r:Sign(Vector3.new(W - 0.15, 9, -5), Vector3.new(-1, 0, 0), Vector2.new(8, 1.6), "BAGGAGE HANDLING  ·  B1 – B4", P.SignDark, P.SignText)
	r:Sign(Vector3.new(W - 0.15, 5.6, -9.5), Vector3.new(-1, 0, 0), Vector2.new(4.5, 1.8), "AUTHORISED STAFF ONLY\nBEYOND THIS POINT", P.Hazard, Color3.fromRGB(20, 18, 14))
	for i, level in { -8, -16, -24, -32 } do
		local back = i % 2 == 1
		r:Sign(Vector3.new(if back then -W + 0.15 else W - 0.15, level + 5, if back then -40 else -6), Vector3.new(if back then 1 else -1, 0, 0),
			Vector2.new(3, 1.6), `B{i}`, P.SignDark, P.Sodium)
	end
	for _, level in LEVELS do
		r:Box(Vector3.new(-W + 0.4, level + 0.9, 0), Vector3.new(-W + 0.5, level + 1.3, -46), P.Hazard, M.SmoothPlastic, { Collide = false })
	end

	-- Light: the last terminal tube at the top, sodium bulkheads at every level, red lamps lower down.
	r:Lamp(Vector3.new(0, TOP - 0.2, -6), Vector3.new(8, 0.25, 1.2), P.Fluorescent, 1.4, 30)
	for i, level in LEVELS do
		local back = i % 2 == 0
		-- (The bottom one moves along the wall, clear of the exit doorway.)
		local z = if back then -39 elseif level == BOTTOM then -20 else -6
		r:Glow(Vector3.new(if back then W - 0.5 else -W + 0.5, level + 8, z), P.Sodium, 1.8, 22, Vector3.new(0.8, 0.5, 0.8))
	end
	r:Glow(Vector3.new(-W + 0.7, -8 + 6, -36), P.Emergency, 1.4, 16, Vector3.new(0.7, 0.7, 0.7), Enum.PartType.Ball)
	r:Glow(Vector3.new(-W + 0.7, -24 + 6, -36), P.Emergency, 1.4, 16, Vector3.new(0.7, 0.7, 0.7), Enum.PartType.Ball)
	r:Glow(Vector3.new(W - 0.7, BOTTOM + 7, -8), P.Emergency, 1.2, 16, Vector3.new(0.7, 0.7, 0.7), Enum.PartType.Ball)

	-- The view beyond the window: the sorting hall, far down in the dark. Decor only (no collision),
	-- so it can never stop this fixed room from being placed.
	local hallFloor = -52
	r:Box(Vector3.new(-26, hallFloor - 1, -47), Vector3.new(26, hallFloor, -78), P.Dark, M.Concrete, { Collide = false, Variant = "PH_DamagedConcrete" }, r.Decor)
	r:Box(Vector3.new(-26, hallFloor, -78), Vector3.new(26, TOP, -79), P.Dark, M.Concrete, { Collide = false }, r.Decor)
	for _, x in { -27, 27 } do
		r:Box(Vector3.new(x - 0.5, hallFloor, -47), Vector3.new(x + 0.5, TOP, -79), P.Dark, M.Concrete, { Collide = false }, r.Decor)
	end
	r:Box(Vector3.new(-27, TOP, -47), Vector3.new(27, TOP + 1, -79), P.Dark, M.Concrete, { Collide = false }, r.Decor)
	for i, x in { -15, 0, 15 } do
		r:Box(Vector3.new(x - 3, hallFloor, -48), Vector3.new(x + 3, hallFloor + 3, -77), P.Belt, M.Rubber, { Collide = false }, r.Decor)
		for _, side in { -1, 1 } do
			r:Box(Vector3.new(x + side * 3 - 0.15, hallFloor + 3, -48), Vector3.new(x + side * 3 + 0.15, hallFloor + 3.25, -77), P.Sodium, M.Neon, { Collide = false }, r.Decor)
		end
		for k = 0, 2 do
			r:Luggage(CFrame.new(x + (k - 1) * 1.2, hallFloor + 3.9, -55 - k * 7 - i * 2) * CFrame.Angles(0, math.rad(90 + k * 20), 0), i + k)
		end
		r:Glow(Vector3.new(x, hallFloor + 12, -62), P.Sodium, 5, 34, Vector3.new(1.2, 0.4, 1.2))
	end
	r:Glow(Vector3.new(-20, hallFloor + 18, -70), P.Beacon, 4, 44, Vector3.new(0.9, 0.9, 0.9), Enum.PartType.Ball, 2.2)
	r:Glow(Vector3.new(18, hallFloor + 18, -60), P.Beacon, 4, 44, Vector3.new(0.9, 0.9, 0.9), Enum.PartType.Ball, 2.7)
	r:Box(Vector3.new(-26, hallFloor + 26, -64), Vector3.new(26, hallFloor + 26.4, -67), P.Steel, M.DiamondPlate, { Collide = false }, r.Decor)
	-- The hall is not seen by the overlap query, so the rooms after this one were sometimes placed
	-- inside it (its black wall and the catwalk showed up in them). This invisible box is the hall's
	-- space: RoomService does not let a later room into it while this room stands.
	local keepOut = r:Box(Vector3.new(-27.5, hallFloor - 1, -47), Vector3.new(27.5, TOP + 1, -79), P.Dark, M.SmoothPlastic,
		{ Collide = false, Transparency = 1, Shadow = false, Name = "KeepOut" }, r.Decor)
	keepOut:SetAttribute("KeepOut", true)

	-- First landing (-8): two fold-down seats and a first-aid box (a card spot).
	r:Seat(CFrame.new(-7, -8, -44) * CFrame.Angles(0, math.pi, 0), P.Seat, M.Fabric)
	r:Seat(CFrame.new(-4.5, -8, -44) * CFrame.Angles(0, math.pi, 0), P.Seat, M.Fabric)
	r:Box(Vector3.new(6, -5, -46), Vector3.new(8.5, -3, -45.4), Color3.fromRGB(196, 54, 46), M.SmoothPlastic, { Collide = false }, r.Decor)
	r:Sign(Vector3.new(7.25, -4, -45.28), Vector3.new(0, 0, 1), Vector2.new(2.4, 1.9), "+", Color3.fromRGB(196, 54, 46), Color3.fromRGB(240, 240, 240))
	r:Hidden("Item_4", Vector3.new(7.25, -4.8, -45.6))
	-- Second half landing (-16): crates someone left, a battery on them.
	r:Box(Vector3.new(4, -16, -2), Vector3.new(7, -13, -5), P.Crate, M.WoodPlanks, {})
	r:Box(Vector3.new(4.4, -13, -2.4), Vector3.new(6.6, -11.4, -4.6), P.Crate, M.WoodPlanks, {})
	r:Item("Item_2", Vector3.new(5.5, -11.4, -3.5))
	-- Third landing (-24): shelving with lost bags.
	for _, x in { 3, 8 } do
		r:Shelf(Vector3.new(x - 2, -24, -42), Vector3.new(x + 2, -24, -45.6), 7, 2, P.Steel)
		r:Luggage(CFrame.new(x, -24 + 0.3 + 3.2 + 0.9, -43.8) * CFrame.Angles(0, math.rad(90), 0), x)
	end
	r:Item("Item_1", Vector3.new(3, -24 + 0.3, -43.8))

	-- The bottom: staff lockers (a card spot), a bench, and under the last flights a storage space
	-- and an unlit nook with bags heaped on the floor.
	for i = 0, 3 do
		local z = -1.2 - i * 2.1
		r:Box(Vector3.new(W - 0.6, BOTTOM, z), Vector3.new(W - 2.6, BOTTOM + 7, z - 2), P.Locker, M.Metal, { Variant = "PH_BluePlate", Name = "Locker" })
		r:Box(Vector3.new(W - 2.6, BOTTOM + 5.2, z - 0.4), Vector3.new(W - 2.7, BOTTOM + 5.6, z - 1.6), P.Dark, M.Metal, { Collide = false })
	end
	r:Hidden("Item_3", Vector3.new(W - 1.6, BOTTOM + 0.4, -5.4))
	r:Seat(CFrame.new(-1, BOTTOM, -2.6), P.Seat, M.Fabric)
	r:Seat(CFrame.new(1.4, BOTTOM, -2.6), P.Seat, M.Fabric)
	for k = 0, 5 do
		r:Luggage(CFrame.new(3 + (k % 3) * 2.8, BOTTOM + 0.9, -38 - math.floor(k / 3) * 3.2) * CFrame.Angles(0, math.rad(k * 37), 0), k + 3)
	end
	r:Box(Vector3.new(7, BOTTOM, -26), Vector3.new(10, BOTTOM + 1.6, -28.5), P.Crate, M.WoodPlanks, {})
	r:Item("Item_5", Vector3.new(8.5, BOTTOM + 1.6, -27.2))

	r:Spawn("Entity_1", Vector3.new(4, BOTTOM, -6))
	r:Spawn("Queue_1", Vector3.new(-7, BOTTOM, -6.5), math.rad(-90))
	r:Spawn("Queue_2", Vector3.new(-3.5, BOTTOM, -6.5), math.rad(-90))
	r:Spawn("Queue_3", Vector3.new(0, BOTTOM, -6.5), math.rad(-90))
	r:Spawn("Prop_Boxes_1", Vector3.new(4.5, BOTTOM, -10))
	r:Spawn("Prop_Trash_2", Vector3.new(-4, -8, -35))
	r:Spawn("Prop_Papers_3", Vector3.new(3, 0, -4))

	-- Pizza boxes (a slice in some of them).
	r:Spawn("Prop_Pizza_7", Vector3.new(-4, -8, -40))
	r:Spawn("Prop_Pizza_8", Vector3.new(-5, -32, -10))

	r:Exit(Vector3.new(-W - 1, BOTTOM, -6), Vector3.new(-1, 0, 0))
	return r:Finish()
end

return Room
