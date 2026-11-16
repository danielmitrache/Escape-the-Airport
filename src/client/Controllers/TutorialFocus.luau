--!strict
-- Keep the outline and its arrow in the target's own coordinate space. Roblox then handles
-- ScreenInsets, UIScale, anchor points and ScrollingFrame movement together with the target.
local Focus = {}

function Focus.New(color: Color3)
	local target: GuiObject? = nil
	local outline: Frame? = nil
	local stroke: UIStroke? = nil
	local api = {}

	function api.Clear()
		if outline then outline:Destroy() end
		target, outline, stroke = nil, nil, nil
	end

	function api.Update(nextTarget: GuiObject?, enabled: boolean, time: number): boolean
		if not nextTarget or not nextTarget.Parent then api.Clear(); return false end
		if nextTarget ~= target or not outline or outline.Parent ~= nextTarget then
			api.Clear()
			target = nextTarget
			local frame = Instance.new("Frame")
			frame.Name = "TutorialFocusOutline"
			frame.BackgroundTransparency, frame.BorderSizePixel, frame.Active = 1, 0, false
			frame.Position, frame.Size, frame.ZIndex = UDim2.new(), UDim2.fromScale(1, 1), 100
			local corner = Instance.new("UICorner")
			corner.CornerRadius, corner.Parent = UDim.new(0, 10), frame
			local edge = Instance.new("UIStroke")
			edge.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
			edge.Color, edge.Thickness, edge.Parent = color, 3, frame
			local pointer = Instance.new("TextLabel")
			pointer.Name = "TargetArrow"
			pointer.BackgroundTransparency, pointer.Active = 1, false
			pointer.AnchorPoint, pointer.Position = Vector2.new(0.5, 1), UDim2.new(0.5, 0, 0, -4)
			pointer.Size = UDim2.fromOffset(38, 32)
			pointer.Font, pointer.TextScaled = Enum.Font.FredokaOne, true
			pointer.Text, pointer.TextColor3, pointer.TextStrokeTransparency, pointer.ZIndex = "▼", color, 0.15, 101
			pointer.Parent, frame.Parent = frame, nextTarget
			outline, stroke = frame, edge
		end
		local visible = enabled and nextTarget.AbsoluteSize.X > 0
		local ancestor: Instance? = nextTarget
		while visible and ancestor do
			if ancestor:IsA("GuiObject") then
				visible = ancestor.Visible
				if visible and ancestor.ClipsDescendants then
					local a, b = ancestor.AbsolutePosition, ancestor.AbsolutePosition + ancestor.AbsoluteSize
					local center = nextTarget.AbsolutePosition + nextTarget.AbsoluteSize / 2
					visible = center.X >= a.X and center.X <= b.X and center.Y >= a.Y and center.Y <= b.Y
				end
			elseif ancestor:IsA("ScreenGui") then visible = ancestor.Enabled end
			ancestor = ancestor.Parent
		end
		local currentOutline, currentStroke = outline :: Frame, stroke :: UIStroke
		currentOutline.Visible = visible
		currentStroke.Transparency = 0.05 + (math.sin(time * 5) + 1) * 0.15
		return visible
	end

	return api
end

return Focus
