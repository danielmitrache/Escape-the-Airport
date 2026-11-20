--!strict
-- The daily reward window (RetentionService on the server owns the streak and every claim): seven
-- days in a row, today's highlighted, the ones already claimed this week ticked off, day 7 a
-- Legendary suitcase (Mythic on the 28th claim in a row). It opens by itself once per session when a
-- reward is waiting (in the hangar, after the tutorial, once other welcome windows are closed). It
-- has no close button and no HUD button: its only way out is CLAIM, and it closes after the claim.
--
-- Made to be wanted: cash shows as a pile that grows with the amount (like the shop's packs), a
-- suitcase as the real model turning over rays in its rarity's colour; everything floats, today's
-- tile pulses and sparkles, CLAIM breathes, and a claim pops the tile and throws its reward out.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AllConfig = require(Shared:WaitForChild("Config") :: ModuleScript) :: any
local Config = AllConfig.Daily
local CashPacks = require(Shared:WaitForChild("CashPacks") :: ModuleScript) :: any
local Economy = require(Shared:WaitForChild("Economy") :: ModuleScript) :: any
local Art = require(Shared:WaitForChild("UIAssets") :: ModuleScript) :: any
local Visuals = require(script.Parent.ShopVisuals) :: any
local Menu = require(script.Parent.MenuVisuals) :: any
local WindowUtil = require(script.Parent.WindowUtil) :: any
local Feedback = require(script.Parent.FeedbackController) :: any
local ReleaseCinematic = require(script.Parent.ReleaseCinematic) :: any

local DailyRewardController = {}

local player = Players.LocalPlayer
local GOLD = Color3.fromRGB(255, 205, 60)
local WHITE = Color3.fromRGB(245, 245, 240)
local DIM = Color3.fromRGB(150, 156, 168)
local GREEN = Color3.fromRGB(80, 220, 110)
local TILE_W, TILE_H, GAP = 106, 214, 10
local WINDOW_W, WINDOW_H = 860, 450

type Tile = {
	index: number, root: Frame, scale: UIScale, stroke: UIStroke, art: Frame, amount: TextLabel, state: TextLabel,
	flash: Frame, key: string, model: Model?, spin: number, icon: string, home: UDim2,
}

-- The same rule as the server: claims in a row now (a missed window breaks it) and whether one waits.
local function state(): (number, boolean)
	local now = workspace:GetServerTimeNow()
	local streak = (player:GetAttribute("DailyStreak") :: number?) or 0
	local breakAt = (player:GetAttribute("DailyBreakAt") :: number?) or 0
	if streak > 0 and breakAt > 0 and now > breakAt then streak = 0 end
	local nextAt = (player:GetAttribute("DailyNextAt") :: number?) or 0
	return streak, streak == 0 or nextAt <= now
end

local function rewardFor(claimNumber: number): any
	local day = (claimNumber - 1) % #Config.Days + 1
	local reward = table.clone(Config.Days[day])
	if reward.Kind == "Suitcase" and day == #Config.Days and claimNumber % Config.MythicEvery == 0 then
		reward.Rarity = "Mythic"
	end
	return reward
end

local function cashAmount(reward: any): number
	return math.max(reward.Min, math.floor(CashPacks.Rate(player) * reward.Minutes * 60))
end

-- How many bills in the pile: bigger days, bigger piles (as the shop's larger cash packs).
local function pileFor(reward: any): number
	return if reward.Minutes >= 60 then 7 elseif reward.Minutes >= 30 then 4 else 2
end

------------------------------------------------------------------ suitcase portrait
-- The real suitcase model (ReplicatedStorage.SuitcasePreviews, as the release cut scene uses), lit
-- and framed in a ViewportFrame; it is turned every frame (spin).
local function suitcaseView(parent: Instance, rarity: string): (ViewportFrame?, Model?)
	local folder = ReplicatedStorage:FindFirstChild("SuitcasePreviews")
	local source = folder and folder:FindFirstChild(rarity)
	if not source or not source:IsA("Model") then return nil, nil end
	local view = Instance.new("ViewportFrame")
	view.Name, view.BackgroundTransparency, view.ZIndex = "Suitcase", 1, 8
	view.Size, view.Position, view.AnchorPoint = UDim2.fromScale(1.15, 1.15), UDim2.fromScale(0.5, 0.5), Vector2.new(0.5, 0.5)
	view.Ambient, view.LightColor, view.LightDirection = Color3.fromRGB(205, 205, 215), Color3.new(1, 1, 1), Vector3.new(-0.4, -1, -0.6)
	view.Parent = parent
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
	return view, model
end

function DailyRewardController.Start()
	local playerGui = player:WaitForChild("PlayerGui") :: PlayerGui
	local claimRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("ClaimDaily") :: RemoteEvent

	------------------------------------------------------------ window
	local gui = Instance.new("ScreenGui")
	gui.Name, gui.ResetOnSpawn, gui.DisplayOrder = "DailyRewardHUD", false, 37
	gui.Enabled, gui.ZIndexBehavior = false, Enum.ZIndexBehavior.Sibling
	local dim = Instance.new("Frame")
	dim.Name, dim.Size, dim.Active = "Backdrop", UDim2.fromScale(1, 1), true
	dim.BackgroundColor3, dim.BackgroundTransparency, dim.BorderSizePixel = Color3.fromRGB(8, 12, 22), 0.32, 0
	dim.Parent = gui
	local window, face = Visuals.Panel(gui, "Window", Color3.fromRGB(150, 95, 30))
	window.Size, window.Position = UDim2.fromOffset(WINDOW_W, WINDOW_H), UDim2.fromScale(0.5, 0.5)
	window.AnchorPoint, window.ZIndex = Vector2.new(0.5, 0.5), 2
	local fitScale = Instance.new("UIScale")
	fitScale.Parent = window
	local popScale = 1
	local fitValue = 1
	local function fit()
		local size = gui.AbsoluteSize
		fitValue = math.max(0.1, math.min(1, (size.X - 24) / WINDOW_W, (size.Y - 24) / (WINDOW_H + 16)))
		fitScale.Scale = fitValue * popScale
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	local title = Visuals.Text(face, "Title", "DAILY REWARDS", UDim2.fromOffset(700, 52), UDim2.fromOffset(80, 12), 40)
	local streakLabel = Visuals.Text(face, "Streak", "", UDim2.fromOffset(700, 28), UDim2.fromOffset(80, 62), 22, GOLD)

	-- Seven tiles.
	local tiles: { Tile } = {}
	local left = (WINDOW_W - (#Config.Days * TILE_W + (#Config.Days - 1) * GAP)) / 2
	for i = 1, #Config.Days do
		local root = Visuals.Frame(face, `Day{i}`, UDim2.fromOffset(TILE_W, TILE_H), UDim2.fromOffset(left + (i - 1) * (TILE_W + GAP) + TILE_W / 2, 100 + TILE_H / 2), Color3.fromRGB(28, 32, 44), 3)
		root.AnchorPoint = Vector2.new(0.5, 0.5)
		root.BackgroundTransparency = 0.05
		Visuals.Corner(root, 14)
		local stroke = Visuals.Stroke(root, DIM, 2)
		local scale = Instance.new("UIScale")
		scale.Parent = root
		Visuals.Text(root, "Day", `DAY {i}`, UDim2.fromOffset(TILE_W, 30), UDim2.fromOffset(0, 8), 22, WHITE)
		local art = Visuals.Frame(root, "Art", UDim2.fromOffset(TILE_W - 6, 92), UDim2.fromOffset(3, 38), nil, 4)
		art.BackgroundTransparency = 1
		local amount = Visuals.Text(root, "Amount", "", UDim2.fromOffset(TILE_W - 8, 40), UDim2.fromOffset(4, 134), 18, WHITE)
		amount.TextWrapped = true
		local tag = Visuals.Text(root, "State", "", UDim2.fromOffset(TILE_W - 8, 26), UDim2.fromOffset(4, 180), 16, DIM)
		local flash = Visuals.Frame(root, "Flash", UDim2.fromScale(1, 1), UDim2.new(), Color3.new(1, 1, 1), 20)
		flash.BackgroundTransparency = 1
		Visuals.Corner(flash, 14)
		table.insert(tiles, { index = i, root = root, scale = scale, stroke = stroke, art = art, amount = amount, state = tag,
			flash = flash, key = "", model = nil, spin = i * 0.9, icon = Art.Miles, home = root.Position })
	end
	local status = Visuals.Text(face, "Status", "", UDim2.fromOffset(760, 26), UDim2.fromOffset(50, 326), 20, DIM)
	local claimButton = Menu.Action(face, "Claim", "CLAIM", Menu.Green or GREEN, UDim2.fromOffset(320, 70), UDim2.fromOffset(270, 360), 34)
	claimButton.Root.Modal = true
	-- Anchored at its centre, so the pulse grows it evenly on every side.
	claimButton.Root.AnchorPoint, claimButton.Root.Position = Vector2.new(0.5, 0.5), UDim2.fromOffset(270 + 160, 360 + 35)
	local claimScale = Instance.new("UIScale")
	claimScale.Parent = claimButton.Root

	-- Sparkles that twinkle around today's tile.
	local sparkles: { ImageLabel } = {}
	for i = 1, 5 do
		local star = Visuals.Image(face, `Sparkle{i}`, Art.Star, UDim2.fromOffset(18, 18), UDim2.new(), 25)
		star.AnchorPoint, star.ImageTransparency, star.Visible = Vector2.new(0.5, 0.5), 1, false
		table.insert(sparkles, star)
	end

	------------------------------------------------------------ sound
	local chime = Instance.new("Sound")
	chime.Name, chime.SoundId, chime.Volume = "DailyChime", Config.SoundId, Config.SoundVolume
	chime.Parent = SoundService

	------------------------------------------------------------ drawing
	local justClaimed: { text: string, color: Color3, untilTime: number }? = nil
	local todayIndex = 0
	local function lobby(): boolean
		return player:GetAttribute("DataLoaded") == true and player:GetAttribute("RunId") == nil
			and player:GetAttribute("TutorialStep") == "Done"
	end

	-- The tile's picture, rebuilt only when what it shows changes.
	local function setArt(tile: Tile, reward: any, highlight: boolean)
		local key = `{reward.Kind}|{reward.Rarity or ""}|{reward.Minutes or ""}|{highlight}`
		if tile.key == key then return end
		tile.key = key
		for _, child in tile.art:GetChildren() do child:Destroy() end
		tile.model = nil
		local suitcase = reward.Kind == "Suitcase"
		-- Rays behind every suitcase and behind today's reward.
		if suitcase or highlight then
			local rays = Visuals.Burst(tile.art, UDim2.fromOffset(150, 150), UDim2.fromScale(0.5, 0.5))
			rays.ImageColor3 = if suitcase then Feedback.GetRarityColor(reward.Rarity) else GOLD
			rays.ImageTransparency = if suitcase then 0.1 else 0.35
		end
		if suitcase then
			local holder = Visuals.Frame(tile.art, "Holder", UDim2.fromScale(1, 1), UDim2.new(), nil, 6)
			holder.BackgroundTransparency = 1
			local _, model = suitcaseView(holder, reward.Rarity)
			tile.model = model
			tile.icon = Art.Inventory
			Visuals.Float(holder, 4, tile.index)
		elseif reward.Kind == "Cash" then
			Visuals.Pile(tile.art, Art.Miles, pileFor(reward), UDim2.fromScale(0.92, 0.92), UDim2.fromScale(0.04, 0.04))
			tile.icon = Art.Miles
		else
			Visuals.Pile(tile.art, Art.Revive, reward.Count or 1, UDim2.fromScale(0.8, 0.8), UDim2.fromScale(0.1, 0.1))
			tile.icon = Art.Revive
		end
	end

	local function refresh()
		local streak, available = state()
		-- Claims already made in the week being shown (0-6), and which claim each tile is.
		local doneThisWeek = if available then streak % #Config.Days else ((streak - 1) % #Config.Days) + 1
		local weekStart = streak - doneThisWeek
		todayIndex = if available then doneThisWeek + 1 else 0
		for i, tile in tiles do
			local reward = rewardFor(weekStart + i)
			local claimed = i <= doneThisWeek
			local today = i == todayIndex
			local tomorrow = not available and i == doneThisWeek + 1
			setArt(tile, reward, today)
			if reward.Kind == "Cash" then
				tile.amount.Text, tile.amount.TextColor3 = `+{Economy.FormatCash(cashAmount(reward))}`, Color3.fromRGB(120, 230, 120)
			elseif reward.Kind == "Revive" then
				tile.amount.Text, tile.amount.TextColor3 = `{reward.Count or 1} REVIVE`, Color3.fromRGB(255, 110, 140)
			else
				tile.amount.Text, tile.amount.TextColor3 = string.upper(reward.Rarity), Feedback.GetRarityColor(reward.Rarity)
			end
			tile.state.Text = if claimed then "CLAIMED" elseif today then "TODAY" elseif tomorrow then "NEXT" else ""
			tile.state.TextColor3 = if claimed then GREEN elseif today then GOLD else DIM
			tile.stroke.Color = if today then GOLD elseif claimed then GREEN else DIM
			tile.stroke.Thickness = if today then 4 else 2
			tile.root.BackgroundTransparency = if claimed then 0.45 else 0.05
			for _, node in tile.art:GetDescendants() do
				if node:IsA("ImageLabel") and node.Name ~= "Sunburst" then node.ImageTransparency = if claimed then 0.55 else 0 end
				if node:IsA("ViewportFrame") then node.ImageTransparency = if claimed then 0.55 else 0 end
			end
		end
		streakLabel.Text = if streak > 0 then `STREAK: {streak} {if streak == 1 then "DAY" else "DAYS"}` else "START YOUR STREAK!"
		local now = workspace:GetServerTimeNow()
		status.TextColor3 = DIM
		if justClaimed and os.clock() < justClaimed.untilTime then
			status.Text, status.TextColor3 = `YOU GOT {justClaimed.text}!`, justClaimed.color
		elseif available then
			status.Text = "Come back every day for bigger rewards. Day 7 is a Legendary suitcase!"
		else
			local wait = math.max(0, ((player:GetAttribute("DailyNextAt") :: number?) or now) - now)
			status.Text = `Next reward in {WindowUtil.FormatTime(wait)}. Miss a day and the streak starts again.`
		end
		claimButton.Price.Text = if available then "CLAIM" else "CLAIMED"
		claimButton.Root.Active = available
		claimButton.Gradient.Color = if available
			then ColorSequence.new(GREEN:Lerp(Color3.new(1, 1, 1), 0.15), GREEN)
			else ColorSequence.new(Color3.fromRGB(130, 136, 146), Color3.fromRGB(95, 100, 110))
	end

	------------------------------------------------------------ motion
	local function animate()
		local t = os.clock()
		if gui.Enabled then
			Visuals.Step(gui, window)
			for _, tile in tiles do
				-- The suitcases turn and rock slowly.
				if tile.model then
					tile.model:PivotTo(CFrame.Angles(math.sin(t * 1.3 + tile.spin) * 0.08, t * 0.9 + tile.spin, 0))
				end
				-- Today's tile breathes and its border shimmers.
				if tile.index == todayIndex then
					tile.scale.Scale = 1.04 + math.sin(t * 3.2) * 0.035
					tile.stroke.Color = GOLD:Lerp(Color3.new(1, 1, 1), (math.sin(t * 4) + 1) * 0.3)
				elseif tile.scale.Scale ~= 1 and not tile.root:GetAttribute("Popping") then
					tile.scale.Scale = 1
				end
			end
			-- Sparkles around today's tile, each on its own cycle.
			local today = tiles[todayIndex]
			for i, star in sparkles do
				if today then
					local cycle = (t * 0.8 + i * 0.37) % 1
					if cycle < 0.04 or not star.Visible then
						local center = today.home
						star.Position = UDim2.fromOffset(center.X.Offset + math.random(-58, 58), center.Y.Offset + math.random(-100, 70))
					end
					star.Visible = true
					star.ImageTransparency = 1 - math.sin(cycle * math.pi) * 0.9
					star.Rotation = t * 90 + i * 40
				else
					star.Visible = false
				end
			end
			-- CLAIM breathes while there is something to claim.
			claimScale.Scale = if claimButton.Root.Active then 1 + math.sin(t * 3.6) * 0.04 else 1
		end
	end
	RunService.RenderStepped:Connect(animate)

	-- The claimed tile pops, flashes and throws its reward out.
	local function celebrate(tile: Tile)
		tile.root:SetAttribute("Popping", true)
		tile.scale.Scale = 1.3
		TweenService:Create(tile.scale, TweenInfo.new(0.5, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
		task.delay(0.5, function() tile.root:SetAttribute("Popping", nil) end)
		tile.flash.BackgroundTransparency = 0.1
		TweenService:Create(tile.flash, TweenInfo.new(0.45), { BackgroundTransparency = 1 }):Play()
		local center = tile.home
		for i = 1, 10 do
			local bit = Visuals.Image(face, "Burst", tile.icon, UDim2.fromOffset(38, 38), UDim2.fromOffset(center.X.Offset, center.Y.Offset - 20), 30)
			bit.AnchorPoint = Vector2.new(0.5, 0.5)
			local angle = (i / 10) * math.pi * 2 + math.random() * 0.4
			local distance = math.random(110, 190)
			local goal = UDim2.fromOffset(center.X.Offset + math.cos(angle) * distance, center.Y.Offset - 20 + math.sin(angle) * distance)
			TweenService:Create(bit, TweenInfo.new(0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ Position = goal, ImageTransparency = 1, Rotation = math.random(-180, 180), Size = UDim2.fromOffset(20, 20) }):Play()
			task.delay(0.75, function() bit:Destroy() end)
		end
		-- The title gives a little jump too.
		title.Position = UDim2.fromOffset(80, 4)
		TweenService:Create(title, TweenInfo.new(0.4, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Position = UDim2.fromOffset(80, 12) }):Play()
	end

	------------------------------------------------------------ open / close
	local function open()
		if not lobby() then return end
		WindowUtil.CloseOthers(gui.Name)
		refresh()
		gui.Enabled = true
		-- Pop in, then the tiles rise into place one after another.
		popScale = 0.75
		fit()
		local pop = Instance.new("NumberValue")
		pop.Value = 0.75
		pop:GetPropertyChangedSignal("Value"):Connect(function()
			popScale = pop.Value
			fit()
		end)
		local popTween = TweenService:Create(pop, TweenInfo.new(0.45, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Value = 1 })
		popTween.Completed:Connect(function() pop:Destroy() end)
		popTween:Play()
		for i, tile in tiles do
			tile.root.Position = tile.home + UDim2.fromOffset(0, 40)
			task.delay(0.05 * i, function()
				TweenService:Create(tile.root, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Position = tile.home }):Play()
			end)
		end
	end
	local function closeWindow() gui.Enabled = false end
	DailyRewardController.Open = open
	DailyRewardController.Close = closeWindow
	local claimedIndex = 0
	claimButton.Root.Activated:Connect(function()
		local _, available = state()
		if gui.Enabled and available then
			claimedIndex = todayIndex
			claimRemote:FireServer()
		end
	end)

	-- The server confirms: the tile celebrates, what was given shows under the tiles, a short chime.
	local feedback = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Feedback") :: RemoteEvent
	feedback.OnClientEvent:Connect(function(kind: string, payload: any)
		if kind ~= "DailyClaimed" or typeof(payload) ~= "table" then return end
		local color = if payload.kind == "Suitcase" and payload.rarity then Feedback.GetRarityColor(payload.rarity) else GREEN
		justClaimed = { text = tostring(payload.text or ""), color = color, untilTime = os.clock() + 4 }
		chime.TimePosition = 0
		chime:Play()
		local tile = tiles[if claimedIndex > 0 then claimedIndex else (payload.day or 1)]
		refresh()
		if tile and gui.Enabled then celebrate(tile) end
		-- Seen and celebrated: the window goes by itself.
		task.delay(2.6, closeWindow)
	end)
	-- A suitcase that does not fit opens RACK FULL: that window takes over, once the claim has been
	-- seen (the celebration lasts about a second).
	local function watchRack(node: Instance)
		if node.Name == "RackFullHUD" and node:IsA("ScreenGui") then
			node:GetPropertyChangedSignal("Enabled"):Connect(function()
				if node.Enabled then
					task.delay(1.5, function()
						if (node :: ScreenGui).Enabled then closeWindow() end
					end)
				end
			end)
		end
	end
	for _, node in playerGui:GetChildren() do watchRack(node) end
	playerGui.ChildAdded:Connect(watchRack)
	for _, name in { "DailyStreak", "DailyNextAt", "DailyBreakAt", "DataLoaded", "RunId", "TutorialStep" } do
		player:GetAttributeChangedSignal(name):Connect(refresh)
	end
	player:GetAttributeChangedSignal("RunId"):Connect(function()
		if player:GetAttribute("RunId") ~= nil then closeWindow() end
	end)
	-- The countdown keeps moving while the window is up.
	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed < 1 then return end
		elapsed = 0
		if gui.Enabled then refresh() end
	end)

	-- By itself, whenever a reward is waiting: in the hangar, when nothing else is on screen, a few
	-- seconds after the welcome windows have gone. Not straight after the tutorial: a player who
	-- arrives before finishing it sees it once back from their first real run.
	local afterTutorial = false
	task.spawn(function()
		while player:GetAttribute("DataLoaded") ~= true do task.wait(0.5) end
		afterTutorial = player:GetAttribute("TutorialStep") == "Done"
		task.wait(3)
		local calmSince = os.clock()
		while true do
			local _, available = state()
			local busy = ReleaseCinematic.IsPlaying() or not lobby() or not afterTutorial
			local result = playerGui:FindFirstChild("ResultHUD") :: ScreenGui?
			local card = result and result:FindFirstChild("Card") :: GuiObject?
			if result and result.Enabled and card and card.Visible then busy = true end
			for _, name in { "OfflineMilesHUD", "StarterPackHUD", "ItemShopHUD", "ShopHUD", "GhostsHUD", "RegistryHUD",
				"FaintCardHUD", "RackFullHUD", "GhostChoiceHUD", "PartyWindowHUD", "InventoryHUD", "GhostBuyerHUD", "BaseUpgradeHUD" } do
				local other = playerGui:FindFirstChild(name) :: ScreenGui?
				if other and other.Enabled then
					local w = other:FindFirstChild("Window") :: GuiObject?
					if name ~= "RegistryHUD" or (w and w.Visible) then busy = true end
				end
			end
			if busy or not available or gui.Enabled then calmSince = os.clock() end
			if os.clock() - calmSince >= 1.5 then open() end
			task.wait(0.5)
		end
	end)
	player:GetAttributeChangedSignal("RunId"):Connect(function()
		if player:GetAttribute("RunId") == nil and player:GetAttribute("TutorialStep") == "Done" then
			-- Back from a run: the tutorial run counts only from the next one.
			task.delay(0, function() afterTutorial = afterTutorial or player:GetAttribute("FirstRealRun") == true end)
		end
	end)

	gui.Parent = playerGui
	fit()
	refresh()
end

return DailyRewardController
