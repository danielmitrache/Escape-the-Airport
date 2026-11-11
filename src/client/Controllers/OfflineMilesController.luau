--!strict
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local Config = require(RS.Shared.Config) :: any
local Art = require(RS.Shared.UIAssets)
local Menu = require(script.Parent.MenuVisuals)
local Visuals = require(script.Parent.ShopVisuals)
local WindowUtil = require(script.Parent.WindowUtil)
local Controller = {}

local function formatMiles(value: number): string
	local digits = string.format("%.0f", value)
	return (digits:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", ""))
end

function Controller.Start()
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")
	local claim = RS:WaitForChild("Remotes"):WaitForChild("ClaimOfflineMiles") :: RemoteEvent
	local product: any
	for _, entry in Config.Monetization.Products do
		if entry.Id == "DoubleOfflineMiles" then
			product = entry
			break
		end
	end
	local gui = Instance.new("ScreenGui")
	gui.Name, gui.ResetOnSpawn, gui.DisplayOrder = "OfflineMilesHUD", false, 36
	gui.Enabled, gui.ZIndexBehavior = false, Enum.ZIndexBehavior.Sibling
	local dim = Instance.new("TextButton")
	dim.Name, dim.Text, dim.Size = "Backdrop", "", UDim2.fromScale(1, 1)
	dim.BackgroundColor3, dim.BackgroundTransparency = Color3.fromRGB(8, 12, 22), 0.32
	dim.AutoButtonColor, dim.Selectable, dim.BorderSizePixel = false, false, 0
	dim.Parent = gui
	local window, face = Visuals.Panel(gui, "Window", Color3.fromRGB(46, 78, 149))
	window.Size, window.Position = UDim2.fromOffset(560, 374), UDim2.fromScale(0.5, 0.5)
	window.AnchorPoint, window.ZIndex = Vector2.new(0.5, 0.5), 2
	local scale = Instance.new("UIScale")
	scale.Parent = window
	local function fit()
		local size = gui.AbsoluteSize
		scale.Scale = math.max(0.1, math.min(1, (size.X - 24) / 560, (size.Y - 24) / 390))
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	Visuals.Text(face, "Title", "WELCOME BACK!", UDim2.fromOffset(516, 49), UDim2.fromOffset(22, 14), 36)
	Visuals.Image(face, "Ghost", Art.Ghosts, UDim2.fromOffset(108, 108), UDim2.fromOffset(226, 62))
	Visuals.Text(face, "Summary", "Your ghosts earned while you were away", UDim2.fromOffset(516, 29), UDim2.fromOffset(22, 172), 22)
	local amountLabel = Visuals.Text(face, "Amount", "", UDim2.fromOffset(516, 56), UDim2.fromOffset(22, 201), 43, Color3.fromRGB(255, 223, 105))
	local status = Visuals.Text(face, "Status", "", UDim2.fromOffset(516, 24), UDim2.fromOffset(22, 258), 18)
	local buttonSize = UDim2.fromOffset(250, 66)
	local collect = Menu.Action(face, "Collect", "COLLECT", Color3.fromRGB(116, 122, 132), buttonSize, UDim2.fromOffset(22, 288), 32)
	collect.Root.Depth.BackgroundColor3 = Color3.fromRGB(57, 62, 71)
	local double = Visuals.Button(face, "Double", buttonSize, UDim2.fromOffset(288, 288), 32)
	double.Gradient.Color = ColorSequence.new(Menu.Green:Lerp(Color3.new(1, 1, 1), 0.15), Menu.Green)
	double.Price.Text = if product then tostring(product.Price) else ""
	local priceRow = double.Price.Parent :: Frame
	local multiplier = Visuals.Text(priceRow, "Multiplier", "2x", UDim2.fromOffset(0, 54), UDim2.new(), 32)
	multiplier.LayoutOrder, multiplier.ZIndex = 0, 25
	multiplier.AutomaticSize, multiplier.TextWrapped = Enum.AutomaticSize.X, false
	local gap = Visuals.Frame(priceRow, "PriceGap", UDim2.fromOffset(10, 1), UDim2.new())
	gap.LayoutOrder = 1
	(priceRow:FindFirstChildOfClass("UIListLayout") :: UIListLayout).Padding = UDim.new(0, 6)
	local icon = double.Robux :: ImageLabel
	icon.Size, icon.LayoutOrder, icon.ImageTransparency = UDim2.fromOffset(32, 32), 2, 1
	double.Price.LayoutOrder = 3
	local black = Color3.new(0, 0, 0)
	-- Offset copies follow the transparent shape of the Robux image.
	for i = 0, 7 do
		local angle = i * math.pi / 4
		local offset = UDim2.fromOffset(3 * math.cos(angle), 3 * math.sin(angle))
		local outline = Visuals.Image(icon, "Outline", icon.Image, UDim2.fromScale(1, 1), offset, 25)
		outline.ImageColor3 = black
	end
	for _, offset in {Vector2.zero, Vector2.new(1, 0), Vector2.new(-1, 0), Vector2.new(0, 1), Vector2.new(0, -1)} do
		Visuals.Image(icon, "Symbol", icon.Image, UDim2.fromScale(1, 1), UDim2.fromOffset(offset.X, offset.Y), 26)
	end
	for _, label in {collect.Price, multiplier, double.Price} do
		local stroke = label:FindFirstChildOfClass("UIStroke")
		if stroke then
			stroke.Color = black
			stroke.Thickness = 3
		end
	end
	collect.Price.TextScaled = false
	collect.Root.Modal = true
	collect.Root.NextSelectionRight, double.Root.NextSelectionLeft = double.Root, collect.Root

	local shownAmount = 0
	local function refresh()
		shownAmount = (player:GetAttribute("OfflineMilesPending") :: number?) or 0
		local busy = player:GetAttribute("OfflineDoubleBusy") == true
		local credit = player:GetAttribute("OfflineDoubleCredit") == true
		local canDouble = product ~= nil and product.ProductId > 0 and not credit
		amountLabel.Text = `+{formatMiles(shownAmount)} MILES`
		status.Text = if busy then "Waiting for Roblox purchase…" elseif credit then "Your purchased ×2 bonus is ready" else ""
		collect.Price.Text = if credit then "COLLECT ×2" else "COLLECT"
		collect.Root.Active, collect.Root.Selectable = not busy, not busy
		double.Root.Visible = canDouble
		double.Root.Active, double.Root.Selectable = canDouble and not busy, canDouble and not busy
		collect.Root.Size = if canDouble then buttonSize else UDim2.fromOffset(516, 66)
		local open = shownAmount > 0 and player:GetAttribute("OfflineClaimEligible") == true
			and player:GetAttribute("DataLoaded") == true and player:GetAttribute("RunId") == nil
		if open and not gui.Enabled then WindowUtil.CloseOthers(gui.Name) end
		gui.Enabled = open
	end
	collect.Root.Activated:Connect(function()
		if gui.Enabled and collect.Root.Active then claim:FireServer("Collect", shownAmount) end
	end)
	double.Root.Activated:Connect(function()
		if gui.Enabled and double.Root.Active then claim:FireServer("Double", shownAmount) end
	end)
	for _, name in { "OfflineMilesPending", "OfflineDoubleBusy", "OfflineDoubleCredit", "OfflineClaimEligible", "DataLoaded", "RunId" } do
		player:GetAttributeChangedSignal(name):Connect(refresh)
	end
	gui.Parent = playerGui
	fit()
	refresh()
end

return Controller
