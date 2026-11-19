--!strict
-- Replaces Roblox's loading screen with a black one that stays up until the player can be shown
-- where they belong. A new player (TutorialStep "Terminal" once the profile is in) starts straight
-- in the tutorial's run (TutorialService), so the screen waits until they are in it: by then the
-- server's fade (ExitBlackout, ExitFadeController) is black underneath, and the hangar is never
-- seen first. Everyone else gets it lifted as soon as their profile is in.

local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local TweenService = game:GetService("TweenService")

-- Never stuck behind it: lifted after this long whatever happens (seconds).
local TIMEOUT = 30
local FADE_SECONDS = 0.4

local player = Players.LocalPlayer
local started = os.clock()

local gui = Instance.new("ScreenGui")
gui.Name = "LoadingScreen"
gui.IgnoreGuiInset = true
gui.ResetOnSpawn = false
gui.DisplayOrder = 1000

local black = Instance.new("Frame")
black.Name = "Black"
black.Size = UDim2.fromScale(1, 1)
black.BackgroundColor3 = Color3.new(0, 0, 0)
black.BorderSizePixel = 0
black.Active = true
black.Parent = gui

local title = Instance.new("TextLabel")
title.Name = "Title"
title.AnchorPoint = Vector2.new(0.5, 0.5)
title.Position = UDim2.fromScale(0.5, 0.45)
title.Size = UDim2.new(0.8, 0, 0, 56)
title.BackgroundTransparency = 1
title.Font = Enum.Font.FredokaOne
title.TextScaled = true
title.TextColor3 = Color3.fromRGB(235, 235, 228)
title.Text = "ESCAPE THE AIRPORT"
title.Parent = black

local status = Instance.new("TextLabel")
status.Name = "Status"
status.AnchorPoint = Vector2.new(0.5, 0)
status.Position = UDim2.new(0.5, 0, 0.45, 40)
status.Size = UDim2.new(0.6, 0, 0, 22)
status.BackgroundTransparency = 1
status.Font = Enum.Font.GothamMedium
status.TextScaled = true
status.TextColor3 = Color3.fromRGB(150, 150, 145)
status.Text = "LOADING..."
status.Parent = black

gui.Parent = player:WaitForChild("PlayerGui")
ReplicatedFirst:RemoveDefaultLoadingScreen()
TweenService:Create(status, TweenInfo.new(0.8, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
	{ TextTransparency = 0.6 }):Play()

local function timedOut(): boolean
	return os.clock() - started >= TIMEOUT
end

if not game:IsLoaded() then
	game.Loaded:Wait()
end
while player:GetAttribute("DataLoaded") ~= true and not timedOut() do
	task.wait(0.1)
end

if player:GetAttribute("TutorialStep") == "Terminal" then
	-- RunId is set at the moment of the teleport into the run, under the server's black fade.
	while player:GetAttribute("RunId") == nil and not timedOut() do
		task.wait(0.05)
	end
	if player:GetAttribute("RunId") ~= nil then
		gui:Destroy()
		return
	end
end

for _, item in { black, title, status } do
	TweenService:Create(item, TweenInfo.new(FADE_SECONDS), if item == black then { BackgroundTransparency = 1 } else { TextTransparency = 1 }):Play()
end
task.wait(FADE_SECONDS)
gui:Destroy()
