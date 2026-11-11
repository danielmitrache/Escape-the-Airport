--!strict
-- Below: the unclaimed hold. A dark store room, lights long dead, its pallets covered in suitcases
-- that all look alike: same make, same glow. Only one is real. By the door, low in a lit glass case,
-- the claim sample shows what it looks like. The others are not bags: take one and it takes you.
-- Two batteries lie about for the torch you will need. MimicService runs it; this builds the room.
local Kit = require(script.Parent.RoomKit)
local P = require(script.Parent.Palette)

local Room = {}
local M = Enum.Material

function Room.Build(): Model
	local r = Kit.new("MimicHold", "Mimic", 13, 25, 3)
	r.Model:SetAttribute("Districts", "2")
	r.Model:SetAttribute("Unique", true)
	r.Model:SetAttribute("HasExitDoor", false)
	r.Model:SetAttribute("Mimic", true)
	r.Model:SetAttribute("OwnLights", true)
	-- Dark from the start: no lights to cut.
	r.Model:SetAttribute("Dark", true)
	local W, L, H = 17, 50, 14
	local hold = Instance.new("Folder")
	hold.Name = "Hold"
	hold.Parent = r.Model

	r:Box(Vector3.new(-W, -1, 0), Vector3.new(W, 0, -L), P.Floor, M.Concrete, { Variant = "PH_DamagedConcrete" })
	r:Box(Vector3.new(-W - 1, H, 0), Vector3.new(W + 1, H + 1, -L), P.Ceiling, M.Concrete, { Variant = "PH_ConcreteWall" })
	r:Wall(-W - 1, -0.5, W + 1, -0.5, 0, H, 1, P.Wall, M.Brick, { Variant = "PH_FactoryWall" }, { { W + 1, 12, 12 } })
	r:Wall(-W - 1, -L + 0.5, W + 1, -L + 0.5, 0, H, 1, P.Wall, M.Brick, { Variant = "PH_FactoryWall" }, { { W + 1, 12, 12 } })
	r:Wall(-W - 0.5, 0, -W - 0.5, -L, 0, H, 1, P.Wall, M.Brick, { Variant = "PH_FactoryWall" })
	r:Wall(W + 0.5, 0, W + 0.5, -L, 0, H, 1, P.Wall, M.Brick, { Variant = "PH_FactoryWall" })
	-- Dead tubes overhead: the light here went long ago.
	for z = -10, -40, -10 do
		r:Part(Vector3.new(1, 0.25, 6), Vector3.new(0, H - 0.3, z), Color3.fromRGB(70, 74, 74), M.SmoothPlastic, { Collide = false, Name = "DeadTube" }, r.Decor)
	end

	-- The claim sample by the door: a low glass case on the floor, lit green from inside.
	r:Box(Vector3.new(8, 0, -2), Vector3.new(13, 0.6, -6), P.Steel, M.Metal, { Variant = "PH_MetalPlate" })
	for _, x in { 8.1, 12.9 } do
		r:Box(Vector3.new(x - 0.1, 0.6, -2), Vector3.new(x + 0.1, 3, -6), P.Glass, M.Glass, { Transparency = 0.7 })
	end
	r:Box(Vector3.new(8, 0.6, -5.9), Vector3.new(13, 3, -6.1), P.Glass, M.Glass, { Transparency = 0.7 })
	r:Box(Vector3.new(8, 0.6, -1.9), Vector3.new(13, 3, -2.1), P.Glass, M.Glass, { Transparency = 0.7 })
	r:Box(Vector3.new(8, 3, -2), Vector3.new(13, 3.15, -6), P.Glass, M.Glass, { Transparency = 0.6 })
	local sample = r:Part(Vector3.new(0.5, 0.5, 0.5), Vector3.new(10.5, 0.6, -4), P.Dark, M.SmoothPlastic, { Collide = false, Transparency = 1, Name = "SampleSpot" }, hold)
	sample:SetAttribute("Sample", true)
	r:Glow(Vector3.new(10.5, 2.8, -4), Color3.fromRGB(120, 255, 150), 1.2, 8, Vector3.new(0.3, 0.1, 0.3))
	r:Sign(Vector3.new(10.5, 4.6, -1.15), Vector3.new(0, 0, -1), Vector2.new(6, 1.6), "CLAIM ONLY YOUR BAG\nTHE OTHERS ARE NOT BAGS", P.Hazard, P.Dark)

	-- Pallets in the dark, bag slots on them: MimicService puts the real bag on one, mimics on the rest.
	local pallets = {
		Vector3.new(-10, 0, -14), Vector3.new(4, 0, -16), Vector3.new(-6, 0, -26),
		Vector3.new(9, 0, -29), Vector3.new(-11, 0, -38), Vector3.new(3, 0, -40),
	}
	local slot = 0
	for _, at in pallets do
		r:Box(at + Vector3.new(-3, 0, -2), at + Vector3.new(3, 0.5, 2), P.Crate, M.WoodPlanks, { Name = "Pallet" })
		for _, dx in { -1.6, 1.6 } do
			slot += 1
			local s = r:Part(Vector3.new(0.4, 0.4, 0.4), at + Vector3.new(dx, 0.5, 0), P.Dark, M.SmoothPlastic, { Collide = false, Transparency = 1, Name = "BagSlot" }, hold)
			s:SetAttribute("Slot", slot)
			s:SetAttribute("Yaw", (slot * 37) % 360)
		end
	end
	-- Old tags and straps scattered on the floor between the pallets.
	for k = 0, 9 do
		r:Part(Vector3.new(0.6, 0.03, 0.35), CFrame.new(-12 + (k * 7.3) % 24, 0.02, -10 - (k * 11.3) % 34) * CFrame.Angles(0, k, 0), P.SignText, M.SmoothPlastic, { Collide = false }, r.Decor)
	end

	-- Two batteries, always (ItemService: Battery_* points), and a bench, a locker with the card spot.
	r:Box(Vector3.new(-16, 0, -20), Vector3.new(-13.5, 2.4, -22.5), P.Crate, M.WoodPlanks, {})
	r:Spawn("Battery_1", Vector3.new(-14.75, 2.4 + 1.2, -21.25))
	r:Box(Vector3.new(13.5, 0, -42), Vector3.new(16, 2.4, -44.5), P.Crate, M.WoodPlanks, {})
	r:Spawn("Battery_2", Vector3.new(14.75, 2.4 + 1.2, -43.25))
	r:Seat(CFrame.new(-W + 1.8, 0, -8) * CFrame.Angles(0, math.rad(-90), 0), P.Seat, M.Fabric)
	r:Seat(CFrame.new(-W + 1.8, 0, -10.5) * CFrame.Angles(0, math.rad(-90), 0), P.Seat, M.Fabric)
	r:Box(Vector3.new(W - 2.4, 0, -46), Vector3.new(W - 0.6, 7, -48), P.Locker, M.Metal, { Variant = "PH_BluePlate" })
	r:Hidden("Item_1", Vector3.new(W - 1.5, 0.4, -47))
	r:Spawn("Entity_1", Vector3.new(0, 0, -45))
	r:Spawn("Prop_Pizza_1", Vector3.new(-8, 0, -46))

	r:Exit(Vector3.new(0, 0, -L), Vector3.new(0, 0, -1))
	return r:Finish()
end

return Room
