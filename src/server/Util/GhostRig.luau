--!strict
-- Deterministic blocky R15 proportions. One uniform Model:ScaleTo after dressing;
-- no avatar-description scales, dynamic heads, layered meshes or duplicated skin shells.
local Rig = {}

function Rig.Part(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?, transparency: number?): Part
	local p = Instance.new("Part")
	p.Name, p.Size, p.CFrame, p.Color = name, size, cf, color
	p.Material, p.Transparency = material or Enum.Material.SmoothPlastic, transparency or 0
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.CanCollide, p.CanTouch, p.CanQuery, p.CastShadow, p.Massless = false, false, false, false, true
	p.Parent = parent
	return p
end

function Rig.Weld(body: BasePart, part: BasePart)
	local weld = Instance.new("WeldConstraint")
	weld.Part0, weld.Part1, weld.Parent = body, part, part
end

local function attachment(part: BasePart, name: string, position: Vector3)
	local a = Instance.new("Attachment")
	a.Name, a.Position, a.Parent = name, position, part
end

function Rig.Build(color: Color3, glow: Color3, rank: number, ghostType: string): Model
	local model = Instance.new("Model")
	local parts: { [string]: BasePart } = {}
	local specs = {
		{ "HumanoidRootPart", Vector3.new(2, 2, 1), Vector3.zero },
		{ "LowerTorso", Vector3.new(1.74, 0.70, 0.92), Vector3.new(0, -0.42, 0) },
		{ "UpperTorso", Vector3.new(2, 1.3, 1), Vector3.new(0, 0.60, 0) },
		{ "Head", Vector3.new(1.28, 1.18, 1.28), Vector3.new(0, 1.95, 0) },
	}
	for _, side in { { "Left", -1 }, { "Right", 1 } } do
		local name, x = side[1] :: string, side[2] :: number
		table.insert(specs, { name .. "UpperArm", Vector3.new(0.68, 0.98, 0.88), Vector3.new(x * 1.40, 0.71, 0) })
		table.insert(specs, { name .. "LowerArm", Vector3.new(0.64, 0.74, 0.80), Vector3.new(x * 1.40, -0.12, 0) })
		table.insert(specs, { name .. "Hand", Vector3.new(0.63, 0.42, 0.76), Vector3.new(x * 1.40, -0.73, -0.02) })
		table.insert(specs, { name .. "UpperLeg", Vector3.new(0.76, 0.84, 0.84), Vector3.new(x * 0.46, -1.23, 0) })
		table.insert(specs, { name .. "LowerLeg", Vector3.new(0.72, 0.80, 0.78), Vector3.new(x * 0.46, -2.08, 0) })
		table.insert(specs, { name .. "Foot", Vector3.new(0.76, 0.38, 1.06), Vector3.new(x * 0.46, -2.70, -0.16) })
	end
	for _, spec in specs do
		local name = spec[1] :: string
		local p = Rig.Part(model, name, spec[2] :: Vector3, CFrame.new(spec[3] :: Vector3), color, nil, 0.22)
		p.Anchored = name == "HumanoidRootPart"
		if name == "Head" or name == "HumanoidRootPart" then p.Transparency = 1 end
		parts[name] = p
	end
	local function joint(name: string, from: string, to: string, origin: Vector3)
		local motor = Instance.new("Motor6D")
		motor.Name, motor.Part0, motor.Part1 = name, parts[from], parts[to]
		motor.C0 = parts[from].CFrame:ToObjectSpace(CFrame.new(origin))
		motor.C1 = parts[to].CFrame:ToObjectSpace(CFrame.new(origin))
		motor.Parent = parts[to]
	end
	joint("Root", "HumanoidRootPart", "LowerTorso", Vector3.new(0, -0.42, 0))
	joint("Waist", "LowerTorso", "UpperTorso", Vector3.new(0, -0.045, 0))
	joint("Neck", "UpperTorso", "Head", Vector3.new(0, 1.30, 0))
	for _, side in { { "Left", -1 }, { "Right", 1 } } do
		local name, x = side[1] :: string, side[2] :: number
		joint(name .. "Shoulder", "UpperTorso", name .. "UpperArm", Vector3.new(x * 1.05, 1.14, 0))
		joint(name .. "Elbow", name .. "UpperArm", name .. "LowerArm", Vector3.new(x * 1.40, 0.255, 0))
		joint(name .. "Wrist", name .. "LowerArm", name .. "Hand", Vector3.new(x * 1.40, -0.505, -0.02))
		joint(name .. "Hip", "LowerTorso", name .. "UpperLeg", Vector3.new(x * 0.46, -0.795, 0))
		joint(name .. "Knee", name .. "UpperLeg", name .. "LowerLeg", Vector3.new(x * 0.46, -1.665, 0))
		joint(name .. "Ankle", name .. "LowerLeg", name .. "Foot", Vector3.new(x * 0.46, -2.495, -0.08))
		attachment(parts[name .. "Hand"], name .. "GripAttachment", Vector3.zero)
		attachment(parts[name .. "UpperArm"], name .. "ShoulderAttachment", Vector3.new(0, 0.49, 0))
	end
	attachment(parts.Head, "HatAttachment", Vector3.new(0, 0.59, 0))
	attachment(parts.Head, "FaceFrontAttachment", Vector3.new(0, 0, -0.64))
	attachment(parts.Head, "FaceCenterAttachment", Vector3.zero)
	attachment(parts.UpperTorso, "NeckAttachment", Vector3.new(0, 0.65, 0))
	attachment(parts.UpperTorso, "BodyFrontAttachment", Vector3.new(0, 0, -0.5))
	attachment(parts.UpperTorso, "BodyBackAttachment", Vector3.new(0, 0, 0.5))
	-- A single native cylinder with its axis vertical. No SpecialMesh scaling can enlarge this twice.
	local head = Rig.Part(model, "GhostHead", Vector3.new(1.18, 1.28, 1.28),
		parts.Head.CFrame * CFrame.Angles(0, 0, math.pi / 2), color, nil, 0.18)
	head.Shape = Enum.PartType.Cylinder
	Rig.Weld(parts.Head, head)
	local face = Instance.new("Folder")
	face.Name, face.Parent = "Face", model
	for _, side in { -1, 1 } do
		local eye = Rig.Part(face, if side < 0 then "LeftEye" else "RightEye", Vector3.new(0.13, if ghostType == "Still Waiting" then 0.08 else 0.19, 0.075),
			parts.Head.CFrame * CFrame.new(side * 0.23, 0.12, -0.65), if rank >= 3 then glow:Lerp(Color3.new(1, 1, 1), 0.5) else Color3.fromRGB(24, 29, 52),
			if rank >= 3 then Enum.Material.Neon else Enum.Material.SmoothPlastic)
		eye.Shape = Enum.PartType.Ball
		Rig.Weld(parts.Head, eye)
	end
	local mouth = Rig.Part(face, "Smile", Vector3.new(0.24, 0.055, 0.05), parts.Head.CFrame * CFrame.new(0, -0.20, -0.65), Color3.fromRGB(34, 38, 64))
	Rig.Weld(parts.Head, mouth)
	for _, side in { -1, 1 } do
		local corner = Rig.Part(face, "SmileCorner", Vector3.new(0.06, 0.09, 0.05), parts.Head.CFrame * CFrame.new(side * 0.14, -0.16, -0.65), Color3.fromRGB(34, 38, 64))
		Rig.Weld(parts.Head, corner)
	end
	local humanoid = Instance.new("Humanoid")
	humanoid.RigType, humanoid.AutomaticScalingEnabled = Enum.HumanoidRigType.R15, false
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	humanoid.RequiresNeck, humanoid.EvaluateStateMachine, humanoid.HipHeight = false, false, 1.89
	humanoid.Parent = model
	model.PrimaryPart = parts.HumanoidRootPart
	model:SetAttribute("GhostVisualVersion", 2)
	return model
end

return Rig
