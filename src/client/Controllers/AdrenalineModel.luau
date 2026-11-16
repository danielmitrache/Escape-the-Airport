--!strict
-- Closed ribbed auto-injector capsule; no exposed needle or syringe parts.
local Model = {}

function Model.Build(): Model
	local model = Instance.new("Model")
	model.Name = "Adrenaline"
	local function cylinder(name: string, length: number, diameter: number, y: number, color: Color3): Part
		local part = Instance.new("Part")
		part.Name, part.Shape = name, Enum.PartType.Cylinder
		part.Size = Vector3.new(length, diameter, diameter)
		part.CFrame = CFrame.new(0, y, 0) * CFrame.Angles(0, 0, math.pi / 2)
		part.Color, part.Material = color, Enum.Material.SmoothPlastic
		part.Anchored, part.CanCollide, part.CanTouch, part.CanQuery, part.CastShadow = true, false, false, false, false
		part.Parent = model
		return part
	end
	cylinder("Body", 1.65, 0.54, 0, Color3.fromRGB(74, 77, 66))
	for _, y in {-0.65, -0.15, 0.35} do
		cylinder("GripRing", 0.14, 0.70, y, Color3.fromRGB(102, 105, 89))
	end
	cylinder("ClosedCap", 0.35, 0.59, 0.92, Color3.fromRGB(122, 125, 106))
	cylinder("ActivationEnd", 0.20, 0.57, -0.88, Color3.fromRGB(32, 33, 31))
	local handle = Instance.new("Part")
	handle.Name, handle.Size, handle.Transparency = "Handle", Vector3.new(0.1, 0.1, 0.1), 1
	handle.Anchored, handle.CanCollide, handle.CanQuery, handle.CanTouch = true, false, false, false
	handle.Parent = model
	model.PrimaryPart = handle
	model:PivotTo(CFrame.identity)
	return model
end

return Model
