--!strict
-- "DEPARTURES EXPRESS" kiosks near the hangar cells that are far from the gates: a glowing floor ring
-- with a signed column; its prompt takes you to the front of the deepest terminal open to your whole party
-- (TerminalService handles the prompt). Nothing happens unless the player uses the prompt.
local Config = (require(game.ReplicatedStorage.Shared.Config) :: any).Terminals.Pads
local Pads = {}

local TEAL = Color3.fromRGB(90, 245, 218)
local INK = Color3.fromRGB(22, 30, 40)
local STEEL = Color3.fromRGB(77, 82, 86)

local function part(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material, solid: boolean?): Part
	local p = Instance.new("Part")
	p.Name, p.Size, p.CFrame, p.Color, p.Material = name, size, cf, color, material
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, solid == true, solid == true, false, solid == true
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function screen(target: BasePart, face: Enum.NormalId)
	local gui = Instance.new("SurfaceGui")
	gui.Face, gui.CanvasSize, gui.LightInfluence = face, Vector2.new(300, 200), 0
	gui.Parent = target
	local icon = Instance.new("TextLabel")
	icon.BackgroundTransparency, icon.Size = 1, UDim2.fromScale(1, 0.45)
	icon.Font, icon.TextScaled, icon.TextColor3, icon.Text = Enum.Font.FredokaOne, true, TEAL, "▲"
	icon.Parent = gui
	local text = Instance.new("TextLabel")
	text.BackgroundTransparency, text.Position, text.Size = 1, UDim2.fromScale(0.05, 0.45), UDim2.fromScale(0.9, 0.5)
	text.Font, text.TextScaled, text.TextColor3, text.Text = Enum.Font.FredokaOne, true, Color3.new(1, 1, 1), "DEPARTURES"
	text.Parent = gui
end

-- Returns each kiosk's prompt.
function Pads.Build(hangar: Model): { ProximityPrompt }
	local old = hangar:FindFirstChild("DeparturePads")
	if old then old:Destroy() end
	local folder = Instance.new("Folder")
	folder.Name = "DeparturePads"
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { hangar }
	local prompts = {}
	for i, spot in Config.Spots do
		local hit = workspace:Raycast(spot + Vector3.new(0, 6, 0), Vector3.new(0, -12, 0), params)
		local floor = if hit then hit.Position.Y else spot.Y
		local pad = Instance.new("Model")
		pad.Name = `DeparturePad_{i}`
		local at = CFrame.new(spot.X, floor, spot.Z)
		-- A glowing ring on the floor (a cylinder lies along X: turn it to stand along Y).
		local flat = CFrame.Angles(0, 0, math.pi / 2)
		local rim = part(pad, "PadRim", Vector3.new(0.12, 7, 7), at * CFrame.new(0, 0.07, 0) * flat, TEAL, Enum.Material.Neon)
		rim.Shape = Enum.PartType.Cylinder
		local base = part(pad, "PadBase", Vector3.new(0.14, 6.3, 6.3), at * CFrame.new(0, 0.08, 0) * flat, INK, Enum.Material.SmoothPlastic)
		base.Shape = Enum.PartType.Cylinder
		-- The column: a foot, a post and a four-sided lit sign on top.
		part(pad, "KioskFoot", Vector3.new(2, 0.3, 2), at * CFrame.new(0, 0.3, 0), STEEL, Enum.Material.Metal, true)
		local post = part(pad, "KioskPost", Vector3.new(0.9, 4.2, 0.9), at * CFrame.new(0, 2.4, 0), STEEL, Enum.Material.Metal, true)
		local sign = part(pad, "KioskSign", Vector3.new(3, 2, 3), at * CFrame.new(0, 5.4, 0), INK, Enum.Material.SmoothPlastic, true)
		for _, face in { Enum.NormalId.Front, Enum.NormalId.Back, Enum.NormalId.Left, Enum.NormalId.Right } do
			screen(sign, face)
		end
		part(pad, "KioskTrim", Vector3.new(3.15, 0.15, 3.15), at * CFrame.new(0, 6.45, 0), TEAL, Enum.Material.Neon)
		part(pad, "KioskTrim", Vector3.new(3.15, 0.15, 3.15), at * CFrame.new(0, 4.35, 0), TEAL, Enum.Material.Neon)
		local glow = Instance.new("PointLight")
		glow.Color, glow.Range, glow.Brightness, glow.Shadows = TEAL, 12, 0.8, false
		glow.Parent = sign
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "DeparturesExpress"
		prompt.ActionText, prompt.ObjectText = "Go to departures", "Departures Express"
		prompt.HoldDuration, prompt.MaxActivationDistance, prompt.RequiresLineOfSight = 0, 9, false
		prompt.Parent = post
		pad.PrimaryPart = post
		pad.Parent = folder
		table.insert(prompts, prompt)
	end
	folder.Parent = hangar
	return prompts
end

return Pads
