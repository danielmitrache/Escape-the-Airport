--!strict
local RS = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local V = require(script.Parent.ShopVisuals)
local M = require(script.Parent.MenuVisuals)
local Art = require(RS.Shared.UIAssets)
local Economy = require(RS.Shared.Economy) :: any
local Preview = require(RS.Shared.UpgradePreview)
local View = {}
local ART: {[string]: any} = {
	GhostSpace = {Art.Ghosts, Color3.fromRGB(166, 67, 245), "+2 GHOSTS"},
	Incubators = {Art.Hatch, Color3.fromRGB(0, 164, 242), "+1 HATCHER"},
	RackSpace = {Art.Inventory, Color3.fromRGB(226, 96, 70), "+2 SPOTS"},
	Battery = {Art.Energy, Color3.fromRGB(27, 177, 190), "LAST LONGER"},
	Malaise = {Art.Shield, Color3.fromRGB(157, 61, 228), "STAY STRONG"},
	Respirator = {Art.Respirator, Color3.fromRGB(120, 150, 70), "BREATHE EASY", (Art :: any).RespiratorLocked},
	Sensor = {Art.HeartbeatSensor, Color3.fromRGB(190, 65, 85), "SENSE IT", (Art :: any).HeartbeatSensorLocked},
	Delay = {Art.PAJammer, Color3.fromRGB(230, 140, 40), "NOT YET", (Art :: any).PAJammerLocked},
	Adrenaline = {Art.Adrenaline, Color3.fromRGB(150, 160, 110), "MOVE NOW", (Art :: any).AdrenalineLocked},
	PackedLunch = {Art.Pizza, Color3.fromRGB(230, 120, 60), "EAT LATER"},
}
local DESCRIPTIONS: {[string]: string} = {
	Battery = "Keep your flashlight on longer.",
	Malaise = "Base Malaise gain per second. Lower is better.",
	Respirator = "Filters Purge Gas and reduces its slowdown.",
	Sensor = "Detects nearby entities.",
	Delay = "Delays The Announcement. Has to recharge after each use.",
	Adrenaline = "Move 1.5x faster for a short burst. Recharges after the boost ends.",
	PackedLunch = "Start every run with pizza slices in your pocket.",
	GhostSpace = "Place more ghosts to earn more cash.",
	Incubators = "Hatch more suitcases at the same time.",
	RackSpace = "Keep more suitcases on your rack.",
}
-- A product without its own art still gets a card rather than breaking the whole desk.
local FALLBACK_ART = {Art.Energy, Color3.fromRGB(120, 130, 150), "UPGRADE"}

-- An upgrade's card art and colour, for other screens (the hangar's "you can afford" nudge).
function View.Art(id: string): (string, Color3)
	local art = ART[id] or FALLBACK_ART
	return art[1], art[2]
end

function View.New(gui: ScreenGui, products: {any}, buy: (string) -> (), title: string): any
	local window = gui:WaitForChild("Window") :: Frame
	for _, node in window:GetChildren() do node:Destroy() end
	gui.DisplayOrder, gui.ZIndexBehavior = 25, Enum.ZIndexBehavior.Sibling
	window.AnchorPoint, window.Position = Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.5)
	local header = M.Header(gui, window, title, M.Gold)
	local balance = V.Text(header.Header, "Balance", "", UDim2.new(0.36, -10, 0, 54), UDim2.new(0.54, -42, 0, 15), 27, M.Green)
	local list = Instance.new("ScrollingFrame")
	list.Name, list.Position, list.Size = "List", UDim2.fromOffset(16, 102), UDim2.new(1, -32, 1, -118)
	list.BackgroundTransparency, list.BorderSizePixel, list.ScrollBarThickness, list.ZIndex = 1, 0, 7, 3
	list.ScrollingDirection, list.AutomaticCanvasSize, list.CanvasSize = Enum.ScrollingDirection.Y, Enum.AutomaticSize.Y, UDim2.new()
	list.Parent = window
	local padding = Instance.new("UIPadding")
	padding.PaddingLeft, padding.PaddingRight, padding.PaddingTop, padding.PaddingBottom = UDim.new(0, 7), UDim.new(0, 18), UDim.new(0, 7), UDim.new(0, 16)
	padding.Parent = list
	local layout = Instance.new("UIListLayout")
	layout.SortOrder, layout.Padding, layout.Parent = Enum.SortOrder.LayoutOrder, UDim.new(0, 22), list
	local cards, states = {}, {}
	for index, product in products do
		local art = ART[product.Id] or FALLBACK_ART
		local card, face = V.Panel(list, "Card_" .. product.Id, art[2])
		card.Size, card.LayoutOrder = UDim2.new(1, 0, 0, 254), index
		cards[product.Id] = card
		local illustration = V.Frame(face, "Illustration", UDim2.fromOffset(180, 180), UDim2.fromOffset(9, 0), nil, 3)
		V.Burst(illustration, UDim2.fromOffset(220, 220), UDim2.fromScale(0.5, 0.5))
		local image = V.Image(illustration, "UpgradeArt", art[1], UDim2.fromOffset(170, 170), UDim2.fromScale(0.5, 0.5), 5)
		image.AnchorPoint = Vector2.new(0.5, 0.5)
		-- Move the whole illustration so the icon always stays centered on its rays.
		V.Float(illustration, 4, index)
		local badge = V.Badge(face, art[3], art[2]:Lerp(M.Ink, 0.4), UDim2.fromOffset(180, 30), UDim2.fromOffset(9, 180))
		badge.BadgeText.TextSize = 21
		V.Text(face, "Name", product.Name, UDim2.new(1, -210, 0, 36), UDim2.fromOffset(198, 7), 31, nil, true)
		local isJammer = product.Id == "Delay"
		V.Text(face, "Effect", DESCRIPTIONS[product.Id] or product.Hint or "Upgrade your equipment.", UDim2.new(1, -212, 0, if isJammer then 72 else 48), UDim2.fromOffset(198, 49), 24, nil, true)
		local comparison = V.Text(face, "Comparison", "", UDim2.new(1, -212, 0, if isJammer then 55 else 81), UDim2.fromOffset(198, if isJammer then 129 else 103), 24, Color3.fromRGB(192, 255, 208), true)
		comparison.TextYAlignment = Enum.TextYAlignment.Center
		local statScale = Instance.new("UIScale")
		statScale.Parent = comparison
		local level = V.Text(card, "Level", "", UDim2.fromOffset(180, 26), UDim2.fromOffset(9, 214), 23, Color3.fromRGB(255, 237, 135))
		level.ZIndex = 12
		local progress = M.Progress(face, "LevelProgress", Color3.fromRGB(253, 223, 71), UDim2.fromOffset(168, 6), UDim2.fromOffset(15, 244))
		progress.Text.Visible = false
		local button = M.Action(card, "Buy", "", M.Green, UDim2.new(1, -212, 0, 46), UDim2.fromOffset(198, 196), 30)
		local lockedFace: Frame? = nil
		if product.UnlockGate then
			lockedFace = V.Frame(card, "LockedFace", UDim2.fromScale(1, 1), UDim2.new(), Color3.fromRGB(88, 93, 101), 30)
			lockedFace.ClipsDescendants = true
			V.Corner(lockedFace, 18)
			V.Stroke(lockedFace, Color3.fromRGB(171, 177, 184), 4)
			V.Gradient(lockedFace, Color3.fromRGB(88, 93, 101))
			V.Texture(lockedFace, Art.ShopDiagonal, 0.82, 340)
			local lockedImage = V.Image(lockedFace, "LockedArt", art[4] or art[1], UDim2.fromOffset(170, 170), UDim2.fromOffset(99, 127), 32)
			lockedImage.AnchorPoint = Vector2.new(0.5, 0.5)
			local lockedName = V.Text(lockedFace, "Name", product.Name, UDim2.new(1, -210, 0, 76), UDim2.fromOffset(198, 44), 31, Color3.fromRGB(228, 231, 235), true)
			lockedName.ZIndex = 32
			local gate = V.Text(lockedFace, "UnlockGate", `UNLOCKS AT GATE {product.UnlockGate}`, UDim2.new(1, -218, 0, 72), UDim2.fromOffset(198, 132), 30, Color3.fromRGB(198, 205, 215), true)
			gate.ZIndex = 32
		end
		local state = {Card = card, Face = face, LockedFace = lockedFace, Comparison = comparison, StatScale = statScale, Level = level, Progress = progress, Buy = button, Badge = badge, CanBuy = false, LastLevel = nil, Pulse = nil, Pop = nil}
		button.Root.Activated:Connect(function() if state.CanBuy then buy(product.Id) end end)
		states[product.Id] = state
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
	function api.Update(player: Player)
		local miles = (player:GetAttribute("Miles") :: number?) or 0
		balance.Text = `{Economy.FormatCash(miles)}`
		for _, product in products do
			local state = states[product.Id]
			local level = (player:GetAttribute("Upgrade_" .. product.Id) :: number?) or 0
			local max = #product.Prices
			local locked = product.UnlockGate ~= nil and ((player:GetAttribute("BestGate") :: number?) or 0) < product.UnlockGate
			state.Face.Visible = not locked
			state.Level.Visible = not locked
			state.Buy.Root.Visible = not locked
			if state.LockedFace then state.LockedFace.Visible = locked end
			state.Comparison.Text = if locked then "" else Preview.Text(product, level)
			if not locked and state.LastLevel ~= nil and level > state.LastLevel and gui.Enabled then
				if state.Pulse then state.Pulse:Cancel() end
				if state.Pop then state.Pop:Cancel() end
				state.Comparison.TextColor3 = Color3.fromRGB(192, 255, 208)
				state.StatScale.Scale = 1
				local pulse = TweenInfo.new(0.18, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, 2, true)
				state.Pulse = TweenService:Create(state.Comparison, pulse, {TextColor3 = Color3.fromRGB(40, 255, 85)})
				state.Pop = TweenService:Create(state.StatScale, pulse, {Scale = 1.025})
				state.Pulse:Play()
				state.Pop:Play()
			end
			state.LastLevel = level
			state.Level.Text = `LEVEL {level}/{max}`
			M.SetProgress(state.Progress, level / max, "")
			local price = product.Prices[level + 1]
			local tutorialStep = player:GetAttribute("TutorialStep")
			local required = if tutorialStep == "UpgradeBattery" then "Battery" elseif tutorialStep == "UpgradeMalaise" then "Malaise" else nil
			local affordable = not locked and price ~= nil and miles >= price and (required == nil or required == product.Id)
			state.CanBuy = affordable
			state.Buy.Price.Text = if locked then `UNLOCKS AT GATE {product.UnlockGate}` elseif price then `{Economy.FormatCash(price)}` else "MAX LEVEL"
			state.Buy.Root.Active = affordable
			local color = if locked then Color3.fromRGB(83, 91, 108) elseif not price then Color3.fromRGB(92, 153, 167) elseif affordable then M.Green else Color3.fromRGB(107, 125, 150)
			state.Buy.Gradient.Color = ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.18), color)
		end
	end
	return api
end
return View
