--!strict
-- The run's touch buttons (Use, Eat, Sit), on phones and tablets only. ContextActionService's own
-- buttons place themselves around the jump button wherever there is room, which on a small screen
-- is half off it. These sit in a fixed arc beside the jump button instead, sized from it, and show
-- only inside a run. Each one calls the same function as its key.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local RunUtil = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("RunUtil") :: ModuleScript) :: any

local TouchButtons = {}

-- Around the jump button's centre, in jump-button sizes: left, up-left, up, far left.
local SLOTS = { Vector2.new(-1.15, 0.05), Vector2.new(-0.85, -0.95), Vector2.new(0.05, -1.2), Vector2.new(-2.15, 0.05) }
local SCALE = 0.72
local MARGIN = 8

type Entry = { button: TextButton, slot: number }

local gui: ScreenGui? = nil
local entries: { Entry } = {}
local inRun = false

local function getJumpButton(): GuiObject?
	local playerGui = Players.LocalPlayer:FindFirstChild("PlayerGui")
	local touchGui = playerGui and playerGui:FindFirstChild("TouchGui")
	local frame = touchGui and touchGui:FindFirstChild("TouchControlFrame")
	return frame and frame:FindFirstChild("JumpButton") :: GuiObject?
end

local function layout()
	local screen = gui
	if not screen then
		return
	end
	local camera = workspace.CurrentCamera
	local viewport = camera.ViewportSize
	local jump = getJumpButton()
	-- Where the jump button is, or where Roblox puts it on a small screen.
	local size = if jump and jump.AbsoluteSize.X > 0 then jump.AbsoluteSize.X else 70
	local center = if jump and jump.AbsoluteSize.X > 0
		then jump.AbsolutePosition + jump.AbsoluteSize / 2
		else Vector2.new(viewport.X - 60, viewport.Y - 55)
	-- Our GUI and the TouchGui may differ by the top bar inset.
	local touchGui = jump and jump:FindFirstAncestorOfClass("ScreenGui")
	screen.IgnoreGuiInset = if touchGui then touchGui.IgnoreGuiInset else false
	local buttonSize = math.floor(size * SCALE)
	for _, entry in entries do
		local offset = SLOTS[entry.slot] * size
		-- While the game loads the viewport can be tiny; the upper bound must not fall below the lower.
		local x = math.clamp(center.X + offset.X - buttonSize / 2, MARGIN, math.max(MARGIN, viewport.X - buttonSize - MARGIN))
		local y = math.clamp(center.Y + offset.Y - buttonSize / 2, MARGIN, math.max(MARGIN, viewport.Y - buttonSize - MARGIN))
		entry.button.Size = UDim2.fromOffset(buttonSize, buttonSize)
		entry.button.Position = UDim2.fromOffset(x, y)
	end
end

local function refresh()
	local screen = gui
	if screen then
		screen.Enabled = UserInputService.TouchEnabled and inRun
		layout()
	end
end

local function getGui(): ScreenGui
	if gui then
		return gui
	end
	local screen = Instance.new("ScreenGui")
	screen.Name = "TouchButtonsHUD"
	screen.ResetOnSpawn = false
	screen.DisplayOrder = 5
	screen.Enabled = false
	screen.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	gui = screen
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(layout)
	RunUtil.WatchMyRun(function(run: Instance?)
		inRun = run ~= nil
		refresh()
	end)
	-- The TouchGui comes and goes with the character, and a touch screen can show up after the start
	-- (Studio's phone emulator, turned on during a test).
	task.spawn(function()
		while true do
			task.wait(1)
			refresh()
		end
	end)
	return screen
end

-- A button in the arc beside the jump button (slot 1 to 4); returns it for the caller to dim.
function TouchButtons.Add(title: string, slot: number, callback: () -> ()): TextButton
	local button = Instance.new("TextButton")
	button.Name = title
	button.AnchorPoint = Vector2.zero
	button.BackgroundColor3 = Color3.fromRGB(20, 20, 24)
	button.BackgroundTransparency = 0.35
	button.AutoButtonColor = true
	button.Font = Enum.Font.FredokaOne
	button.TextScaled = true
	button.TextColor3 = Color3.fromRGB(240, 240, 235)
	button.Text = title
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = button
	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Color = Color3.fromRGB(255, 255, 255)
	stroke.Transparency = 0.6
	stroke.Thickness = 2
	stroke.Parent = button
	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0.3, 0)
	padding.PaddingBottom = UDim.new(0.3, 0)
	padding.PaddingLeft = UDim.new(0.12, 0)
	padding.PaddingRight = UDim.new(0.12, 0)
	padding.Parent = button
	button.Activated:Connect(function()
		if button:GetAttribute("Disabled") ~= true then
			callback()
		end
	end)
	button.Parent = getGui()
	table.insert(entries, { button = button, slot = slot })
	refresh()
	return button
end

-- Dimmed and dead while what it does is not possible.
function TouchButtons.SetEnabled(button: TextButton, enabled: boolean)
	if (button:GetAttribute("Disabled") == true) == not enabled then
		return
	end
	button:SetAttribute("Disabled", not enabled)
	button.AutoButtonColor = enabled
	button.TextTransparency = if enabled then 0 else 0.6
	button.BackgroundTransparency = if enabled then 0.35 else 0.7
end

local function find(title: string): TextButton?
	for _, entry in entries do
		if entry.button.Name == title then
			return entry.button
		end
	end
	return nil
end

function TouchButtons.GetButton(title: string): TextButton?
	return find(title)
end

-- A button that calls for attention (the tutorial's flashlight): it glows and pulses until turned off.
local highlights: { [TextButton]: thread } = {}
function TouchButtons.SetHighlight(title: string, on: boolean, color: Color3?)
	local button = find(title)
	if not button then
		return
	end
	local stroke = button:FindFirstChildOfClass("UIStroke") :: UIStroke
	local scale = button:FindFirstChildOfClass("UIScale") or Instance.new("UIScale")
	scale.Parent = button
	local running = highlights[button]
	if running then
		task.cancel(running)
		highlights[button] = nil
	end
	if not on then
		stroke.Color = Color3.fromRGB(255, 255, 255)
		stroke.Transparency = 0.6
		stroke.Thickness = 2
		scale.Scale = 1
		return
	end
	stroke.Color = color or Color3.fromRGB(70, 225, 255)
	stroke.Transparency = 0
	highlights[button] = task.spawn(function()
		while true do
			local pulse = (math.sin(os.clock() * 6) + 1) / 2
			scale.Scale = 1 + pulse * 0.18
			stroke.Thickness = 2 + pulse * 3
			task.wait()
		end
	end)
end

return TouchButtons
