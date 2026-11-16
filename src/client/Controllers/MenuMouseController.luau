--!strict
-- A free mouse while a menu is open. In first person the camera locks the mouse to the centre
-- every frame, so the shop, the Registry or the full-cell choice could not be clicked. While one
-- of them is open, the mouse is let go each frame, right after the camera has had its turn.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local MenuMouseController = {}

local playerGui: PlayerGui

local function isEnabled(name: string): boolean
	local gui = playerGui:FindFirstChild(name) :: ScreenGui?
	return gui ~= nil and gui.Enabled
end

local function isMenuOpen(): boolean
	if isEnabled("ShopHUD") or isEnabled("BaseUpgradeHUD") or isEnabled("GhostChoiceHUD") or isEnabled("GhostBuyerHUD") or isEnabled("RackFullHUD")
		or isEnabled("ItemShopHUD") or isEnabled("InventoryHUD") or isEnabled("GhostsHUD") or isEnabled("SecondWindHUD") or isEnabled("FaintScreen") or isEnabled("OfflineMilesHUD") or isEnabled("SpectateHUD") then
		return true
	end
	local registry = playerGui:FindFirstChild("RegistryHUD") :: ScreenGui?
	local window = registry and registry:FindFirstChild("Window") :: Frame?
	return registry ~= nil and registry.Enabled and window ~= nil and window.Visible
end

-- Also read by CameraFeelController, which hides the cursor behind a dot when no menu is open.
function MenuMouseController.IsMenuOpen(): boolean
	return playerGui ~= nil and isMenuOpen()
end

function MenuMouseController.Start()
	playerGui = Players.LocalPlayer:WaitForChild("PlayerGui") :: PlayerGui
	RunService:BindToRenderStep("MenuMouse", Enum.RenderPriority.Camera.Value + 1, function()
		if isMenuOpen() then
			UserInputService.MouseBehavior = Enum.MouseBehavior.Default
			UserInputService.MouseIconEnabled = true
		end
	end)
end

return MenuMouseController
