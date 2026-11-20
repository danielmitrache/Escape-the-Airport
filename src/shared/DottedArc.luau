--!strict
-- Floor marks sit clear of the sampled floor, with a gap between every dot.
local Arc = {}

function Arc.Build(parent: Instance, name: string, frame: CFrame, radiusX: number, radiusZ: number, color: Color3, hangar: Model, hidden: boolean?): Model
	local marks = Instance.new("Model")
	marks.Name = name
	local ray = RaycastParams.new()
	ray.FilterType = Enum.RaycastFilterType.Include
	ray.FilterDescendantsInstances = { hangar }
	for i = 0, 24 do
		local angle = math.pi * i / 24
		local point = (frame * CFrame.new(math.cos(angle) * radiusX, 0, -math.sin(angle) * radiusZ)).Position
		local floor = workspace:Raycast(point + Vector3.new(0, 1, 0), Vector3.new(0, -4, 0), ray)
		assert(floor and floor.Normal.Y > 0.95, `No flat floor for {parent.Name}/{name} marker {i}`)
		local dot = Instance.new("Part")
		dot.Name = `Dot_{i + 1}`
		dot.Shape, dot.Size = Enum.PartType.Cylinder, Vector3.new(0.04, 0.38, 0.38)
		dot.CFrame = CFrame.new(point.X, floor.Position.Y + 0.08, point.Z) * CFrame.Angles(0, 0, math.pi / 2)
		dot.Anchored, dot.CanCollide, dot.CanTouch, dot.CanQuery = true, false, false, false
		dot.CastShadow, dot.Material, dot.Color = false, Enum.Material.Neon, color
		dot.Transparency = if hidden then 1 else 0
		dot.Parent = marks
	end
	marks.Parent = parent
	return marks
end

return Arc
