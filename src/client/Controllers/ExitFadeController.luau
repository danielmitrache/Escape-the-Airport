--!strict
-- Draws the black screen while the server keeps the player's ExitBlackout attribute true.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = (require(Shared:WaitForChild("Config") :: ModuleScript) :: any).ExitDoor

local ExitFadeController = {}

function ExitFadeController.Start()
	local player = Players.LocalPlayer
	local gui = (player:WaitForChild("PlayerGui") :: PlayerGui):WaitForChild("ExitFade")
	local black = gui:WaitForChild("Black") :: Frame
	local tweenInfo = TweenInfo.new(Config.FadeSeconds)

	player:GetAttributeChangedSignal("ExitBlackout"):Connect(function()
		local active = player:GetAttribute("ExitBlackout") == true
		TweenService:Create(black, tweenInfo, { BackgroundTransparency = if active then 0 else 1 }):Play()
	end)
end

return ExitFadeController
