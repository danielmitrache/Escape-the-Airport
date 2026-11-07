--!strict
-- Phones and tablets: the run's HUD lives in the bottom corners on a computer, which on a touch
-- screen is under the thumbstick (left) and the jump and action buttons (right). There, the two
-- stacks move to the top corners instead, under the Miles counter and the tutorial's Skip button.
-- Windows bigger than the screen (the Registry) are scaled down to fit, and key hints in brackets
-- ("[F] FLASHLIGHT") are dropped: there are no keys. Nothing changes on a computer.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local MobileLayoutController = {}

-- Below the Miles chip (12 + 32) and an 8px gap.
local TOP = 52
-- One row per chip (24) plus the 8px gap between HUD elements.
local LINE = 32
local SIDE = 16

-- [ScreenGui] = { [child] = row from the top, in lines }
local LEFT: { [string]: { [string]: number } } = {
	MalaiseHUD = { Label = 0, Bar = 1 },
	PizzaHUD = { Label = 2 },
}
local RIGHT: { [string]: { [string]: number } } = {
	FlashlightHUD = { Label = 0, Bar = 1 },
	KeycardHUD = { Label = 2, MasterLabel = 3 },
	SuitcaseHUD = { List = 4 },
}
-- Windows that are scaled down when the screen is smaller than they are.
-- (The Registry fits itself: RegistryController.)
local FIT = { ShopHUD = "Window", GhostChoiceHUD = "Window" }
local FIT_MARGIN = 16

local playerGui: PlayerGui

local function place(gui: Instance, rows: { [string]: number }, right: boolean)
	-- Rows are counted below the top bar; a GUI that ignores the inset starts above it.
	local top = TOP + (if gui:IsA("ScreenGui") and gui.IgnoreGuiInset then GuiService:GetGuiInset().Y else 0)
	for name, row in rows do
		local child = gui:FindFirstChild(name) :: GuiObject?
		if child then
			child.AnchorPoint = Vector2.new(if right then 1 else 0, 0)
			child.Position = UDim2.new(if right then 1 else 0, if right then -SIDE else SIDE, 0, top + row * LINE)
		end
	end
end

-- The run's board line ("GATE 12") sits top centre, on the same row as the Miles chip, which on a
-- phone it runs into. It moves down to the stacks' first row, between them, as wide as fits; on a
-- screen too narrow for that, under both stacks. Its text shrinks rather than overflowing.
local BOARD_MAX_WIDTH = 440
local BOARD_MIN_WIDTH = 200
local STACK_WIDTH = 190
local STACK_ROWS = 5

local function fitBoard(gui: Instance)
	local label = gui:FindFirstChild("BoardText") :: TextLabel?
	if not label then
		return
	end
	local constraint = label:FindFirstChildOfClass("UITextSizeConstraint")
	if not constraint then
		local newConstraint = Instance.new("UITextSizeConstraint")
		newConstraint.MaxTextSize = label.TextSize
		newConstraint.MinTextSize = 9
		newConstraint.Parent = label
	end
	label.TextScaled = true
	local function refresh()
		local viewport = workspace.CurrentCamera.ViewportSize
		local top = TOP + (if gui:IsA("ScreenGui") and gui.IgnoreGuiInset then GuiService:GetGuiInset().Y else 0)
		-- Free width between the left and the right stack, with the 8px gap on both sides.
		local between = viewport.X - 2 * (SIDE + STACK_WIDTH + 8)
		label.AnchorPoint = Vector2.new(0.5, 0)
		if between >= BOARD_MIN_WIDTH then
			label.Size = UDim2.fromOffset(math.min(BOARD_MAX_WIDTH, between), label.Size.Y.Offset)
			label.Position = UDim2.new(0.5, 0, 0, top)
		else
			label.Size = UDim2.fromOffset(math.min(BOARD_MAX_WIDTH, viewport.X - 2 * SIDE), label.Size.Y.Offset)
			label.Position = UDim2.new(0.5, 0, 0, top + STACK_ROWS * LINE)
		end
	end
	refresh()
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(refresh)
end

local function fit(gui: Instance, windowName: string)
	local window = gui:FindFirstChild(windowName) :: GuiObject?
	if not window then
		return
	end
	local scale = window:FindFirstChild("FitScale") :: UIScale?
	if not scale then
		local newScale = Instance.new("UIScale")
		newScale.Name = "FitScale"
		newScale.Parent = window
		scale = newScale
	end
	local function refresh()
		local viewport = workspace.CurrentCamera.ViewportSize
		-- The window's own size at scale 1 (offset and scale parts).
		local width = window.Size.X.Offset + window.Size.X.Scale * viewport.X
		local height = window.Size.Y.Offset + window.Size.Y.Scale * viewport.Y
		local fits = math.min(1, (viewport.X - FIT_MARGIN) / math.max(width, 1), (viewport.Y - FIT_MARGIN) / math.max(height, 1))
		;(scale :: UIScale).Scale = fits
	end
	refresh()
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(refresh)
end

-- "[F] FLASHLIGHT" -> "FLASHLIGHT": no keys to press on a touch screen. Only a single key in
-- brackets, so "[DATA EXPUNGED]" stays.
local function stripKeys(text: string): string
	local stripped = string.gsub(text, "%[%w%]%s*", "")
	stripped = string.gsub(stripped, "%s+$", "")
	return stripped
end

local function watchText(object: Instance)
	if not (object:IsA("TextLabel") or object:IsA("TextButton")) then
		return
	end
	local label = object :: TextLabel
	local function refresh()
		local stripped = stripKeys(label.Text)
		if stripped ~= label.Text then
			label.Text = stripped
		end
	end
	label:GetPropertyChangedSignal("Text"):Connect(refresh)
	refresh()
end

local function apply(gui: Instance)
	if gui:IsA("ScreenGui") then
		gui.DescendantAdded:Connect(watchText)
		for _, descendant in gui:GetDescendants() do
			watchText(descendant)
		end
	end
	if LEFT[gui.Name] then
		place(gui, LEFT[gui.Name], false)
	end
	if RIGHT[gui.Name] then
		place(gui, RIGHT[gui.Name], true)
	end
	if FIT[gui.Name] then
		fit(gui, FIT[gui.Name])
	end
	if gui.Name == "BoardHUD" then
		fitBoard(gui)
	end
end

function MobileLayoutController.Start()
	if not UserInputService.TouchEnabled then
		return
	end
	playerGui = Players.LocalPlayer:WaitForChild("PlayerGui") :: PlayerGui
	-- HUDs that reset with the character come back as new copies.
	playerGui.ChildAdded:Connect(function(child: Instance)
		task.defer(apply, child)
	end)
	for _, child in playerGui:GetChildren() do
		apply(child)
	end
end

return MobileLayoutController
