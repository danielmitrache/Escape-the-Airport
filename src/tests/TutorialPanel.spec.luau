--!strict
-- Execute the production panel layout at phone resolutions without reducing the font sizes.
return function(source: string, parent: Instance): any
	local start = assert(source:find("\tfitInstructions = function()", 1, true))
	local stop = assert(source:find("\n\tgui:GetPropertyChangedSignal", start, true))
	local factory = assert(loadstring("local gui, WindowUtil, player, instruction, instructionTitle, instructionBody, nextButton = ...\nlocal fitInstructions\n"
		.. source:sub(start, stop - 1) .. "\nreturn fitInstructions"))
	start = assert(source:find("local MOBILE_MESSAGES = ", 1, true)) + #"local MOBILE_MESSAGES = "
	stop = assert(source:find("\n-- The last path", start, true))
	local messages = assert(loadstring("return " .. source:sub(start, stop - 1)))()
	local screen = Instance.new("ScreenGui")
	screen.Name, screen.Enabled, screen.Parent = "TutorialPanelRegression", true, parent
	local viewport = Instance.new("Frame")
	viewport.Position, viewport.Parent = UDim2.fromOffset(-10000, 0), screen
	local panel = Instance.new("Frame"); panel.Parent = viewport
	local title = Instance.new("TextLabel"); title.Font = Enum.Font.FredokaOne; title.Parent = panel
	local body = Instance.new("TextLabel"); body.Font = Enum.Font.GothamMedium; body.TextWrapped = true; body.Parent = panel
	local button = Instance.new("TextButton"); button.Parent = panel
	local info = { FirstDoor = true, Income = true, UpgradeShop = true, OtherDoors = true, Collection = true }
	local checks, failures = 0, {}
	for _, size in { Vector2.new(320, 568), Vector2.new(390, 844), Vector2.new(667, 375), Vector2.new(844, 390) } do
		viewport.Size = UDim2.fromOffset(size.X, size.Y)
		local fit = factory({ AbsoluteSize = size }, { IsMobile = function() return true end },
			{ GetAttribute = function() return 1 end }, panel, title, body, button)
		for step, message in messages do
			title.Text, body.Text, button.Visible = message[1], message[2], info[step] == true
			fit(); task.wait()
			checks += 1
			if not title.TextFits or not body.TextFits then table.insert(failures, `{size.X}x{size.Y} {step}: text clipped`) end
			checks += 1
			if title.TextSize ~= 23 or body.TextSize ~= 17 or title.TextScaled then table.insert(failures, "Phone text shrank") end
			checks += 1
			if panel.AnchorPoint.Y ~= 1 or panel.Position.Y.Scale ~= 1 or panel.Position.Y.Offset >= 0
				or panel.Size.Y.Offset > 116 then table.insert(failures, "Phone panel is not compact and at the bottom") end
		end
	end
	screen:Destroy()
	return { Checks = checks, Failures = failures }
end
