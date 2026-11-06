--!strict
-- The MILES DESK window and the Miles counter. The desk's prompt opens the window; walking away or
-- entering the terminal closes it. Buttons only ask the server (Remotes/BuyUpgrade); levels and
-- Miles come back as attributes on the Player.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = (require(Shared:WaitForChild("Config") :: ModuleScript) :: any).Shop

local SHOP_PROMPT = "ShopPrompt"
local CHECK_INTERVAL = 0.3

local ShopController = {}

local player: Player
local gui: ScreenGui
local window: Frame
local milesLabel: TextLabel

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
	milesLabel.Text = formatMiles(miles)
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
	local remote = (ReplicatedStorage:WaitForChild("Remotes") :: Folder):WaitForChild("BuyUpgrade") :: RemoteEvent

	local list = window:WaitForChild("List") :: Frame
	for i, product in Config.Products do
		local card = list:WaitForChild(`Card{i}`)
		local buy = card:WaitForChild("Buy") :: TextButton
		buy.Activated:Connect(function()
			remote:FireServer(product.Id)
		end)
	end
	;(window:WaitForChild("Close") :: TextButton).Activated:Connect(function()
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

	player:GetAttributeChangedSignal("Miles"):Connect(refresh)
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
	refresh()
end

return ShopController
