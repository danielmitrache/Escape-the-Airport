--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Icons = require(ReplicatedStorage.Shared.UIAssets)
local MilesHud = {}

function MilesHud.Build(gui: ScreenGui, label: TextLabel)
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	local wallet = Instance.new("Frame")
	wallet.Name = "Wallet"
	wallet.Position = UDim2.fromOffset(16, 16)
	wallet.Size = UDim2.fromOffset(280, 78)
	wallet.BackgroundColor3 = Color3.fromRGB(17, 21, 30)
	wallet.BackgroundTransparency = 1
	wallet.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.14, 0)
	corner.Parent = wallet
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(5, 7, 11)
	stroke.Thickness = 3
	stroke.Transparency = 1
	stroke.Parent = wallet
	-- The cash icon on its own, no button background behind it.
	local plane = Instance.new("ImageLabel")
	plane.Name = "Plane"
	plane.Image = Icons.Miles
	plane.BackgroundTransparency = 1
	plane.ScaleType = Enum.ScaleType.Fit
	plane.Size = UDim2.fromOffset(78, 78)
	plane.Position = UDim2.fromOffset(0, 0)
	plane.Parent = wallet
	game:GetService("CollectionService"):RemoveTag(label, "HudChip")
	label.Parent = wallet
	-- Vertically centred on the icon.
	label.AnchorPoint = Vector2.new(0, 0.5)
	label.Position = UDim2.fromOffset(90, 39)
	label.Size = UDim2.fromOffset(186, 48)
	label.TextYAlignment = Enum.TextYAlignment.Center
	label.BackgroundTransparency = 1
	label.TextColor3 = Color3.fromRGB(115, 239, 80)
	label.Font = Enum.Font.FredokaOne
	label.TextSize = 42
	label.TextScaled = true
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextStrokeTransparency = 1
	for _, child in label:GetChildren() do
		if child:IsA("UIPadding") or child:IsA("UIStroke") or child:IsA("UISizeConstraint") or child:IsA("UITextSizeConstraint") then child:Destroy() end
	end
	local textStroke = Instance.new("UIStroke")
	textStroke.Color = Color3.fromRGB(5, 7, 11)
	textStroke.Thickness = 2
	textStroke.Parent = label
	local textLimit = Instance.new("UITextSizeConstraint")
	textLimit.MinTextSize = 26
	textLimit.MaxTextSize = 42
	textLimit.Parent = label
	local caption = Instance.new("TextLabel")
	caption.Name = "Currency"
	caption.Position = UDim2.fromOffset(92, 7)
	caption.Size = UDim2.fromOffset(150, 18)
	caption.BackgroundTransparency = 1
	caption.Font = Enum.Font.FredokaOne
	caption.TextColor3 = Color3.fromRGB(240, 240, 230)
	caption.TextSize = 14
	caption.TextXAlignment = Enum.TextXAlignment.Left
	caption.Text = ""
	caption.Visible = false
	caption.Parent = wallet
	local scale = Instance.new("UIScale")
	scale.Parent = wallet
	local function fit()
		local compact = gui.AbsoluteSize.Y < 560 or gui.AbsoluteSize.X < 800
		scale.Scale = math.min(if compact then 0.65 else 1, math.max(1, gui.AbsoluteSize.X - 32) / 280)
		wallet.Position = UDim2.fromOffset(if compact then 10 else 16, if compact then 10 else 16)
		plane.Size = UDim2.fromOffset(if compact then 54 else 78, if compact then 54 else 78)
		plane.Position = UDim2.fromOffset(0, if compact then 12 else 0)
		label.Position = UDim2.fromOffset(if compact then 66 else 90, 39)
		caption.Position = UDim2.fromOffset(if compact then 68 else 92, 7)
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	fit()
end

return MilesHud
