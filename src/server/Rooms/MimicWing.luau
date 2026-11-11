--!strict
-- Below: the unclaimed hold, an annex behind a DO NOT ENTER door (a dark wing, like The Cleaner's).
-- A store room, lights long dead, its pallets covered in suitcases that all look alike: same make,
-- same glow. Only one is real; by the door, low in a lit glass case, the claim sample shows its
-- colours. The others are not bags: take one and it takes you. Two batteries for the torch.
-- Built into ServerStorage/Wings at server start; WingService picks it in the baggage halls and
-- MimicService runs it. Laid out like the other wings: floor top at 0, the way in at the -Z end
-- of the return door, which stands at z = 0 facing in.
local ServerStorage = game:GetService("ServerStorage")
local Kit = require(script.Parent.RoomKit)
local P = require(script.Parent.Palette)

local Room = {}
local M = Enum.Material

function Room.Build(): Model
	local r = Kit.new("Wing_Mimic", "Wing", 1, nil, 1)
	local model = r.Model :: Model
	model:SetAttribute("Dark", true)
	model:SetAttribute("Mimic", true)
	-- A wing, not a room: the wing parts come from an existing wing.
	for _, name in { "RoomType", "MinIndex", "Weight", "HasExitDoor" } do
		model:SetAttribute(name, nil)
	end
	local source = ServerStorage:WaitForChild("Wings"):WaitForChild("Wing_A") :: Model
	;(model.PrimaryPart :: BasePart):Destroy()
	local entry = (source:FindFirstChild("Entry") :: BasePart):Clone()
	entry.Parent = model
	model.PrimaryPart = entry
	local back = (source:FindFirstChild("ReturnDoor") :: Model):Clone()
	back.Parent = model
	for _, name in { "HidingSpots" } do
		local f = Instance.new("Folder")
		f.Name = name
		f.Parent = model
	end

	local W, L, H = 16, 46, 14
	local hold = Instance.new("Folder")
	hold.Name = "Hold"
	hold.Parent = model

	local floor = r:Box(Vector3.new(-W, -1, 1.5), Vector3.new(W, 0, -L), P.Floor, M.Concrete, { Variant = "PH_DamagedConcrete" })
	floor.Name = "Floor"
	r:Box(Vector3.new(-W - 1, H, 1.5), Vector3.new(W + 1, H + 1, -L), P.Ceiling, M.Concrete, { Variant = "PH_ConcreteWall" })
	-- The wall the return door stands against.
	r:Wall(-W - 1, 1, W + 1, 1, 0, H, 1, P.Wall, M.Brick, { Variant = "PH_FactoryWall" })
	r:Wall(-W - 1, -L - 0.5, W + 1, -L - 0.5, 0, H, 1, P.Wall, M.Brick, { Variant = "PH_FactoryWall" })
	r:Wall(-W - 0.5, 1.5, -W - 0.5, -L, 0, H, 1, P.Wall, M.Brick, { Variant = "PH_FactoryWall" })
	r:Wall(W + 0.5, 1.5, W + 0.5, -L, 0, H, 1, P.Wall, M.Brick, { Variant = "PH_FactoryWall" })
	for z = -10, -40, -10 do
		r:Part(Vector3.new(1, 0.25, 6), Vector3.new(0, H - 0.3, z), Color3.fromRGB(70, 74, 74), M.SmoothPlastic, { Collide = false, Name = "DeadTube" }, r.Decor)
	end
	-- Puddles and a dripping pipe, like the other wings.
	r:Pipe(Vector3.new(-W + 0.8, H - 1, -2), Vector3.new(-W + 0.8, H - 1, -L + 1), 0.4, P.PipeA)

	-- The claim sample, low by the door in a lit glass case.
	local cx, cz = 8, -5
	r:Box(Vector3.new(cx - 2.5, 0, cz + 2), Vector3.new(cx + 2.5, 0.6, cz - 2), P.Steel, M.Metal, { Variant = "PH_MetalPlate" })
	for _, side in { -1, 1 } do
		r:Box(Vector3.new(cx + side * 2.5 - 0.1, 0.6, cz + 2), Vector3.new(cx + side * 2.5 + 0.1, 3, cz - 2), P.Glass, M.Glass, { Transparency = 0.7 })
		r:Box(Vector3.new(cx - 2.5, 0.6, cz + side * 2 - 0.1), Vector3.new(cx + 2.5, 3, cz + side * 2 + 0.1), P.Glass, M.Glass, { Transparency = 0.7 })
	end
	r:Box(Vector3.new(cx - 2.5, 3, cz + 2), Vector3.new(cx + 2.5, 3.15, cz - 2), P.Glass, M.Glass, { Transparency = 0.6 })
	local sample = r:Part(Vector3.new(0.5, 0.5, 0.5), Vector3.new(cx, 0.85, cz), P.Dark, M.SmoothPlastic, { Collide = false, Transparency = 1, Name = "SampleSpot" }, hold)
	sample:SetAttribute("Sample", true)
	r:Glow(Vector3.new(cx, 2.8, cz), Color3.fromRGB(120, 255, 150), 1.2, 8, Vector3.new(0.3, 0.1, 0.3))
	r:Sign(Vector3.new(cx, 4.6, cz - 2.2), Vector3.new(0, 0, -1), Vector2.new(6, 1.6), "CLAIM ONLY YOUR BAG\nTHE OTHERS ARE NOT BAGS", P.Hazard, P.Dark)

	-- Pallets in the dark, bag slots on them, well apart so one prompt shows at a time.
	local pallets = {
		Vector3.new(-9, 0, -12), Vector3.new(5, 0, -15), Vector3.new(-6, 0, -24),
		Vector3.new(9, 0, -27), Vector3.new(-10, 0, -36), Vector3.new(4, 0, -39),
	}
	local slot = 0
	for _, at in pallets do
		r:Box(at + Vector3.new(-3, 0, -2), at + Vector3.new(3, 0.5, 2), P.Crate, M.WoodPlanks, { Name = "Pallet" })
		for _, dx in { -1.8, 1.8 } do
			slot += 1
			local s = r:Part(Vector3.new(0.4, 0.4, 0.4), at + Vector3.new(dx, 0.7, 0), P.Dark, M.SmoothPlastic, { Collide = false, Transparency = 1, Name = "BagSlot" }, hold)
			s:SetAttribute("Slot", slot)
			s:SetAttribute("Yaw", (slot * 37) % 360)
		end
	end
	for k = 0, 9 do
		r:Part(Vector3.new(0.6, 0.03, 0.35), CFrame.new(-12 + (k * 7.3) % 24, 0.02, -8 - (k * 11.3) % 34) * CFrame.Angles(0, k, 0), P.SignText, M.SmoothPlastic, { Collide = false }, r.Decor)
	end

	-- Two batteries (wing items: Kind = Battery), the master key spot, a bench, path points.
	r:Box(Vector3.new(-15, 0, -19), Vector3.new(-12.5, 2.4, -21.5), P.Crate, M.WoodPlanks, {})
	r:Spawn("Item_1", Vector3.new(-13.75, 2.4 + 1.2, -20.25), 0, { Kind = "Battery" })
	r:Box(Vector3.new(12.5, 0, -40), Vector3.new(15, 2.4, -42.5), P.Crate, M.WoodPlanks, {})
	r:Spawn("Item_2", Vector3.new(13.75, 2.4 + 1.2, -41.25), 0, { Kind = "Battery" })
	r:Box(Vector3.new(W - 2.4, 0, -44), Vector3.new(W - 0.6, 7, -45.8), P.Locker, M.Metal, { Variant = "PH_BluePlate" })
	r:Spawn("MasterKey", Vector3.new(W - 1.5, 0.05, -44.9))
	-- Unused by this wing (it has no single prize bag) but every wing carries one.
	r:Spawn("Suitcase", Vector3.new(0, 0.05, -44))
	r:Seat(CFrame.new(-W + 1.8, 0, -6) * CFrame.Angles(0, math.rad(-90), 0), P.Seat, M.Fabric)
	for i, z in { -8, -20, -32, -44 } do
		r:Spawn(`Path_{i}`, Vector3.new(0, 0, z))
	end

	-- The kit puts points relative to a room entrance (y 6, z 0); a wing's are relative to its pivot.
	local pivot = model:GetPivot()
	for _, a in r.Spawns:GetChildren() do
		if a:IsA("Attachment") then
			a.CFrame = pivot:ToObjectSpace(CFrame.new(0, 6, 0) * a.CFrame)
		end
	end

	-- Into the wings folder, replacing an older build.
	local wings = ServerStorage:WaitForChild("Wings") :: Folder
	local old = wings:FindFirstChild(model.Name)
	if old then
		old:Destroy()
	end
	model.Parent = wings
	return model
end

return Room
