--!strict
-- Real GUI geometry, including GUI insets, UIScale and scrolling.
return function(Focus: any, parent: Instance): any
	local checks = 0
	local function check(value, message) checks += 1; assert(value, message) end
	local gui = Instance.new("ScreenGui")
	gui.Name, gui.Enabled, gui.DisplayOrder = "TutorialFocusRegression", true, 100
	gui.Parent = parent
	local focus = Focus.New(Color3.fromRGB(70, 225, 255))
	local ok, failure = pcall(function()
		local window = Instance.new("Frame")
		window.Position, window.Size = UDim2.fromOffset(150, 100), UDim2.fromOffset(500, 300)
		window.Parent = gui
		local scale = Instance.new("UIScale"); scale.Parent = window
		local list = Instance.new("ScrollingFrame")
		list.Size, list.CanvasSize, list.Parent = UDim2.fromScale(1, 1), UDim2.fromOffset(0, 900), window
		local buy = Instance.new("TextButton")
		buy.Name, buy.Position, buy.Size, buy.Parent = "Buy", UDim2.fromOffset(20, 360), UDim2.fromOffset(400, 48), list
		for _, ignore in { false, true } do
			gui.IgnoreGuiInset = ignore
			for _, zoom in { 0.55, 1, 1.2 } do
				scale.Scale = zoom
				list.CanvasPosition = Vector2.new(0, 300 * zoom)
				task.wait()
				check(focus.Update(buy, true, 100), "Visible purchase lost its highlight")
				task.wait()
				local frame = assert(buy:FindFirstChild("TutorialFocusOutline")) :: Frame
				check((frame.AbsolutePosition - buy.AbsolutePosition).Magnitude < 1, "Highlight position drifted with inset/scale")
				check((frame.AbsoluteSize - buy.AbsoluteSize).Magnitude < 1, "Highlight size drifted with scale")
				check(frame.TargetArrow.Text == "▼", "Arrow glyph was corrupted")
				focus.Update(buy, true, 101)
				local count = 0
				for _, item in buy:GetChildren() do if item.Name == "TutorialFocusOutline" then count += 1 end end
				check(count == 1, "Highlight duplicated during refresh")
			end
		end
		gui.Enabled = false
		check(not focus.Update(buy, true, 101), "Closed menu retained visible focus")
		gui.Enabled = true
		list.CanvasPosition = Vector2.zero; task.wait()
		check(not focus.Update(buy, true, 102), "Offscreen purchase retained its arrow")
		buy:Destroy()
		check(not focus.Update(buy, true, 103), "Destroyed target retained focus")
		focus.Clear()
	end)
	focus.Clear(); gui:Destroy()
	assert(ok, tostring(failure))
	return { Checks = checks, Failures = {} }
end
