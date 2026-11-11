--!strict
local RS = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local V = require(script.Parent.ShopVisuals)
local M = require(script.Parent.MenuVisuals)
local Style = require(script.Parent.UIStyle)
local Windows = require(script.Parent.WindowUtil) :: any
local Feedback = require(script.Parent.FeedbackController) :: any
local Economy = require(RS.Shared.Economy) :: any
local Perks = require(RS.Shared.Perks) :: any
local Art = require(RS.Shared.UIAssets)
local Collection = {}

function Collection.New(gui: ScreenGui, activate: (any) -> (), picture: (ViewportFrame, any) -> boolean): any
	for _, child in gui:GetChildren() do child:Destroy() end
	gui.DisplayOrder = 25
	local window = V.Frame(gui, "Window", UDim2.fromOffset(680, 780), UDim2.fromScale(0.5, 0.5), M.Ink)
	window.AnchorPoint = Vector2.new(0.5, 0.5)
	local header = M.Header(gui, window, "", M.Pink, Art.Ghosts)
	header.Close.Parent = window
	header.Close.Position = UDim2.new(1, -82, 0, 12)
	local counter = M.Progress(header.Header, "Capacity", M.Green, UDim2.fromOffset(200, 54), UDim2.new(1, -294, 0, 15))
	local list = Instance.new("ScrollingFrame")
	list.Name, list.Size, list.Position = "GhostList", UDim2.new(1, -28, 1, -232), UDim2.fromOffset(14, 98)
	list.BackgroundTransparency, list.BorderSizePixel, list.ScrollBarThickness = 1, 0, 7
	list.ScrollBarImageColor3, list.ScrollingDirection = Color3.fromRGB(159, 165, 175), Enum.ScrollingDirection.Y
	list.AutomaticCanvasSize, list.CanvasSize, list.ZIndex, list.Parent = Enum.AutomaticSize.Y, UDim2.new(), 3, window
	local padding = Instance.new("UIPadding")
	padding.PaddingLeft, padding.PaddingRight, padding.PaddingTop, padding.PaddingBottom = UDim.new(0, 9), UDim.new(0, 18), UDim.new(0, 4), UDim.new(0, 12)
	padding.Parent = list
	local layout = Instance.new("UIListLayout")
	layout.SortOrder, layout.Padding, layout.Parent = Enum.SortOrder.LayoutOrder, UDim.new(0, 14), list
	local activeHeader = V.Text(list, "ActiveHeader", "IN YOUR SPACE", UDim2.new(1, 0, 0, 38), UDim2.new(), 30, nil, true)
	activeHeader.LayoutOrder = 0
	local storedHeader = V.Text(list, "StoredHeader", "STORAGE", UDim2.new(1, 0, 0, 38), UDim2.new(), 30, nil, true)
	local notice = V.Text(window, "Notice", "Only placed ghosts earn Miles", UDim2.new(1, -36, 0, 28), UDim2.new(0, 18, 1, -130), 20)
	local best = M.Action(window, "EquipBest", "EQUIP BEST", M.Gold, UDim2.new(1, -40, 0, 82), UDim2.new(0, 20, 1, -98), 42)
	local fitScale = Instance.new("UIScale")
	fitScale.Name, fitScale.Parent = "FitScale", window
	local function fit()
		local size = gui.AbsoluteSize
		local width = if size.X < size.Y then 620 else 760
		local scale = math.min(1, math.max(1, size.X - 20) / width, math.max(1, size.Y - 24) / 520)
		fitScale.Scale = scale
		window.Size = UDim2.fromOffset(width, math.min(if size.X < size.Y then math.huge else 800, math.max(520, (size.Y - 24) / scale)))
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	fit()
	M.Animate(gui, list)
	local rows: {[string]: any} = {}
	local api = {Face = window, List = list, Best = best.Root}
	header.Close.Name = "Close"
	function api.Update(entries: {any}, summary: string, buttonText: (any) -> (string, boolean))
		local player = game:GetService("Players").LocalPlayer
		local capacity = Perks.CellCapacity(player)
		local active = 0
		for _, entry in entries do if entry.active then active += 1 end end
		M.SetProgress(counter, active / math.max(1, capacity), `{active}/{capacity}`)
		activeHeader.Text, storedHeader.Text = `IN YOUR SPACE  {active}/{capacity}`, `STORAGE  {#entries - active}`
		activeHeader.TextColor3, storedHeader.TextColor3 = M.Green, Color3.fromRGB(255, 210, 71)
		storedHeader.LayoutOrder, storedHeader.Visible = active + 1, #entries - active > 0
		notice.Text = if string.find(summary, "REPLACE") then "SPACE FULL / TAP A GHOST TO REPLACE" elseif #entries == 0 then "Hatch a suitcase to find your first ghost!" else "Only placed ghosts earn Miles"
		local keep = {}
		for index, entry in entries do
			keep[entry.key] = true
			local row = rows[entry.key]
			if not row then
				local card = V.Frame(list, `Ghost_{entry.key}`, UDim2.new(1, 0, 0, 138), UDim2.new(), M.Ink, 3)
				V.Corner(card, 20)
				local outline = V.Stroke(card, M.Ink, 4)
				local view = Instance.new("ViewportFrame")
				view.Name, view.Position, view.Size = "Portrait", UDim2.fromOffset(8, 8), UDim2.fromOffset(122, 122)
				view.BackgroundTransparency, view.Ambient, view.LightColor, view.LightDirection = 1, Color3.fromRGB(220, 228, 255), Color3.new(1, 1, 1), Vector3.new(-1, -1, -1)
				view.Parent = card
				local name = V.Text(card, "Name", "", UDim2.new(1, -318, 0, 42), UDim2.fromOffset(144, 22), 30, nil, true)
				local rate = V.Text(card, "Rate", "", UDim2.new(1, -318, 0, 39), UDim2.fromOffset(144, 64), 29, M.Green, true)
				local rarity = V.Text(card, "Rarity", "", UDim2.new(1, -318, 0, 24), UDim2.fromOffset(145, 106), 17, nil, true)
				local action = M.Action(card, "Action", "EQUIP", M.Green, UDim2.fromOffset(148, 72), UDim2.new(1, -160, 0.5, -36), 25)
				row = {Card = card, Portrait = view, Name = name, Rate = rate, Rarity = rarity, Action = action, Outline = outline, Pictured = nil :: string?, Entry = entry}
				rows[entry.key] = row
				action.Root.Activated:Connect(function() activate(row.Entry) end)
			end
			row.Entry = entry
			row.Card.LayoutOrder = index + (if entry.active then 0 else 1)
			row.Outline.Color = if entry.active then Color3.fromRGB(237, 237, 249) else Color3.fromRGB(8, 8, 14)
			local color = Feedback.GetRarityColor(entry.data.rarity)
			Style.Portrait(row.Portrait, color)
			row.Name.Text, row.Name.TextColor3 = entry.data.type, color:Lerp(Color3.new(1, 1, 1), 0.25)
			row.Rate.Text = Economy.FormatRate(entry.data.rate)
			row.Rarity.Text = entry.data.rarity .. (if entry.data.mutation ~= "None" then ` / {entry.data.mutation}` else "")
			local actionText = buttonText(entry)
			row.Action.Price.Text = if actionText == "STORE GHOST" then "STORE" elseif actionText == "PLACE IN SPACE" then "EQUIP" else "REPLACE"
			local actionColor = if entry.active then Color3.fromRGB(13, 174, 255) else M.Green
			row.Action.Gradient.Color = ColorSequence.new(actionColor:Lerp(Color3.new(1, 1, 1), 0.18), actionColor)
			-- A row is kept by key, and an active ghost's key is its pad: after Equip Best the same
			-- pad can hold another ghost, so the portrait is redrawn whenever the type changes.
			if row.Pictured ~= entry.data.type and picture(row.Portrait, entry.data) then row.Pictured = entry.data.type end
		end
		for key, row in rows do if not keep[key] then row.Card:Destroy() rows[key] = nil end end
	end
	-- A ghost that just arrived: scrolled into view, with a gold frame that pulses for a while.
	function api.Highlight(id: any)
		for _, row in rows do
			if row.Entry.data.id == id then
				local card = row.Card
				local old = card:FindFirstChild("Spotlight")
				if old then old:Destroy() end
				local spotlight = V.Frame(card, "Spotlight", UDim2.fromScale(1, 1), UDim2.new(), nil, 30)
				V.Corner(spotlight, 20)
				local stroke = V.Stroke(spotlight, M.Gold, 6)
				local badge = V.Text(spotlight, "New", "JUST ARRIVED", UDim2.fromOffset(190, 30), UDim2.new(1, -200, 0, 6), 22, M.Gold)
				badge.ZIndex = 31
				task.defer(function()
					list.CanvasPosition = Vector2.new(0, math.max(0, card.AbsolutePosition.Y - list.AbsolutePosition.Y + list.CanvasPosition.Y - 20))
				end)
				local pulse = TweenService:Create(stroke, TweenInfo.new(0.5, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Thickness = 2, Transparency = 0.4 })
				pulse:Play()
				task.delay(6, function()
					pulse:Cancel()
					spotlight:Destroy()
				end)
			end
		end
	end
	function api.Open(open: boolean)
		if open then
			Windows.CloseOthers(gui.Name)
			fit()
			if not gui.Enabled then
				-- Use the fitting scale itself; opening must never enlarge the window past the screen.
				local target = fitScale.Scale
				fitScale.Scale = target * 0.92
				TweenService:Create(fitScale, TweenInfo.new(0.22, Enum.EasingStyle.Back), {Scale = target}):Play()
			end
		end
		gui.Enabled = open
	end
	return api
end

return Collection
