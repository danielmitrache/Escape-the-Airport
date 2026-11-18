--!strict
-- Hangar nudges, one at a time and only in the lobby (never in a run, over a menu, during a suitcase /
-- ghost cut scene or before the tutorial is over):
--   * bottom: "play with friends" soon after the tutorial ends or is skipped, then now and then;
--   * bottom: "you can afford <upgrade>" with its art and a GO button (the server teleports to the desk);
--   * bottom, rarely: a shop offer that opens the shop on its section.
-- Purely suggestions: buying and teleporting are validated by the server as everywhere else.
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local AllConfig = require(RS.Shared.Config) :: any
local Config = AllConfig.LobbyNudges
local Monetization = AllConfig.Monetization
local Economy = require(RS.Shared.Economy) :: any
local CashPacks = require(RS.Shared.CashPacks) :: any
local Art = require(RS.Shared.UIAssets) :: any
local V = require(script.Parent.ShopVisuals) :: any
local DeskView = require(script.Parent.MilesDeskView) :: any
local Shop = require(script.Parent.ItemShopController) :: any
local Party = require(script.Parent.PartyController) :: any
local ReleaseCinematic = require(script.Parent.ReleaseCinematic) :: any

local MENUS = { "ShopHUD", "BaseUpgradeHUD", "GhostsHUD", "InventoryHUD", "ItemShopHUD", "GhostBuyerHUD",
	"GhostChoiceHUD", "RackFullHUD", "SecondWindHUD", "FaintScreen", "OfflineMilesHUD", "StarterPackHUD", "DailyRewardHUD", "FaintCardHUD" }
local WIDTH, HEIGHT = 660, 104

local Controller = {}

type Card = { group: CanvasGroup, icon: ImageLabel, title: TextLabel, body: TextLabel, button: any, stroke: UIStroke }

local player: Player
local playerGui: PlayerGui

local function newCard(gui: ScreenGui): Card
	local group = Instance.new("CanvasGroup")
	group.Name = "BottomNudge"
	group.Size = UDim2.fromOffset(WIDTH, HEIGHT)
	group.AnchorPoint = Vector2.new(0.5, 1)
	group.Position = UDim2.new(0.5, 0, 1, -24)
	group.BackgroundColor3, group.BorderSizePixel = Color3.fromRGB(21, 30, 43), 0
	group.Visible, group.GroupTransparency = false, 1
	group.Parent = gui
	V.Corner(group, 18)
	local stroke = V.Stroke(group, Color3.fromRGB(96, 207, 179), 2)
	local icon = V.Image(group, "Icon", "", UDim2.fromOffset(80, 80), UDim2.fromOffset(12, 12), 3)
	local title = V.Text(group, "Title", "", UDim2.fromOffset(370, 30), UDim2.fromOffset(104, 14), 23, Color3.fromRGB(244, 244, 238), true)
	local body = V.Text(group, "Body", "", UDim2.fromOffset(370, 46), UDim2.fromOffset(104, 46), 17, Color3.fromRGB(200, 210, 222), true)
	body.TextWrapped = true
	body.TextYAlignment = Enum.TextYAlignment.Top
	for _, label in { title, body } do
		label.TextScaled = true
		local limit = Instance.new("UITextSizeConstraint")
		limit.MaxTextSize, limit.MinTextSize, limit.Parent = label.TextSize, 11, label
	end
	local button = V.Button(group, "Action", UDim2.fromOffset(150, 64), UDim2.new(1, -170, 0.5, -34), 30)
	-- A small close cross in the corner.
	local close = Instance.new("TextButton")
	close.Name, close.Text, close.Font, close.TextSize = "Close", "×", Enum.Font.GothamBold, 22
	close.TextColor3, close.BackgroundTransparency = Color3.fromRGB(160, 170, 182), 1
	close.AnchorPoint, close.Size, close.Position = Vector2.new(1, 0), UDim2.fromOffset(24, 24), UDim2.new(1, -2, 0, 0)
	close.ZIndex = 30
	close.Parent = group
	return { group = group, icon = icon, title = title, body = body, button = button, stroke = stroke, close = close } :: any
end

function Controller.Start()
	player = Players.LocalPlayer
	playerGui = player:WaitForChild("PlayerGui") :: PlayerGui
	local gui = Instance.new("ScreenGui")
	gui.Name, gui.ResetOnSpawn, gui.DisplayOrder = "LobbyNudgesHUD", false, 13
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	local bottom = newCard(gui)
	local scale = Instance.new("UIScale")
	scale.Parent = bottom.group
	local function fit()
		local s = math.min(1, math.max(1, gui.AbsoluteSize.X - 24) / WIDTH, math.max(1, gui.AbsoluteSize.Y) / 480)
		scale.Scale = s
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	gui.Parent = playerGui
	fit()

	local now = os.clock()
	local friendsAt = now + Config.Friends.FirstDelay
	local upgradeAt = now + Config.Upgrade.FirstDelay
	local offerAt = now + Config.Offer.FirstDelay
	local lastHidden = -math.huge
	local announced: { [string]: boolean } = {}
	local current: Card? = nil
	local hideAt = 0
	local action: (() -> ())? = nil
	local tween: Tween? = nil

	local function hide()
		if not current then return end
		local card = current :: Card
		current, action = nil, nil
		lastHidden = os.clock()
		if tween then tween:Cancel() end
		local fade = TweenService:Create(card.group, TweenInfo.new(0.25), { GroupTransparency = 1 })
		fade.Completed:Connect(function(state)
			if state == Enum.PlaybackState.Completed and current ~= card then card.group.Visible = false end
		end)
		tween = fade
		fade:Play()
	end
	local function show(card: Card, duration: number, onPress: () -> ())
		current, action, hideAt = card, onPress, os.clock() + duration
		if tween then tween:Cancel() end
		card.group.Visible, card.group.GroupTransparency = true, 1
		tween = TweenService:Create(card.group, TweenInfo.new(0.35), { GroupTransparency = 0 })
		;(tween :: Tween):Play()
	end
	for _, card in { bottom } do
		card.button.Root.Activated:Connect(function()
			if current == card and action then
				local run = action
				hide()
				run()
			end
		end)
		;((card :: any).close :: TextButton).Activated:Connect(function()
			if current == card then hide() end
		end)
	end

	-- The tutorial just ended (completed or skipped): the friends nudge comes first, AfterTutorial
	-- seconds later, ahead of any other nudge and of MinGap.
	local afterTutorial = false
	local lastStep = player:GetAttribute("TutorialStep")
	player:GetAttributeChangedSignal("TutorialStep"):Connect(function()
		local step = player:GetAttribute("TutorialStep")
		if step == "Done" and lastStep ~= nil and lastStep ~= "Done" then
			afterTutorial = true
			friendsAt = os.clock() + Config.Friends.AfterTutorial
			upgradeAt = math.max(upgradeAt, friendsAt + Config.Friends.Duration + Config.MinGap)
		end
		lastStep = step
	end)

	local function menuOpen(): boolean
		for _, name in MENUS do
			local menu = playerGui:FindFirstChild(name) :: ScreenGui?
			if menu and menu.Enabled then return true end
		end
		local registry = playerGui:FindFirstChild("RegistryHUD") :: ScreenGui?
		local window = registry and registry:FindFirstChild("Window") :: GuiObject?
		if registry and registry.Enabled and window and window.Visible then return true end
		local result = playerGui:FindFirstChild("ResultHUD") :: ScreenGui?
		local resultCard = result and result:FindFirstChild("Card") :: GuiObject?
		if result and result.Enabled and resultCard and resultCard.Visible then return true end
		return Party.InviteShown ~= nil and Party.InviteShown()
	end
	local function inLobby(): boolean
		local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		return player:GetAttribute("RunId") == nil and player:GetAttribute("DataLoaded") == true
			and player:GetAttribute("TutorialStep") == "Done" and player:GetAttribute("BoardingTerminal") == nil
			and player:GetAttribute("ExitBlackout") ~= true and humanoid ~= nil and humanoid.Health > 0
			and not ReleaseCinematic.IsPlaying()
	end
	local function bottomBusy(): boolean
		-- The offline-earnings reminder uses the same spot.
		local reminder = playerGui:FindFirstChild("OfflineReminderHUD")
		local card = reminder and reminder:FindFirstChild("Card") :: GuiObject?
		return card ~= nil and card.Visible
	end
	local function inParty(): boolean
		local n = 0
		for _ in string.gmatch((player:GetAttribute("PartyMembers") :: string?) or "", "[^,]+") do n += 1 end
		return n > 1
	end

	-- The cheapest Upgrade Desk level the player can buy now and has not been told about.
	local function affordableUpgrade(): (any, number, number)
		local miles = (player:GetAttribute("Miles") :: number?) or 0
		local best = (player:GetAttribute("BestGate") :: number?) or 0
		local pick, pickPrice, pickLevel = nil, math.huge, 0
		for _, product in AllConfig.Shop.Products do
			local level = (player:GetAttribute(`Upgrade_{product.Id}`) :: number?) or 0
			local price = product.Prices[level + 1]
			if price and miles >= price and price < pickPrice and (not product.UnlockGate or best >= product.UnlockGate)
				and not announced[`{product.Id}:{level + 1}`] then
				pick, pickPrice, pickLevel = product, price, level + 1
			end
		end
		return pick, pickPrice, pickLevel
	end

	local function style(card: Card, icon: string, color: Color3, title: string, body: string, buttonText: string, robux: boolean)
		card.icon.Image = icon
		card.stroke.Color = color
		card.title.Text, card.body.Text = title, body
		V.SetButton(card.button, buttonText, true)
		card.button.Robux.Visible = robux
	end

	-- Studio preview (/nudge upgrade): the next level of any upgrade, money or not.
	local function previewUpgrade(): (any, number, number)
		local fallback = AllConfig.Shop.Products[1]
		for _, product in AllConfig.Shop.Products do
			local level = (player:GetAttribute(`Upgrade_{product.Id}`) :: number?) or 0
			if product.Prices[level + 1] then return product, product.Prices[level + 1], level + 1 end
		end
		return fallback, fallback.Prices[#fallback.Prices], #fallback.Prices
	end

	local function tryUpgrade(force: boolean?): boolean
		local product, price, level
		if force then product, price, level = previewUpgrade() else product, price, level = affordableUpgrade() end
		if not product then return false end
		announced[`{product.Id}:{level}`] = true
		local icon, color = DeskView.Art(product.Id)
		style(bottom, icon, color, `YOU CAN AFFORD {product.Name}!`,
			`Level {level} costs {Economy.FormatCash(price)}. Head to the Upgrade Desk.`, "GO", false)
		show(bottom, Config.Upgrade.Duration, function()
			(RS:WaitForChild("Remotes"):WaitForChild("GoToUpgradeDesk") :: RemoteEvent):FireServer()
		end)
		upgradeAt = os.clock() + Config.Upgrade.Cooldown
		return true
	end
	local function tryFriends(force: boolean?): boolean
		friendsAt = os.clock() + Config.Friends.Interval
		if inParty() and not force then return false end
		style(bottom, Art.Plus, Color3.fromRGB(96, 207, 179), "PLAY WITH FRIENDS!",
			"Friends can revive you for free when you faint. Go further together!", "INVITE", false)
		show(bottom, Config.Friends.Duration, function() Party.OpenInvite() end)
		return true
	end
	local function tryOffer(force: boolean?, onlyId: string?): boolean
		offerAt = os.clock() + Random.new():NextNumber(Config.Offer.IntervalMin, Config.Offer.IntervalMax)
		local pool = {}
		local function consider(data: any)
			if onlyId and data.Id ~= onlyId then return end
			if Shop.Owns(data.Id) and not force then return end
			local section, icon, color = Shop.Describe(data.Id)
			if not section then return end
			local body = data.Description or data.Short or ""
			if data.Grant and data.Grant.ProductionCash then
				-- Cash packs pay a share of the player's income: say how much, as the shop card does.
				local amount = (player:GetAttribute(`CashQuote_{data.Id}`) :: number?) or CashPacks.Amount(data, CashPacks.Rate(player))
				if amount <= 0 and not force then return end
				body = `Get +{Economy.FormatCash(amount)} cash instantly!`
			end
			table.insert(pool, { data = data, section = section, icon = icon, color = color, body = body })
		end
		for _, data in Monetization.Products do
			-- A preview may name any catalog product; the timed offers keep to Config's list.
			if table.find(Config.Offer.Products, data.Id) or (force and onlyId) then consider(data) end
		end
		for _, data in Monetization.Passes do consider(data) end
		if #pool == 0 then return false end
		local offer = pool[math.random(1, #pool)]
		style(bottom, offer.icon, offer.color, offer.data.Name, offer.body, tostring(offer.data.Price), true)
		show(bottom, Config.Offer.Duration, function() Shop.OpenSection(offer.section) end)
		return true
	end

	-- Studio: /nudge upgrade | friends | offer [productId] (ShopService) shows one right now, on top of
	-- whatever is showing and regardless of the timers; it then stays its usual time.
	local previewUntil = 0
	local remote = RS:WaitForChild("Remotes"):WaitForChild("Feedback") :: RemoteEvent
	remote.OnClientEvent:Connect(function(kind: string, payload: any)
		if kind ~= "DebugNudge" or typeof(payload) ~= "table" then return end
		if current then
			local old = current :: Card
			current = nil
			old.group.Visible = false
		end
		local shown = if payload.kind == "upgrade" then tryUpgrade(true)
			elseif payload.kind == "friends" then tryFriends(true)
			else tryOffer(true, payload.id)
		if shown then
			previewUntil = os.clock() + 12
		else
			warn(`[LobbyNudges] nothing to preview for {payload.kind} {payload.id or ""}`)
		end
	end)

	task.spawn(function()
		while gui.Parent do
			local t = os.clock()
			if t < previewUntil then
				-- A /nudge preview is not hidden by menus or lobby rules (only by its own timer).
				if current and t >= hideAt then hide() end
			elseif not inLobby() or menuOpen() then
				if current then hide() end
			elseif current then
				if t >= hideAt or (current == bottom and bottomBusy()) then hide() end
			elseif afterTutorial then
				if t >= friendsAt and not bottomBusy() then
					afterTutorial = false
					tryFriends()
				end
			elseif t - lastHidden >= Config.MinGap then
				local _ = (t >= upgradeAt and not bottomBusy() and tryUpgrade())
					or (t >= friendsAt and not bottomBusy() and tryFriends())
					or (t >= offerAt and not bottomBusy() and tryOffer())
			end
			task.wait(0.25)
		end
	end)
end

return Controller
