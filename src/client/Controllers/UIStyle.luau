--!strict
-- Shared visual language: saturated headers, dark cards, outlined Fredoka typography.
local TweenService = game:GetService("TweenService")
local Images = require(game:GetService("ReplicatedStorage").Shared.UIAssets)
local Style = {}
local Texture = require(script.Parent.UITexture)
Style.Ink = Color3.fromRGB(6, 6, 12)
Style.Panel = Color3.fromRGB(47, 51, 53)
Style.Gold = Color3.fromRGB(255, 188, 18)
Style.Pink = Color3.fromRGB(235, 52, 205)
Style.Blue = Color3.fromRGB(25, 187, 255)
Style.Green = Color3.fromRGB(101, 223, 20)

function Style.Corner(parent: Instance, radius: number)
	local corner = parent:FindFirstChildOfClass("UICorner") or Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = parent
end

function Style.Stroke(parent: Instance, color: Color3, thickness: number)
	local stroke = parent:FindFirstChildOfClass("UIStroke") or Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = thickness
	stroke.LineJoinMode = Enum.LineJoinMode.Round
	if parent:IsA("TextButton") then stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border end
	stroke.Parent = parent
end

function Style.Label(parent: Instance, name: string, text: string, size: UDim2, position: UDim2, textSize: number): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.Text = text
	label.Size = size
	label.Position = position
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.FredokaOne
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextSize = textSize
	label.TextWrapped = true
	label.ZIndex = 3
	Style.Stroke(label, Style.Ink, if textSize >= 28 then 3 else 1.5)
	label.Parent = parent
	return label
end

function Style.Sheen(parent: GuiObject)
	if parent:FindFirstChild("ReferenceSheen") then return end
	local sheen = Instance.new("Frame")
	sheen.Name = "ReferenceSheen"
	sheen.Size = UDim2.fromScale(1, 1)
	sheen.BackgroundColor3 = Color3.new(1, 1, 1)
	sheen.BorderSizePixel = 0
	sheen.ZIndex = parent.ZIndex
	Style.Corner(sheen, 12)
	local band = Instance.new("UIGradient")
	band.Rotation = 30
	band.Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.3, 1),
		NumberSequenceKeypoint.new(0.301, 0.85), NumberSequenceKeypoint.new(0.48, 0.85),
		NumberSequenceKeypoint.new(0.481, 1), NumberSequenceKeypoint.new(0.66, 1),
		NumberSequenceKeypoint.new(0.661, 0.9), NumberSequenceKeypoint.new(0.75, 0.9),
		NumberSequenceKeypoint.new(0.751, 1), NumberSequenceKeypoint.new(1, 1)})
	band.Parent = sheen
	sheen.Parent = parent
end

function Style.Button(parent: Instance, name: string, text: string, color: Color3, size: UDim2, position: UDim2): TextButton
	local button = Instance.new("TextButton")
	button.Name = name
	button.Text = ""
	button.Size = size
	button.Position = position
	button.BackgroundColor3 = color
	button.BorderSizePixel = 0
	button.ZIndex = 4
	Style.Corner(button, 12)
	Style.Stroke(button, Style.Ink, 3)
	Style.Sheen(button)
	local label = Style.Label(button, "Text", text, UDim2.new(1, -12, 1, -8), UDim2.fromOffset(6, 4), 26)
	label.ZIndex = 5
	button.Parent = parent
	return button
end

function Style.Glass(parent: GuiObject)
	if parent:FindFirstChild("SmokedGlass") then return end
	local image = Instance.new("ImageLabel")
	image.Name, image.Image = "SmokedGlass", Images.ShopGlass
	image.Size = UDim2.fromScale(1, 1)
	image.BackgroundTransparency, image.ImageTransparency, image.ZIndex = 1, 0.10, 0
	image.ScaleType = Enum.ScaleType.Crop
	Style.Corner(image, 16)
	image.Parent = parent
end

function Style.Portrait(view: ViewportFrame, color: Color3)
	local parent = view.Parent
	if not parent then return end
	local name = view.Name .. "Backdrop"
	local backdrop = parent:FindFirstChild(name) :: Frame?
	if not backdrop then
		backdrop = Instance.new("Frame")
		backdrop.Name, backdrop.BorderSizePixel, backdrop.ZIndex = name, 0, 1
		Style.Corner(backdrop, 14)
		local gradient = Instance.new("UIGradient")
		gradient.Rotation = 90
		gradient.Parent = backdrop
		local pattern = Instance.new("ImageLabel")
		pattern.Name, pattern.Image = "PortraitStripes", Images.ShopDiagonal
		pattern.Size, pattern.BackgroundTransparency = UDim2.fromScale(1, 1), 1
		pattern.ImageTransparency, pattern.ZIndex = 0.72, 1
		pattern.ScaleType, pattern.TileSize = Enum.ScaleType.Tile, UDim2.fromOffset(140, 140)
		Texture.Stripes(pattern, 0.83)
		Style.Corner(pattern, 14)
		pattern.Parent = backdrop
		backdrop.Parent = parent
	end
	backdrop.Size, backdrop.Position, backdrop.AnchorPoint = view.Size, view.Position, view.AnchorPoint
	backdrop.BackgroundColor3 = Color3.new(1, 1, 1)
	local gradient = backdrop:FindFirstChildOfClass("UIGradient") :: UIGradient
	gradient.Color = ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.22), color:Lerp(Color3.new(0, 0, 0), 0.18))
	view.BackgroundTransparency, view.ZIndex = 1, 2
end

local function decorateButton(button: GuiButton)
	local face = button:FindFirstChild("Face")
	if face and face:IsA("GuiObject") and not face:FindFirstChild("ButtonTexture") and not face:FindFirstChildOfClass("UIListLayout") then
		local pattern = Instance.new("ImageLabel")
		pattern.Name, pattern.Image = "ButtonTexture", Images.ShopDiagonal
		pattern.Size, pattern.BackgroundTransparency, pattern.ImageTransparency = UDim2.fromScale(1, 1), 1, 0.72
		pattern.ZIndex, pattern.ScaleType, pattern.TileSize = face.ZIndex, Enum.ScaleType.Tile, UDim2.fromOffset(210, 210)
		Texture.Stripes(pattern, 0.83)
		Style.Corner(pattern, 12)
		pattern.Parent = face
	end
	if button:FindFirstChild("ReferenceMotion") or button:FindFirstChild("Hover") then return end
	local scale = Instance.new("UIScale")
	scale.Name, scale.Parent = "ReferenceMotion", button
	button.MouseEnter:Connect(function() TweenService:Create(scale, TweenInfo.new(0.12, Enum.EasingStyle.Back), { Scale = 1.035 }):Play() end)
	button.MouseLeave:Connect(function() TweenService:Create(scale, TweenInfo.new(0.12), { Scale = 1 }):Play() end)
	button.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
			TweenService:Create(scale, TweenInfo.new(0.08), { Scale = 0.97 }):Play()
		end
	end)
	button.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
			TweenService:Create(scale, TweenInfo.new(0.12), { Scale = 1 }):Play()
		end
	end)
end

function Style.Apply(gui: ScreenGui, accent: Color3)
	-- The illustrated shop owns its image layers, typography and animated surfaces.
	if gui:GetAttribute("IllustratedShop") then return end
	for _, node in gui:GetDescendants() do
		if node:IsA("GuiButton") then decorateButton(node) end
		if node:IsA("TextLabel") or node:IsA("TextButton") then
			node.Font = Enum.Font.FredokaOne
			if node:IsA("TextLabel") then
				Style.Stroke(node, Style.Ink, if node.Name == "Title" then 3 elseif node.TextSize >= 28 then 2.5 else 1.5)
			end
		elseif node:IsA("Frame") and (node.Name == "Face" or node.Name == "Window") then
			if node.BackgroundTransparency < 1 then
				local gradient = node:FindFirstChildOfClass("UIGradient")
				if node.Name == "Window" or (node.Parent and node.Parent.Name == "Window") then
					node.BackgroundColor3 = Style.Panel
					if gradient then gradient.Color = ColorSequence.new(Style.Panel, Color3.fromRGB(39, 43, 46)) end
					if node.Name == "Face" or not node:FindFirstChild("Face") then Style.Glass(node) end
				end
			end
		end
	end
	local canvas = gui:FindFirstChild("CanvasFrame")
	local window = if canvas then canvas:FindFirstChild("Window") else gui:FindFirstChild("Window")
	if not window or not window:IsA("GuiObject") then return end
	local face = window:FindFirstChild("Face") or window
	-- Legacy generated labels used ZIndex 0; keep all content above the glass image.
	for _, child in face:GetChildren() do
		if child:IsA("GuiObject") and child.Name ~= "SmokedGlass" then child.ZIndex = math.max(2, child.ZIndex) end
	end
	local closeButton = face:FindFirstChild("Close")
	if closeButton and closeButton:IsA("GuiObject") then closeButton.ZIndex = 12 end
	local header = face:FindFirstChild("Header")
	local headerFace = header and (header:FindFirstChild("Face") or header)
	if headerFace and headerFace:IsA("GuiObject") then
		if header and header:IsA("GuiObject") then header.ZIndex = 4 end
		headerFace.BackgroundColor3 = accent
		local gradient = headerFace:FindFirstChildOfClass("UIGradient")
		if gradient then gradient.Color = ColorSequence.new(accent, accent:Lerp(Color3.new(1, 1, 1), 0.28)) end
		Style.Sheen(headerFace)
	elseif face:IsA("GuiObject") then
		local title = face:FindFirstChild("Title") :: TextLabel?
		if title and not face:FindFirstChild("ReferenceHeader") then
			local strip = Instance.new("Frame")
			strip.Name = "ReferenceHeader"
			strip.Size = UDim2.new(1, -8, 0, 62)
			strip.Position = UDim2.fromOffset(4, 4)
			strip.BackgroundColor3 = accent
			strip.BorderSizePixel = 0
			strip.ZIndex = 1
			Style.Corner(strip, 12)
			Style.Sheen(strip)
			strip.Parent = face
			title.ZIndex = 3
			title.TextColor3 = Color3.new(1, 1, 1)
			Style.Stroke(title, Style.Ink, 3)
			local close = face:FindFirstChild("Close")
			if close and close:IsA("GuiObject") then close.ZIndex = 4 end
		end
	end
end

return Style
