--!strict
-- The MILES DESK window and the Miles counter. The desk's prompt opens the window; walking away or
-- entering the terminal closes it. Buttons only ask the server (Remotes/BuyUpgrade); levels and
-- Miles come back as attributes on the Player.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = (require(Shared:WaitForChild("Config") :: ModuleScript) :: any).Shop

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

local function formatMiles(value: number): string
	local text = tostring(math.floor(value))
	-- Thousands separators: 12500 -> 12,500.
	local formatted = string.reverse((string.gsub(string.reverse(text), "(%d%d%d)", "%1,")))
	if string.sub(formatted, 1, 1) == "," then
		formatted = string.sub(formatted, 2)
	end
	return `✈ {formatted} MILES`
end

local function refresh()
	local miles = (player:GetAttribute("Miles") :: number?) or 0
	local balance = window:FindFirstChild("Balance") :: TextLabel
	balance.Text = formatMiles(miles)
	local list = window:FindFirstChild("List") :: Frame
	for i, product in Config.Products do
		local card = list:FindFirstChild(`Card{i}`) :: Frame?
		if card then
			local level = (player:GetAttribute(`Upgrade_{product.Id}`) :: number?) or 0
			local max = #product.Prices
			local shown = if product.PerLevel < 1 then math.floor(product.PerLevel * 100 + 0.5) else product.PerLevel
			local nameLabel = card:FindFirstChild("Name") :: TextLabel
			local effect = card:FindFirstChild("Effect") :: TextLabel
			local levelLabel = card:FindFirstChild("Level") :: TextLabel
			local buy = card:FindFirstChild("Buy") :: TextButton
			nameLabel.Text = product.Name
			effect.Text = string.format(product.Effect, shown) .. (if max > 1 then " per level" else "")
			levelLabel.Text = `LEVEL {level}/{max}`
			local price = product.Prices[level + 1]
			if price then
				buy.Text = `✈ {price}`
				buy.AutoButtonColor = miles >= price
				buy.BackgroundTransparency = if miles >= price then 0 else 0.6
			else
				buy.Text = "MAX"
				buy.AutoButtonColor = false
				buy.BackgroundTransparency = 0.6
			end
		end
	end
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
		pop(milesLabel, 1.25)
		milesLabel.TextColor3 = Color3.fromRGB(255, 235, 140)
	elseif target < start then
		pop(milesLabel, 0.85)
	end
	local seconds = math.clamp(math.abs(target - start) / 2000, 0.3, 1.2)
	local began = os.clock()
	task.spawn(function()
		while mine == countVersion do
			local t = math.clamp((os.clock() - began) / seconds, 0, 1)
			shownMiles = start + (target - start) * (1 - (1 - t) ^ 2)
			milesLabel.Text = formatMiles(shownMiles)
			if t >= 1 then
				shownMiles = target
				milesLabel.Text = formatMiles(target)
				TweenService:Create(milesLabel, TweenInfo.new(0.4), { TextColor3 = baseColor }):Play()
				break
			end
			RunService.RenderStepped:Wait()
		end
	end)
end

-- The card of a product just bought flashes; a refused one shakes its button.
local function getCard(id: string): Frame?
	local list = window:FindFirstChild("List") :: Frame
	for i, product in Config.Products do
		if product.Id == id then
			return list:FindFirstChild(`Card{i}`) :: Frame?
		end
	end
	return nil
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
	baseColor = milesLabel.TextColor3
	local remote = (ReplicatedStorage:WaitForChild("Remotes") :: Folder):WaitForChild("BuyUpgrade") :: RemoteEvent

	local list = window:WaitForChild("List") :: Frame
	for i, product in Config.Products do
		local card = list:WaitForChild(`Card{i}`)
		local buy = card:WaitForChild("Buy") :: TextButton
		buy.Activated:Connect(function()
			remote:FireServer(product.Id)
		end)
	end
	local close = window:WaitForChild("Close") :: TextButton
	-- While the window is open, the mouse is free even in first person (it would be locked to the centre).
	close.Modal = true
	close.Activated:Connect(function()
		setOpen(false)
	end)

	local hangar = workspace:WaitForChild("Hangar")
	local shop = hangar:WaitForChild("Shop")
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
	;((ReplicatedStorage:WaitForChild("Remotes") :: Folder):WaitForChild("Feedback") :: RemoteEvent).OnClientEvent:Connect(onFeedback)
	for _, product in Config.Products do
		player:GetAttributeChangedSignal(`Upgrade_{product.Id}`):Connect(refresh)
	end
	-- Closes when the player walks away or goes into the terminal.
	task.spawn(function()
		while true do
			task.wait(CHECK_INTERVAL)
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
	milesLabel.Text = formatMiles(shownMiles)
	refresh()
end

return ShopController
