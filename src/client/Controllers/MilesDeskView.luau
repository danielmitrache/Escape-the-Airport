--!strict
local RS = game:GetService("ReplicatedStorage")
local V = require(script.Parent.ShopVisuals)
local M = require(script.Parent.MenuVisuals)
local Art = require(RS.Shared.UIAssets)
local Config = require(RS.Shared.Config) :: any
local Economy = require(RS.Shared.Economy) :: any
local View = {}
local ART: {[string]: any} = {
	GhostSpace = {Art.Ghosts, Color3.fromRGB(166, 67, 245), "+2 GHOSTS"},
	Incubators = {Art.Hatch, Color3.fromRGB(0, 164, 242), "+1 HATCHER"},
	RackSpace = {Art.Inventory, Color3.fromRGB(226, 96, 70), "+2 SPOTS"},
	HatchSpeed = {Art.Hatch, Color3.fromRGB(237, 124, 24), "HATCH FASTER"},
	Battery = {Art.Energy, Color3.fromRGB(27, 177, 190), "LAST LONGER"},
	Malaise = {Art.Shield, Color3.fromRGB(157, 61, 228), "STAY STRONG"},
	Speed = {Art.Shoe, Color3.fromRGB(40, 152, 239), "MOVE FASTER"},
	StartPizza = {Art.Pizza, Color3.fromRGB(242, 120, 31), "PACK A SNACK"},
	StartMasterKey = {Art.Key, Color3.fromRGB(232, 167, 14), "BE PREPARED"},
	Luck = {Art.Clover, Color3.fromRGB(23, 192, 108), "FIND RARER"},
}

function View.New(gui: ScreenGui, products: {any}, buy: (string) -> (), selectTab: (string) -> ()): any
	local window = gui:WaitForChild("Window") :: Frame
	for _, node in window:GetChildren() do node:Destroy() end
	gui.DisplayOrder, gui.ZIndexBehavior = 25, Enum.ZIndexBehavior.Sibling
	window.AnchorPoint, window.Position = Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.5)
	local header = M.Header(gui, window, "Miles Desk", M.Gold)
	local balance = V.Text(header.Header, "Balance", "", UDim2.new(0.36, -10, 0, 54), UDim2.new(0.54, -42, 0, 15), 27, M.Green)
	local list = Instance.new("ScrollingFrame")
	list.Name, list.Position, list.Size = "List", UDim2.fromOffset(16, 169), UDim2.new(1, -32, 1, -185)
	list.BackgroundTransparency, list.BorderSizePixel, list.ScrollBarThickness, list.ZIndex = 1, 0, 7, 3
	list.ScrollingDirection, list.AutomaticCanvasSize, list.CanvasSize = Enum.ScrollingDirection.Y, Enum.AutomaticSize.Y, UDim2.new()
	list.Parent = window
	local padding = Instance.new("UIPadding")
	padding.PaddingLeft, padding.PaddingRight, padding.PaddingTop, padding.PaddingBottom = UDim.new(0, 7), UDim.new(0, 18), UDim.new(0, 7), UDim.new(0, 16)
	padding.Parent = list
	local layout = Instance.new("UIListLayout")
	layout.SortOrder, layout.Padding, layout.Parent = Enum.SortOrder.LayoutOrder, UDim.new(0, 22), list
	local tabs = {}
	for i, definition in {{"Space", "YOUR SPACE"}, {"Run", "RUN UPGRADES"}} do
		local tab = M.Action(window, definition[1] .. "Tab", definition[2], Color3.fromRGB(67, 176, 249), UDim2.new(0.5, -24, 0, 52), UDim2.new((i - 1) * 0.5, if i == 1 then 16 else 8, 0, 102), 24)
		tabs[definition[1]] = tab
		tab.Root.Activated:Connect(function() list.CanvasPosition = Vector2.zero selectTab(definition[1]) end)
	end
	local cards, states = {}, {}
	for index, product in products do
		local art = ART[product.Id]
		local card, face = V.Panel(list, "Card_" .. product.Id, art[2])
		card.Size, card.LayoutOrder = UDim2.new(1, 0, 0, 254), index
		cards[product.Id] = card
		if (product.Section or "Run") == "Space" then
			local airport = V.Texture(face, Art.ShopAirport, 0.30)
			airport.ScaleType = Enum.ScaleType.Crop
		end
		V.Burst(face, UDim2.fromOffset(245, 245), UDim2.new(0, 100, 0.5, 0))
		local image = V.Image(face, "UpgradeArt", art[1], UDim2.fromOffset(180, 180), UDim2.fromOffset(9, 20), 5)
		V.Float(image, 6, index)
		local badge = V.Badge(face, art[3], art[2]:Lerp(M.Ink, 0.4), UDim2.fromOffset(180, 35), UDim2.fromOffset(9, 207))
		badge.BadgeText.TextSize = 18
		V.Text(face, "Name", product.Name, UDim2.new(1, -218, 0, 60), UDim2.fromOffset(204, 10), 31, nil, true)
		local effect = V.Text(face, "Effect", "", UDim2.new(1, -228, 0, 48), UDim2.fromOffset(207, 71), 21, nil, true)
		local level = V.Text(card, "Level", "", UDim2.new(1, -228, 0, 26), UDim2.fromOffset(207, 128), 19, Color3.fromRGB(255, 237, 135), true)
		level.ZIndex = 12
		local progress = M.Progress(face, "LevelProgress", Color3.fromRGB(253, 223, 71), UDim2.new(1, -232, 0, 10), UDim2.fromOffset(207, 161))
		progress.Text.Visible = false
		local button = M.Action(card, "Buy", "", M.Green, UDim2.new(1, -226, 0, 56), UDim2.fromOffset(204, 184), 26)
		button.Root.Activated:Connect(function() buy(product.Id) end)
		states[product.Id] = {Card = card, Effect = effect, Level = level, Progress = progress, Buy = button}
	end
	local fit = Instance.new("UIScale")
	fit.Name, fit.Parent = "FitScale", window
	local function resize()
		local size = gui.AbsoluteSize
		local width = if size.X < size.Y then 620 else 900
		local scale = math.min(1, math.max(1, size.X - 20) / width, math.max(1, size.Y - 24) / 520)
		fit.Scale = scale
		window.Size = UDim2.fromOffset(width, math.min(if size.X < size.Y then math.huge else 810, math.max(520, (size.Y - 24) / scale)))
		local constraint = window:FindFirstChildOfClass("UISizeConstraint")
		if constraint then constraint:Destroy() end
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(resize)
	resize()
	M.Animate(gui, list)
	local api = {Window = window, List = list, Close = header.Close, Cards = cards}
	function api.Update(player: Player, section: string)
		local miles = (player:GetAttribute("Miles") :: number?) or 0
		balance.Text = `{Economy.FormatNumber(miles)} Miles`
		for key, tab in tabs do
			local color = if key == section then M.Gold else Color3.fromRGB(71, 132, 211)
			tab.Gradient.Color = ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.2), color)
		end
		for _, product in products do
			local state = states[product.Id]
			state.Card.Visible = (product.Section or "Run") == section
			local level = (player:GetAttribute("Upgrade_" .. product.Id) :: number?) or 0
			local max = #product.Prices
			local shown = if product.PerLevel < 1 then math.floor(product.PerLevel * 100 + 0.5) else product.PerLevel
			state.Effect.Text = if product.Id == "GhostSpace" then "Place 2 more ghosts and earn more Miles!" elseif product.Id == "Incubators" then "Hatch one more suitcase at the same time!" elseif product.Id == "RackSpace" then "Keep 2 more suitcases on your rack!" else string.format(product.Effect, shown) .. (if max > 1 then " per level" else "")
			state.Level.Text = if product.Id == "GhostSpace" then `{Config.Cell.Pads + level * 2} GHOST SPACES / LEVEL {level}/{max}` elseif product.Id == "Incubators" then `{Config.Cell.Machines + level} HATCHERS / LEVEL {level}/{max}` elseif product.Id == "RackSpace" then `{Config.Cell.RackSpots + level * 2} RACK SPOTS / LEVEL {level}/{max}` else `LEVEL {level}/{max}`
			M.SetProgress(state.Progress, level / max, "")
			local price = product.Prices[level + 1]
			local affordable = price ~= nil and miles >= price
			state.Buy.Price.Text = if price then `{Economy.FormatNumber(price)} MILES` else "MAX LEVEL"
			state.Buy.Root.Active = affordable
			local color = if not price then Color3.fromRGB(92, 153, 167) elseif affordable then M.Green else Color3.fromRGB(107, 125, 150)
			state.Buy.Gradient.Color = ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.18), color)
		end
	end
	return api
end
return View
