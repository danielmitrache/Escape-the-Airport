--!strict
-- Roblox's "favorite this experience?" prompt, once per player (RetentionService decides when and
-- sends Feedback "PromptFavorite"). Shown only once the hangar is calm: out of the run, the result
-- card gone, no window, cut scene or faint card up. The answer goes back for analytics.

local AvatarEditorService = game:GetService("AvatarEditorService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ReleaseCinematic = require(script.Parent.ReleaseCinematic) :: any

local FavoritePromptController = {}

local player = Players.LocalPlayer
local WINDOWS = { "ItemShopHUD", "ShopHUD", "GhostsHUD", "InventoryHUD", "GhostBuyerHUD", "BaseUpgradeHUD",
	"OfflineMilesHUD", "StarterPackHUD", "RackFullHUD", "GhostChoiceHUD", "DailyRewardHUD", "FaintCardHUD", "PartyWindowHUD" }

local function calm(playerGui: PlayerGui): boolean
	if player:GetAttribute("RunId") ~= nil or player:GetAttribute("DataLoaded") ~= true or ReleaseCinematic.IsPlaying() then
		return false
	end
	for _, name in WINDOWS do
		local screen = playerGui:FindFirstChild(name) :: ScreenGui?
		if screen and screen.Enabled then return false end
	end
	local registry = playerGui:FindFirstChild("RegistryHUD") :: ScreenGui?
	local window = registry and registry:FindFirstChild("Window") :: GuiObject?
	if registry and registry.Enabled and window and window.Visible then return false end
	local result = playerGui:FindFirstChild("ResultHUD") :: ScreenGui?
	local card = result and result:FindFirstChild("Card") :: GuiObject?
	return not (result and result.Enabled and card and card.Visible)
end

function FavoritePromptController.Start()
	local playerGui = player:WaitForChild("PlayerGui") :: PlayerGui
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local resultRemote = remotes:WaitForChild("FavoriteResult") :: RemoteEvent
	local pending = false
	AvatarEditorService.PromptSetFavoriteCompleted:Connect(function(result: Enum.AvatarPromptResult)
		resultRemote:FireServer(result.Name)
	end)
	local feedback = remotes:WaitForChild("Feedback") :: RemoteEvent
	feedback.OnClientEvent:Connect(function(kind: string)
		if kind ~= "PromptFavorite" or pending then return end
		pending = true
		task.spawn(function()
			-- Back in the hangar and settled (the result card stays a few seconds), at most 3 minutes.
			local deadline = os.clock() + 180
			local calmSince: number? = nil
			while os.clock() < deadline do
				if calm(playerGui) then
					calmSince = calmSince or os.clock()
					if os.clock() - (calmSince :: number) >= 1.5 then break end
				else
					calmSince = nil
				end
				task.wait(0.25)
			end
			pending = false
			if os.clock() >= deadline then
				resultRemote:FireServer("NotShown")
				return
			end
			local ok = pcall(AvatarEditorService.PromptSetFavorite, AvatarEditorService, game.PlaceId, Enum.AvatarItemType.Asset, true)
			if not ok then resultRemote:FireServer("PromptFailed") end
		end)
	end)
end

return FavoritePromptController
