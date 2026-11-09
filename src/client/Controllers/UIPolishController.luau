--!strict
-- What every screen shares, whoever built it: the game's one font, a click on every button, and a
-- sound when a menu opens or closes. Windows made in Studio or by a controller are treated alike.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = (require(Shared:WaitForChild("Config") :: ModuleScript) :: any).Feedback
local Feedback = require(script.Parent:WaitForChild("FeedbackController") :: ModuleScript) :: any

local CLICK_GAP = 0.05
local MENUS = { "ItemShopHUD", "GhostsHUD", "InventoryHUD", "GhostBuyerHUD", "ShopHUD", "RackFullHUD" }

local UIPolishController = {}

local lastClick = 0

local function click()
	local now = os.clock()
	if now - lastClick >= CLICK_GAP then
		lastClick = now
		Feedback.PlaySound(Config.ClickSoundId, Config.ClickVolume, Config.ClickPitch)
	end
end

local function polish(object: Instance)
	if object:IsA("TextLabel") or object:IsA("TextButton") or object:IsA("TextBox") then
		(object :: TextLabel).Font = Enum.Font.FredokaOne
	end
	if object:IsA("GuiButton") then
		object.Activated:Connect(function()
			if object:GetAttribute("Disabled") ~= true then
				click()
			end
		end)
	end
end

local function menuSound(open: boolean)
	Feedback.PlaySound(Config.MenuSoundId, Config.MenuVolume, if open then 1 else 0.75)
end

function UIPolishController.Start()
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui") :: PlayerGui
	playerGui.DescendantAdded:Connect(polish)
	for _, descendant in playerGui:GetDescendants() do
		polish(descendant)
	end
	for _, name in MENUS do
		local menu = playerGui:WaitForChild(name) :: ScreenGui
		menu:GetPropertyChangedSignal("Enabled"):Connect(function()
			menuSound(menu.Enabled)
		end)
	end
	-- The Index stays enabled and shows or hides its window.
	local registry = playerGui:WaitForChild("RegistryHUD"):WaitForChild("Window") :: GuiObject
	registry:GetPropertyChangedSignal("Visible"):Connect(function()
		menuSound(registry.Visible)
	end)
end

return UIPolishController
