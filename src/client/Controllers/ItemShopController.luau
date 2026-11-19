--!strict
-- One continuous image-led catalog: Featured -> Passes -> Revives -> Miles. Featured opens with the
-- community group's free suitcase (Config.Group; GroupRewardService checks and gives it) until it is
-- claimed, kept shorter than the STARTER PACK under it so that stays on the first screen.
-- The side rail scrolls to anchors; it never filters or replaces products.
local GroupService = game:GetService("GroupService")
local Market = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Lighting = game:GetService("Lighting")
local Config = (require(RS.Shared.Config) :: any).Monetization
local GhostsConfig = (require(RS.Shared.Config) :: any).Ghosts
local GroupConfig = (require(RS.Shared.Config) :: any).Group
local Economy = require(RS.Shared.Economy) :: any
local CashPacks = require(RS.Shared.CashPacks)
local Perks = require(RS.Shared.Perks) :: any
local RunUtil = require(RS.Shared.RunUtil) :: any
local Windows = require(script.Parent.WindowUtil) :: any
local V = require(script.Parent.ShopVisuals)
local Art = require(RS.Shared.UIAssets)

local Shop = {}
local ORDER = { "Featured", "Passes", "Revives", "Miles" }
-- What each section is called on screen (the Miles section sells cash).
local TITLES: { [string]: string } = { Miles = "Cash" }
local INK = Color3.fromRGB(8, 9, 16)
local PURPLE = Color3.fromRGB(139, 46, 250)
local BLUE = Color3.fromRGB(0, 160, 255)
local GOLD = Color3.fromRGB(255, 183, 0)
-- The STARTER PACK's ghost (HatchService.GrantStarterGhost), shown on its card.
local STARTER_GHOST = "Jet Lag"
local GREEN = Color3.fromRGB(18, 208, 66)
local PINK = Color3.fromRGB(248, 53, 133)
local gui: ScreenGui
local player: Player
local face: Frame
local list: ScrollingFrame
local heading: TextLabel
local rail: Frame
local header: Frame
local close: any
local blur: BlurEffect
local sections: { [string]: any } = {}
local cards: { any } = {}
local prices: { [string]: number } = {}
local portraits: { any } = {}
local nav: { [string]: any } = {}
local compact = false
local scrollTween: Tween? = nil
-- The group offer at the top of Featured (nil while Config.Group.Id is 0), its texts and button.
local groupCard: Frame? = nil
local groupButton: any = nil
local groupTitle: TextLabel? = nil
local groupBody: TextLabel? = nil
local GROUP_CARD_HEIGHT = 150
-- Already in the group when the game started (checked here, only to hide the offer; the reward
-- itself is the server's call): they are not shown it.
local alreadyMember = false
local GROUP_COLOR = Color3.fromRGB(139, 46, 250)

local PASS_ART: { [string]: any } = {
	DoubleMiles = { "2x Cash", Art.Miles, BLUE, "Double your cash, forever!", "x2" },
	FastHatch = { "Fast Hatch", Art.Hatch, PURPLE, "Hatch your suitcases twice as fast!", "x2" },
	BigBackpack = { "Big Backpack", Art.Inventory, Color3.fromRGB(255, 142, 18), "Carry 5 suitcases on every run!", "+2" },
	NightVision = { "Night Vision", Art.NightVision, Color3.fromRGB(24, 186, 125), "See clearly in the dark!", "24/7" },
	QueueMask = { "The Eye Mask", Art.Shield, Color3.fromRGB(233, 74, 111), "Twice the time to look away!", "x2" },
	GuardianAngel = { "Guardian Angel", Art.Angel, Color3.fromRGB(213, 145, 24), "One free revive every run!", "+1" },
	KeycardXray = { "Keycard Xray", Art.Key, Color3.fromRGB(69, 113, 244), "Spot the hidden keycard through walls!", "XRAY" },
	PizzaXray = { "Pizza Xray", Art.Pizza, Color3.fromRGB(239, 145, 35), "See pizza outlines in your current room!", "XRAY" },
}

local function owns(entry: any): boolean
	if entry.Pass then return player:GetAttribute(`Pass_{entry.Data.Id}`) == true end
	return entry.Data.Once == true and table.find(string.split(player:GetAttribute("Bought") or "", ","), entry.Data.Id) ~= nil
end

local function productId(entry: any): number
	local data = entry.Data
	return if entry.Pass and (data.GamePassId or 0) > 0 then data.GamePassId else (data.ProductId or 0)
end

local function price(entry: any): number return prices[entry.Data.Id] or entry.Data.Price end

local function cashAmount(product: any, rate: number): number
	return (player:GetAttribute(`CashQuote_{product.Id}`) :: number?) or CashPacks.Amount(product, rate)
end

local function refresh()
	if not gui then return end
	local production = CashPacks.Rate(player)
	for _, card in cards do
		if card.Quantity and card.Entry.Data.Grant.ProductionCash then
			card.Units = cashAmount(card.Entry.Data, production)
			card.Quantity.Text = `+{Economy.FormatCash(card.Units)}`
		end
	end
	for _, card in cards do
		local entry, data = card.Entry, card.Entry.Data
		local owned, available = owns(entry), productId(entry) > 0
		local needsOwnership = entry.Pass and (data.GamePassId or 0) > 0 and player:GetAttribute(`PassChecked_{data.Id}`) ~= true
		local checkingOwnership = needsOwnership and player:GetAttribute(`PassChecking_{data.Id}`) == true
		local dynamicCash = data.Grant and data.Grant.ProductionCash
		local noIncome = dynamicCash and card.Units <= 0
		local busy = dynamicCash and player:GetAttribute("CashPackBusy") == true
		if owned and entry.Pass and data.Toggle then
			-- An owned pass that acts in a run turns off and on right here (a harder run, say).
			local off = player:GetAttribute(`PassOff_{data.Id}`) == true
			V.SetButton(card.Buy, if off then "OFF" else "ON", false, not off)
			card.Buy.Root.Active = true
			card.Buy.Price.TextSize = card.Buy.FontSize
		elseif not owned and needsOwnership then
			V.SetButton(card.Buy, if checkingOwnership then "CHECKING..." else "CHECK OWNERSHIP", false, false)
			card.Buy.Root.Active = not checkingOwnership
		else
			V.SetButton(card.Buy, if owned then "OWNED" elseif not available then "COMING SOON"
				elseif busy then "PENDING" elseif noIncome then "NO INCOME" else tostring(price(entry)),
				available and not owned and not noIncome and not busy, owned)
		end
		if card.Status then
			if entry.Section == "Revives" then
				card.Status.Text = `{player:GetAttribute("ReviveTokens") or 0} saved`
			elseif data.Grant and data.Grant.Boosts then
				local left = Perks.BoostLeft(player, data.Grant.Boosts[1])
				card.Status.Text = if left > 0 then `ACTIVE / {Windows.FormatTime(left)}` else "1 HOUR"
			end
		end
		-- Value means lower cost per unit than the smallest pack. Never invent a sale or old price.
		-- Cash packs qualify through their Bonus (Config); with no income there is nothing to compare.
		if card.Badge and dynamicCash and card.Units <= 0 then
			card.Badge.Visible = false
		elseif card.Badge and card.Units and card.Units > 0 then
			local better, groupCount, base = 0, 0, nil
			for _, other in cards do
				if other.Entry.Section == entry.Section and other.Units then
					groupCount += 1
					local rate = price(other.Entry) / other.Units
					if other.Units < card.Units and (base == nil or other.Units < base.Units) then base = { Units = other.Units, Rate = rate } end
					if rate < price(entry) / card.Units then better += 1 end
				end
			end
			card.Badge.Visible = base ~= nil and price(entry) / card.Units < base.Rate
			if card.Badge.Visible then
				card.Badge.BadgeText.Text = if better == 0 then "Best Value" elseif better == 1 then "Great Value" else "Good Value"
			end
		end
	end
end

local function register(entry: any, root: Frame, buy: any, extra: any?): any
	local card = extra or {}
	card.Entry, card.Frame, card.Buy = entry, root, buy
	root:SetAttribute("Section", entry.Section)
	table.insert(cards, card)
	table.insert(sections[entry.Section].Cards, card)
	buy.Root.Activated:Connect(function()
		if owns(entry) and entry.Pass and entry.Data.Toggle then
			(RS:WaitForChild("Remotes"):WaitForChild("PassToggle") :: RemoteEvent):FireServer(entry.Data.Id)
			return
		end
		if owns(entry) or productId(entry) <= 0 then return end
		if entry.Data.Grant and entry.Data.Grant.ProductionCash then
			if player:GetAttribute("CashPackBusy") == true then return end
			local amount = card.Units or 0
			if amount > 0 then
				(RS:WaitForChild("Remotes"):WaitForChild("BuyCashPack") :: RemoteEvent):FireServer(entry.Data.Id, amount)
			end
			return
		end
		if entry.Pass and (entry.Data.GamePassId or 0) > 0 then
			(RS:WaitForChild("Remotes"):WaitForChild("RequestGamePass") :: RemoteEvent):FireServer(entry.Data.Id)
		else Market:PromptProductPurchase(player, entry.Data.ProductId) end
	end)
	if productId(entry) > 0 then
		task.spawn(function()
			local ok, info = pcall(Market.GetProductInfo, Market, productId(entry),
				if entry.Pass and (entry.Data.GamePassId or 0) > 0 then Enum.InfoType.GamePass else Enum.InfoType.Product)
			if ok and info.PriceInRobux then prices[entry.Data.Id] = info.PriceInRobux end
			refresh()
		end)
	end
	return card
end

local function ghost(parent: Frame): Frame
	local holder = V.Frame(parent, "StarterGhost", UDim2.new(0.31, 0, 1, -108), UDim2.fromOffset(8, 82), nil, 5)
	V.Burst(holder, UDim2.fromOffset(190, 190), UDim2.fromScale(0.5, 0.5))
	local view = Instance.new("ViewportFrame")
	view.Name = "StarterGhostPortrait"
	view.Size = UDim2.fromScale(1, 0.92)
	view.BackgroundTransparency, view.ZIndex = 1, 7
	view.Ambient, view.LightColor = Color3.fromRGB(240, 225, 255), Color3.new(1, 1, 1)
	view.LightDirection = Vector3.new(-1, -1, -1)
	view.Parent = holder
	local function loadPreview(): boolean
		local folder = RS:FindFirstChild("GhostPreviews")
		local source = folder and folder:FindFirstChild(STARTER_GHOST)
		if not source or not source:IsA("Model") then return false end
		local model = source:Clone()
		for _, node in model:GetDescendants() do
			if node:IsA("Script") or node:IsA("LocalScript") or node:IsA("BillboardGui") or node:IsA("ParticleEmitter") then node:Destroy()
			elseif node:IsA("BasePart") then
				node.Anchored = true
				-- Make the two afterimages readable without revealing hidden rig/effect roots.
				if string.sub(node.Name, 1, 4) == "Echo" then
					node.Transparency = 0.12
					node.LocalTransparencyModifier = 0
				end
			end
		end
		local world = Instance.new("WorldModel")
		world.Parent = view
		model.Parent = world
		local cf, size = model:GetBoundingBox()
		local camera = Instance.new("Camera")
		camera.FieldOfView = 28
		local distance = math.max(size.Y, size.X) * 2.18
		camera.CFrame = CFrame.lookAt(cf.Position + cf.LookVector * distance, cf.Position)
		camera.Parent, view.CurrentCamera = view, camera
		table.insert(portraits, { View = view, Camera = camera, Center = cf.Position, Direction = cf.LookVector * distance })
		return true
	end
	if not loadPreview() then
		task.spawn(function() for _ = 1, 20 do task.wait(0.5) if loadPreview() then return end end end)
	end
	V.Float(view, 6)
	-- Same width and inset as the badge under it, centred, so the two line up.
	local name = V.Text(holder, "GhostName", `LEGENDARY {string.upper(STARTER_GHOST)}`, UDim2.new(1, -24, 0, 34), UDim2.new(0, 12, 1, -84), 30, GOLD)
	name.ZIndex = 9
	local fixed = Config.StarterGhost
	local badge = V.Badge(holder, `{string.upper(fixed.Mutation)} · {fixed.Destination}`, GOLD, UDim2.new(1, -24, 0, 42), UDim2.new(0, 12, 1, -46))
	badge.BadgeText.TextSize = 22
	-- The mutation in its own colour.
	local label = badge.BadgeText :: TextLabel
	label.RichText = true
	local mutationColor = Color3.fromRGB(90, 150, 220)
	for _, mutation in GhostsConfig.Mutations do
		if mutation.Name == fixed.Mutation and mutation.Color then mutationColor = mutation.Color end
	end
	label.Text = `<font color="#{mutationColor:ToHex()}">{string.upper(fixed.Mutation)}</font> · {fixed.Destination}`
	return holder
end

local function starter(entry: any)
	local root, f = V.Panel(sections.Featured.Body, entry.Data.Id, PURPLE)
	local background = V.Texture(f, Art.ShopAirport, 0)
	background.ScaleType = Enum.ScaleType.Crop
	background.ZIndex = 3
	local title = V.Text(f, "Name", "STARTER PACK", UDim2.new(0.71, -24, 0, 66), UDim2.fromOffset(24, 10), 48, Color3.fromRGB(255, 241, 60), true)
	-- Every few seconds: a quick shake left and right, a few flashes, then still.
	local titleBase, titleColor = title.Position, title.TextColor3
	V.Animate(title, function(t: number)
		local c = t % 3.5
		local shake = if c < 0.6 then math.sin(c * 55) * 9 * (1 - c / 0.6) else 0
		title.Position = UDim2.new(titleBase.X.Scale, titleBase.X.Offset + shake, titleBase.Y.Scale, titleBase.Y.Offset)
		local flash = c >= 0.6 and c < 1.4 and math.floor((c - 0.6) / 0.1) % 2 == 0
		title.TextColor3 = if flash then Color3.new(1, 1, 1) else titleColor
	end)
	local badge = V.Badge(f, "ONE-TIME PACK", BLUE, UDim2.new(0.25, -8, 0, 42), UDim2.new(0.75, -10, 0, 23), true)
	badge.BadgeText.TextSize = 24
	ghost(f)
	local rewardColor = Color3.fromRGB(67, 20, 113)
	local grant = entry.Data.Grant or {}
	for _, reward in { { "MilesReward", Art.Miles, 4, `{Economy.FormatCash(grant.Miles or 0)}`, 0.35 }, { "ReviveReward", Art.Revive, 3, `{grant.Revive or 0} REVIVES`, 0.67 } } do
		local slot = V.Frame(f, reward[1], UDim2.new(0.28, 0, 0, 214), UDim2.new(reward[5], 0, 0, 96), rewardColor, 4)
		slot.BackgroundTransparency = 0.48
		V.Corner(slot, 16)
		V.Stroke(slot, Color3.fromRGB(231, 175, 255), 2, 0.35)
		V.Burst(slot, UDim2.fromOffset(160, 160), UDim2.new(0.5, 0, 0, 90))
		V.Pile(slot, reward[2], reward[3], UDim2.new(1, -10, 0, 155), UDim2.fromOffset(5, 5))
		local strip = V.Frame(slot, "RewardStrip", UDim2.new(1, -8, 0, 44), UDim2.new(0, 4, 1, -48), rewardColor, 14)
		strip.BackgroundTransparency = 0.20
		V.Corner(strip, 18)
		local text = V.Text(strip, "Quantity", reward[4], UDim2.fromScale(1, 1), UDim2.new(), 27)
		text.ZIndex = 15
	end
	local buy = V.Button(f, "Buy", UDim2.new(0.61, -16, 0, 80), UDim2.new(0.35, 0, 1, -96), 46)
	register(entry, root, buy, { Height = 430, Title = title, HeroBadge = badge })
end

local function boost(entry: any)
	local root, f = V.Panel(sections.Featured.Body, entry.Data.Id, Color3.fromRGB(4, 175, 230))
	V.Burst(f, UDim2.fromOffset(112, 112), UDim2.new(0.15, 0, 0.5, 0))
	V.Pile(f, Art.Miles, 4, UDim2.new(0.27, 0, 1, -14), UDim2.fromOffset(8, 6))
	V.Text(f, "Name", "2x CASH", UDim2.new(0.65, 0, 0, 68), UDim2.new(0.30, 0, 0, 9), 45, Color3.fromRGB(255, 245, 82), true)
	local status = V.Text(f, "Duration", "1 HOUR", UDim2.new(0.34, 0, 0, 52), UDim2.new(0.30, 0, 0, 87), 30, nil, true)
	local buy = V.Button(f, "Buy", UDim2.new(0.36, -22, 0, 76), UDim2.new(0.64, 0, 1, -96), 41)
	register(entry, root, buy, { Height = 210, Status = status })
end

local function pass(entry: any)
	local data = PASS_ART[entry.Data.Id] or { entry.Data.Name, Art.Star, PURPLE, entry.Data.Short, "PASS" }
	local root, f = V.Panel(sections.Passes.Body, entry.Data.Id, data[3])
	V.Text(f, "Name", data[1], UDim2.new(1, -28, 0, 65), UDim2.fromOffset(14, 6), 37, nil, true)
	local circle = V.Frame(f, "IconHalo", UDim2.new(0.36, 0, 0, 166), UDim2.new(0.025, 0, 0, 86), Color3.new(1, 1, 1), 3)
	circle.BackgroundTransparency = 0.72
	V.Corner(circle, 100)
	V.Burst(f, UDim2.fromOffset(128, 128), UDim2.new(0.20, 0, 0, 164))
	V.Pile(f, data[2], 1, UDim2.new(0.39, 0, 0, 180), UDim2.new(0.01, 0, 0, 75))
	local multiplier = V.Badge(f, data[5], Color3.fromRGB(36, 51, 81), UDim2.new(0.15, 0, 0, 36), UDim2.new(0.235, 0, 0, 229))
	multiplier.BackgroundTransparency = 0.15
	multiplier.BadgeText.TextSize = 24
	V.Text(f, "Benefit", data[4], UDim2.new(0.57, -14, 0, 125), UDim2.new(0.42, 0, 0, 71), 29)
	local buy = V.Button(f, "Buy", UDim2.new(0.56, -12, 0, 75), UDim2.new(0.42, 0, 1, -91), 38)
	register(entry, root, buy, { Height = 300 })
end

local function pack(entry: any, index: number)
	local revive = entry.Section == "Revives"
	local dynamicCash = entry.Data.Grant.ProductionCash == true
	local units = if revive then entry.Data.Grant.Revive elseif dynamicCash then cashAmount(entry.Data, CashPacks.Rate(player)) else entry.Data.Grant.Miles
	local asset = if revive then Art.Revive else Art.Miles
	local color = if revive then PINK else GREEN
	local root, f = V.Panel(sections[entry.Section].Body, entry.Data.Id, color)
	local badge = V.Badge(f, "Good Value", BLUE, UDim2.new(1, -14, 0, 43), UDim2.fromOffset(7, 8), index == 4)
	if index == 1 then badge.Visible = false end
	local ray = V.Burst(f, UDim2.fromOffset(144, 144), UDim2.new(0.5, 0, 0, 164))
	ray.ImageTransparency = 0.05
	V.Pile(f, asset, ({1, 3, 5, 9})[index] or 9, UDim2.new(1, -14, 0, 202), UDim2.fromOffset(7, 63))
	local strip = V.Frame(f, "QuantityStrip", UDim2.new(1, -16, 0, 45), UDim2.new(0, 8, 1, -138), color:Lerp(INK, 0.65), 14)
	strip.BackgroundTransparency = 0.18
	V.Corner(strip, 22)
	local quantity = if revive then `{units} {if units == 1 then "REVIVE" else "REVIVES"}` else `+{Economy.FormatCash(units)}`
	local text = V.Text(strip, "Quantity", quantity, UDim2.fromScale(1, 1), UDim2.new(), 28)
	text.ZIndex = 15
	local buy = V.Button(f, "Buy", UDim2.new(1, -18, 0, 76), UDim2.new(0, 9, 1, -87), 39)
	register(entry, root, buy, { Height = 370, Units = units, Badge = badge, Quantity = text })
end

local function divider(parent: Frame, name: string)
	local line = V.Frame(parent, "DividerLine", UDim2.new(1, -12, 0, 2), UDim2.fromOffset(6, 32), Color3.fromRGB(133, 139, 158), 3)
	line.BackgroundTransparency = 0.2
	local pill = V.Frame(parent, "SectionTitle", UDim2.new(0.48, 0, 0, 54), UDim2.fromScale(0.5, 0), Color3.fromRGB(48, 57, 83), 4)
	pill.AnchorPoint = Vector2.new(0.5, 0)
	V.Corner(pill, 28)
	V.Stroke(pill, INK, 2)
	V.Gradient(pill, Color3.fromRGB(64, 76, 104))
	V.Text(pill, "Title", name, UDim2.fromScale(1, 1), UDim2.new(), 37)
end

local function layout()
	if not gui or not list then return end
	local size = gui.AbsoluteSize
	compact = size.X < size.Y * 0.95
	local small = size.X < 1000 or size.Y < 560
	-- Wider on a small screen, so the panels and the bars come out smaller on it.
	local width = if compact then 620 elseif small then 1120 else 1200
	local scale = math.min(1, (size.X - 20) / width, (size.Y - 24) / 400)
	local height = if small then math.max(400, (size.Y - 24) / math.max(0.1, scale)) else 700
	gui:SetAttribute("DesignWidth", width)
	gui:SetAttribute("DesignHeight", height)
	Windows.Fit(gui)
	rail.Visible = not compact
	header.Size = UDim2.new(1, -4, 0, if small then 82 else 94)
	close.Root.Size = UDim2.fromOffset(if small then 62 else 76, if small then 58 else 72)
	close.Root.Position = UDim2.new(1, if small then -74 else -88, 0, if small then 9 else 8)
	close.Price.TextSize = if small then 36 else 44
	heading.Size = UDim2.fromOffset(300, if small then 70 else 82)
	list.Position = UDim2.fromOffset(14, if small then 92 else 104)
	rail.Position = UDim2.new(1, -120, 0, if small then 97 else 119)
	rail.Size = UDim2.new(0, 110, 1, if small then -98 else -120)
	-- The shortcut column must fit short landscape phones as well as tall desktop windows.
	local railHeight = height - (if small then 118 else 140)
	local navScale = math.min(1, railHeight / (4 * 113))
	for index, name in ORDER do
		local button = nav[name]
		if button then
			button.Position = UDim2.fromOffset(2, (index - 1) * 113 * navScale)
			local fit = button:FindFirstChild("RailFit") :: UIScale
			fit.Scale = navScale
			button:SetAttribute("NavScale", navScale)
		end
	end
	list.Size = UDim2.new(1, if compact then -28 else -146, 1, if small then -102 else -114)
	heading.TextSize = if small then 46 else 56
	local y = 12
	local inRun = RunUtil.GetMyRunId() ~= nil
	for _, name in ORDER do
		local section = sections[name]
		section.Root.Visible = not inRun or name == "Miles"
		if section.Root.Visible then
			section.Root.Position = UDim2.fromOffset(0, y)
			local columns = if name == "Featured" then 1 elseif name == "Passes" then (if compact then 1 else 2) else (if compact then 2 else 4)
			local bodyY = 0
			if name == "Featured" then
				local offer = groupCard
				if offer then
					offer.Visible = player:GetAttribute("GroupRewardClaimed") ~= true and not alreadyMember
					if offer.Visible then
						offer.Size, offer.Position = UDim2.new(1, -10, 0, GROUP_CARD_HEIGHT), UDim2.fromOffset(5, 0)
						if groupTitle then groupTitle.TextSize = if compact then 32 else 46 end
						if groupBody then groupBody.TextSize = if compact then 22 else 30 end
						if groupButton then
							groupButton.Root.Size = UDim2.fromOffset(if compact then 150 else 220, 84)
							groupButton.Root.Position = UDim2.new(1, if compact then -166 else -244, 0.5, -42)
						end
						bodyY += GROUP_CARD_HEIGHT + 24
					end
				end
				for _, card in section.Cards do
					card.Frame.Size, card.Frame.Position = UDim2.new(1, -10, 0, card.Height), UDim2.fromOffset(5, bodyY)
					if card.Title then card.Title.TextSize = if compact then 35 else 48 end
					if card.HeroBadge then card.HeroBadge.BadgeText.TextSize = if compact then 17 else 24 end
					if card.Status then card.Status.TextSize = if compact then 24 else 30 end
					bodyY += card.Height + 24
				end
			else
				local h = if name == "Passes" then 300 else 370
				for index, card in section.Cards do
					local row, col = math.floor((index - 1) / columns), (index - 1) % columns
					card.Frame.Size = UDim2.new(1 / columns, -18, 0, h)
					card.Frame.Position = UDim2.new(col / columns, 7, 0, row * (h + 24))
				end
				bodyY = math.ceil(#section.Cards / columns) * (h + 24)
			end
			section.Body.Size = UDim2.new(1, 0, 0, bodyY)
			section.Root.Size = UDim2.new(1, 0, 0, bodyY + 76)
			y += bodyY + 94
		end
	end
	list.CanvasSize = UDim2.fromOffset(0, y)
end

local function jump(name: string, instant: boolean?)
	local section = sections[name]
	if not section or not section.Root.Visible then return end
	if scrollTween then scrollTween:Cancel() end
	local scale = (gui.CanvasFrame:FindFirstChildOfClass("UIScale") :: UIScale).Scale
	local target = math.clamp(section.Root.Position.Y.Offset * scale - 8, 0, math.max(0, list.AbsoluteCanvasSize.Y - list.AbsoluteWindowSize.Y))
	if instant then list.CanvasPosition = Vector2.new(0, target)
	else
		scrollTween = TweenService:Create(list, TweenInfo.new(0.45, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), { CanvasPosition = Vector2.new(0, target) })
		scrollTween:Play()
	end
end

function Shop.SetOpen(open: boolean)
	if not gui then return end
	if open then
		(RS:WaitForChild("Remotes"):WaitForChild("RefreshPasses") :: RemoteEvent):FireServer()
		Windows.CloseOthers("ItemShopHUD")
		layout()
		refresh()
		Windows.Open(gui)
		if RunUtil.GetMyRunId() ~= nil then jump("Miles", true) else list.CanvasPosition = Vector2.zero end
	else gui.Enabled = false end
end

function Shop.OpenMilesPacks()
	Shop.SetOpen(true)
	jump("Miles", true)
end

-- Opens on one section ("Featured", "Passes", "Revives" or "Miles"); used by hangar offers.
function Shop.OpenSection(name: string)
	Shop.SetOpen(true)
	jump(name, true)
end

-- Which section a catalog product sits in, and its art (nil for products not in the catalog).
function Shop.Describe(id: string): (string?, string?, Color3?)
	for _, data in Config.Passes do
		local art = PASS_ART[data.Id]
		if data.Id == id and not data.Hidden and art then return "Passes", art[2], art[3] end
	end
	for _, data in Config.Products do
		if data.Id == id and not data.ContextOnly then
			if data.Once then return "Featured", Art.Miles, PURPLE end
			if data.Grant.Revive then return "Revives", Art.Revive, PINK end
			if data.Grant.Miles or data.Grant.ProductionCash then return "Miles", Art.Miles, GREEN end
			return "Featured", Art.Miles, BLUE
		end
	end
	return nil, nil, nil
end

-- Whether the player already owns a pass or a one-time product (nothing else is ever "owned").
function Shop.Owns(id: string): boolean
	if player:GetAttribute(`Pass_{id}`) == true then return true end
	return table.find(string.split(player:GetAttribute("Bought") or "", ","), id) ~= nil
end

function Shop.IsOpen(): boolean return gui ~= nil and gui.Enabled end

function Shop.Start()
	player = Players.LocalPlayer
	gui = player.PlayerGui:WaitForChild("ItemShopHUD") :: ScreenGui
	gui.Enabled, gui.DisplayOrder = false, 25
	gui:SetAttribute("IllustratedShop", true)
	task.spawn(function()
		pcall(function() game:GetService("ContentProvider"):PreloadAsync({Art.ShopAirport, Art.ShopGlass, Art.ShopDiagonal,
			Art.ShopRays, Art.ShopSparkles, Art.Miles, Art.Revive, Art.Robux, Art.Angel, Art.Key, Art.Shield, Art.NightVision, Art.Pizza}) end)
	end)
	local window = Windows.Window(gui)
	face = Windows.Face(window)
	for _, child in window:GetChildren() do if child:IsA("GuiObject") and child ~= face then child:Destroy() end end
	for _, node in face:GetChildren() do node:Destroy() end
	window.BackgroundTransparency = 1
	face.BackgroundColor3, face.BackgroundTransparency = Color3.fromRGB(47, 51, 52), 0.12
	face.Size, face.Position = UDim2.fromScale(1, 1), UDim2.new()
	V.Corner(face, 18)
	V.Stroke(face, Color3.fromRGB(106, 119, 142), 4)
	local glass = V.Texture(face, Art.ShopGlass, 0.06)
	glass.ZIndex = 1
	header = V.Frame(face, "Header", UDim2.new(1, -4, 0, 94), UDim2.fromOffset(2, 2), GOLD, 5)
	V.Corner(header, 16)
	V.Gradient(header, GOLD, Color3.fromRGB(255, 213, 30))
	V.Texture(header, Art.ShopDiagonal, 0.60, 600)
	heading = V.Text(header, "Title", "Shop", UDim2.fromOffset(300, 82), UDim2.fromOffset(24, 3), 56, nil, true)
	heading.ZIndex = 8
	close = V.Button(header, "Close", UDim2.fromOffset(76, 72), UDim2.new(1, -88, 0, 8), 44)
	close.Root.Modal, close.Robux.Visible, close.Price.Text = true, false, "X"
	close.Gradient.Color = ColorSequence.new(Color3.fromRGB(255, 93, 122), Color3.fromRGB(223, 5, 44))
	close.Root.Activated:Connect(function() Shop.SetOpen(false) end)
	list = Instance.new("ScrollingFrame")
	list.Name, list.BackgroundTransparency, list.BorderSizePixel = "Catalog", 1, 0
	list.Position, list.Size = UDim2.fromOffset(14, 104), UDim2.new(1, -146, 1, -114)
	list.ScrollBarThickness, list.ScrollBarImageColor3 = 8, Color3.fromRGB(158, 169, 183)
	-- The canvas stops short of the scroll bar, so the right-hand cards are never cut by it.
	list.VerticalScrollBarInset = Enum.ScrollBarInset.Always
	list.ScrollingDirection, list.ElasticBehavior = Enum.ScrollingDirection.Y, Enum.ElasticBehavior.WhenScrollable
	list.ZIndex, list.Parent = 3, face
	rail = V.Frame(face, "SectionShortcuts", UDim2.new(0, 110, 1, -120), UDim2.new(1, -120, 0, 119), nil, 4)
	for index, name in ORDER do
		local root = V.Frame(list, name, UDim2.new(1, -12, 0, 100), UDim2.new(), nil, 3)
		divider(root, TITLES[name] or name)
		local body = V.Frame(root, "Offers", UDim2.new(1, 0, 0, 1), UDim2.fromOffset(0, 73), nil, 3)
		sections[name] = { Root = root, Body = body, Cards = {} }
		local button = Instance.new("TextButton")
		button.Name, button.Text, button.BackgroundTransparency = name, "", 1
		button.Size, button.Position = UDim2.fromOffset(106, 103), UDim2.fromOffset(2, (index - 1) * 113)
		button.AutoButtonColor, button.ZIndex, button.Parent = false, 5, rail
		local visual = V.Frame(button, "Visual", UDim2.fromScale(1, 1), UDim2.fromScale(0.5, 0.5), nil, 5)
		visual.AnchorPoint = Vector2.new(0.5, 0.5)
		local icon = V.Image(visual, "Icon", ({Art.Star, Art.Shop, Art.Revive, Art.Miles})[index], UDim2.fromOffset(68, 68), UDim2.fromOffset(19, 0), 6)
		V.Float(icon, 2, index)
		V.Text(visual, "Caption", TITLES[name] or name, UDim2.new(1, 0, 0, 32), UDim2.fromOffset(0, 67), 23)
		local fit = Instance.new("UIScale")
		fit.Name, fit.Parent = "RailFit", button
		local hover = Instance.new("UIScale")
		hover.Parent = visual
		button.MouseEnter:Connect(function() TweenService:Create(hover, TweenInfo.new(0.12), { Scale = 1.01 }):Play() end)
		button.MouseLeave:Connect(function() TweenService:Create(hover, TweenInfo.new(0.12), { Scale = 1 }):Play() end)
		button.Activated:Connect(function() jump(name) end)
		nav[name] = button
	end
	list:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
		local scale = (gui.CanvasFrame:FindFirstChildOfClass("UIScale") :: UIScale).Scale
		local active = "Featured"
		for _, name in ORDER do
			if sections[name].Root.Visible and list.CanvasPosition.Y + 90 >= sections[name].Root.Position.Y.Offset * scale then active = name end
		end
		for name, button in nav do
			(button.Visual.Caption :: TextLabel).TextColor3 = if name == active then Color3.fromRGB(255, 235, 80) else Color3.new(1, 1, 1)
		end
	end)
	list.InputBegan:Connect(function(input)
		if scrollTween and (input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1) then scrollTween:Cancel() end
	end)
	local packIndex: { [string]: number } = { Revives = 0, Miles = 0 }
	for _, data in Config.Products do
		if not data.ContextOnly and not data.Hidden then
			local section = if data.Once then "Featured" elseif data.Grant.Revive then "Revives" elseif data.Grant.Miles or data.Grant.ProductionCash then "Miles" else "Featured"
			local entry = { Data = data, Section = section }
			if data.Once then starter(entry) elseif section == "Featured" then boost(entry)
			else packIndex[section] += 1 pack(entry, packIndex[section]) end
		end
	end
	for _, data in Config.Passes do if not data.Hidden then pass({ Data = data, Section = "Passes", Pass = true }) end end
	if GroupConfig.Id ~= 0 then
		-- JOIN OUR GROUP: Roblox's own join prompt, then the server checks membership and gives the
		-- suitcase. Players already in the group when the game starts are not shown it.
		local root, f = V.Panel(sections.Featured.Body, "GroupOffer", GROUP_COLOR)
		root.ZIndex = 3
		local burst = V.Burst(f, UDim2.fromOffset(150, 150), UDim2.new(0, 88, 0.5, 0))
		burst.ImageTransparency = 0.1
		-- The real Epic suitcase (ReplicatedStorage.SuitcasePreviews, as the daily reward shows it),
		-- turning slowly; the hatch icon when there is no model.
		local previews = RS:FindFirstChild("SuitcasePreviews")
		local source = previews and previews:FindFirstChild(GroupConfig.RewardRarity)
		if source and source:IsA("Model") then
			local view = Instance.new("ViewportFrame")
			view.Name, view.BackgroundTransparency, view.ZIndex = "Suitcase", 1, 12
			view.Size, view.Position = UDim2.fromOffset(130, 130), UDim2.new(0, 23, 0.5, -65)
			view.Ambient, view.LightColor, view.LightDirection = Color3.fromRGB(205, 205, 215), Color3.new(1, 1, 1), Vector3.new(-0.4, -1, -0.6)
			view.Parent = f
			local world = Instance.new("WorldModel")
			world.Parent = view
			local model = source:Clone()
			for _, node in model:GetDescendants() do
				if node:IsA("Script") or node:IsA("LocalScript") or node:IsA("ProximityPrompt") or node:IsA("BillboardGui") then
					node:Destroy()
				elseif node:IsA("BasePart") then
					node.Anchored = true
				end
			end
			model:PivotTo(CFrame.new())
			model.Parent = world
			local _, size = model:GetBoundingBox()
			local reach = math.max(size.X, size.Y, size.Z)
			local camera = Instance.new("Camera")
			camera.FieldOfView = 30
			camera.CFrame = CFrame.lookAt(Vector3.new(0, reach * 0.35, reach * 2.6), Vector3.zero)
			camera.Parent = view
			view.CurrentCamera = camera
			V.Animate(view, function(t: number) model:PivotTo(CFrame.Angles(0, t * 0.8, 0)) end)
		else
			local icon = V.Image(f, "Suitcase", Art.Hatch, UDim2.fromOffset(100, 100), UDim2.new(0, 38, 0.5, -50), 12)
			V.Float(icon, 3, 7)
		end
		local title = V.Text(f, "Title", "JOIN OUR GROUP", UDim2.new(1, -420, 0, 52), UDim2.fromOffset(165, 22), 46, nil, true)
		title.ZIndex = 12
		local body = V.Text(f, "Body", `Get a FREE {string.upper(GroupConfig.RewardRarity)} SUITCASE!`, UDim2.new(1, -420, 0, 40), UDim2.fromOffset(165, 80), 30, Color3.fromRGB(255, 225, 90), true)
		body.ZIndex = 12
		groupTitle, groupBody = title, body
		groupButton = V.Button(f, "Join", UDim2.fromOffset(220, 84), UDim2.new(1, -244, 0.5, -42), 40)
		V.SetButton(groupButton, "JOIN", true, false)
		groupButton.Robux.Visible = false
		local asking = false
		groupButton.Root.Activated:Connect(function()
			if asking or player:GetAttribute("GroupRewardClaimed") == true then return end
			asking = true
			V.SetButton(groupButton, "...", false, false)
			task.spawn(function()
				local ok, status = pcall(GroupService.PromptJoinAsync, GroupService, GroupConfig.Id)
				local result = if ok and typeof(status) == "EnumItem" then status.Name else "None"
				local remote = RS:WaitForChild("Remotes"):FindFirstChild("ClaimGroupReward") :: RemoteEvent?
				if remote and result ~= "None" then remote:FireServer(result) elseif remote then remote:FireServer("None") end
				task.wait(1)
				asking = false
				if groupButton then
					V.SetButton(groupButton, "JOIN", true, false)
					groupButton.Robux.Visible = false
				end
			end)
		end)
		groupCard = root
		player:GetAttributeChangedSignal("GroupRewardClaimed"):Connect(layout)
		task.spawn(function()
			local ok, member = pcall(player.IsInGroupAsync, player, GroupConfig.Id)
			if ok and member then
				alreadyMember = true
				layout()
			end
		end)
	end
	-- A copy left in the place (saved from a Studio preview) would blur the world for good.
	for _, stale in Lighting:GetChildren() do
		if stale.Name == "ShopGlassBlur" and stale:IsA("BlurEffect") then stale:Destroy() end
	end
	blur = Instance.new("BlurEffect")
	blur.Name, blur.Size, blur.Enabled, blur.Parent = "ShopGlassBlur", 0, false, Lighting
	gui:GetPropertyChangedSignal("Enabled"):Connect(function()
		if gui.Enabled then blur.Enabled = true end
		TweenService:Create(blur, TweenInfo.new(0.22), { Size = if gui.Enabled then 16 else 0 }):Play()
		if not gui.Enabled then task.delay(0.25, function() if not gui.Enabled then blur.Enabled = false end end) end
	end)
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)
	RunUtil.WatchMyRun(function(run: Instance?) if run then Shop.SetOpen(false) end end)
	RunService.RenderStepped:Connect(function()
		if not gui.Enabled then return end
		V.Step(gui, list)
		local t = os.clock()
		for _, portrait in portraits do
			if portrait.View.AbsolutePosition.Y + portrait.View.AbsoluteSize.Y > list.AbsolutePosition.Y
				and portrait.View.AbsolutePosition.Y < list.AbsolutePosition.Y + list.AbsoluteSize.Y then
				local direction = CFrame.Angles(0, math.sin(t * 0.6) * 0.16, 0):VectorToWorldSpace(portrait.Direction)
				portrait.Camera.CFrame = CFrame.lookAt(portrait.Center + direction, portrait.Center)
			end
		end
	end)
	layout()
	refresh()
	for _, data in Config.Passes do
		if data.Toggle then player:GetAttributeChangedSignal(`PassOff_{data.Id}`):Connect(refresh) end
		for _, prefix in { "Pass_", "PassChecked_", "PassChecking_" } do
			player:GetAttributeChangedSignal(prefix .. data.Id):Connect(refresh)
		end
	end
	player:GetAttributeChangedSignal("CashPackBusy"):Connect(refresh)
	for _, data in Config.Products do
		if data.Grant.ProductionCash then player:GetAttributeChangedSignal(`CashQuote_{data.Id}`):Connect(refresh) end
	end
	task.spawn(function() while true do task.wait(0.5) if gui.Enabled then refresh() end end end)
end

return Shop
