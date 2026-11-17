--!strict
-- Phones and tablets: windows bigger than the screen are scaled down to fit (the Registry fits
-- itself), and key hints in brackets ("[E] OPEN") are dropped because there are no keys. Whether
-- this is a phone is asked each time, since Studio's emulator can be turned on after the start.
-- The run's own HUD lays itself out (RunHudController). Nothing changes on a computer.

local Players = game:GetService("Players")

local Windows = require(script.Parent.WindowUtil) :: any
local InputHints = require(script.Parent.InputHints) :: any

local MobileLayoutController = {}

local FIT = { GhostChoiceHUD = "Window" }
local FIT_MARGIN = 16

local playerGui: PlayerGui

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
		-- A tablet or phone with a controller keeps its hints: GamepadController shows the buttons.
		if stripped ~= label.Text and Windows.IsMobile() and not InputHints.UsingGamepad() then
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
end

function MobileLayoutController.Start()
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
