--!strict
-- Gate 20: THE COMPACTOR. A long bunker full of unclaimed baggage, and its far wall is the ram of a
-- hydraulic compactor. When you come in, the alarm goes and the ram starts to close in, shoving the
-- heaps before it. Three release valves stop it, one in each third of the hall, each hidden among
-- three identical valve boxes: only the real one has a green lamp blinking. Find all three before
-- the ram reaches you. Contact trips a safety stop and resets the attempt without ending the run.
-- The far third goes under the ram first: start there.
-- Once released, the ram draws back and shows the exit, and the bag left behind it.
-- RunChallengeService runs it (setupCompactor); this only builds the room.
local Kit = require(script.Parent.RoomKit)
local P = require(script.Parent.Palette)

local Room = {}
local M = Enum.Material

Room.RamStart = -56 -- the ram's face, room space z
Room.RamDepth = 4
Room.Width = 16

function Room.Build(): Model
	local r = Kit.new("BaggageCompactor", "Challenge", 20, 20, 1)
	r.Model:SetAttribute("Districts", "2")
	r.Model:SetAttribute("HasExitDoor", true)
	r.Model:SetAttribute("RunChallenge", "BaggageCompactor")
	r.Model:SetAttribute("OwnLights", true)
	local W, L, H = Room.Width, 72, 16
	local challenge = Instance.new("Folder")
	challenge.Name = "Challenge"
	challenge.Parent = r.Model
	local pushables = Instance.new("Folder")
	pushables.Name = "Pushables"
	pushables.Parent = challenge

	-- Shell: bare concrete, a drain channel down the middle, scored by the ram along both walls.
	r:Box(Vector3.new(-W, -1, 0), Vector3.new(W, 0, -L), P.Floor, M.Concrete, { Variant = "PH_DamagedConcrete" })
	r:Box(Vector3.new(-W - 1, H, 0), Vector3.new(W + 1, H + 1, -L), P.Ceiling, M.Concrete, { Variant = "PH_ConcreteWall" })
	r:Wall(-W - 1, -0.5, W + 1, -0.5, 0, H, 1, P.Wall, M.Concrete, { Variant = "PH_ConcreteWall" }, { { W + 1, 12, 12 } })
	r:Wall(-W - 1, -L + 0.5, W + 1, -L + 0.5, 0, H, 1, P.Wall, M.Concrete, { Variant = "PH_ConcreteWall" }, { { W + 1, 12, 12 } })
	r:Wall(-W - 0.5, 0, -W - 0.5, -L, 0, H, 1, P.Wall, M.Concrete, { Variant = "PH_ConcreteWall" })
	r:Wall(W + 0.5, 0, W + 0.5, -L, 0, H, 1, P.Wall, M.Concrete, { Variant = "PH_ConcreteWall" })
	r:Box(Vector3.new(-0.8, 0, -8), Vector3.new(0.8, 0.02, -60), P.Dark, M.DiamondPlate, { Collide = false })
	for _, x in { -W + 0.05, W - 0.05 } do
		r:Box(Vector3.new(x - 0.05, 1, -8), Vector3.new(x + 0.05, 1.3, -60), P.Hazard, M.SmoothPlastic, { Collide = false })
		r:Box(Vector3.new(x - 0.05, 12, -8), Vector3.new(x + 0.05, 12.3, -60), P.Hazard, M.SmoothPlastic, { Collide = false })
	end

	-- The ram: a steel wall the full width and height, striped, on four pistons that run back into
	-- the far chamber. Moved by the server.
	local ram = r:Box(Vector3.new(-W, 0, Room.RamStart), Vector3.new(W, H, Room.RamStart - Room.RamDepth), P.Steel, M.Metal, { Variant = "PH_MetalPlate", Name = "Ram" })
	ram.Parent = challenge
	for k = -3, 3 do
		local stripe = r:Part(Vector3.new(2.2, H - 1, 0.1), CFrame.new(k * 4.4, H / 2, Room.RamStart + 0.06) * CFrame.Angles(0, 0, math.rad(35)), if k % 2 == 0 then P.Hazard else P.Dark, M.SmoothPlastic,
			{ Collide = false, Name = "RamStripe" }, challenge)
		stripe:SetAttribute("Offset", Vector3.new(k * 4.4, H / 2, 0.06))
	end
	for _, at in { Vector3.new(-9, 4, 0), Vector3.new(9, 4, 0), Vector3.new(-9, 12, 0), Vector3.new(9, 12, 0) } do
		local piston = r:Part(Vector3.new(1.6, 1.6, 8), CFrame.new(at.X, at.Y, Room.RamStart - Room.RamDepth - 4), P.Rail, M.Metal, { Collide = false, Name = "Piston" }, challenge)
		piston:SetAttribute("Offset", Vector3.new(at.X, at.Y, -Room.RamDepth - 4))
	end
	local warning = r:Sign(Vector3.new(0, 13, Room.RamStart + 0.1), Vector3.new(0, 0, 1), Vector2.new(14, 2.2), "COMPACTOR B2  ·  STAND CLEAR", P.SignDark, P.Emergency)
	warning.Name = "RamBoard"
	warning.Parent = challenge
	warning:SetAttribute("Offset", Vector3.new(0, 13, 0.1))

	-- Heaps of bags in the way: crates and cases the ram shoves before it (Pushables).
	local rng = Random.new(20)
	local heaps = {
		{ -12, -14, 6, 3 }, { 3, -16, 7, 2.4 }, { -4, -24, 5, 4 }, { 10, -27, 6, 3 },
		{ -11, -33, 6, 2.6 }, { 1, -38, 8, 3.4 }, { 11, -44, 5, 2.2 }, { -8, -47, 6, 3.8 },
	}
	for i, h in heaps do
		local x, z, w, top = h[1], h[2], h[3], h[4]
		local crate = r:Box(Vector3.new(x - w / 2, 0, z - 1.8), Vector3.new(x + w / 2, top, z + 1.8), P.Crate, M.WoodPlanks, { Name = "Heap" })
		crate.Parent = pushables
		for k = 0, 2 do
			local size = Vector3.new(rng:NextNumber(1.6, 2.4), rng:NextNumber(1, 1.6), rng:NextNumber(1.1, 1.6))
			r:Part(size, CFrame.new(x - w / 2 + 0.9 + k * (w - 1.8) / 2, top + size.Y / 2, z + rng:NextNumber(-1, 1)) * CFrame.Angles(0, rng:NextNumber(-0.6, 0.6), 0),
				if (i + k) % 3 == 0 then P.PipeB elseif (i + k) % 3 == 1 then P.Locker else P.CartRoof, M.Leather, { Variant = "PH_Leather", Name = "Bag", Collide = false, Shadow = true }, pushables)
		end
	end

	-- Valve boxes: three per third of the hall, only one real in each (RunChallengeService picks it).
	local spots = {
		{ Vector3.new(-W + 0.6, 0, -11), Vector3.new(W - 0.6, 0, -19), Vector3.new(-1, 0, -21) },
		{ Vector3.new(-W + 0.6, 0, -28), Vector3.new(W - 0.6, 0, -36), Vector3.new(5, 0, -31) },
		{ Vector3.new(-W + 0.6, 0, -42), Vector3.new(W - 0.6, 0, -50), Vector3.new(-2, 0, -52) },
	}
	for zone, list in spots do
		for k, at in list do
			local onWall = math.abs(at.X) > W - 1
			local face = if onWall then Vector3.new(-math.sign(at.X), 0, 0) else Vector3.new(0, 0, 1)
			local base = at + face * 0.6 + Vector3.new(0, 3, 0)
			local box = r:Part(Vector3.new(1.8, 2.2, 1.2), CFrame.lookAt(base, base + face), P.Emergency, M.Metal, { Name = `Valve{zone}_{k}` }, challenge)
			-- The wheel, and the small status lamp that blinks green on the real one.
			r:Part(Vector3.new(0.3, 1.6, 1.6), CFrame.lookAt(base + face * 0.75, base + face * 2) * CFrame.Angles(0, math.rad(90), 0), P.Rail, M.Metal,
				{ Shape = Enum.PartType.Cylinder, Collide = false, Name = "Wheel" }, box)
			local lamp = r:Part(Vector3.new(0.35, 0.35, 0.2), CFrame.lookAt(base + Vector3.new(0, 1.35, 0) + face * 0.62, base + Vector3.new(0, 1.35, 0) + face * 2), Color3.fromRGB(40, 50, 40), M.SmoothPlastic,
				{ Collide = false, Name = "StatusLamp" }, box)
			lamp.Shape = Enum.PartType.Ball
			if not onWall then
				-- Freestanding ones sit on a post.
				r:Part(Vector3.new(0.5, 2, 0.5), at + Vector3.new(0, 1, 0), P.Steel, M.Metal, {})
			end
		end
	end

	-- Light: sodium over the hall; the alarm beacons on the ram turn red when it starts (server).
	for z = -8, -52, -11 do
		local lamp = r:Glow(Vector3.new(0, H - 1, z), P.Sodium, 2, 26, Vector3.new(2, 0.4, 2))
		lamp.Name = "HallLamp"
	end
	for _, x in { -12, 12 } do
		local beacon = r:Glow(Vector3.new(x, H - 1.5, Room.RamStart + 0.6), P.Beacon, 0, 30, Vector3.new(1, 1, 1), Enum.PartType.Ball)
		beacon.Name = "AlarmBeacon"
		beacon.Parent = challenge
		beacon:SetAttribute("Offset", Vector3.new(x, H - 1.5, 0.6))
	end

	-- Behind the ram: the far chamber with the exit, the prize plinth and the side EXIT.
	local plinth = r:Box(Vector3.new(-9, 0, -63), Vector3.new(-5, 1.2, -67), P.Hazard, M.Metal, { Name = "Plinth" })
	plinth.Parent = challenge
	r:Glow(Vector3.new(-7, 6, -65), P.Fluorescent, 1.6, 16, Vector3.new(1, 0.4, 1))
	r:Spawn("ExitDoor", Vector3.new(W, 0, -66), math.rad(90))

	-- By the entrance: benches, a locker (a card spot every room needs), and the instructions.
	-- Both chairs stay in the entrance alcove, clear of Valve1_1 and its wheel.
	r:Seat(CFrame.new(-W + 2, 0, -4) * CFrame.Angles(0, math.rad(-90), 0), P.Seat, M.Fabric)
	r:Seat(CFrame.new(-W + 2, 0, -6.5) * CFrame.Angles(0, math.rad(-90), 0), P.Seat, M.Fabric)
	r:Box(Vector3.new(W - 2.4, 0, -7), Vector3.new(W - 0.6, 7, -9), P.Locker, M.Metal, { Variant = "PH_BluePlate" })
	r:Hidden("Item_1", Vector3.new(W - 1.5, 0.4, -8))
	r:Sign(Vector3.new(-W + 0.15, 8, -4.5), Vector3.new(1, 0, 0), Vector2.new(6, 2.6),
		"OPEN THE 3 GREEN RELEASE VALVES\nKEEP CLEAR OF THE MOVING WALL\nCONTACT RESTARTS THIS ATTEMPT", P.Hazard, P.Dark)
	r:Spawn("Entity_1", Vector3.new(0, 0, -64))

	-- Pizza boxes (a slice in some of them).
	r:Spawn("Prop_Pizza_7", Vector3.new(10, 0, -4.5))

	r:Exit(Vector3.new(0, 0, -L), Vector3.new(0, 0, -1))
	return r:Finish()
end

return Room
