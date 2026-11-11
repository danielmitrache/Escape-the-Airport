--!strict
-- The STARTER PACK bought: money and hearts rain down, STARTER PACK! pops in, and what it gave lands
-- line by line (the ghost, the Miles, the revives). A big RECEIVE <GHOST> button closes it and hands
-- over to the release cut scene (FeedbackController passes it as onReceive). Without a scene (bought
-- during a run, the ghost waits in storage) the button just closes it.
-- Not a controller: FeedbackController calls Play.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AllConfig = require(Shared:WaitForChild("Config") :: ModuleScript) :: any
local Economy = require(Shared:WaitForChild("Economy") :: ModuleScript) :: any
local Art = require(Shared:WaitForChild("UIAssets") :: ModuleScript) :: any

local StarterPackCelebration = {}

local INK = Color3.fromRGB(8, 9, 16)
local WHITE = Color3.fromRGB(255, 255, 255)
local GOLD = Color3.fromRGB(255, 205, 60)
local GREEN = Color3.fromRGB(70, 220, 90)
local PINK = Color3.fromRGB(255, 120, 170)
local RAIN = { "💵", "💵", "💵", "💰", "❤️", "💖", "💵", "💗" }
local RAIN_PER_SECOND = 16
local CARD_SIZE = Vector2.new(620, 540)

local playing = false

-- What the pack gives besides its ghost, from its Grant (Config.Monetization).
local function packGrant(): any
	for _, list in AllConfig.Monetization do
		if type(list) == "table" then
			for _, entry in list do
				if type(entry) == "table" and entry.Id == "StarterPack" then return entry.Grant or {} end
			end
		end
	end
	return {}
end

local function corner(parent: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

local function outline(parent: Instance, thickness: number, mode: Enum.ApplyStrokeMode?)
	local s = Instance.new("UIStroke")
	s.Color = INK
	s.Thickness = thickness
	if mode then s.ApplyStrokeMode = mode end
	s.Parent = parent
end

local function label(parent: Instance, text: string, position: UDim2, size: UDim2, textSize: number, color: Color3): TextLabel
	local l = Instance.new("TextLabel")
	l.AnchorPoint = Vector2.new(0.5, 0)
	l.Position = position
	l.Size = size
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.FredokaOne
	l.Text = text
	l.TextSize = textSize
	l.TextColor3 = color
	l.TextScaled = false
	l.ZIndex = 5
	outline(l, if textSize >= 50 then 6 else 4)
	l.Parent = parent
	return l
end

local function pop(instance: Instance, to: number, seconds: number)
	local scale = Instance.new("UIScale")
	scale.Scale = 0.05
	scale.Parent = instance
	TweenService:Create(scale, TweenInfo.new(seconds, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = to }):Play()
end

-- One line of what the pack gave: an icon and its text, popping in.
local function rewardRow(card: Frame, y: number, icon: string, text: string, color: Color3)
	local row = Instance.new("Frame")
	row.AnchorPoint = Vector2.new(0.5, 0)
	row.Position = UDim2.new(0.5, 0, 0, y)
	row.Size = UDim2.fromOffset(520, 66)
	row.BackgroundColor3 = Color3.fromRGB(28, 22, 52)
	row.BackgroundTransparency = 0.15
	row.ZIndex = 4
	corner(row, 18)
	outline(row, 4, Enum.ApplyStrokeMode.Border)
	local image = Instance.new("ImageLabel")
	image.AnchorPoint = Vector2.new(0, 0.5)
	image.Position = UDim2.new(0, 10, 0.5, 0)
	image.Size = UDim2.fromOffset(56, 56)
	image.BackgroundTransparency = 1
	image.Image = icon
	image.ZIndex = 5
	image.Parent = row
	local words = Instance.new("TextLabel")
	words.Position = UDim2.fromOffset(76, 0)
	words.Size = UDim2.new(1, -86, 1, 0)
	words.BackgroundTransparency = 1
	words.Font = Enum.Font.FredokaOne
	words.Text = text
	words.TextSize = 38
	words.TextColor3 = color
	words.TextXAlignment = Enum.TextXAlignment.Left
	words.ZIndex = 5
	outline(words, 4)
	words.Parent = row
	row.Parent = card
	pop(row, 1, 0.4)
end

-- data: the ghost (type, rarity). onReceive: what the button starts (the cut scene), or nil.
function StarterPackCelebration.Play(feedback: any, data: any, onReceive: (() -> ())?)
	if playing then
		if onReceive then onReceive() end
		return
	end
	playing = true
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui") :: PlayerGui
	local sounds = AllConfig.Feedback
	local ghostName = string.upper(tostring(data.type or "GHOST"))
	local rarity = tostring(data.rarity or "Legendary")
	local grant = packGrant()

	local screen = Instance.new("ScreenGui")
	screen.Name = "StarterPackHUD"
	screen.ResetOnSpawn = false
	screen.IgnoreGuiInset = true
	screen.DisplayOrder = 60
	screen.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screen.Parent = playerGui

	local backdrop = Instance.new("Frame")
	backdrop.Size = UDim2.fromScale(1, 1)
	backdrop.BackgroundColor3 = Color3.fromRGB(20, 6, 30)
	backdrop.BackgroundTransparency = 1
	backdrop.BorderSizePixel = 0
	backdrop.Active = true
	backdrop.Parent = screen
	TweenService:Create(backdrop, TweenInfo.new(0.3), { BackgroundTransparency = 0.3 }):Play()

	local rays = Instance.new("ImageLabel")
	rays.AnchorPoint = Vector2.new(0.5, 0.5)
	rays.Position = UDim2.fromScale(0.5, 0.45)
	rays.Size = UDim2.fromOffset(1300, 1300)
	rays.BackgroundTransparency = 1
	rays.Image = Art.ShopRays
	rays.ImageColor3 = GOLD
	rays.ImageTransparency = 0.3
	rays.ZIndex = 1
	rays.Parent = backdrop

	-- The rain: money and hearts falling from the top, swaying and turning, the whole time.
	local rain = Instance.new("Frame")
	rain.Size = UDim2.fromScale(1, 1)
	rain.BackgroundTransparency = 1
	rain.ZIndex = 2
	rain.Parent = backdrop
	local drops: { { label: TextLabel, x: number, y: number, speed: number, sway: number, phase: number, spin: number } } = {}
	local owed = 0
	local function addDrop(y: number)
		local width = rain.AbsoluteSize.X
		local drop = Instance.new("TextLabel")
		drop.AnchorPoint = Vector2.new(0.5, 0.5)
		drop.BackgroundTransparency = 1
		drop.Text = RAIN[math.random(#RAIN)]
		drop.TextScaled = true
		local size = math.random(36, 70)
		drop.Size = UDim2.fromOffset(size, size)
		drop.ZIndex = 2
		drop.Parent = rain
		table.insert(drops, { label = drop, x = math.random() * width, y = y, speed = math.random(220, 480),
			sway = math.random(10, 40), phase = math.random() * 6, spin = math.random(-90, 90) })
	end
	for _ = 1, 26 do addDrop(math.random() * rain.AbsoluteSize.Y * 0.8 - 60) end
	local step = RunService.RenderStepped:Connect(function(dt: number)
		rays.Rotation = (os.clock() * 30) % 360
		owed += dt * RAIN_PER_SECOND
		while owed >= 1 do
			owed -= 1
			addDrop(-60)
		end
		local height = rain.AbsoluteSize.Y
		for index = #drops, 1, -1 do
			local drop = drops[index]
			drop.y += drop.speed * dt
			if drop.y > height + 80 then
				drop.label:Destroy()
				table.remove(drops, index)
			else
				drop.label.Position = UDim2.fromOffset(drop.x + math.sin(os.clock() * 3 + drop.phase) * drop.sway, drop.y)
				drop.label.Rotation += drop.spin * dt
			end
		end
	end)

	-- The card: what was bought and what it gave.
	local card = Instance.new("Frame")
	card.AnchorPoint = Vector2.new(0.5, 0.5)
	card.Position = UDim2.fromScale(0.5, 0.5)
	card.Size = UDim2.fromOffset(CARD_SIZE.X, CARD_SIZE.Y)
	card.BackgroundTransparency = 1
	card.ZIndex = 3
	card.Parent = backdrop
	local screenSize = backdrop.AbsoluteSize
	local fit = math.min(1, (screenSize.X - 32) / CARD_SIZE.X, (screenSize.Y - 32) / CARD_SIZE.Y)
	local cardScale = Instance.new("UIScale")
	cardScale.Scale = fit
	cardScale.Parent = card

	local title = label(card, "STARTER PACK!", UDim2.new(0.5, 0, 0, 0), UDim2.new(1, 0, 0, 100), 88, GOLD)
	local shine = Instance.new("UIGradient")
	shine.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 240, 150)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 255, 255)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 170, 40)),
	})
	shine.Rotation = 90
	shine.Parent = title
	pop(title, 1, 0.55)
	feedback.PlaySound(sounds.FanfareSoundId, 0.9)
	feedback.PlaySound(sounds.PurchaseSoundId, 0.9)
	feedback.ScreenFlash(0.5, GOLD)
	feedback.Shake(0.3)
	task.wait(0.45)

	local got = label(card, "YOU GOT", UDim2.new(0.5, 0, 0, 104), UDim2.new(1, 0, 0, 36), 32, WHITE)
	pop(got, 1, 0.3)
	task.wait(0.3)
	local rows = {
		{ icon = Art.Ghosts, text = `{string.upper(rarity)} {ghostName}`, color = feedback.GetRarityColor(rarity) },
	}
	if grant.Miles then
		table.insert(rows, { icon = Art.Miles, text = `+{Economy.FormatNumber(grant.Miles)} MILES`, color = GREEN })
	end
	if grant.Revive then
		table.insert(rows, { icon = Art.Revive, text = `+{grant.Revive} REVIVES`, color = PINK })
	end
	for index, row in rows do
		rewardRow(card, 148 + (index - 1) * 76, row.icon, row.text, row.color)
		feedback.PlaySound(sounds.RecordSoundId, 0.5, 1 + index * 0.08)
		task.wait(0.35)
	end

	-- The button: RECEIVE <GHOST>, pulsing until it is pressed.
	local button = Instance.new("TextButton")
	button.AnchorPoint = Vector2.new(0.5, 0)
	button.Position = UDim2.new(0.5, 0, 0, 148 + #rows * 76 + 18)
	button.Size = UDim2.fromOffset(460, 92)
	button.BackgroundColor3 = GREEN
	button.AutoButtonColor = true
	button.Font = Enum.Font.FredokaOne
	button.Text = if onReceive then `RECEIVE {ghostName}` else "AWESOME!"
	button.TextSize = 46
	button.TextColor3 = WHITE
	button.ZIndex = 6
	corner(button, 24)
	outline(button, 5, Enum.ApplyStrokeMode.Border)
	local buttonText = Instance.new("UIStroke")
	buttonText.Color = INK
	buttonText.Thickness = 4
	buttonText.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	buttonText.Parent = button
	local gradient = Instance.new("UIGradient")
	gradient.Rotation = 90
	gradient.Color = ColorSequence.new(Color3.fromRGB(150, 255, 140), Color3.fromRGB(40, 190, 70))
	gradient.Parent = button
	button.Parent = card
	pop(button, 1, 0.4)
	if not onReceive then
		label(card, `{ghostName} IS WAITING IN YOUR INVENTORY`, UDim2.new(0.5, 0, 0, 148 + #rows * 76 + 118), UDim2.new(1, 0, 0, 30), 24, WHITE)
	end
	local pulse = TweenService:Create(button, TweenInfo.new(0.6, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
		{ Size = UDim2.fromOffset(486, 98) })
	task.delay(0.4, function() pulse:Play() end)

	local closed = false
	button.Activated:Connect(function()
		if closed then return end
		closed = true
		pulse:Cancel()
		feedback.PlaySound(sounds.PurchaseSoundId, 0.7, 1.2)
		local info = TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.In)
		TweenService:Create(cardScale, info, { Scale = 0 }):Play()
		TweenService:Create(backdrop, TweenInfo.new(0.3), { BackgroundTransparency = 1 }):Play()
		TweenService:Create(rays, TweenInfo.new(0.3), { ImageTransparency = 1 }):Play()
		task.wait(0.32)
		step:Disconnect()
		screen:Destroy()
		playing = false
		if onReceive then onReceive() end
	end)
end

return StarterPackCelebration
