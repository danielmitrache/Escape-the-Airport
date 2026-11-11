--!strict
-- Airport self-service kiosks, beside each holding cell's entrance.
local Stations = {}
local INK = Color3.fromRGB(20, 32, 45)
local STEEL = Color3.fromRGB(81, 101, 113)
local CYAN = Color3.fromRGB(69, 215, 237)
local GOLD = Color3.fromRGB(255, 194, 67)

function Stations.Build(cell: Model)
	if cell:FindFirstChild("UpgradeStation") or not cell.PrimaryPart then return end
	local model = Instance.new("Model")
	model.Name = "UpgradeStation"
	-- The ten-stud entrance stays clear; the kiosk stands beside the front railing.
	local origin = cell.PrimaryPart.CFrame * CFrame.new(9, 0.2, -18.8)
	local function part(name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?): BasePart
		local p = Instance.new("Part")
		p.Name, p.Size, p.CFrame, p.Color = name, size, origin * cf, color
		p.Material, p.Anchored = material or Enum.Material.Metal, true
		p.CanCollide, p.CanTouch = false, false
		p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		p.Parent = model
		return p
	end
	part("Foot", Vector3.new(3.5, 0.25, 2.7), CFrame.new(0, 0.125, 0), STEEL)
	part("Plinth", Vector3.new(2.8, 0.3, 2.1), CFrame.new(0, 0.4, 0), INK)
	part("Pedestal", Vector3.new(1.9, 3, 1.35), CFrame.new(0, 1.95, 0.15), STEEL)
	part("FrontInset", Vector3.new(1.45, 2.4, 0.08), CFrame.new(0, 1.85, -0.57), INK)
	for _, x in {-0.66, 0.66} do
		part("StatusStrip", Vector3.new(0.06, 1.9, 0.07), CFrame.new(x, 1.85, -0.64), CYAN, Enum.Material.Neon)
	end
	local screenCF = CFrame.new(0, 4.25, 0) * CFrame.Angles(math.rad(12), 0, 0)
	part("ScreenHousing", Vector3.new(4.2, 2.9, 0.55), screenCF, INK)
	part("UpperTrim", Vector3.new(4.3, 0.12, 0.68), screenCF * CFrame.new(0, 1.48, 0), GOLD)
	local screen = part("Screen", Vector3.new(3.85, 2.48, 0.07), screenCF * CFrame.new(0, 0.03, -0.32), Color3.fromRGB(15, 36, 53), Enum.Material.SmoothPlastic)
	model.PrimaryPart = screen
	local surface = Instance.new("SurfaceGui")
	surface.Name, surface.Face, surface.SizingMode, surface.PixelsPerStud = "Display", Enum.NormalId.Front, Enum.SurfaceGuiSizingMode.PixelsPerStud, 100
	surface.LightInfluence, surface.Brightness, surface.Parent = 0, 1.4, screen
	local function label(name: string, text: string, y: number, height: number, color: Color3): TextLabel
		local t = Instance.new("TextLabel")
		t.Name, t.Text, t.Font = name, text, Enum.Font.GothamBold
		t.Position, t.Size = UDim2.new(0, 12, 0, y), UDim2.new(1, -24, 0, height)
		t.BackgroundTransparency, t.TextColor3, t.TextScaled = 1, color, true
		t.Parent = surface
		return t
	end
	label("Heading", "BASE UPGRADES", 13, 37, GOLD)
	local owner = label("Owner", "", 57, 23, CYAN)
	label("Ghosts", "GHOST SPACES   +2", 98, 25, Color3.fromRGB(197, 159, 255))
	label("Hatchers", "INCUBATORS      +1", 134, 25, CYAN)
	label("Rack", "RACK SPACES     +2", 170, 25, Color3.fromRGB(255, 172, 129))
	local status = label("Status", "", 211, 22, Color3.fromRGB(150, 230, 174))
	part("Scanner", Vector3.new(1, 0.16, 0.13), CFrame.new(0, 0.93, -0.65), CYAN, Enum.Material.Neon)
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name, prompt.ActionText, prompt.ObjectText = "BaseUpgradePrompt", "Upgrade Base", "Your Base"
	prompt.HoldDuration, prompt.MaxActivationDistance, prompt.RequiresLineOfSight = 0.2, 10, false
	prompt.Parent = screen
	local function update()
		owner.Text = string.upper((cell:GetAttribute("OwnerName") :: string?) or "UNASSIGNED")
		status.Text = if cell:GetAttribute("OwnerUserId") then "PAY WITH MILES" else "AWAITING OWNER"
	end
	cell:GetAttributeChangedSignal("OwnerName"):Connect(update)
	cell:GetAttributeChangedSignal("OwnerUserId"):Connect(update)
	update()
	model.Parent = cell
end
return Stations
