--!strict
-- The marked half-disc is on the customer side of a counter, in its local -Z direction.
local Zone = {}
Zone.Radius = 8
Zone.FrontGap = 0.45
Zone.ExitMargin = 0.75

function Zone.Frame(counter: BasePart): CFrame
	return counter.CFrame * CFrame.new(0, -counter.Size.Y / 2, -counter.Size.Z / 2 - Zone.FrontGap)
end

function Zone.Contains(counter: BasePart, position: Vector3, margin: number?): boolean
	local p = Zone.Frame(counter):PointToObjectSpace(position)
	local extra = margin or 0
	return math.abs(p.Y) < 6 and p.Z <= extra and p.X * p.X + p.Z * p.Z <= (Zone.Radius + extra) ^ 2
end

return Zone
