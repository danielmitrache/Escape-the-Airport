--!strict
-- Extraction and detour doors share wall space, regardless of callback order.
local Placement = {}

local function intersects(frame: CFrame, cf: CFrame, size: Vector3): boolean
	local low, high = Vector3.one * math.huge, -Vector3.one * math.huge
	for _, x in {-1, 1} do
		for _, y in {-1, 1} do
			for _, z in {-1, 1} do
				local p = frame:PointToObjectSpace(cf * (size * Vector3.new(x, y, z) / 2))
				low, high = low:Min(p), high:Max(p)
			end
		end
	end
	-- Include the sign above the door and room for someone using its prompt.
	return low.X < 4.9 and high.X > -4.9 and low.Y < 12.5 and high.Y > -0.2
		and low.Z < 0.3 and high.Z > -5.5
end

function Placement.Available(room: Model, point: Attachment, reserveExit: boolean?): boolean
	local frame = point.WorldCFrame
	for _, name in {"Door", "ExitDoor", "WingDoor"} do
		local door = room:FindFirstChild(name)
		if door and door:IsA("Model") then
			local cf, size = door:GetBoundingBox()
			if intersects(frame, cf, size + Vector3.new(1, 0.4, 1)) then return false end
		end
	end
	local entrance = room:FindFirstChild("Entrance")
	if entrance and entrance:IsA("BasePart") and intersects(frame, entrance.CFrame, entrance.Size + Vector3.new(1, 0, 6)) then
		return false
	end
	if reserveExit and room:GetAttribute("HasExitDoor") == true then
		local spawns = room:FindFirstChild("Spawns")
		local exit = spawns and spawns:FindFirstChild("ExitDoor")
		if exit and exit:IsA("Attachment") and exit ~= point
			and intersects(frame, exit.WorldCFrame * CFrame.new(0, 6, -2.5), Vector3.new(9.8, 12.4, 6)) then
			return false
		end
	end
	return true
end

function Placement.Points(room: Model, prefix: string, reserveExit: boolean?): {Attachment}
	local points: {Attachment} = {}
	local spawns = room:FindFirstChild("Spawns")
	if spawns then
		for _, point in spawns:GetChildren() do
			if point:IsA("Attachment") and string.match(point.Name, `^{prefix}%d*$`)
				and Placement.Available(room, point, reserveExit) then
				table.insert(points, point)
			end
		end
	end
	table.sort(points, function(a, b) return a.Name < b.Name end)
	return points
end

return Placement
