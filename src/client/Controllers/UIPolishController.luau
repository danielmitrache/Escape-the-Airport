--!strict
-- What every screen shares, whoever built it: the game's one font and a click on every button.
-- Windows made in Studio or by a controller are treated alike.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = (require(Shared:WaitForChild("Config") :: ModuleScript) :: any).Feedback
local Feedback = require(script.Parent:WaitForChild("FeedbackController") :: ModuleScript) :: any

local CLICK_GAP = 0.05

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

function UIPolishController.Start()
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui") :: PlayerGui
	playerGui.DescendantAdded:Connect(polish)
	for _, descendant in playerGui:GetDescendants() do
		polish(descendant)
	end
end

return UIPolishController
