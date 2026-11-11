--!strict
-- Gate 20: THE JAM. The sorting line has jammed over the reject pit, and the exit only opens once
-- someone restarts it from the console on the far side. The way across is the line itself:
-- * two cross belts that drag you sideways towards their open ends, with gaps to jump between;
-- * a checkpoint platform;
-- * a long belt running back at you, swept by two pusher arms.
-- Fall, or get swept, and you land in the pit: back to the last checkpoint, and the Malaise climbs.
-- The console restarts the line, opens the door and the EXIT, and drops a prize bag on the plinth.
-- RunChallengeService runs it (setupJam); this only builds the room.
local Kit = require(script.Parent.RoomKit)
local P = require(script.Parent.Palette)

local Room = {}
local M = Enum.Material

function Room.Build(): Model
	local r = Kit.new("BaggageJam", "Challenge", 20, 20, 1)
	r.Model:SetAttribute("Districts", "2")
	r.Model:SetAttribute("HasExitDoor", true)
	r.Model:SetAttribute("RunChallenge", "BaggageJam")
	local W, L, H, PIT = 22, 88, 22, -18
	local challenge = Instance.new("Folder")
	challenge.Name = "Challenge"
	challenge.Parent = r.Model

	-- Shell, from the pit floor up.
	r:Box(Vector3.new(-W, PIT - 1, 0), Vector3.new(W, PIT, -L), P.Dark, M.Concrete, { Variant = "PH_DamagedConcrete" })
	r:Box(Vector3.new(-W - 1, H, 0), Vector3.new(W + 1, H + 1, -L), P.Ceiling, M.Concrete, { Variant = "PH_ConcreteWall" })
	r:Wall(-W - 1, -0.5, W + 1, -0.5, PIT, -PIT, 1, P.Wall, M.Concrete, { Variant = "PH_ConcreteWall" })
	r:Wall(-W - 1, -0.5, W + 1, -0.5, 0, H, 1, P.Wall, M.Concrete, { Variant = "PH_ConcreteWall" }, { { W + 1, 12, 12 } })
	r:Wall(-W - 1, -L + 0.5, W + 1, -L + 0.5, PIT, -PIT, 1, P.Wall, M.Concrete, { Variant = "PH_ConcreteWall" })
	r:Wall(-W - 1, -L + 0.5, W + 1, -L + 0.5, 0, H, 1, P.Wall, M.Concrete, { Variant = "PH_ConcreteWall" }, { { W + 1, 12, 12 } })
	r:Wall(-W - 0.5, 0, -W - 0.5, -L, PIT, H - PIT, 1, P.Wall, M.Brick, { Variant = "PH_FactoryWall" })
	r:Wall(W + 0.5, 0, W + 0.5, -L, PIT, H - PIT, 1, P.Wall, M.Brick, { Variant = "PH_FactoryWall" })

	-- Start and end platforms, full width, on pillars down into the pit.
	local function platform(name: string, z0: number, z1: number, x: number): BasePart
		local p = r:Box(Vector3.new(-x, -1.2, z0), Vector3.new(x, 0, z1), P.Floor, M.Concrete, { Variant = "PH_ConcreteFloor" })
		p.Name = name
		for _, px in { -x + 1, x - 1 } do
			r:Box(Vector3.new(px - 0.6, PIT, (z0 + z1) / 2 - 0.6), Vector3.new(px + 0.6, -1.2, (z0 + z1) / 2 + 0.6), P.Steel, M.Metal, { Variant = "PH_MetalPlate" })
		end
		-- Yellow edge where it drops away.
		for _, z in { z0, z1 } do
			r:Box(Vector3.new(-x, 0, z - 0.15), Vector3.new(x, 0.03, z + 0.15), P.Hazard, M.SmoothPlastic, { Collide = false })
		end
		return p
	end
	local start = platform("Start", 0, -12, W)
	local finish = platform("Finish", -69, -L, W)
	local mid = platform("Middle", -37, -45, 6)
	start.Parent, finish.Parent, mid.Parent = challenge, challenge, challenge
	start:SetAttribute("Checkpoint", 0)
	mid:SetAttribute("Checkpoint", 1)

	-- The belts. Cross belts drag you along X towards their open ends; the treadmill runs back at you.
	local b1 = r:Belt(Vector3.new(-10, -1.2, -15), Vector3.new(10, 0, -23), Vector3.new(1, 0, 0), 11, P.Belt, P.Steel)
	local b2 = r:Belt(Vector3.new(-10, -1.2, -26), Vector3.new(10, 0, -34), Vector3.new(-1, 0, 0), 13, P.Belt, P.Steel)
	local tread = r:Belt(Vector3.new(-4, -1.2, -48), Vector3.new(4, 0, -66), Vector3.new(0, 0, 1), 8, P.Belt, P.Steel)
	b1.Name, b2.Name, tread.Name = "Belt1", "Belt2", "Treadmill"
	for _, belt in { b1, b2, tread } do
		belt.Parent = challenge
		r:Box(belt.Position - Vector3.new(0.6, 0, 0.6) + Vector3.new(0, PIT - belt.Position.Y, 0), belt.Position + Vector3.new(0.6, -1.2, 0.6), P.Steel, M.Metal, {})
	end
	for k = 0, 2 do
		r:Rider(b1, -8 + k * 7, k + 1)
		r:Rider(b2, -6 + k * 7, k + 4)
	end
	-- Chevrons along the treadmill showing it runs back.
	for z = -50, -64, -3 do
		r:Part(Vector3.new(0.8, 0.05, 0.25), CFrame.new(-3.6, 0.03, z) * CFrame.Angles(0, math.rad(35), 0), P.Hazard, M.SmoothPlastic, { Collide = false }, r.Decor)
		r:Part(Vector3.new(0.8, 0.05, 0.25), CFrame.new(3.6, 0.03, z) * CFrame.Angles(0, math.rad(-35), 0), P.Hazard, M.SmoothPlastic, { Collide = false }, r.Decor)
	end

	-- Pusher arms over the treadmill: heavy paddles on a rail, sweeping across. Moved by the server.
	for i, z in { -54.5, -61 } do
		r:Box(Vector3.new(-12, 8.5, z - 0.5), Vector3.new(12, 9.5, z + 0.5), P.Steel, M.Metal, { Variant = "PH_MetalPlate" })
		local arm = r:Part(Vector3.new(2.2, 3.4, 1.6), Vector3.new(-9, 1.7, z), P.Hazard, M.Metal, { Name = `Pusher{i}` }, challenge)
		arm:SetAttribute("SweepFrom", -9)
		arm:SetAttribute("SweepTo", 9)
		arm:SetAttribute("Period", if i == 1 then 2.6 else 3.3)
		r:Part(Vector3.new(0.4, 6.4, 0.4), Vector3.new(-9, 5.3, z), P.Steel, M.Metal, { Collide = false, Name = `PusherRod{i}` }, challenge)
		r:Part(Vector3.new(2.3, 0.6, 1.7), Vector3.new(-9, 3.1, z), P.Dark, M.Metal, { Collide = false, Name = `PusherStripe{i}` }, challenge)
	end

	-- The console on the far side, and the plinth the prize lands on.
	local console = r:Box(Vector3.new(6, 0, -74), Vector3.new(10, 3.6, -76.5), P.Steel, M.Metal, { Variant = "PH_MetalPlate" })
	console.Name = "Console"
	console.Parent = challenge
	local lever = r:Part(Vector3.new(0.3, 1.6, 0.3), CFrame.new(8, 4.2, -75.2) * CFrame.Angles(math.rad(-30), 0, 0), P.Emergency, M.Metal, { Collide = false, Name = "Lever" }, challenge)
	lever.Parent = challenge
	local screen = r:Part(Vector3.new(3.4, 1.2, 0.2), CFrame.new(8, 3.2, -73.9) * CFrame.Angles(math.rad(-15), 0, 0), P.Screen, M.Neon, { Collide = false, Name = "ConsoleScreen" }, challenge)
	r:Label(screen, "LINE B2 · JAMMED", P.Emergency, Enum.NormalId.Back)
	local plinth = r:Box(Vector3.new(-10, 0, -74), Vector3.new(-6, 1.2, -78), P.Hazard, M.Metal, {})
	plinth.Name = "Plinth"
	plinth.Parent = challenge
	-- The big board over the line.
	local board = r:Sign(Vector3.new(0, 15, -L + 1.15), Vector3.new(0, 0, 1), Vector2.new(20, 2.4), "LINE B2 JAMMED  ·  RESTART AT CONSOLE", P.SignDark, P.Emergency)
	board.Name = "StatusBoard"
	board.Parent = challenge
	r:Sign(Vector3.new(0, 15, -1.15), Vector3.new(0, 0, -1), Vector2.new(14, 1.6), "REJECT PIT  ·  DO NOT CROSS THE LINE", P.Hazard, P.Dark)

	-- Light: the line under hard work lamps, the pit in red, beacons turning at the belt ends.
	r:Lamp(Vector3.new(0, H - 0.3, -6), Vector3.new(10, 0.3, 1.4), P.Sodium, 2, 30)
	r:Lamp(Vector3.new(0, H - 0.3, -24), Vector3.new(4, 0.4, 4), P.Sodium, 2.4, 34)
	r:Lamp(Vector3.new(0, H - 0.3, -42), Vector3.new(3, 0.4, 3), P.Sodium, 2, 30)
	r:Lamp(Vector3.new(0, H - 0.3, -58), Vector3.new(3, 0.4, 6), P.Sodium, 2.4, 34)
	r:Lamp(Vector3.new(0, H - 0.3, -78), Vector3.new(10, 0.3, 1.4), P.Sodium, 2, 30)
	r:Glow(Vector3.new(8, 7, -76), P.Sodium, 2.2, 18, Vector3.new(1, 0.4, 1))
	r:Glow(Vector3.new(-8, 7, -76), P.Fluorescent, 1.8, 16, Vector3.new(1, 0.4, 1))
	for _, z in { -20, -40, -60 } do
		r:Glow(Vector3.new(-W + 1, PIT + 2, z), P.Emergency, 2, 26, Vector3.new(0.8, 0.8, 0.8), Enum.PartType.Ball)
		r:Glow(Vector3.new(W - 1, PIT + 2, z - 8), P.Emergency, 2, 26, Vector3.new(0.8, 0.8, 0.8), Enum.PartType.Ball)
	end
	for _, at in { Vector3.new(11.5, 1.5, -19), Vector3.new(-11.5, 1.5, -30) } do
		r:Glow(at, P.Beacon, 2, 18, Vector3.new(0.7, 0.7, 0.7), Enum.PartType.Ball, 3)
	end
	-- Bags that went over the edge, down in the pit.
	for k = 0, 9 do
		r:Luggage(CFrame.new(-16 + (k * 7.3) % 32, PIT + 0.9, -18 - (k * 11.7) % 46) * CFrame.Angles(0, k, (k % 3) * 0.6), k + 2)
	end

	-- The far side: seats, a locker (card spot, needed by every room), the side EXIT.
	r:Seat(CFrame.new(-14, 0, -84) * CFrame.Angles(0, math.pi, 0), P.Seat, M.Fabric)
	r:Seat(CFrame.new(-11.5, 0, -84) * CFrame.Angles(0, math.pi, 0), P.Seat, M.Fabric)
	r:Seat(CFrame.new(14, 0, -4), P.Seat, M.Fabric)
	r:Box(Vector3.new(-W + 0.6, 0, -78), Vector3.new(-W + 2.5, 7, -80), P.Locker, M.Metal, { Variant = "PH_BluePlate" })
	r:Hidden("Item_1", Vector3.new(-W + 1.5, 0.4, -79))
	r:Spawn("Entity_1", Vector3.new(0, 0, -80))
	r:Spawn("ExitDoor", Vector3.new(W, 0, -80), math.rad(90))

	r:Exit(Vector3.new(0, 0, -L), Vector3.new(0, 0, -1))
	return r:Finish()
end

return Room
