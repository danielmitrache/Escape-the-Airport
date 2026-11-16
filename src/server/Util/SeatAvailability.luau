--!strict
-- Complete sparse seating inside the selected room; room probabilities do not depend on seats.
local Availability = {}

function Availability.Count(room: Model): number
	local count = 0
	for _, part in room:GetDescendants() do
		if part:IsA("Seat") and not part.Disabled and part.CanQuery then
			count += 1
		end
	end
	return count
end


-- Authored floor positions, measured clear of furniture, spawn points and door swings.
-- X/Z are relative to Entrance; every bench faces into the room from its side wall.
local SPOTS = {
	FoodCourt = { x = -34, z = -32, yaw = -math.pi / 2 },
	DutyFree = { x = -28, z = -69, yaw = -math.pi / 2 },
	FirstAidStation = { x = -22, z = -21, yaw = -math.pi / 2 },
	StairThree = { x = 16, z = -27, yaw = math.pi / 2 },
	ServicePassage = { x = -4.8, z = -9, yaw = -math.pi / 2 },
}

local function piece(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, metal: boolean): Part
	local part = Instance.new("Part")
	part.Name, part.Anchored = name, true
	part.Size, part.CFrame, part.Color = size, cf, color
	part.Material = if metal then Enum.Material.Metal else Enum.Material.Fabric
	part.CanCollide, part.CanTouch = false, false
	part.TopSurface, part.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

function Availability.EnsureMinimum(room: Model, minimum: number)
	local missing = minimum - Availability.Count(room)
	if missing <= 0 then return end
	local spot = SPOTS[room.Name]
	assert(spot, `{room.Name}: missing an authored seating position`)
	local entrance = assert(room.PrimaryPart)
	local base = entrance.CFrame * CFrame.new(spot.x, -entrance.Size.Y / 2, spot.z) * CFrame.Angles(0, spot.yaw, 0)
	local bench = Instance.new("Model")
	bench.Name = "SupplementalSeating"
	local fabric, metal = Color3.fromRGB(62, 70, 75), Color3.fromRGB(40, 43, 47)
	for i = 1, missing do
		local cf = base * CFrame.new((i - (missing + 1) / 2) * 2.6, 0, 0)
		local seat = Instance.new("Seat")
		seat.Name, seat.Anchored = "Seat", true
		seat.Size, seat.CFrame = Vector3.new(2.2, 0.5, 2.2), cf * CFrame.new(0, 1.35, 0)
		seat.Color, seat.Material = fabric, Enum.Material.Fabric
		seat.CanTouch, seat.CanQuery = false, true
		seat.TopSurface, seat.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		seat.Parent = bench
		piece(bench, "Backrest", Vector3.new(2.2, 2.4, 0.3), cf * CFrame.new(0, 2.6, 1), fabric, false)
		for _, x in { -0.9, 0.9 } do
			for _, z in { -0.8, 0.8 } do
				piece(bench, "Leg", Vector3.new(0.25, 1.1, 0.25), cf * CFrame.new(x, 0.55, z), metal, true)
			end
		end
	end
	bench.Parent = assert(room:FindFirstChild("Seats"))
end

return Availability
