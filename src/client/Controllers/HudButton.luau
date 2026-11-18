--!strict
local StarterGui = game:GetService("StarterGui")
local WindowUtil = require(script.Parent.WindowUtil) :: any
local HudButton = {}

local PALETTE = {
	IndexButton = Color3.fromRGB(56, 185, 105),
	ShopButton = Color3.fromRGB(240, 165, 45),
	InventoryButton = Color3.fromRGB(231, 94, 102),
	GhostsButton = Color3.fromRGB(157, 91, 223),
	Plane = Color3.fromRGB(47, 160, 201),
	InviteButton = Color3.fromRGB(72, 128, 232),
}

local function colorsFor(name: string): ColorSequence
	local color = PALETTE[name]
	if not color then return WindowUtil.Colors.Blue end
	return ColorSequence.new(color:Lerp(Color3.new(0, 0, 0), 0.10), color:Lerp(Color3.new(1, 1, 1), 0.14))
end

function HudButton.New(parent: Instance, name: string, caption: string, image: string, colors: ColorSequence?): TextButton
	local template = StarterGui.GhostBuyerHUD.CanvasFrame.Window.Face.Close :: TextButton
	local button = template:Clone()
	button.Name = name
	button.Modal = false
	button.AnchorPoint = Vector2.zero
	button.Size = UDim2.fromOffset(124, 114)
	button.Parent = parent
	button.ClipsDescendants = false
	WindowUtil.SetButton(button, caption, colors or colorsFor(name))
	local face = WindowUtil.Face(button)
	face.ClipsDescendants = false
	-- A stationary diagonal reflection. Rotate the gradient, never a clipping GUI frame.
	local sheen = Instance.new("Frame")
	sheen.Name = "Sheen"
	sheen.Size = UDim2.fromScale(1, 1)
	sheen.BackgroundColor3 = Color3.new(1, 1, 1)
	sheen.BorderSizePixel = 0
	sheen.ZIndex = 5
	sheen.Active = false
	sheen.Parent = face
	local corner = face:FindFirstChildOfClass("UICorner")
	if corner then corner:Clone().Parent = sheen end
	local band = Instance.new("UIGradient")
	band.Rotation = -35
	band.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.30, 1),
		NumberSequenceKeypoint.new(0.305, 0.78),
		NumberSequenceKeypoint.new(0.51, 0.78),
		NumberSequenceKeypoint.new(0.515, 1),
		NumberSequenceKeypoint.new(1, 1),
	})
	band.Parent = sheen
	local label = face:FindFirstChild("Text", true) :: TextLabel
	label.Position = UDim2.fromScale(0.025, 0.72)
	label.AnchorPoint = Vector2.zero
	label.Size = UDim2.fromScale(0.95, 0.24)
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = false
	label.TextSize = 17
	label.TextWrapped = false
	label.ZIndex = 6
	label.Visible = caption ~= ""
	local textStroke = label:FindFirstChildOfClass("UIStroke")
	if textStroke then textStroke.Thickness = 2 end
	local limit = label:FindFirstChildOfClass("UITextSizeConstraint") or Instance.new("UITextSizeConstraint")
	limit.MinTextSize = 12
	limit.MaxTextSize = 18
	limit.Parent = label
	local icon = Instance.new("ImageLabel")
	icon.Name = "Icon"
	icon.BackgroundTransparency = 1
	icon.AnchorPoint = Vector2.new(0.5, 0)
	icon.Position = UDim2.fromScale(0.5, if caption == "" then 0.04 else -0.16)
	icon.Size = UDim2.fromScale(if caption == "" then 0.92 else 0.90, if caption == "" then 0.92 else 0.92)
	icon.ScaleType = Enum.ScaleType.Fit
	icon.Image = image
	icon.ZIndex = 6
	icon.Parent = face
	return button
end

function HudButton.Place(button: TextButton, side: string, order: number)
	local gui = button:FindFirstAncestorOfClass("ScreenGui") :: ScreenGui
	local scale = Instance.new("UIScale")
	scale.Name = "FitScale"
	scale.Parent = button
	local function layout()
		local compact = gui.AbsoluteSize.Y < 560 or gui.AbsoluteSize.X < 800
		local size = if compact then math.clamp(math.min((gui.AbsoluteSize.Y - 100) / 400, gui.AbsoluteSize.X / 760), 0.27, 0.52) else 1
		scale.Scale = size
		local label = button.Face:FindFirstChild("Text", true) :: TextLabel
		local limit = label:FindFirstChildOfClass("UITextSizeConstraint")
		if limit then limit.MaxTextSize = if compact then 24 else 18 end
		label.TextSize = if compact then 22 else 17
		label.Position = UDim2.fromScale(if compact then -0.20 else 0.025, 0.72)
		label.Size = UDim2.fromScale(if compact then 1.4 else 0.95, if compact then 0.26 else 0.24)
		local stackHeight = 3 * 114 * size + 2 * 14 * size
		local top = if compact then math.clamp((gui.AbsoluteSize.Y - stackHeight) / 2, 62, math.max(62, gui.AbsoluteSize.Y - stackHeight - 20)) else math.max(112, (gui.AbsoluteSize.Y - 370) / 2)
		if side == "Right" then
			button.AnchorPoint = Vector2.new(1, 0.5)
			-- Stacked downwards from the first one (order 1 stays where it always was).
			button.Position = UDim2.new(1, if compact then -10 else -16, 0.43, (order - 1) * 128 * size)
		else
			button.AnchorPoint = Vector2.zero
			button.Position = UDim2.fromOffset(if compact then 10 else 16, top + (order - 1) * 128 * size)
		end
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)
	-- Menus own the screen, especially on phones. Their close button brings the HUD back.
	local player = game:GetService("Players").LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")
	local menuNames = {ItemShopHUD = true, RegistryHUD = true, GhostsHUD = true, InventoryHUD = true, ShopHUD = true, BaseUpgradeHUD = true, GhostBuyerHUD = true, OfflineMilesHUD = true, DailyRewardHUD = true}
	local function visibility()
		local open = false
		for name in menuNames do
			local menu = playerGui:FindFirstChild(name) :: ScreenGui?
			if menu and menu.Enabled then
				local window = menu:FindFirstChild("Window") :: GuiObject?
				if name ~= "RegistryHUD" or (window and window.Visible) then open = true break end
			end
		end
		button.Visible = not open and player:GetAttribute("RunId") == nil
	end
	local function watch(node: Instance)
		if node:IsA("ScreenGui") and menuNames[node.Name] then
			node:GetPropertyChangedSignal("Enabled"):Connect(visibility)
			local window = node:FindFirstChild("Window") :: GuiObject?
			if window then window:GetPropertyChangedSignal("Visible"):Connect(visibility) end
		end
	end
	for _, node in playerGui:GetChildren() do watch(node) end
	playerGui.ChildAdded:Connect(watch)
	player:GetAttributeChangedSignal("RunId"):Connect(visibility)
	task.defer(visibility)
	layout()
end

return HudButton
