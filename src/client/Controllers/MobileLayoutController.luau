--!strict
-- Phones and tablets: the run's HUD lives in the bottom corners on a computer, which on a touch
-- screen is under the thumbstick (left) and the jump and action buttons (right). There, the two
-- stacks move to the very top corners, compact: each chip only as wide as its text, an empty one
-- takes no room, and the Miles counter is hidden during a run so the left stack can start at the
-- top. The board line ("GATE 12") sits top centre, between them. Windows bigger than the screen
-- are scaled down to fit (the Registry fits itself), and key hints in brackets ("[F] FLASHLIGHT")
-- are dropped: there are no keys. Nothing changes on a computer.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local RunUtil = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("RunUtil") :: ModuleScript) :: any

local MobileLayoutController = {}

-- Just under Roblox's top bar.
local TOP = 6
local SIDE = 10
local GAP = 4
local CHIP_HEIGHT = 20
local CHIP_TEXT = 12
local CHIP_PADDING = 6
local BAR_WIDTH = 110
local BAR_HEIGHT = 8

-- Each corner, top to bottom: { ScreenGui, child }.
local LEFT = {
	{ "MalaiseHUD", "Label" },
	{ "MalaiseHUD", "Bar" },
	{ "PizzaHUD", "Label" },
}
local RIGHT = {
	{ "FlashlightHUD", "Label" },
	{ "FlashlightHUD", "Bar" },
	{ "KeycardHUD", "Label" },
	{ "KeycardHUD", "MasterLabel" },
	{ "SuitcaseHUD", "List" },
}
local FIT = { ShopHUD = "Window", GhostChoiceHUD = "Window" }
local FIT_MARGIN = 16

local playerGui: PlayerGui
local layoutQueued = false

local function find(guiName: string, childName: string): (ScreenGui?, GuiObject?)
	local gui = playerGui:FindFirstChild(guiName) :: ScreenGui?
	return gui, gui and gui:FindFirstChild(childName) :: GuiObject?
end

-- A chip as small as its text.
local function compact(label: GuiObject)
	if not label:IsA("TextLabel") or label:GetAttribute("Compact") then
		return
	end
	label:SetAttribute("Compact", true)
	label.TextScaled = false
	label.TextSize = CHIP_TEXT
	label.AutomaticSize = Enum.AutomaticSize.X
	label.Size = UDim2.fromOffset(0, CHIP_HEIGHT)
	local padding = label:FindFirstChildOfClass("UIPadding")
	if padding then
		padding.PaddingLeft = UDim.new(0, CHIP_PADDING)
		padding.PaddingRight = UDim.new(0, CHIP_PADDING)
	end
	label:GetPropertyChangedSignal("Text"):Connect(function()
		MobileLayoutController.Queue()
	end)
end

local function stack(items: { { string } }, right: boolean)
	local y = TOP
	for _, item in items do
		local gui, child = find(item[1], item[2])
		if gui and child then
			local top = y + (if gui.IgnoreGuiInset then GuiService:GetGuiInset().Y else 0)
			local height: number
			if child:IsA("TextLabel") then
				compact(child)
				height = CHIP_HEIGHT
			elseif item[2] == "Bar" then
				child.Size = UDim2.fromOffset(BAR_WIDTH, BAR_HEIGHT)
				height = BAR_HEIGHT
			else
				height = child.AbsoluteSize.Y
			end
			child.AnchorPoint = Vector2.new(if right then 1 else 0, 0)
			child.Position = UDim2.new(if right then 1 else 0, if right then -SIDE else SIDE, 0, top)
			-- An empty chip takes no room.
			local empty = child:IsA("TextLabel") and child.Text == ""
			if not empty then
				y += height + GAP
			end
		end
	end
end

local function placeBoard()
	local gui, label = find("BoardHUD", "BoardText")
	if not gui or not label then
		return
	end
	compact(label)
	label.AnchorPoint = Vector2.new(0.5, 0)
	label.Position = UDim2.new(0.5, 0, 0, TOP + (if gui.IgnoreGuiInset then GuiService:GetGuiInset().Y else 0))
end

local function layout()
	layoutQueued = false
	stack(LEFT, false)
	stack(RIGHT, true)
	placeBoard()
end

function MobileLayoutController.Queue()
	if not layoutQueued then
		layoutQueued = true
		task.defer(layout)
	end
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
	if FIT[gui.Name] then
		fit(gui, FIT[gui.Name])
	end
	MobileLayoutController.Queue()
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
	-- Rotating the device or resizing the window lays the corners out again.
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(MobileLayoutController.Queue)
	-- No Miles counter during a run: the corner belongs to the run's HUD.
	RunUtil.WatchMyRun(function(run: Instance?)
		local miles = playerGui:FindFirstChild("MilesHUD") :: ScreenGui?
		if miles then
			miles.Enabled = run == nil
		end
		MobileLayoutController.Queue()
	end)
end

return MobileLayoutController
