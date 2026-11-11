--!strict
-- What every window built with the roblox-ui skill needs (ui/build_ui.py): scaling the
-- 1280x720 page to the screen, opening with a small pop, and buttons whose colour is their face's
-- gradient (the face itself is white). Not a controller: required by the ones that own a window.

local TweenService = game:GetService("TweenService")

local WindowUtil = {}

function WindowUtil.CloseOthers(except: string)
	local player = game:GetService("Players").LocalPlayer
	local playerGui = player:FindFirstChildOfClass("PlayerGui")
	if not playerGui then return end
	for _, name in { "GhostsHUD", "InventoryHUD", "ItemShopHUD", "GhostBuyerHUD", "ShopHUD", "BaseUpgradeHUD", "RegistryHUD" } do
		if name ~= except then
			local gui = playerGui:FindFirstChild(name) :: ScreenGui?
			if gui then
				if name == "RegistryHUD" then
					local window = gui:FindFirstChild("Window") :: Frame?
					if window then window.Visible = false end
				else gui.Enabled = false end
			end
		end
	end
end

-- A phone or a tablet, not a laptop that happens to have a touch screen. Studio's phone emulator
-- reports a keyboard too, so a small touch screen counts whatever it says.
function WindowUtil.IsMobile(): boolean
	local input = game:GetService("UserInputService")
	if not input.TouchEnabled then return false end
	local viewport = workspace.CurrentCamera.ViewportSize
	return not input.KeyboardEnabled or viewport.Y < 560 or viewport.X < 900
end

local REF_SIZE = Vector2.new(1280, 720)
local RESPONSIVE = { GhostBuyerHUD = true, GhostsHUD = true, InventoryHUD = true, RackFullHUD = true }
-- Laid out wider on a small landscape screen, so that its rows come out smaller there.
local WIDE_ON_PHONE = { GhostBuyerHUD = true }

-- Gradients for button faces, light at the top like the skill's depth stack.
WindowUtil.Colors = {
	Green = ColorSequence.new(Color3.fromRGB(76, 208, 8), Color3.fromRGB(145, 249, 40)),
	Gold = ColorSequence.new(Color3.fromRGB(255, 163, 0), Color3.fromRGB(255, 218, 33)),
	Grey = ColorSequence.new(Color3.fromRGB(74, 80, 96), Color3.fromRGB(110, 116, 132)),
	Red = ColorSequence.new(Color3.fromRGB(234, 20, 55), Color3.fromRGB(255, 96, 120)),
	Blue = ColorSequence.new(Color3.fromRGB(0, 147, 237), Color3.fromRGB(64, 215, 255)),
}

-- The page's UIScale, so 1280x720 fits the screen.
function WindowUtil.Fit(gui: ScreenGui)
	local canvas = gui:FindFirstChild("CanvasFrame") :: Frame
	local scale = canvas:FindFirstChildOfClass("UIScale") :: UIScale
	local size = gui.AbsoluteSize
	if size.X > 0 and size.Y > 0 then
		local width, height = gui:GetAttribute("DesignWidth"), gui:GetAttribute("DesignHeight")
		if RESPONSIVE[gui.Name] then
			local compact = size.X < 1000 or size.Y < 560
			local portrait = size.X < size.Y * 0.95
			width = if compact then (if portrait then 620 elseif WIDE_ON_PHONE[gui.Name] then 1200 else 1000) else 1200
			local fitScale = math.min(1, (size.X - 16) / width, (size.Y - 24) / 400)
			height = if compact then math.max(400, (size.Y - 24) / math.max(0.1, fitScale)) else 680
			local face = WindowUtil.Face(WindowUtil.Window(gui))
			local cards = face:FindFirstChild("Cards")
			local grid = cards and cards:FindFirstChildOfClass("UIGridLayout")
			if grid then
				if not grid:GetAttribute("BaseCellSize") then grid:SetAttribute("BaseCellSize", grid.CellSize) end
				grid.CellSize = if compact then UDim2.new(if portrait then 1 else 0.5, -12, 0, 207)
					else grid:GetAttribute("BaseCellSize") :: UDim2
			end
		end
		if typeof(width) == "number" and typeof(height) == "number" then
			WindowUtil.Window(gui).Size = UDim2.fromOffset(width, height)
			scale.Scale = math.min((size.X - 16) / width, (size.Y - 24) / height, 1)
		else scale.Scale = math.min(size.X / REF_SIZE.X, size.Y / REF_SIZE.Y) end
	end
end

function WindowUtil.Window(gui: ScreenGui): Frame
	return (gui:FindFirstChild("CanvasFrame") :: Frame):FindFirstChild("Window") :: Frame
end

-- The Face of a depth-stacked element (where its content lives).
function WindowUtil.Face(element: Instance): Frame
	return element:FindFirstChild("Face") :: Frame
end

function WindowUtil.Open(gui: ScreenGui)
	WindowUtil.Fit(gui)
	if gui.Enabled then
		return
	end
	local window = WindowUtil.Window(gui)
	local pop = window:FindFirstChildOfClass("UIScale") or Instance.new("UIScale")
	pop.Parent = window
	pop.Scale = 0.85
	TweenService:Create(pop, TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	gui.Enabled = true
end

-- A button's label text and colour; hidden buttons are made not to take clicks.
function WindowUtil.SetButton(button: GuiButton, text: string, colors: ColorSequence?, visible: boolean?)
	button.Visible = visible ~= false
	local face = button:FindFirstChild("Face") :: Frame
	local label = face:FindFirstChild("Text", true) :: TextLabel
	label.Text = text
	local gradient = face:FindFirstChildOfClass("UIGradient")
	if gradient and colors then
		gradient.Color = colors
		-- The shadow under it follows, darker, as the skill's depth stack draws it.
		local shadow = button:FindFirstChild("Shadow") :: Frame?
		if shadow then
			local base = colors.Keypoints[1].Value
			shadow.BackgroundColor3 = Color3.new(base.R * 0.55, base.G * 0.55, base.B * 0.6)
		end
	end
end

function WindowUtil.SetText(parent: Instance, name: string, text: string, color: Color3?)
	local label = parent:FindFirstChild(name, true) :: TextLabel?
	if label then
		label.Text = text
		if color then
			label.TextColor3 = color
		end
	end
end

function WindowUtil.FormatTime(seconds: number): string
	seconds = math.max(0, math.floor(seconds))
	local hours = seconds // 3600
	local minutes = (seconds % 3600) // 60
	local rest = seconds % 60
	if hours > 0 then
		return string.format("%d:%02d:%02d", hours, minutes, rest)
	end
	return string.format("%d:%02d", minutes, rest)
end

return WindowUtil
