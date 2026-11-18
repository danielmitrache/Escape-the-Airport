--!strict
-- Which buttons to show: the keyboard's, or the controller's when one is in use. A key hint is
-- written with the keyboard's letter ("[F] LIGHT"); on a controller GamepadController rewrites it
-- with the button bound to the same action (GAMEPAD), named as that controller names it (Xbox LT,
-- PlayStation L2). Not a controller: required by the ones that write hints.

local UserInputService = game:GetService("UserInputService")

local InputHints = {}

-- The keyboard key of each action and its button on a controller (GamepadController binds them).
InputHints.GAMEPAD = {
	F = Enum.KeyCode.ButtonL2, -- flashlight
	G = Enum.KeyCode.ButtonB, -- eat pizza
	Q = Enum.KeyCode.DPadDown, -- sit
	R = Enum.KeyCode.DPadRight, -- sensor
	E = Enum.KeyCode.ButtonX, -- prompts, leave the locker
	L = Enum.KeyCode.DPadLeft, -- Registry
}

local XBOX = {
	ButtonA = "A", ButtonB = "B", ButtonX = "X", ButtonY = "Y",
	ButtonL1 = "LB", ButtonR1 = "RB", ButtonL2 = "LT", ButtonR2 = "RT",
	ButtonSelect = "VIEW", ButtonStart = "MENU",
}
-- PlayStation's face buttons by name: the game's font has no ✕ ○ □ △ glyphs (they render blank or
-- as empty boxes).
local PLAYSTATION = {
	ButtonA = "CROSS", ButtonB = "CIRCLE", ButtonX = "SQUARE", ButtonY = "TRIANGLE",
	ButtonL1 = "L1", ButtonR1 = "R1", ButtonL2 = "L2", ButtonR2 = "R2",
	ButtonSelect = "CREATE", ButtonStart = "OPTIONS",
}
local DPAD = { DPadUp = "↑", DPadDown = "↓", DPadLeft = "←", DPadRight = "→" }

-- DebugGamepad (an attribute on the local player, set from Studio's command bar) turns the controller
-- layout on without a controller, for testing: Studio's input tools send buttons as keyboard input.
-- It only changes this player's own screen.
local player = game:GetService("Players").LocalPlayer

function InputHints.UsingGamepad(): boolean
	return UserInputService.PreferredInput == Enum.PreferredInput.Gamepad
		or (player ~= nil and player:GetAttribute("DebugGamepad") == true)
end

local function isPlayStation(): boolean
	local ok, name = pcall(UserInputService.GetStringForKeyCode, UserInputService, Enum.KeyCode.ButtonA)
	return ok and name == "ButtonCross"
end

-- A controller button as the player's controller labels it.
function InputHints.ButtonName(keyCode: Enum.KeyCode): string
	local dpad = DPAD[keyCode.Name]
	if dpad then
		return dpad
	end
	local names = if isPlayStation() then PLAYSTATION else XBOX
	return names[keyCode.Name] or keyCode.Name
end

-- The key to show for a keyboard letter: the letter, or its controller button.
function InputHints.Key(letter: string): string
	local button = InputHints.GAMEPAD[letter]
	if button and InputHints.UsingGamepad() then
		return InputHints.ButtonName(button)
	end
	return letter
end

-- "[F] LIGHT" -> "[LT] LIGHT" on a controller. Only single keys that have a button change.
function InputHints.Replace(text: string): string
	return (string.gsub(text, "%[(%u)%]", function(letter: string): string?
		local button = InputHints.GAMEPAD[letter]
		if not button then
			return nil
		end
		return `[{InputHints.ButtonName(button)}]`
	end))
end

-- Fires when the player switches between keyboard/mouse, touch and a controller.
local changed = Instance.new("BindableEvent")
UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(function() changed:Fire() end)
if player then
	player:GetAttributeChangedSignal("DebugGamepad"):Connect(function() changed:Fire() end)
end
InputHints.Changed = changed.Event

return InputHints
