--!strict
-- One clear way back into a run; the server selects and validates the departure.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Menu = require(script.Parent.MenuVisuals)
local ReleaseCinematic = require(script.Parent.ReleaseCinematic)
local Controller = {}

local WINDOWS = { "DailyRewardHUD", "OfflineMilesHUD", "StarterPackHUD", "ItemShopHUD", "ShopHUD",
	"GhostsHUD", "InventoryHUD", "GhostBuyerHUD", "BaseUpgradeHUD", "RackFullHUD", "GhostChoiceHUD",
	"PartyWindowHUD", "FaintCardHUD", "SecondWindHUD", "TutorialHUD" }
local REMINDERS = { LobbyNudgesHUD = "BottomNudge", OfflineReminderHUD = "Card" }

function Controller.Start()
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui") :: PlayerGui
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("PlayBestTerminal") :: RemoteEvent
	local gui = Instance.new("ScreenGui")
	gui.Name, gui.ResetOnSpawn, gui.DisplayOrder = "PlayHUD", false, 10
	local action = Menu.Action(gui, "Play", "PLAY", Menu.Green, UDim2.fromOffset(200, 60), UDim2.new(0.5, 0, 1, -18), 30)
	local button = action.Root
	button.AnchorPoint = Vector2.new(0.5, 1)
	local textLimit = Instance.new("UITextSizeConstraint")
	textLimit.MaxTextSize, textLimit.Parent = 30, action.Price
	local function layout()
		local compact = gui.AbsoluteSize.Y < 560 or gui.AbsoluteSize.X < 800
		button.Size = UDim2.fromOffset(if compact then 160 else 200, if compact then 48 else 60)
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)
	local requestedAt = -math.huge
	button.Activated:Connect(function()
		if not button.Visible or os.clock() - requestedAt < 1.5 then return end
		requestedAt = os.clock()
		remote:FireServer()
	end)
	local function refresh()
		local visible = player:GetAttribute("DataLoaded") == true and player:GetAttribute("TutorialStep") == "Done"
			and player:GetAttribute("RunId") == nil and player:GetAttribute("BoardingTerminal") == nil
			and player:GetAttribute("ExitBlackout") ~= true and not ReleaseCinematic.IsPlaying()
		for _, name in WINDOWS do
			local window = playerGui:FindFirstChild(name) :: ScreenGui?
			if window and window.Enabled then visible = false end
		end
		for name, cardName in REMINDERS do
			local reminder = playerGui:FindFirstChild(name) :: ScreenGui?
			local card = reminder and reminder:FindFirstChild(cardName) :: GuiObject?
			if reminder and reminder.Enabled and card and card.Visible then visible = false end
		end
		local registry = playerGui:FindFirstChild("RegistryHUD") :: ScreenGui?
		local window = registry and registry:FindFirstChild("Window") :: GuiObject?
		if registry and registry.Enabled and window and window.Visible then visible = false end
		button.Visible = visible
	end
	-- Hide immediately on a banner's first frame and keep PLAY hidden through its fade-out.
	local function watchReminder(node: Instance)
		local cardName = REMINDERS[node.Name]
		if not cardName or not node:IsA("ScreenGui") then return end
		node:GetPropertyChangedSignal("Enabled"):Connect(refresh)
		local function watchCard(card: Instance)
			if card.Name ~= cardName or not card:IsA("GuiObject") then return end
			card:GetPropertyChangedSignal("Visible"):Connect(refresh)
			refresh()
		end
		node.ChildAdded:Connect(watchCard)
		node.ChildRemoved:Connect(refresh)
		for _, card in node:GetChildren() do watchCard(card) end
		refresh()
	end
	playerGui.ChildAdded:Connect(watchReminder)
	playerGui.ChildRemoved:Connect(refresh)
	for _, node in playerGui:GetChildren() do watchReminder(node) end
	button.Visible = false
	gui.Parent = playerGui
	layout()
	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed < 0.15 then return end
		elapsed = 0
		refresh()
	end)
	for _, name in { "DataLoaded", "TutorialStep", "RunId", "BoardingTerminal", "ExitBlackout" } do
		player:GetAttributeChangedSignal(name):Connect(refresh)
	end
	refresh()
end

return Controller
