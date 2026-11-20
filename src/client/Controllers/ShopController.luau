--!strict
-- The MILES DESK window and the Miles counter. The desk's prompt opens the window; walking away or
-- entering the terminal closes it. Buttons only ask the server (Remotes/BuyUpgrade); levels and
-- Miles come back as attributes on the Player.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AllConfig = require(Shared:WaitForChild("Config") :: ModuleScript) :: any
local Config = AllConfig.Shop
local Economy = require(Shared.Economy) :: any
local MilesHud = require(script.Parent.MilesHud)
local WindowUtil = require(script.Parent.WindowUtil) :: any
local WalkInCounter = require(script.Parent.WalkInCounter)
local products = {}
for _, product in Config.Products do table.insert(products, product) end
local cards: { [string]: Frame } = {}

local SHOP_PROMPT = "ShopPrompt"
local CHECK_INTERVAL = 0.3

local ShopController = {}

local player: Player
local gui: ScreenGui
local window: Frame
local milesLabel: TextLabel
-- The HUD counter runs to the new balance instead of jumping.
local shownMiles = 0
local countVersion = 0
local baseColor = Color3.fromRGB(255, 205, 60)

local desk: any
local guidedStep: string? = nil
local function refresh()
	if desk then desk.Update(player) end
end

local function pop(instance: GuiObject, from: number)
	local scale = instance:FindFirstChildOfClass("UIScale") or Instance.new("UIScale")
	scale.Parent = instance
	scale.Scale = from
	TweenService:Create(scale, TweenInfo.new(0.45, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
end

local function countTo(target: number)
	countVersion += 1
	local mine = countVersion
	local start = shownMiles
	if target > start then
		pop(milesLabel, 1.08)
		-- A brighter green while it counts up; the balance always reads as money.
		milesLabel.TextColor3 = Color3.fromRGB(190, 255, 150)
	elseif target < start then
		pop(milesLabel, 0.85)
	end
	local seconds = math.clamp(math.abs(target - start) / 2000, 0.3, 1.2)
	local began = os.clock()
	task.spawn(function()
		while mine == countVersion do
			local t = math.clamp((os.clock() - began) / seconds, 0, 1)
			shownMiles = start + (target - start) * (1 - (1 - t) ^ 2)
			milesLabel.Text = Economy.FormatCash(shownMiles)
			if t >= 1 then
				shownMiles = target
				milesLabel.Text = Economy.FormatCash(target)
				TweenService:Create(milesLabel, TweenInfo.new(0.4), { TextColor3 = baseColor }):Play()
				break
			end
			RunService.RenderStepped:Wait()
		end
	end)
end

-- The card of a product just bought flashes; a refused one shakes its button.
local function getCard(id: string): Frame?
    return cards[id]
end

local function onFeedback(kind: string, payload: any)
	if type(payload) ~= "table" or type(payload.id) ~= "string" then
		return
	end
	local card = getCard(payload.id)
	if not card then
		return
	end
	if kind == "Purchase" then
		local color = card.BackgroundColor3
		card.BackgroundColor3 = Color3.fromRGB(120, 230, 140)
		TweenService:Create(card, TweenInfo.new(0.6), { BackgroundColor3 = color }):Play()
		pop(card, 1.08)
		local level = card:FindFirstChild("Level") :: TextLabel?
		if level then
			pop(level, 1.6)
		end
	elseif kind == "PurchaseFailed" then
		local buy = card:FindFirstChild("Buy") :: TextButton?
		if buy then
			local position = buy.Position
			local color = buy.BackgroundColor3
			buy.BackgroundColor3 = Color3.fromRGB(220, 70, 60)
			task.spawn(function()
				for k = 1, 6 do
					buy.Position = position + UDim2.fromOffset(if k % 2 == 0 then 5 else -5, 0)
					task.wait(0.04)
				end
				buy.Position = position
				TweenService:Create(buy, TweenInfo.new(0.4), { BackgroundColor3 = color }):Play()
			end)
		end
	end
end

local function setOpen(open: boolean)
	gui.Enabled = open
	if open then
		WindowUtil.CloseOthers("ShopHUD")
		refresh()
	end
end

local function getDesk(): BasePart?
	local hangar = workspace:FindFirstChild("Hangar")
	local shop = hangar and hangar:FindFirstChild("Shop") :: Model?
	return shop and shop.PrimaryPart
end

function ShopController.Start()
	player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui") :: PlayerGui
	gui = playerGui:WaitForChild("ShopHUD") :: ScreenGui
	window = gui:WaitForChild("Window") :: Frame
	milesLabel = playerGui:WaitForChild("MilesHUD"):WaitForChild("Label") :: TextLabel
	MilesHud.Build(playerGui.MilesHUD, milesLabel)
	baseColor = milesLabel.TextColor3
	local remote = (ReplicatedStorage:WaitForChild("Remotes") :: Folder):WaitForChild("BuyUpgrade") :: RemoteEvent

    desk = require(script.Parent.MilesDeskView).New(gui, products, function(id: string)
        remote:FireServer(id)
    end, "Run Upgrades")
    window, cards = desk.Window, desk.Cards
    desk.Close.Activated:Connect(function() setOpen(false) end)

	local hangar = workspace:WaitForChild("Hangar")
	local shop = hangar:WaitForChild("Shop")
	WalkInCounter.Watch((shop :: Model).PrimaryPart :: BasePart, function() setOpen(true) end, function() setOpen(false) end)
	local prompt = shop:FindFirstChild(SHOP_PROMPT, true) :: ProximityPrompt?
	if prompt then
		prompt.Triggered:Connect(function()
			setOpen(true)
		end)
	end

	player:GetAttributeChangedSignal("Miles"):Connect(function()
		refresh()
		countTo((player:GetAttribute("Miles") :: number?) or 0)
	end)
	player:GetAttributeChangedSignal("BestGate"):Connect(refresh)
	player:GetAttributeChangedSignal("TutorialStep"):Connect(refresh)
	;((ReplicatedStorage:WaitForChild("Remotes") :: Folder):WaitForChild("Feedback") :: RemoteEvent).OnClientEvent:Connect(onFeedback)
	for _, product in products do
		player:GetAttributeChangedSignal(`Upgrade_{product.Id}`):Connect(refresh)
	end
	-- Closes when the player walks away or goes into the terminal.
	task.spawn(function()
		while true do
			task.wait(CHECK_INTERVAL)
			local step = player:GetAttribute("TutorialStep")
			local upgrade = if step == "UpgradeBattery" then "Battery" elseif step == "UpgradeMalaise" then "Malaise" else nil
			if upgrade then
				local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
				local counter = getDesk()
				if root and counter and (root.Position - counter.Position).Magnitude <= Config.MaxDistance
					and player:GetAttribute("RunId") == nil and player:GetAttribute("ExitBlackout") ~= true
					and (guidedStep ~= step or not gui.Enabled) then
					setOpen(true)
					guidedStep = step
					local card = cards[upgrade]
					if card then desk.List.CanvasPosition = Vector2.new(0, math.max(0, desk.List.CanvasPosition.Y + card.AbsolutePosition.Y - desk.List.AbsolutePosition.Y - 8)) end
				end
			elseif guidedStep then
				guidedStep = nil
				setOpen(false)
			end
			if gui.Enabled then
				local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
				local desk = getDesk()
				local far = not root or not desk or (root.Position - desk.Position).Magnitude > Config.MaxDistance
				if far or player:GetAttribute("RunId") ~= nil then
					setOpen(false)
				end
			end
		end
	end)
	shownMiles = (player:GetAttribute("Miles") :: number?) or 0
	milesLabel.Text = Economy.FormatCash(shownMiles)
	refresh()
end

return ShopController
