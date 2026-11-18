--!strict
-- Playing with a controller (Xbox, PlayStation, or one plugged into a computer). Each button calls
-- the same function as its key, so the rules stay where they are:
--   in a run    LT/L2 flashlight · RT/R2 use the picked item · LB/RB (L1/R1) walk the toolbelt
--               B/Circle eat pizza · D-pad down sit · D-pad right sensor
--   hangar      D-pad left REGISTRY · right SHOP · down GHOSTS · up INVITE
--   menus       the first button is selected so the D-pad moves between buttons and A presses;
--               B/Circle closes the window (not the choices that must be answered)
-- Key hints in brackets ("[F] LIGHT") show the controller's button while one is in use.
-- A (jump) and X/Square (every ProximityPrompt) stay Roblox's own.

local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local RunUtil = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("RunUtil") :: ModuleScript) :: any
local InputHints = require(script.Parent.InputHints) :: any
local Toolbelt = require(script.Parent.ToolbeltController) :: any
local Flashlight = require(script.Parent.FlashlightController) :: any
local Pizza = require(script.Parent.PizzaController) :: any
local Seat = require(script.Parent.SeatController) :: any
local BlindSpot = require(script.Parent.BlindSpotController) :: any
local Registry = require(script.Parent.RegistryController) :: any
local ItemShop = require(script.Parent.ItemShopController) :: any
local Ghosts = require(script.Parent.GhostsController) :: any
local Party = require(script.Parent.PartyController) :: any

local GamepadController = {}

local player = Players.LocalPlayer
local playerGui: PlayerGui

------------------------------------------------------------------ menus
-- Windows a controller has to reach, topmost first. root: the part that holds the buttons (nil
-- while closed); close: what B does (nil for a choice that must be answered).
type Menu = { name: string, root: () -> GuiObject?, close: (() -> ())? }

local function gui(name: string): ScreenGui?
	return playerGui:FindFirstChild(name) :: ScreenGui?
end

local function shown(object: GuiObject?): boolean
	if not object then
		return false
	end
	local node: Instance? = object
	while node and node ~= playerGui do
		if node:IsA("GuiObject") and not node.Visible then
			return false
		end
		if node:IsA("ScreenGui") and not node.Enabled then
			return false
		end
		node = node.Parent
	end
	return node == playerGui
end

-- A backdrop that closes on a click covers the screen; it is never a button to start on.
local function isBackdrop(object: GuiObject): boolean
	local screen = object:FindFirstAncestorOfClass("ScreenGui")
	local size = if screen then screen.AbsoluteSize else Vector2.zero
	return object.AbsoluteSize.X >= size.X * 0.9 and object.AbsoluteSize.Y >= size.Y * 0.9
end

local function hasButton(root: Instance): boolean
	for _, node in root:GetDescendants() do
		if node:IsA("GuiButton") and not isBackdrop(node) then
			return true
		end
	end
	return false
end

-- A window built by WindowUtil (CanvasFrame/Window), one called Window, or else the first panel
-- on the screen that holds a button.
local function windowOf(name: string): () -> GuiObject?
	return function()
		local screen = gui(name)
		if not screen or not screen.Enabled then
			return nil
		end
		local canvas = screen:FindFirstChild("CanvasFrame")
		local window = canvas and canvas:FindFirstChild("Window") or screen:FindFirstChild("Window")
		if window and window:IsA("GuiObject") then
			return window
		end
		for _, node in screen:GetChildren() do
			if node:IsA("GuiObject") and node.Visible and not isBackdrop(node) and hasButton(node) then
				return node
			end
		end
		return nil
	end
end

local function child(name: string, path: { string }): () -> GuiObject?
	return function()
		local node: Instance? = gui(name)
		for _, part in path do
			node = node and node:FindFirstChild(part)
		end
		local object = node :: GuiObject?
		return if object and shown(object) then object else nil
	end
end

local function disable(name: string): () -> ()
	return function()
		local screen = gui(name)
		if screen then
			screen.Enabled = false
		end
	end
end

local MENUS: { Menu } = {
	-- The one-time faint card covers everything, the faint screen included: its CONTINUE comes first.
	{ name = "FaintCardHUD", root = child("FaintCardHUD", { "Root" }) },
	{ name = "FaintScreen", root = child("FaintScreen", { "Column" }) },
	{ name = "SpectateHUD", root = child("SpectateHUD", { "ReviveControls" }) },
	-- Not the party invite card: it shows up while the player walks, and a selected button would
	-- take the stick. It answers to D-pad up / down instead (bindButtons).
	{ name = "StarterPackHUD", root = windowOf("StarterPackHUD") },
	{ name = "OfflineMilesHUD", root = windowOf("OfflineMilesHUD") },
	{ name = "DailyRewardHUD", root = windowOf("DailyRewardHUD") },
	{ name = "GhostChoiceHUD", root = windowOf("GhostChoiceHUD") },
	{ name = "RackFullHUD", root = windowOf("RackFullHUD") },
	{ name = "PartyWindowHUD", root = child("PartyWindowHUD", { "Window" }), close = disable("PartyWindowHUD") },
	{ name = "RegistryHUD", root = child("RegistryHUD", { "Window" }), close = function() Registry.SetOpen(false) end },
	{ name = "ItemShopHUD", root = windowOf("ItemShopHUD"), close = function() ItemShop.SetOpen(false) end },
	{ name = "GhostsHUD", root = windowOf("GhostsHUD"), close = function() Ghosts.SetOpen(false) end },
	{ name = "InventoryHUD", root = windowOf("InventoryHUD"), close = disable("InventoryHUD") },
	{ name = "GhostBuyerHUD", root = windowOf("GhostBuyerHUD"), close = disable("GhostBuyerHUD") },
	{ name = "ShopHUD", root = windowOf("ShopHUD"), close = disable("ShopHUD") },
	{ name = "BaseUpgradeHUD", root = windowOf("BaseUpgradeHUD"), close = disable("BaseUpgradeHUD") },
	-- The tutorial's CONTINUE on its information steps.
	{ name = "TutorialHUD", root = function()
		local button = child("TutorialHUD", { "Instructions", "Continue" })()
		return if button then button.Parent :: GuiObject else nil
	end },
}

local function openMenu(): (Menu?, GuiObject?)
	for _, menu in MENUS do
		local root = menu.root()
		if root and shown(root) then
			return menu, root
		end
	end
	return nil, nil
end

-- The button to start on: the top-left one that can be pressed (a window's own CLOSE last).
local function firstButton(root: GuiObject): GuiObject?
	local best: GuiObject? = nil
	local bestScore = math.huge
	for _, node in root:GetDescendants() do
		if node:IsA("GuiButton") and node.Selectable and node.Active and shown(node) and node.AbsoluteSize.X > 4
			and not isBackdrop(node) then
			local position = node.AbsolutePosition
			local score = position.Y * 4 + position.X
			if node.Name == "Close" or node.Name == "Skip" then
				score += 1e6
			end
			if score < bestScore then
				best, bestScore = node, score
			end
		end
	end
	return best
end

local lastRoot: GuiObject? = nil
local function syncSelection()
	if not InputHints.UsingGamepad() then
		return
	end
	local _, root = openMenu()
	local selected = GuiService.SelectedObject
	if not root then
		-- Nothing open: let go of a button left behind in a closed window.
		if selected and (not shown(selected) or (lastRoot and selected:IsDescendantOf(lastRoot))) then
			GuiService.SelectedObject = nil
		end
		lastRoot = nil
		return
	end
	if root ~= lastRoot then
		if lastRoot and lastRoot.Parent then
			lastRoot.SelectionGroup = false
		end
		-- The D-pad stays inside the window instead of wandering onto the HUD behind it.
		root.SelectionGroup = true
		lastRoot = root
	end
	if not selected or not selected:IsDescendantOf(root) or not shown(selected) then
		GuiService.SelectedObject = firstButton(root)
	end
end

------------------------------------------------------------------ buttons
local function inRun(): boolean
	return RunUtil.GetMyRunId() ~= nil and player:GetAttribute("Spectating") ~= true
end

-- While a window is up the buttons belong to it (A presses, the D-pad moves).
local function free(): boolean
	return GuiService.SelectedObject == nil and openMenu() == nil
end

local function bind(name: string, keys: { Enum.KeyCode }, handler: (Enum.KeyCode) -> boolean)
	ContextActionService:BindAction(name, function(_, state: Enum.UserInputState, input: InputObject)
		if state ~= Enum.UserInputState.Begin or not free() then
			return Enum.ContextActionResult.Pass
		end
		return if handler(input.KeyCode) then Enum.ContextActionResult.Sink else Enum.ContextActionResult.Pass
	end, false, table.unpack(keys))
end

local function bindButtons()
	bind("GamepadFlashlight", { Enum.KeyCode.ButtonL2 }, function()
		if not inRun() then return false end
		Flashlight.Toggle()
		return true
	end)
	bind("GamepadUse", { Enum.KeyCode.ButtonR2 }, function()
		if not inRun() then return false end
		Toolbelt.Use()
		return true
	end)
	bind("GamepadToolbelt", { Enum.KeyCode.ButtonL1, Enum.KeyCode.ButtonR1 }, function(key)
		if not inRun() then return false end
		Toolbelt.Cycle(if key == Enum.KeyCode.ButtonL1 then -1 else 1)
		return true
	end)
	bind("GamepadEat", { Enum.KeyCode.ButtonB }, function()
		if not inRun() or not Pizza.Eat then return false end
		Pizza.Eat()
		return true
	end)
	bind("GamepadDPad", { Enum.KeyCode.DPadUp, Enum.KeyCode.DPadDown, Enum.KeyCode.DPadLeft, Enum.KeyCode.DPadRight }, function(key)
		if player:GetAttribute("Spectating") == true then return false end
		-- An invite on screen: up accepts, down declines.
		if Party.InviteShown and Party.InviteShown() and (key == Enum.KeyCode.DPadUp or key == Enum.KeyCode.DPadDown) then
			Party.AnswerInvite(key == Enum.KeyCode.DPadUp)
			return true
		end
		if inRun() then
			if key == Enum.KeyCode.DPadDown and Seat.Sit then Seat.Sit() return true end
			if key == Enum.KeyCode.DPadRight and BlindSpot.ToggleSensor then BlindSpot.ToggleSensor() return true end
			return false
		end
		if RunUtil.GetMyRunId() ~= nil then return false end
		if key == Enum.KeyCode.DPadLeft then Registry.SetOpen(true)
		elseif key == Enum.KeyCode.DPadRight then ItemShop.SetOpen(true)
		elseif key == Enum.KeyCode.DPadDown then Ghosts.SetOpen(true)
		elseif key == Enum.KeyCode.DPadUp then Party.OpenInvite() end
		task.defer(syncSelection)
		return true
	end)
	-- B/Circle closes the open window, before Roblox's own B (which only drops the selection).
	ContextActionService:BindActionAtPriority("GamepadBack", function(_, state: Enum.UserInputState)
		if state ~= Enum.UserInputState.Begin or not InputHints.UsingGamepad() then
			return Enum.ContextActionResult.Pass
		end
		local menu = openMenu()
		if menu and menu.close then
			menu.close()
			GuiService.SelectedObject = nil
			return Enum.ContextActionResult.Sink
		end
		return Enum.ContextActionResult.Pass
	end, false, Enum.ContextActionPriority.High.Value + 10, Enum.KeyCode.ButtonB)
end

------------------------------------------------------------------ hints
-- What each rewritten label said for the keyboard, to put back when the controller is put down.
local originals: { [TextLabel]: string } = setmetatable({}, { __mode = "k" }) :: any
local watched: { [TextLabel]: boolean } = setmetatable({}, { __mode = "k" }) :: any
-- The text this module last wrote: its own change comes back through the (deferred) Text signal
-- and must not be taken for the game writing a new hint.
local written: { [TextLabel]: string } = setmetatable({}, { __mode = "k" }) :: any

local function refreshLabel(label: TextLabel)
	if InputHints.UsingGamepad() then
		local replaced = InputHints.Replace(label.Text)
		if replaced ~= label.Text then
			originals[label] = label.Text
			written[label] = replaced
			label.Text = replaced
		end
	else
		local original = originals[label]
		if original then
			originals[label] = nil
			written[label] = original
			label.Text = original
		end
	end
end

local function watchText(object: Instance)
	if object:GetAttribute("HideOnGamepad") == true and object:IsA("GuiObject") then
		local guiObject = object :: GuiObject
		if guiObject:GetAttribute("KeyboardVisible") == nil then
			guiObject:SetAttribute("KeyboardVisible", guiObject.Visible)
		end
		guiObject.Visible = not InputHints.UsingGamepad() and guiObject:GetAttribute("KeyboardVisible") == true
	end
	if not (object:IsA("TextLabel") or object:IsA("TextButton")) then
		return
	end
	local label = object :: TextLabel
	if not watched[label] then
		watched[label] = true
		-- Hints are often written after the label is made ("[F] LIGHT" with the battery).
		label:GetPropertyChangedSignal("Text"):Connect(function()
			if label.Text == written[label] then
				return
			end
			written[label] = nil
			originals[label] = nil
			refreshLabel(label)
		end)
	end
	refreshLabel(label)
end

local function refreshAll()
	for _, node in playerGui:GetDescendants() do
		watchText(node)
	end
end

------------------------------------------------------------------ start
function GamepadController.Start()
	playerGui = player:WaitForChild("PlayerGui") :: PlayerGui
	-- Roblox's console guidelines: no chat window on Xbox and PlayStation.
	if GuiService:IsTenFootInterface() then
		local window = game:GetService("TextChatService"):FindFirstChildOfClass("ChatWindowConfiguration")
		if window then
			window.Enabled = false
		end
	end
	bindButtons()
	playerGui.DescendantAdded:Connect(function(node)
		task.defer(watchText, node)
	end)
	refreshAll()
	InputHints.Changed:Connect(function()
		refreshAll()
		if not InputHints.UsingGamepad() and lastRoot then
			GuiService.SelectedObject = nil
		end
	end)
	-- Windows open from many places (prompts, the server, the tutorial): checked a few times a second.
	local elapsed = 0
	RunService.Heartbeat:Connect(function(deltaTime: number)
		elapsed += deltaTime
		if elapsed >= 0.15 then
			elapsed = 0
			syncSelection()
		end
	end)
end

return GamepadController
