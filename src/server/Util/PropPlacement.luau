--!strict
-- Randomly rotated clutter must stay on its room's floor. A protruding cone can
-- otherwise reject every following room after a turn and leave the gate shut.
local Placement = {}
local WALKABLE: {[string]: boolean} = {
	Floor = true, Landing = true, ViewingDeck = true, ObservationDeck = true,
	XRayBridge = true, Walkway = true, GratedCrossing = true,
}

function Placement.Fits(room: Model, prop: Model): boolean
	local floors: {BasePart} = {}
	for _, p in room:GetDescendants() do
		if p:IsA("BasePart") and WALKABLE[p.Name] and p.CanCollide and p.CFrame.UpVector.Y > 0.99 then
			table.insert(floors, p)
		end
	end
	local frame, size = prop:GetBoundingBox()
	local bottom = frame.Position.Y - (math.abs(frame.RightVector.Y) * size.X
		+ math.abs(frame.UpVector.Y) * size.Y + math.abs(frame.ZVector.Y) * size.Z) / 2
	for _, x in {-1, 1} do
		for _, y in {-1, 1} do
			for _, z in {-1, 1} do
				local corner = frame * Vector3.new(x * size.X / 2, y * size.Y / 2, z * size.Z / 2)
				corner = Vector3.new(corner.X, bottom, corner.Z)
				local supported = false
				for _, floor in floors do
					local p = floor.CFrame:PointToObjectSpace(corner)
					local height = p.Y - floor.Size.Y / 2
					if math.abs(p.X) <= floor.Size.X / 2 - 0.25 and math.abs(p.Z) <= floor.Size.Z / 2 - 0.25
						and height >= -0.35 and height <= 0.75 then
						supported = true
						break
					end
				end
				if not supported then return false end
			end
		end
	end
	return true
end

return Placement
