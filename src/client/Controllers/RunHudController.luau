--!strict
-- The run's HUD, in the style of the menus. One layout on every screen: Malaise on the left, the
-- flashlight and everything carried on the right, the gate in the middle. On a computer the
-- two columns sit in the bottom corners; on a phone that is under the thumbs, so they sit in the top
-- corners, in the same arrangement, with the bars on the outer edge and the items towards the middle
-- of the screen. It only reads what the server writes on the Player, and takes no touches.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AllConfig = require(Shared:WaitForChild("Config") :: ModuleScript) :: any
local RunUtil = require(Shared:WaitForChild("RunUtil") :: ModuleScript) :: any
local Art = require(Shared.UIAssets)

local V = require(script.Parent.ShopVisuals)
local M = require(script.Parent.MenuVisuals)
local Windows = require(script.Parent.WindowUtil) :: any
local Feedback = require(script.Parent.FeedbackController) :: any
local InputHints = require(script.Parent.InputHints) :: any

local PILL_WIDTH = 270
local PILL_HEIGHT = 46
local BAR_HEIGHT = 34
local TILE = 40
local GAP = 6
local COLUMN_HEIGHT = PILL_HEIGHT + GAP + TILE
local SIDE = 12
local EDGE = 12
-- Room the gate needs between the two columns; narrower than this, it drops under them.
local GATE_ROOM = 150
local MALAISE_COLOR = Color3.fromRGB(150, 205, 90)
local MALAISE_HIGH = Color3.fromRGB(235, 60, 50)
local LIGHT_COLOR = Color3.fromRGB(255, 200, 70)
local LIGHT_LOW = Color3.fromRGB(235, 70, 55)
local EMPTY_SLOT = Color3.fromRGB(60, 66, 80)
local KEYCARD_COLOR = Color3.fromRGB(70, 150, 245)
local MASTER_COLOR = Color3.fromRGB(245, 180, 40)
local PIZZA_COLOR = Color3.fromRGB(240, 120, 40)
local OLD_ELEMENTS = {
	MalaiseHUD = { "Label", "Bar" },
	FlashlightHUD = { "Label", "Bar" },
	PizzaHUD = { "Label" },
	KeycardHUD = { "Label", "MasterLabel" },
	SuitcaseHUD = { "List" },
}

local RunHudController = {}

local player: Player
local gui: ScreenGui
local columns: { any } = {}
local malaise: any
local light: any
local lightIcon: ImageLabel
local pizza: any
local keycard: any
local master: any
local slots: { any } = {}
local slotRow: Frame
local gate: TextLabel
local gateScale: UIScale
local lastCount = 0

local function setFill(bar: any, color: Color3)
	if bar.Color ~= color then
		bar.Color = color
		;(bar.Fill:FindFirstChildOfClass("UIGradient") :: UIGradient).Color = ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.24), color:Lerp(Color3.new(0, 0, 0), 0.22))
	end
end

local function setTileColor(tile: any, color: Color3)
	tile.Gradient.Color = ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.2), color:Lerp(Color3.new(0, 0, 0), 0.25))
end

local function makeColumn(name: string, right: boolean): any
	local frame = V.Frame(gui, name, UDim2.fromOffset(PILL_WIDTH, COLUMN_HEIGHT), UDim2.new(), nil, 1)
	local scale = Instance.new("UIScale")
	scale.Parent = frame
	local pill = V.Frame(frame, "Pill", UDim2.new(1, 0, 0, PILL_HEIGHT), UDim2.new(), nil, 1)
	local row = V.Frame(frame, "Items", UDim2.new(1, 0, 0, TILE), UDim2.new(), nil, 1)
	local layout = Instance.new("UIListLayout")
	layout.FillDirection, layout.Padding = Enum.FillDirection.Horizontal, UDim.new(0, 5)
	layout.HorizontalAlignment = if right then Enum.HorizontalAlignment.Right else Enum.HorizontalAlignment.Left
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = row
	local column = { Frame = frame, Scale = scale, Pill = pill, Row = row, Right = right }
	table.insert(columns, column)
	return column
end

-- An icon on the outer edge and a bar beside it.
local function makeBar(column: any, name: string, icon: string, color: Color3): (any, ImageLabel)
	local right = column.Right
	local image = V.Image(column.Pill, "Icon", icon, UDim2.fromOffset(PILL_HEIGHT, PILL_HEIGHT), UDim2.new(if right then 1 else 0, if right then -PILL_HEIGHT else 0, 0, 0), 12)
	local bar = M.Progress(column.Pill, name, color, UDim2.new(1, -(PILL_HEIGHT + 6), 0, BAR_HEIGHT), UDim2.new(0, if right then 0 else PILL_HEIGHT + 6, 0, (PILL_HEIGHT - BAR_HEIGHT) / 2))
	bar.Root.BackgroundTransparency = 0.2
	bar.Text.TextSize = 20
	bar.Color = color
	return bar, image
end

local function makeTile(row: Frame, name: string, order: number, icon: string, color: Color3): any
	local frame = V.Frame(row, name, UDim2.fromOffset(TILE, TILE), UDim2.new(), color, 3)
	frame.LayoutOrder, frame.BackgroundTransparency = order, 0.2
	V.Corner(frame, 10)
	V.Stroke(frame, M.Ink, 2)
	local gradient = V.Gradient(frame, color)
	local image = V.Image(frame, "Icon", icon, UDim2.new(1, -6, 1, -6), UDim2.fromOffset(3, 3), 4)
	local count = V.Text(frame, "Count", "", UDim2.new(1, 0, 0, 18), UDim2.new(0, 0, 1, -17), 18, nil)
	count.TextXAlignment = Enum.TextXAlignment.Right
	local key = V.Text(frame, "Key", "", UDim2.fromOffset(16, 16), UDim2.fromOffset(2, 1), 15)
	local scale = Instance.new("UIScale")
	scale.Parent = frame
	frame.Visible = false
	return { Frame = frame, Gradient = gradient, Image = image, Count = count, Key = key, Scale = scale }
end

local function pop(tile: any)
	tile.Scale.Scale = 1.5
	TweenService:Create(tile.Scale, TweenInfo.new(0.4, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
end

local function refreshMalaise()
	local value = (player:GetAttribute("Malaise") :: number?) or 0
	M.SetProgress(malaise, value / AllConfig.Malaise.Max, "MALAISE")
	setFill(malaise, if value >= AllConfig.Malaise.HighValue then MALAISE_HIGH else MALAISE_COLOR)
end

local function refreshLight()
	local battery = (player:GetAttribute("FlashlightBattery") :: number?) or 0
	local config = AllConfig.Flashlight
	M.SetProgress(light, battery / config.MaxBattery, if Windows.IsMobile() then "LIGHT" else "[F] LIGHT")
	setFill(light, if battery < config.LowBattery then LIGHT_LOW else LIGHT_COLOR)
	lightIcon.ImageTransparency = if player:GetAttribute("FlashlightOn") == true then 0 else 0.45
end

local function refreshPizza()
	local count = (player:GetAttribute("PizzaCount") :: number?) or 0
	if count > 0 and not pizza.Frame.Visible then
		pop(pizza)
	end
	pizza.Frame.Visible = count > 0
	pizza.Count.Text = `x{count}`
	pizza.Key.Text = if Windows.IsMobile() then "" else InputHints.Key("G")
end

local function refreshKeys()
	for _, entry in { { keycard, "HasKeycard" }, { master, "HasMasterKey" } } do
		local tile, held = entry[1], player:GetAttribute(entry[2]) == true
		if held and not tile.Frame.Visible then
			pop(tile)
		end
		tile.Frame.Visible = held
	end
end

local function refreshSuitcases()
	local count = (player:GetAttribute("SuitcaseCount") :: number?) or 0
	local max = (player:GetAttribute("MaxSuitcases") :: number?) or AllConfig.Suitcases.MaxCarried
	local names = string.split((player:GetAttribute("CarriedSuitcases") :: string?) or "", ",")
	for i = #slots + 1, max do
		local tile = makeTile(slotRow, `Slot{i}`, i + 1, Art.Inventory, EMPTY_SLOT)
		slots[i] = tile
	end
	for i, tile in slots do
		tile.Frame.Visible = i <= max
		local name = names[i]
		local filled = i <= count and name ~= nil and name ~= ""
		setTileColor(tile, if filled then Feedback.GetRarityColor(name) else EMPTY_SLOT)
		tile.Frame.BackgroundTransparency = if filled then 0.1 else 0.55
		tile.Image.Visible = filled
	end
	if count > lastCount and slots[count] then
		pop(slots[count])
	end
	lastCount = count
end

local function layout()
	local viewport = workspace.CurrentCamera.ViewportSize
	local mobile = Windows.IsMobile()
	local scale = if mobile then math.clamp(viewport.Y / 500, 0.62, 0.85) else math.clamp(viewport.Y / 850, 0.85, 1.15)
	-- Never wider than the screen, whatever its shape.
	scale = math.min(scale, (viewport.X - 2 * SIDE - 8) / (2 * PILL_WIDTH))
	for _, column in columns do
		local right = column.Right
		column.Scale.Scale = scale
		column.Frame.AnchorPoint = Vector2.new(if right then 1 else 0, if mobile then 0 else 1)
		column.Frame.Position = UDim2.new(if right then 1 else 0, if right then -SIDE else SIDE, if mobile then 0 else 1, if mobile then EDGE - 6 else -EDGE)
		column.Pill.Position = UDim2.fromOffset(0, if mobile then 0 else TILE + GAP)
		column.Row.Position = UDim2.fromOffset(0, if mobile then PILL_HEIGHT + GAP else 0)
	end
	gateScale.Scale = scale
	local below = mobile and viewport.X - 2 * SIDE - 2 * PILL_WIDTH * scale < GATE_ROOM * scale
	gate.Position = UDim2.new(0.5, 0, 0, if below then EDGE - 6 + (PILL_HEIGHT + GAP) * scale else EDGE - 6)
end

-- The controllers no longer write to the old labels and bars; the vignette and the Sit hint stay.
local function removeOldElements(playerGui: PlayerGui)
	for guiName, names in OLD_ELEMENTS do
		local old = playerGui:WaitForChild(guiName)
		for _, name in names do
			local element = old:FindFirstChild(name)
			if element then
				element:Destroy()
			end
		end
	end
end

-- BoardUIController keeps writing the text; this gives the label its pill.
local function styleGate(playerGui: PlayerGui)
	gate = playerGui:WaitForChild("BoardHUD"):WaitForChild("BoardText") :: TextLabel
	CollectionService:RemoveTag(gate, "HudChip")
	for _, child in gate:GetChildren() do
		if not child:IsA("UIScale") then
			child:Destroy()
		end
	end
	gate.AnchorPoint = Vector2.new(0.5, 0)
	gate.AutomaticSize = Enum.AutomaticSize.X
	gate.Size = UDim2.fromOffset(0, 38)
	gate.BackgroundColor3, gate.BackgroundTransparency = M.Ink, 0.2
	gate.BorderSizePixel = 0
	gate.Font, gate.TextScaled, gate.TextSize = Enum.Font.FredokaOne, false, 26
	gate.TextColor3 = Color3.fromRGB(255, 225, 90)
	gate.TextStrokeTransparency = 1
	V.Corner(gate, 14)
	V.Stroke(gate, M.Ink, 3)
	local padding = Instance.new("UIPadding")
	padding.PaddingLeft, padding.PaddingRight = UDim.new(0, 16), UDim.new(0, 16)
	padding.Parent = gate
	gateScale = Instance.new("UIScale")
	gateScale.Parent = gate
end

function RunHudController.Start()
	player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui") :: PlayerGui
	removeOldElements(playerGui)
	styleGate(playerGui)

	gui = Instance.new("ScreenGui")
	gui.Name = "RunHUD"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = false
	gui.DisplayOrder = 3
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Enabled = false
	gui.Parent = playerGui

	local left = makeColumn("Left", false)
	local right = makeColumn("Right", true)
	slotRow = right.Row
	malaise = makeBar(left, "Malaise", Art.Shield, MALAISE_COLOR)
	light, lightIcon = makeBar(right, "Light", Art.Energy, LIGHT_COLOR)
	pizza = makeTile(right.Row, "Pizza", 19, Art.Pizza, PIZZA_COLOR)
	keycard = makeTile(right.Row, "Keycard", 20, Art.Key, KEYCARD_COLOR)
	master = makeTile(right.Row, "MasterKey", 21, Art.Key, MASTER_COLOR)

	for attribute, refresh in {
		Malaise = refreshMalaise,
		FlashlightBattery = refreshLight,
		FlashlightOn = refreshLight,
		PizzaCount = refreshPizza,
		HasKeycard = refreshKeys,
		HasMasterKey = refreshKeys,
		SuitcaseCount = refreshSuitcases,
		MaxSuitcases = refreshSuitcases,
		CarriedSuitcases = refreshSuitcases,
	} do
		player:GetAttributeChangedSignal(attribute):Connect(refresh)
	end
	refreshMalaise()
	refreshLight()
	refreshPizza()
	refreshKeys()
	refreshSuitcases()

	layout()
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(layout)
	-- No Miles counter during a run. A touch screen can show up after the start (Studio's emulator).
	RunUtil.WatchMyRun(function(run: Instance?)
		gui.Enabled = run ~= nil
		local miles = playerGui:FindFirstChild("MilesHUD") :: ScreenGui?
		if miles then
			miles.Enabled = run == nil
		end
	end)
	task.spawn(function()
		while true do
			task.wait(1)
			if gui.Enabled then
				layout()
				refreshLight()
				refreshPizza()
			end
		end
	end)

	-- Malaise close to the end: its bar beats.
	local malaiseStroke = malaise.Root:FindFirstChildOfClass("UIStroke") :: UIStroke
	RunService.RenderStepped:Connect(function()
		if not gui.Enabled then
			return
		end
		local value = (player:GetAttribute("Malaise") :: number?) or 0
		if value >= AllConfig.Malaise.HighValue then
			local beat = (math.sin(os.clock() * 7) + 1) / 2
			malaiseStroke.Color = M.Ink:Lerp(MALAISE_HIGH, beat)
			malaiseStroke.Thickness = 3 + beat * 2
		elseif malaiseStroke.Thickness ~= 3 then
			malaiseStroke.Color, malaiseStroke.Thickness = M.Ink, 3
		end
	end)
end

return RunHudController
