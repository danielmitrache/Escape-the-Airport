--!strict
-- Collection and buyer share the existing navy/gold window, depth-stacked cards and buttons.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")
local WindowUtil = require(script.Parent.WindowUtil) :: any
local Feedback = require(script.Parent.FeedbackController) :: any
local Style = require(script.Parent.UIStyle)
local Economy = require(ReplicatedStorage.Shared.Economy) :: any

local GhostListView = {}

function GhostListView.Read(): { any }
	local raw = Players.LocalPlayer:GetAttribute("GhostInventory")
	local ok, entries = pcall(HttpService.JSONDecode, HttpService, raw or "[]")
	if not ok or typeof(entries) ~= "table" then return {} end
	table.sort(entries, function(a, b)
		if a.active ~= b.active then return a.active end
		if a.data.rate ~= b.data.rate then return a.data.rate > b.data.rate end
		return a.key < b.key
	end)
	return entries
end

local function picture(view: ViewportFrame, data: any): boolean
	local previews = ReplicatedStorage:FindFirstChild("GhostPreviews")
	local source = previews and previews:FindFirstChild(data.type) :: Model?
	if not source then return false end
	-- A portrait being redrawn for another ghost drops the old one first.
	for _, old in view:GetChildren() do
		if old:IsA("WorldModel") or old:IsA("Camera") then old:Destroy() end
	end
	local model = source:Clone()
	-- The preview is a still portrait; no production, effects, tags or animation scripts.
	for _, child in model:GetDescendants() do
		if child:IsA("Script") or child:IsA("LocalScript") or child:IsA("BillboardGui")
			or child:IsA("ParticleEmitter") or child:IsA("Highlight") then child:Destroy()
		elseif child:IsA("BasePart") then child.Anchored = true end
	end
	local world = Instance.new("WorldModel")
	world.Parent = view
	model.Parent = world
	local box, size = model:GetBoundingBox()
	local camera = Instance.new("Camera")
	camera.FieldOfView = 30
	local distance = math.max(size.Y, size.X * 1.2) / (2 * math.tan(math.rad(15))) * 1.12
	camera.CFrame = CFrame.lookAt(box.Position + box.LookVector * distance, box.Position)
	camera.Parent = view
	view.CurrentCamera = camera
	return true
end

function GhostListView.New(gui: ScreenGui, title: string, activate: (any) -> ())
	if title == "YOUR GHOSTS" then return require(script.Parent.CollectionView).New(gui, activate, picture) end
	local face = WindowUtil.Face(WindowUtil.Window(gui))
	WindowUtil.SetText(face:FindFirstChild("Header"), "Title", title)
	local oldCards = face:FindFirstChild("Cards") :: Frame
	local template = oldCards:FindFirstChild("Ghost1") :: Frame
	template.Parent = nil
	local templateFace = WindowUtil.Face(template)
	for _, child in templateFace:GetChildren() do
		if child:IsA("UIPadding") then child:Destroy() end
	end
	local list = Instance.new("ScrollingFrame")
	list.Name = "GhostList"
	list.Size = UDim2.new(1, -48, 1, -228)
	list.Position = UDim2.fromOffset(24, 138)
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.ScrollBarThickness = 8
	list.ScrollBarImageColor3 = Color3.fromRGB(255, 190, 80)
	list.ScrollingDirection = Enum.ScrollingDirection.Y
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.CanvasSize = UDim2.new()
	list.Parent = face
	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, 6)
	padding.PaddingBottom = UDim.new(0, 12)
	padding.PaddingLeft = UDim.new(0, 6)
	padding.PaddingRight = UDim.new(0, 18)
	padding.Parent = list
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 16)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = list
	oldCards:Destroy()
	for _, name in { "Prev", "Next", "Page" } do
		local control = face:FindFirstChild(name) :: GuiObject?
		if control then control.Visible = false end
	end
	local rows: { [string]: any } = {}
	local api = { Gui = gui, List = list, Face = face }
	function api.Update(entries: { any }, summary: string, buttonText: (any) -> (string, boolean))
		WindowUtil.SetText(face, "Summary", summary)
		-- A short landscape screen: thinner rows and no empty strip under the list, so more than one fits.
		local short = gui.AbsoluteSize.X >= gui.AbsoluteSize.Y * 0.95 and (gui.AbsoluteSize.X < 1000 or gui.AbsoluteSize.Y < 560)
		list.Size = UDim2.new(1, -48, 1, if short then -150 else -228)
		local keep = {}
		for index, entry in entries do
			keep[entry.key] = true
			local row = rows[entry.key]
			if not row then
				local card = template:Clone()
				card.Name = `Ghost_{entry.key}`
				card.Size = UDim2.new(1, 0, 0, 232)
				card.Visible = true
				card.Parent = list
				local f = WindowUtil.Face(card)
				local view = Instance.new("ViewportFrame")
				view.Name = "Portrait"
				view.BackgroundTransparency = 1
				view.Position = UDim2.fromOffset(12, 12)
				view.Size = UDim2.fromOffset(172, 208)
				view.Ambient = Color3.fromRGB(210, 220, 255)
				view.LightColor = Color3.new(1, 1, 1)
				view.LightDirection = Vector3.new(-1, -1, -1)
				view.Parent = f
				local name = f:FindFirstChild("Name") :: TextLabel
				local rarity = f:FindFirstChild("Rarity") :: TextLabel
				local info = f:FindFirstChild("Info") :: TextLabel
				for i, label in { name, rarity, info } do
					label.AnchorPoint = Vector2.zero
					label.Position = UDim2.fromOffset(204, 16 + (i - 1) * 40)
					label.Size = UDim2.new(1, -516, 0, if i == 3 then 68 else 32)
					label.TextSize = if i == 1 then 28 else 24
					label.TextScaled = false
					label.TextWrapped = true
					label.TextXAlignment = Enum.TextXAlignment.Left
					label.TextYAlignment = Enum.TextYAlignment.Top
				end
				local state = rarity:Clone()
				state.Name = "State"
				state.Position = UDim2.fromOffset(204, 174)
				state.Size = UDim2.new(1, -516, 0, 38)
				state.Parent = f
				local button = f:FindFirstChild("Sell") :: TextButton
				button.Name = "Action"
				button.AnchorPoint = Vector2.new(1, 0.5)
				button.Position = UDim2.new(1, -18, 0.5, 0)
				button.Size = UDim2.fromOffset(272, 100)
				local text = button.Face:FindFirstChild("Text", true) :: TextLabel
				text.TextSize = 25
				text.TextScaled = false
				text.TextWrapped = true
				-- The price (the line under the action) is drawn bigger.
				text.RichText = true
				row = { card = card, entry = entry, portrait = view, pictured = nil :: string? }
				rows[entry.key] = row
				button.Activated:Connect(function() activate(row.entry) end)
			end
			row.entry = entry
			row.card.LayoutOrder = index
			local f = WindowUtil.Face(row.card)
			local narrow = gui.AbsoluteSize.X < gui.AbsoluteSize.Y * 0.95
			row.card.Size = UDim2.new(1, 0, 0, if short then 176 else 232)
			row.portrait.Size = UDim2.fromOffset(if narrow then 136 else 172, if short then 152 else 208)
			for i, name in { "Name", "Rarity", "Info", "State" } do
				local label = f:FindFirstChild(name) :: TextLabel
				label.Position = UDim2.fromOffset(if narrow then 164 else 204,
					if narrow then ({16, 76, 108, 184})[i] elseif short then ({12, 46, 80, 138})[i] else ({16, 56, 96, 174})[i])
				label.Size = UDim2.new(1, if narrow then -350 else -516, 0,
					if narrow then ({56, 26, 70, 38})[i] elseif short then ({32, 32, 56, 30})[i] else ({32, 32, 68, 38})[i])
				label.TextSize = if narrow then (if i == 1 then 25 else 21) else (if i == 1 then 28 else 24)
			end
			local action = f:FindFirstChild("Action") :: TextButton
			action.Size = UDim2.fromOffset(if narrow then 150 else 272, 100)
			local actionLabel = action.Face:FindFirstChild("Text", true) :: TextLabel
			actionLabel.TextSize = if narrow then 23 else 25
			local data = entry.data
			local color = Feedback.GetRarityColor(data.rarity)
			Style.Stroke(f, Color3.fromRGB(210, 211, 226), 3)
			Style.Portrait(row.portrait, color)
			WindowUtil.SetText(f, "Name", string.upper(data.type))
			WindowUtil.SetText(f, "Rarity", `{data.rarity} / {data.mutation}`, color)
			WindowUtil.SetText(f, "Info", `{data.era} / {data.destination}\n{Economy.FormatRate(data.rate)}`)
			WindowUtil.SetText(f, "State", if entry.active then "IN YOUR SPACE" else "IN STORAGE", if entry.active then Color3.fromRGB(120, 230, 140) else Color3.fromRGB(180, 180, 170))
			local text, confirm = buttonText(entry)
			local action1, price = string.match(text, "^(.-)\n(.+)$")
			if action1 and price then
				text = `{action1}\n<font size="{if narrow then 32 else 38}">{price}</font>`
			end
			WindowUtil.SetButton(f.Action, text, if confirm then WindowUtil.Colors.Red elseif entry.active and title == "YOUR GHOSTS" then WindowUtil.Colors.Grey else WindowUtil.Colors.Green)
			-- Rows are kept by key (an active ghost's is its pad), so redraw when the type changes.
			if row.pictured ~= data.type and picture(row.portrait, data) then row.pictured = data.type end
		end
		for key, row in rows do
			if not keep[key] then row.card:Destroy() rows[key] = nil end
		end
	end
	function api.Open(open: boolean)
		if open then WindowUtil.Open(gui) else gui.Enabled = false end
	end
	-- The same red X as the Ghost Index, inside the header bar: centred on it, off its right edge.
	local oldClose = face:FindFirstChild("Close") :: GuiButton
	local header = face:FindFirstChild("Header") :: GuiObject
	local middle = header.Position.Y.Offset + header.Size.Y.Offset * (0.5 - header.AnchorPoint.Y)
	-- The header is centred and Size.X.Offset narrower than the face; 12 px of green after the X.
	local right = -header.Size.X.Offset / 2 + 12
	local close = require(script.Parent.MenuVisuals).CloseButton(face, UDim2.new(1, -right, 0, middle)).Root :: GuiButton
	close.AnchorPoint = Vector2.new(1, 0.5)
	close.Size = UDim2.fromOffset(56, 54)
	close.ZIndex = math.max(close.ZIndex, oldClose.ZIndex)
	oldClose:Destroy()
	close.Name = "Close"
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function() WindowUtil.Fit(gui) end)
	return api
end

return GhostListView
