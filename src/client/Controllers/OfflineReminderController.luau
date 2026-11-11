--!strict
-- A quiet hangar reminder, using the same placed-ghost rate and cap as offline payouts.
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Config = require(RS.Shared.Config) :: any
local Economy = require(RS.Shared.Economy)
local Perks = require(RS.Shared.Perks)
local Art = require(RS.Shared.UIAssets)
local V = require(script.Parent.ShopVisuals)
local Controller = {}
local MENUS = {"ShopHUD", "BaseUpgradeHUD", "GhostsHUD", "InventoryHUD", "ItemShopHUD",
	"GhostBuyerHUD", "GhostChoiceHUD", "RackFullHUD", "SecondWindHUD", "FaintScreen", "RegistryHUD", "OfflineMilesHUD"}

function Controller.Start()
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")
	local settings = Config.Hangar.OfflineReminder
	local gui = Instance.new("ScreenGui")
	gui.Name, gui.ResetOnSpawn, gui.DisplayOrder = "OfflineReminderHUD", false, 12
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	local card = Instance.new("CanvasGroup")
	card.Name, card.Size, card.AnchorPoint = "Card", UDim2.fromOffset(650, 90), Vector2.new(0.5, 1)
	card.Position, card.Visible, card.GroupTransparency = UDim2.new(0.5, 0, 1, -24), false, 1
	card.BackgroundColor3, card.BorderSizePixel = Color3.fromRGB(21, 30, 43), 0
	card.Parent = gui
	V.Corner(card, 18)
	V.Stroke(card, Color3.fromRGB(96, 207, 179), 2)
	V.Image(card, "Ghost", Art.Ghosts, UDim2.fromOffset(70, 70), UDim2.fromOffset(12, 10), 3)
	local title = V.Text(card, "Title", "YOUR GHOSTS KEEP EARNING!", UDim2.fromOffset(546, 25), UDim2.fromOffset(92, 15), 21, Color3.fromRGB(244, 244, 238), true)
	local amount = V.Text(card, "Amount", "", UDim2.fromOffset(546, 31), UDim2.fromOffset(92, 43), 25, Color3.fromRGB(133, 244, 118), true)
	local hours = Config.Data.OfflineProductionHours
	for _, label in {title, amount} do
		label.TextScaled = true
		local limit = Instance.new("UITextSizeConstraint")
		limit.MaxTextSize, limit.MinTextSize, limit.Parent = label.TextSize, 12, label
	end
	local scale = Instance.new("UIScale")
	scale.Parent = card
	local function fit()
		scale.Scale = math.min(1, math.max(1, gui.AbsoluteSize.X - 24) / 650, math.max(1, gui.AbsoluteSize.Y) / 500)
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	gui.Parent = playerGui
	fit()

	local nextAt = os.clock() + settings.FirstDelay
	local hideAt = 0
	local fading = false
	local wasEligible = false
	local animation: Tween? = nil
	local function hide()
		if animation then animation:Cancel() animation = nil end
		card.Visible, card.GroupTransparency = false, 1
		fading = false
	end
	local function reset()
		hide()
		wasEligible = false
		nextAt = os.clock() + settings.FirstDelay
	end
	-- Do not wait for a run folder to replicate: the RunId itself immediately hides the reminder.
	player:GetAttributeChangedSignal("RunId"):Connect(reset)
	player:GetAttributeChangedSignal("CellIndex"):Connect(reset)
	player:GetAttributeChangedSignal("DataLoaded"):Connect(reset)
	player.CharacterRemoving:Connect(reset)

	local function offlineMiles(): number
		local hangar = workspace:FindFirstChild("Hangar")
		local cells = hangar and hangar:FindFirstChild("Cells")
		local index = player:GetAttribute("CellIndex")
		local cell = cells and index and cells:FindFirstChild(`Cell_{index}`)
		if not cell or cell:GetAttribute("OwnerUserId") ~= player.UserId then return 0 end
		local rate = (cell:GetAttribute("MilesRate") :: number?) or 0
		return math.floor(math.max(0, rate * Perks.Get(player, "MilesMult") * hours * 3600))
	end
	local function menuOpen(): boolean
		for _, name in MENUS do
			local menu = playerGui:FindFirstChild(name) :: ScreenGui?
			if menu and menu.Enabled then
				local window = menu:FindFirstChild("Window") :: GuiObject?
				if name ~= "RegistryHUD" or (window and window.Visible) then return true end
			end
		end
		local result = playerGui:FindFirstChild("ResultHUD") :: ScreenGui?
		local resultCard = result and result:FindFirstChild("Card") :: GuiObject?
		return result ~= nil and result.Enabled and resultCard ~= nil and resultCard.Visible
	end
	task.spawn(function()
		while gui.Parent do
			local now = os.clock()
			local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
			local total = offlineMiles()
			local eligible = player:GetAttribute("RunId") == nil and player:GetAttribute("DataLoaded") == true
				and player:GetAttribute("TutorialStep") == "Done" and humanoid ~= nil and humanoid.Health > 0 and total > 0
			if not eligible then
				reset()
			else
				if not wasEligible then nextAt = now + settings.FirstDelay end
				wasEligible = true
				if menuOpen() then
					hide()
				elseif card.Visible then
					amount.Text = `UP TO {Economy.FormatNumber(total)} MILES WHILE OFFLINE`
					if now >= hideAt then
						hide()
					elseif not fading and now >= hideAt - settings.FadeOut then
						fading = true
						animation = TweenService:Create(card, TweenInfo.new(hideAt - now, Enum.EasingStyle.Linear), {GroupTransparency = 1})
						animation:Play()
					end
				elseif now >= nextAt then
					amount.Text = `UP TO {Economy.FormatNumber(total)} MILES WHILE OFFLINE`
					card.Visible, card.GroupTransparency = true, 1
					animation = TweenService:Create(card, TweenInfo.new(0.35), {GroupTransparency = 0})
					animation:Play()
					hideAt, nextAt = now + settings.Duration, now + settings.Interval
				end
			end
			task.wait(if card.Visible then 0.05 else 0.25)
		end
	end)
end
return Controller
