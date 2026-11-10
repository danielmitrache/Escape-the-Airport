--!strict
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local V = require(script.Parent.ShopVisuals)
local Art = require(game:GetService("ReplicatedStorage").Shared.UIAssets)
local M = {}
M.Ink = Color3.fromRGB(11, 12, 19)
M.Pink = Color3.fromRGB(222, 31, 205)
M.Gold = Color3.fromRGB(255, 181, 8)
M.Green = Color3.fromRGB(98, 240, 32)

-- The red X that closes a window (the Ghost Index's, and every window that wants to match it).
function M.CloseButton(parent: Instance, position: UDim2): any
	local close = V.Button(parent, "Close", UDim2.fromOffset(66, 64), position, 40)
	close.Robux.Visible, close.Price.Text, close.Root.Modal = false, "X", true
	close.Gradient.Color = ColorSequence.new(Color3.fromRGB(255, 93, 122), Color3.fromRGB(223, 5, 44))
	return close
end

function M.Header(gui: ScreenGui, window: Frame, title: string, color: Color3, icon: string?): any
	gui:SetAttribute("IllustratedShop", true)
	window.BackgroundColor3, window.BackgroundTransparency = Color3.fromRGB(43, 47, 50), 0
	V.Corner(window, 20)
	V.Stroke(window, Color3.fromRGB(111, 123, 140), 4)
	local glass = V.Texture(window, Art.ShopGlass, 0.08)
	glass.Name, glass.ZIndex = "MenuGlass", 0
	local header = V.Frame(window, "IllustratedHeader", UDim2.new(1, -8, 0, 86), UDim2.fromOffset(4, 4), color, 5)
	V.Corner(header, 16)
	V.Gradient(header, color)
	V.Texture(header, Art.ShopDiagonal, 0.77)
	local image: ImageLabel? = nil
	if icon then
		image = V.Image(header, "HeaderIcon", icon, UDim2.fromOffset(86, 86), UDim2.fromOffset(12, -3), 8)
		V.Float(image :: ImageLabel, 2)
	end
	local label: TextLabel? = nil
	if title ~= "" then
		label = V.Text(header, "MenuTitle", title, UDim2.new(0.59, -30, 1, -10), UDim2.fromOffset(if icon then 105 else 22, 4), 44, nil, true)
	end
	local close = M.CloseButton(header, UDim2.new(1, -76, 0, 8))
	local api: any = { Header = header, Close = close.Root }
	-- A thinner bar for small screens; what is in it shrinks with it.
	function api.SetHeight(height: number)
		local k = height / 86
		header.Size = UDim2.new(1, -8, 0, height)
		if image then image.Size = UDim2.fromOffset(86 * k, 86 * k) end
		if label then
			label.TextSize = math.floor(44 * k)
			label.Position = UDim2.fromOffset(if icon then 18 + 86 * k else 22, 4)
		end
		close.Root.Size = UDim2.fromOffset(66 * k, 64 * k)
		close.Price.TextSize = math.floor(40 * k)
	end
	return api
end

function M.Action(parent: Instance, name: string, text: string, color: Color3, size: UDim2, position: UDim2, font: number?): any
	local b = V.Button(parent, name, size, position, font or 28)
	b.Robux.Visible, b.Price.Text = false, text
	b.Price.AutomaticSize = Enum.AutomaticSize.None
	b.Price.Size, b.Price.TextScaled = UDim2.new(1, -8, 1, 0), true
	local row = b.Price.Parent :: Frame
	local layout = row:FindFirstChildOfClass("UIListLayout")
	if layout then layout:Destroy() end
	row.AutomaticSize, row.Size = Enum.AutomaticSize.None, UDim2.new(1, -8, 1, -8)
	b.Gradient.Color = ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.15), color)
	return b
end

function M.Progress(parent: Instance, name: string, color: Color3, size: UDim2, pos: UDim2): any
	local bar = V.Frame(parent, name, size, pos, M.Ink, 8)
	V.Corner(bar, 16)
	V.Stroke(bar, M.Ink, 3)
	-- The fill sits in a rounded CanvasGroup that clips it, so even a sliver near 0 keeps the bar's
	-- rounded shape and the bar can show any value down to empty.
	local clip = Instance.new("CanvasGroup")
	clip.Name = "FillClip"
	clip.BackgroundTransparency = 1
	clip.Size = UDim2.fromScale(1, 1)
	clip.ZIndex = 9
	clip.Parent = bar
	V.Corner(clip, 14)
	local fill = V.Frame(clip, "Fill", UDim2.fromScale(0, 1), UDim2.new(), color, 9)
	fill.Visible = false
	V.Gradient(fill, color)
	V.Texture(fill, Art.ShopDiagonal, 0.80)
	local label = V.Text(bar, "Progress", "", UDim2.fromScale(1, 1), UDim2.new(), 29)
	label.ZIndex = 11
	return { Root = bar, Fill = fill, Text = label }
end

function M.SetProgress(bar: any, fraction: number, text: string)
	bar.Text.Text = text
	if bar.Fraction == fraction then return end
	bar.Fraction = fraction
	bar.Fill.Visible = fraction > 0
	TweenService:Create(bar.Fill, TweenInfo.new(0.45, Enum.EasingStyle.Quint), {Size = UDim2.fromScale(math.clamp(fraction, 0, 1), 1)}):Play()
end

function M.Animate(gui: ScreenGui, list: ScrollingFrame)
	RunService.RenderStepped:Connect(function() if gui.Enabled then V.Step(gui, list) end end)
end
return M
