--!strict
-- Image-led shop surfaces and motion. One animation step, paused while the shop is closed.
local TweenService = game:GetService("TweenService")
local Assets = require(game:GetService("ReplicatedStorage").Shared.UIAssets) :: any
local V = {}
local Texture = require(script.Parent.UITexture)
local INK = Color3.fromRGB(8, 9, 16)
local motion: { any } = {}

function V.Corner(parent: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

function V.Stroke(parent: Instance, color: Color3, thickness: number, transparency: number?): UIStroke
	local s = Instance.new("UIStroke")
	s.Color, s.Thickness, s.Transparency = color, thickness, transparency or 0
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = parent
	return s
end

function V.Frame(parent: Instance, name: string, size: UDim2, pos: UDim2, color: Color3?, z: number?): Frame
	local f = Instance.new("Frame")
	f.Name, f.Size, f.Position = name, size, pos
	f.BackgroundColor3 = color or Color3.new(1, 1, 1)
	f.BackgroundTransparency = if color then 0 else 1
	f.BorderSizePixel, f.ZIndex = 0, z or 1
	f.Parent = parent
	return f
end

function V.Text(parent: Instance, name: string, text: string, size: UDim2, pos: UDim2, fontSize: number, color: Color3?, left: boolean?): TextLabel
	local l = Instance.new("TextLabel")
	l.Name, l.Text, l.Size, l.Position = name, text, size, pos
	l.Font, l.TextSize = Enum.Font.FredokaOne, fontSize
	l.TextColor3 = color or Color3.new(1, 1, 1)
	l.TextWrapped, l.BackgroundTransparency = true, 1
	l.TextXAlignment = if left then Enum.TextXAlignment.Left else Enum.TextXAlignment.Center
	l.ZIndex = 6
	local s = Instance.new("UIStroke")
	s.Color, s.Thickness = INK, if fontSize >= 34 then 3.5 else 2
	s.LineJoinMode = Enum.LineJoinMode.Round
	s.Parent = l
	l.Parent = parent
	return l
end

function V.Image(parent: Instance, name: string, asset: string, size: UDim2, pos: UDim2, z: number?): ImageLabel
	local im = Instance.new("ImageLabel")
	im.Name, im.Image, im.Size, im.Position = name, asset, size, pos
	im.BackgroundTransparency, im.ZIndex = 1, z or 3
	im.ScaleType = Enum.ScaleType.Fit
	im.Parent = parent
	return im
end

function V.Texture(parent: GuiObject, asset: string, transparency: number, tile: number?): ImageLabel
	local im = V.Image(parent, "Texture", asset, UDim2.fromScale(1, 1), UDim2.new(), parent.ZIndex + 1)
	im.ImageTransparency = transparency
	im.ScaleType = if tile then Enum.ScaleType.Tile else Enum.ScaleType.Stretch
	if tile then im.TileSize = UDim2.fromOffset(tile, tile) end
	if asset == Assets.ShopDiagonal then Texture.Stripes(im, transparency) end
	V.Corner(im, 16)
	return im
end

function V.Gradient(parent: Instance, color: Color3, other: Color3?): UIGradient
	if parent:IsA("GuiObject") then parent.BackgroundColor3 = Color3.new(1, 1, 1) end
	local gradient = Instance.new("UIGradient")
	gradient.Color = ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.24), other or color:Lerp(Color3.new(0, 0, 0), 0.22))
	gradient.Rotation = 65
	gradient.Parent = parent
	return gradient
end

function V.Panel(parent: Instance, name: string, color: Color3): (Frame, Frame)
	local root = V.Frame(parent, name, UDim2.fromScale(1, 1), UDim2.new())
	local shadow = V.Frame(root, "Shadow", UDim2.new(1, 0, 1, 0), UDim2.fromOffset(0, 7), INK)
	V.Corner(shadow, 20)
	V.Stroke(shadow, INK, 5)
	local face = V.Frame(root, "Artwork", UDim2.fromScale(1, 1), UDim2.new(), color, 2)
	V.Corner(face, 18)
	V.Stroke(face, color:Lerp(Color3.new(1, 1, 1), 0.68), 4)
	V.Gradient(face, color)
	face.ClipsDescendants = true
	V.Texture(face, Assets.ShopDiagonal, 0.65, 340)
	V.Texture(face, Assets.ShopSparkles, 0.77, 270)
	return root, face
end

function V.Float(object: GuiObject, amplitude: number?, phase: number?)
	table.insert(motion, { Kind = "Float", Object = object, Base = object.Position, Angle = object.Rotation,
		Amplitude = amplitude or 5, Phase = phase or #motion * 0.73 })
end

-- Any per-frame effect of the shop's own: render(t) runs with the other motion, only while visible.
function V.Animate(object: GuiObject, render: (number) -> ())
	table.insert(motion, { Kind = "Custom", Object = object, Render = render })
end

function V.Burst(parent: Instance, size: UDim2, pos: UDim2): ImageLabel
	local im = V.Image(parent, "Sunburst", Assets.ShopRays, size, pos, 3)
	im.AnchorPoint, im.ImageTransparency = Vector2.new(0.5, 0.5), 0.18
	table.insert(motion, { Kind = "Rays", Object = im, Phase = #motion * 0.4 })
	return im
end

function V.Pile(parent: Instance, asset: string, count: number, size: UDim2, pos: UDim2): Frame
	local art = V.Frame(parent, "RewardArt", size, pos, nil, 4)
	local placements = {
		{0.5, 0.59, 0.72, 0}, {0.28, 0.49, 0.54, -18}, {0.72, 0.44, 0.54, 17},
		{0.48, 0.30, 0.48, -8}, {0.70, 0.73, 0.48, 15}, {0.22, 0.74, 0.44, -12},
		{0.22, 0.27, 0.40, -22}, {0.78, 0.22, 0.40, 20}, {0.5, 0.08, 0.35, 5},
	}
	count = math.clamp(count, 1, 9)
	for index = count, 1, -1 do
		local p = placements[index]
		local im = V.Image(art, `Collectible{index}`, asset, UDim2.fromScale(if count == 1 then 0.90 else p[3], if count == 1 then 0.90 else p[3]),
			UDim2.fromScale(if count == 1 then 0.5 else p[1], if count == 1 then 0.5 else p[2]), 4 + (10 - index))
		im.AnchorPoint = Vector2.new(0.5, 0.5)
		im.Rotation = if count == 1 then -8 else p[4]
	end
	V.Float(art, 5)
	return art
end

function V.Badge(parent: Instance, text: string, color: Color3, size: UDim2, pos: UDim2, rainbow: boolean?): Frame
	local f = V.Frame(parent, "ValueBadge", size, pos, color, 12)
	V.Corner(f, 20)
	V.Stroke(f, INK, 3)
	local gradient = V.Gradient(f, color)
	if rainbow then
		gradient.Color = ColorSequence.new({ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 110, 0)),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 226, 25)), ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 15, 211))})
		table.insert(motion, { Kind = "Rainbow", Object = f, Gradient = gradient })
	end
	local l = V.Text(f, "BadgeText", text, UDim2.new(1, -8, 1, -2), UDim2.fromOffset(4, 0), 28)
	l.ZIndex = 14
	return f
end

function V.Button(parent: Instance, name: string, size: UDim2, pos: UDim2, fontSize: number?): any
	local root = Instance.new("TextButton")
	root.Name, root.Size, root.Position = name, size, pos
	root.BackgroundTransparency, root.Text, root.AutoButtonColor = 1, "", false
	root.ZIndex = 20
	-- Keep the hit target fixed; scale the artwork around its center in all directions.
	local visual = V.Frame(root, "Visual", UDim2.fromScale(1, 1), UDim2.fromScale(0.5, 0.5), nil, 20)
	visual.AnchorPoint = Vector2.new(0.5, 0.5)
	local shadow = V.Frame(visual, "Depth", UDim2.fromScale(1, 1), UDim2.fromOffset(0, 6), Color3.fromRGB(38, 101, 4), 20)
	V.Corner(shadow, 14)
	V.Stroke(shadow, INK, 4)
	local face = V.Frame(visual, "ButtonFace", UDim2.fromScale(1, 1), UDim2.new(), Color3.fromRGB(100, 255, 0), 21)
	V.Corner(face, 14)
	V.Stroke(face, INK, 3)
	local gradient = V.Gradient(face, Color3.fromRGB(107, 255, 0), Color3.fromRGB(37, 202, 0))
	V.Texture(face, Assets.ShopDiagonal, 0.62, 240)
	local glint = V.Frame(face, "MovingGlint", UDim2.fromScale(1, 1), UDim2.new(), Color3.new(1, 1, 1), 23)
	glint.BackgroundTransparency = 0.76
	V.Corner(glint, 14)
	local sweep = Instance.new("UIGradient")
	sweep.Rotation = 25
	sweep.Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.42, 1),
		NumberSequenceKeypoint.new(0.49, 0.15), NumberSequenceKeypoint.new(0.54, 0.15),
		NumberSequenceKeypoint.new(0.61, 1), NumberSequenceKeypoint.new(1, 1)})
	sweep.Parent = glint
	table.insert(motion, { Kind = "Glint", Object = glint, Gradient = sweep, Button = root, Phase = #motion * 0.21 })
	local inset = V.Frame(face, "LitEdge", UDim2.new(1, -8, 1, -8), UDim2.fromOffset(4, 4), nil, 23)
	V.Corner(inset, 11)
	V.Stroke(inset, Color3.new(1, 1, 1), 2, 0.38)
	local row = V.Frame(face, "PriceRow", UDim2.fromOffset(0, 56), UDim2.fromScale(0.5, 0.5), nil, 24)
	row.AnchorPoint, row.AutomaticSize = Vector2.new(0.5, 0.5), Enum.AutomaticSize.X
	local layout = Instance.new("UIListLayout")
	layout.FillDirection, layout.VerticalAlignment = Enum.FillDirection.Horizontal, Enum.VerticalAlignment.Center
	layout.SortOrder, layout.Padding = Enum.SortOrder.LayoutOrder, UDim.new(0, 9)
	layout.Parent = row
	local robux = V.Image(row, "Robux", Assets.Robux, UDim2.fromOffset(42, 42), UDim2.new(), 25)
	robux.LayoutOrder = 1
	local price = V.Text(row, "Price", "", UDim2.fromOffset(0, 54), UDim2.new(), fontSize or 40)
	price.AutomaticSize, price.TextWrapped, price.LayoutOrder, price.ZIndex = Enum.AutomaticSize.X, false, 2, 25
	local scale = Instance.new("UIScale")
	scale.Parent = visual
	local hovering = false
	local animation: Tween? = nil
	local function animate(target: number)
		if animation then animation:Cancel() end
		animation = TweenService:Create(scale, TweenInfo.new(0.14, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), { Scale = target })
		animation:Play()
	end
	root.MouseEnter:Connect(function() hovering = true if root.Active then animate(1.01) end end)
	root.MouseLeave:Connect(function() hovering = false animate(1) end)
	root.SelectionGained:Connect(function() if root.Active then animate(1.01) end end)
	root.SelectionLost:Connect(function() animate(1) end)
	root.InputBegan:Connect(function(input)
		if root.Active and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then animate(0.96) end
	end)
	root.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then animate(if hovering then 1.01 else 1) end
	end)
	root.Parent = parent
	return { Root = root, Face = face, Depth = shadow, Gradient = gradient, Price = price, Robux = robux, FontSize = fontSize or 40 }
end

function V.SetButton(button: any, text: string, available: boolean, owned: boolean?)
	button.Root.Active = available
	button.Price.Text = text
	button.Price.TextSize = if available then button.FontSize else 25
	button.Robux.Visible = available
	local color = if owned then Color3.fromRGB(62, 164, 117) elseif not available then Color3.fromRGB(105, 119, 136) else Color3.fromRGB(107, 255, 0)
	button.Gradient.Color = ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.18), color:Lerp(Color3.new(0, 0, 0), 0.15))
end

function V.Step(gui: ScreenGui, list: ScrollingFrame)
	if not gui.Enabled then return end
	local t = os.clock()
	local top, bottom = list.AbsolutePosition.Y - 200, list.AbsolutePosition.Y + list.AbsoluteSize.Y + 200
	for _, item in motion do
		local object = item.Object
		if object.Parent and object:IsDescendantOf(gui) and object.AbsolutePosition.Y + object.AbsoluteSize.Y > top and object.AbsolutePosition.Y < bottom then
			if item.Kind == "Float" then
				local p = item.Base
				object.Position = UDim2.new(p.X.Scale, p.X.Offset, p.Y.Scale, p.Y.Offset + math.sin(t * 1.8 + item.Phase) * item.Amplitude)
				object.Rotation = item.Angle + math.sin(t * 1.2 + item.Phase) * 2
			elseif item.Kind == "Rays" then object.Rotation = (t * 6 + item.Phase * 30) % 360
			elseif item.Kind == "Rainbow" then item.Gradient.Offset = Vector2.new(math.sin(t * 1.2) * 0.3, 0)
			elseif item.Kind == "Custom" then item.Render(t)
			elseif item.Kind == "Glint" then
				object.Visible = item.Button.Active
				item.Gradient.Offset = Vector2.new(((t * 0.35 + item.Phase) % 2.8) - 1.4, 0)
			end
		end
	end
end

return V
