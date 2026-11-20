--!strict
-- Feedback: what the player sees and hears when something good (or refused) happens. The server
-- sends events on Remotes/Feedback (see server/Util/Feedback); this only shows them: banners,
-- toasts, sounds, particle bursts, light flashes, a little screen shake and a white flash. The
-- bigger moments scale with rarity (Config.Feedback.Tiers). Other controllers use the helpers too.

local Players = game:GetService("Players")
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AllConfig = require(Shared:WaitForChild("Config") :: ModuleScript) :: any
local RunUtil = require(Shared:WaitForChild("RunUtil") :: ModuleScript) :: any
local Economy = require(Shared:WaitForChild("Economy") :: ModuleScript) :: any
local Config = AllConfig.Feedback
local Art = require(Shared.UIAssets)
local ReleaseCinematic = require(script.Parent:WaitForChild("ReleaseCinematic") :: ModuleScript) :: any
local StarterPackCelebration = require(script.Parent:WaitForChild("StarterPackCelebration") :: ModuleScript) :: any
local WindowUtil = require(script.Parent.WindowUtil)

local CONFETTI_COUNT = 45
local CELEBRATION_SECONDS = 3.6
local CONFETTI = {
	Color3.fromRGB(255, 70, 90), Color3.fromRGB(255, 205, 60), Color3.fromRGB(90, 225, 120),
	Color3.fromRGB(70, 170, 255), Color3.fromRGB(205, 110, 255), Color3.fromRGB(255, 140, 40),
}
local GOLD = Color3.fromRGB(255, 205, 60)
local GREEN = Color3.fromRGB(120, 230, 140)
local RED = Color3.fromRGB(240, 90, 80)
local WHITE = Color3.fromRGB(245, 245, 240)

local FeedbackController = {}

local player: Player
local gui: ScreenGui? = nil
local bannerVersion = 0
local bannerQueue: { { title: string, subtitle: string?, color: Color3, size: number? } } = {}
local bannerBusy = false
local storedCallbacks: { (id: any) -> () } = {}
local shakeAmount = 0

local function compactScreen(screen: ScreenGui): boolean
	return WindowUtil.IsMobile() or screen.AbsoluteSize.X < 800 or screen.AbsoluteSize.Y < 560
end

local function layoutToasts(screen: ScreenGui, toasts: Frame, bottomClearance: number?)
	local compact = compactScreen(screen)
	local bottom = if compact then math.clamp(screen.AbsoluteSize.Y * 0.07, 24, 48) else 150
	toasts.Position = UDim2.new(0.5, 0, 1, -math.max(bottom, bottomClearance or 0))
	toasts.Size = UDim2.fromOffset(math.min(460, math.max(1, screen.AbsoluteSize.X - 32)), 124)
end

local function bannerLayout(screen: ScreenGui, frame: Frame, size: number?): number
	local compact = compactScreen(screen)
	frame.Size = if compact then UDim2.fromOffset(math.min(440, screen.AbsoluteSize.X * 0.78), 64) else UDim2.fromOffset(560, 110)
	return if compact then math.min(size or 1, 1) else (size or 1)
end

-- Helpers -----------------------------------------------------------------------------------------

function FeedbackController.GetRarityColor(name: string): Color3
	for _, rarity in AllConfig.Suitcases.Rarities do
		if rarity.Name == name then
			return rarity.Color
		end
	end
	return WHITE
end

function FeedbackController.GetRarityRank(name: string): number
	for i, rarity in AllConfig.Suitcases.Rarities do
		if rarity.Name == name then
			return i
		end
	end
	return 1
end

function FeedbackController.GetTier(rarity: string): any
	return Config.Tiers[rarity] or Config.Tiers.Common
end

function FeedbackController.FormatNumber(value: number): string
	return Economy.FormatNumber(math.floor(value))
end

local function getGui(): ScreenGui
	if gui and gui.Parent then
		return gui
	end
	local screen = Instance.new("ScreenGui")
	screen.Name = "FeedbackHUD"
	screen.ResetOnSpawn = false
	screen.IgnoreGuiInset = true
	screen.DisplayOrder = 50
	screen.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	local flash = Instance.new("Frame")
	flash.Name = "Flash"
	flash.Size = UDim2.fromScale(1, 1)
	flash.BackgroundColor3 = Color3.new(1, 1, 1)
	flash.BackgroundTransparency = 1
	flash.BorderSizePixel = 0
	flash.ZIndex = 1
	flash.Parent = screen

	local toasts = Instance.new("Frame")
	toasts.Name = "Toasts"
	toasts.AnchorPoint = Vector2.new(0.5, 1)
	toasts.Position = UDim2.new(0.5, 0, 1, -150)
	toasts.Size = UDim2.fromOffset(460, 220)
	toasts.BackgroundTransparency = 1
	toasts.Parent = screen
	local layout = Instance.new("UIListLayout")
	layout.VerticalAlignment = Enum.VerticalAlignment.Bottom
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 4)
	layout.Parent = toasts
	local function refreshToasts()
		local clearance = if player:GetAttribute("RunId") == nil then 100 else 0
		local belt = player.PlayerGui:FindFirstChild("ToolbeltHUD") :: ScreenGui?
		local row = belt and belt:FindFirstChild("Row") :: GuiObject?
		if player:GetAttribute("RunId") ~= nil and belt and belt.Enabled and row then
			local top = row.AbsolutePosition.Y
			for _, item in row:GetChildren() do
				if item:IsA("GuiObject") and item.Visible then top = math.min(top, item.AbsolutePosition.Y) end
			end
			local inset = if belt.IgnoreGuiInset then Vector2.zero else GuiService:GetGuiInset()
			clearance = math.max(clearance, screen.AbsoluteSize.Y - top - inset.Y + 10)
		end
		layoutToasts(screen, toasts, clearance)
	end
	screen:GetPropertyChangedSignal("AbsoluteSize"):Connect(refreshToasts)
	player:GetAttributeChangedSignal("RunId"):Connect(refreshToasts)
	RunService.RenderStepped:Connect(function()
		if toasts:FindFirstChildOfClass("TextLabel") then refreshToasts() end
	end)

	local announce = Instance.new("TextLabel")
	announce.Name = "Announce"
	announce.AnchorPoint = Vector2.new(0.5, 0)
	announce.Position = UDim2.new(0.5, 0, 0, 58)
	announce.Size = UDim2.new(0.8, 0, 0, 30)
	announce.BackgroundTransparency = 1
	announce.Font = Enum.Font.FredokaOne
	announce.TextScaled = true
	announce.TextTransparency = 1
	announce.TextStrokeTransparency = 1
	announce.Text = ""
	announce.Parent = screen

	screen.Parent = player:WaitForChild("PlayerGui")
	refreshToasts()
	gui = screen
	return screen
end

-- A sound for this client: 2D, or in the world at a part.
function FeedbackController.PlaySound(id: string?, volume: number?, pitch: number?, at: Instance?): Sound?
	if not id then
		return nil
	end
	local sound = Instance.new("Sound")
	sound.SoundId = id
	sound.Volume = volume or 0.6
	sound.PlaybackSpeed = pitch or 1
	if at and at:IsA("BasePart") then
		sound.RollOffMinDistance = 15
		sound.RollOffMaxDistance = 120
		sound.Parent = at
	else
		sound.Parent = SoundService
	end
	sound.Ended:Connect(function()
		sound:Destroy()
	end)
	task.delay(20, function()
		if sound.Parent then
			sound:Destroy()
		end
	end)
	sound:Play()
	return sound
end

-- Particles thrown out from a point, and a flash of light.
function FeedbackController.Burst(position: Vector3, color: Color3, count: number, flash: number?)
	if count <= 0 and (flash or 0) <= 0 then
		return
	end
	local part = Instance.new("Part")
	part.Name = "FeedbackBurst"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Transparency = 1
	part.Size = Vector3.new(1, 1, 1)
	part.Position = position
	part.Parent = workspace
	if count > 0 then
		local emitter = Instance.new("ParticleEmitter")
		emitter.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		emitter.Color = ColorSequence.new(color, WHITE)
		emitter.LightEmission = 1
		emitter.Rate = 0
		emitter.Lifetime = NumberRange.new(0.6, 1.4)
		emitter.Speed = NumberRange.new(6, 16 + count / 8)
		emitter.SpreadAngle = Vector2.new(180, 180)
		emitter.Acceleration = Vector3.new(0, -8, 0)
		emitter.Drag = 2
		emitter.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.5),
			NumberSequenceKeypoint.new(1, 0),
		})
		emitter.Transparency = NumberSequence.new(0, 1)
		emitter.Parent = part
		emitter:Emit(count)
	end
	if flash and flash > 0 then
		local light = Instance.new("PointLight")
		light.Color = color
		light.Range = flash
		light.Brightness = 6
		light.Parent = part
		TweenService:Create(light, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Brightness = 0 }):Play()
	end
	task.delay(2.5, function()
		part:Destroy()
	end)
end

function FeedbackController.ScreenFlash(alpha: number, color: Color3?)
	if alpha <= 0 then
		return
	end
	local flash = getGui():FindFirstChild("Flash") :: Frame
	flash.BackgroundColor3 = color or Color3.new(1, 1, 1)
	flash.BackgroundTransparency = 1 - alpha
	TweenService:Create(flash, TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundTransparency = 1 }):Play()
end

function FeedbackController.Shake(amount: number)
	shakeAmount = math.max(shakeAmount, amount)
end

-- A small line near the bottom of the screen, gone after a few seconds.
function FeedbackController.Toast(text: string, color: Color3?)
	-- During the tutorial's run the tutorial panel already says what just happened, and the toasts
	-- would sit on top of it (+KEYCARD, PIZZA — MALAISE EASED, ...), on phones and desktop alike.
	local player = Players.LocalPlayer
	local step = player:GetAttribute("TutorialStep")
	if step ~= nil and step ~= "Done" and player:GetAttribute("RunId") ~= nil then
		return
	end
	local toasts = getGui():FindFirstChild("Toasts") :: Frame
	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(1, 0, 0, 28)
	label.BackgroundColor3 = Color3.fromRGB(20, 20, 24)
	label.BackgroundTransparency = 0.35
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.TextColor3 = color or WHITE
	label.Text = text
	local textLimit = Instance.new("UITextSizeConstraint")
	textLimit.MaxTextSize = 20
	textLimit.Parent = label
	label.LayoutOrder = math.floor(os.clock() * 100)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = label
	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, 4)
	padding.PaddingBottom = UDim.new(0, 4)
	padding.Parent = label
	local scale = Instance.new("UIScale")
	scale.Scale = 0.6
	scale.Parent = label
	label.Parent = toasts
	TweenService:Create(scale, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	-- Never more than four at once.
	local children = {}
	for _, child in toasts:GetChildren() do
		if child:IsA("TextLabel") then
			table.insert(children, child)
		end
	end
	if #children > 4 then
		table.sort(children, function(a, b)
			return a.LayoutOrder < b.LayoutOrder
		end)
		children[1]:Destroy()
	end
	task.delay(2.6, function()
		if label.Parent then
			local info = TweenInfo.new(0.4)
			TweenService:Create(label, info, { TextTransparency = 1, BackgroundTransparency = 1 }):Play()
			task.wait(0.4)
			label:Destroy()
		end
	end)
end

-- A big title in the upper middle of the screen that pops in; size scales the pop. Shown one at a
-- time, so two at once (a suitcase and a record) both get seen. Yields until it is gone.
local function showBanner(title: string, subtitle: string?, color: Color3, size: number?)
	local screen = getGui()
	local old = screen:FindFirstChild("Banner")
	if old then
		old:Destroy()
	end
	bannerVersion += 1
	local mine = bannerVersion
	local frame = Instance.new("Frame")
	frame.Name = "Banner"
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromScale(0.5, 0.28)
	local scaleTo = bannerLayout(screen, frame, size)
	frame.BackgroundTransparency = 1
	frame.ZIndex = 5
	local titleLabel = Instance.new("TextLabel")
	titleLabel.Name = "Title"
	titleLabel.Size = UDim2.fromScale(1, 0.62)
	titleLabel.BackgroundTransparency = 1
	titleLabel.Font = Enum.Font.FredokaOne
	titleLabel.TextScaled = true
	titleLabel.TextColor3 = color
	titleLabel.TextStrokeTransparency = 0.2
	titleLabel.Text = title
	titleLabel.ZIndex = 5
	titleLabel.Parent = frame
	local titleLimit = Instance.new("UITextSizeConstraint")
	titleLimit.MaxTextSize = if compactScreen(screen) then 28 else 100
	titleLimit.Parent = titleLabel
	local gradient = Instance.new("UIGradient")
	gradient.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, color),
		ColorSequenceKeypoint.new(0.5, color:Lerp(WHITE, 0.6)),
		ColorSequenceKeypoint.new(1, color),
	})
	gradient.Offset = Vector2.new(-1, 0)
	gradient.Parent = titleLabel
	local subtitleLabel = Instance.new("TextLabel")
	subtitleLabel.Name = "Subtitle"
	subtitleLabel.Position = UDim2.fromScale(0, 0.64)
	subtitleLabel.Size = UDim2.fromScale(1, 0.32)
	subtitleLabel.BackgroundTransparency = 1
	subtitleLabel.Font = Enum.Font.FredokaOne
	subtitleLabel.TextScaled = true
	subtitleLabel.TextColor3 = WHITE
	subtitleLabel.TextStrokeTransparency = 0.4
	subtitleLabel.Text = subtitle or ""
	subtitleLabel.ZIndex = 5
	subtitleLabel.Parent = frame
	local subtitleLimit = Instance.new("UITextSizeConstraint")
	subtitleLimit.MaxTextSize = if compactScreen(screen) then 16 else 100
	subtitleLimit.Parent = subtitleLabel
	local scale = Instance.new("UIScale")
	scale.Scale = 0.2
	scale.Parent = frame
	frame.Parent = screen
	TweenService:Create(scale, TweenInfo.new(0.45, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = scaleTo }):Play()
	-- A shine that sweeps over the title, more often on the bigger ones.
	TweenService:Create(gradient, TweenInfo.new(1.1, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, if scaleTo >= 1.4 then 2 else 0), { Offset = Vector2.new(1, 0) }):Play()
	-- Shorter while others wait their turn.
	task.wait(if #bannerQueue > 0 then 1.6 else 2.4 + scaleTo)
	if mine ~= bannerVersion or not frame.Parent then
		return
	end
	local info = TweenInfo.new(0.4)
	TweenService:Create(titleLabel, info, { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	TweenService:Create(subtitleLabel, info, { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	TweenService:Create(scale, info, { Scale = scaleTo * 1.15 }):Play()
	task.wait(0.4)
	frame:Destroy()
end

function FeedbackController.Banner(title: string, subtitle: string?, color: Color3, size: number?)
	table.insert(bannerQueue, { title = title, subtitle = subtitle, color = color, size = size })
	if bannerBusy then
		return
	end
	bannerBusy = true
	task.spawn(function()
		while #bannerQueue > 0 do
			local entry = table.remove(bannerQueue, 1)
			showBanner(entry.title, entry.subtitle, entry.color, entry.size)
		end
		bannerBusy = false
	end)
end

-- A ghost of this player's went to storage after its cut scene, with its id (GhostsController
-- opens the storage on it).
function FeedbackController.OnGhostStored(callback: (id: any) -> ())
	table.insert(storedCallbacks, callback)
end

-- Danger: a red title now, ahead of whatever banners were waiting.
function FeedbackController.Alert(title: string, subtitle: string?)
	table.clear(bannerQueue)
	task.spawn(showBanner, title, subtitle, RED, 1.35)
end

-- A line at the top of the screen, for news from other players.
function FeedbackController.Announce(text: string, color: Color3)
	local label = getGui():FindFirstChild("Announce") :: TextLabel
	label.Text = text
	label.TextColor3 = color
	label.TextTransparency = 0
	label.TextStrokeTransparency = 0.3
	local version = ((label:GetAttribute("Version") :: number?) or 0) + 1
	label:SetAttribute("Version", version)
	task.delay(5, function()
		if label:GetAttribute("Version") == version then
			local info = TweenInfo.new(0.8)
			TweenService:Create(label, info, { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		end
	end)
end

-- Text that rises from a point in the world and fades, seen by whoever is near.
function FeedbackController.FloatText(position: Vector3, text: string, color: Color3, size: number?)
	local part = Instance.new("Part")
	part.Name = "FeedbackText"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Transparency = 1
	part.Size = Vector3.new(0.2, 0.2, 0.2)
	part.Position = position
	part.Parent = workspace
	local billboard = Instance.new("BillboardGui")
	local studs = size or 1
	billboard.Size = UDim2.fromScale(6 * studs, 1.6 * studs)
	billboard.LightInfluence = 0
	billboard.MaxDistance = 90
	billboard.Adornee = part
	billboard.Parent = part
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.TextColor3 = color
	label.TextStrokeTransparency = 0.2
	label.Text = text
	label.Parent = billboard
	local info = TweenInfo.new(1.8, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(billboard, info, { StudsOffset = Vector3.new(0, 4, 0) }):Play()
	TweenService:Create(label, TweenInfo.new(1.8, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	task.delay(1.9, function()
		part:Destroy()
	end)
end

-- Everything a rarity tier brings: sound and sting, burst and flash, shake and white flash.
function FeedbackController.Celebrate(rarity: string, position: Vector3?, at: Instance?, silent: boolean?)
	local tier = FeedbackController.GetTier(rarity)
	local color = FeedbackController.GetRarityColor(rarity)
	if not silent then
		FeedbackController.PlaySound(tier.Sound, tier.Volume, tier.Pitch, at)
		if tier.Sting then
			FeedbackController.PlaySound(tier.Sting, tier.Volume * 0.8, nil, at)
		end
	end
	if position then
		FeedbackController.Burst(position, color, tier.Burst, tier.Flash)
	end
	FeedbackController.Shake(tier.Shake)
	FeedbackController.ScreenFlash(tier.ScreenFlash, color:Lerp(WHITE, 0.6))
end

-- Events ------------------------------------------------------------------------------------------

local PICKUPS: { [string]: { text: string, color: Color3 } } = {
	Battery = { text = "+ BATTERY", color = Color3.fromRGB(150, 230, 120) },
	Pizza = { text = "+ PIZZA SLICE", color = Color3.fromRGB(255, 170, 70) },
	PizzaEaten = { text = "PIZZA — LESS FEAR", color = Color3.fromRGB(255, 200, 120) },
	Keycard = { text = "+ KEYCARD — find the STAFF ONLY door", color = Color3.fromRGB(120, 200, 255) },
	MasterKey = { text = "+ MASTER KEY", color = GOLD },
}

local function isMe(owner: any): boolean
	return owner == player
end

local handlers: { [string]: (payload: any) -> () } = {}

handlers.Pickup = function(payload)
	local style = PICKUPS[payload.item]
	if not style then
		return
	end
	if payload.item == "PizzaEaten" then
		FeedbackController.PlaySound(Config.EatSoundId, 0.9)
	else
		FeedbackController.PlaySound(Config.PickupSoundId, 0.5)
	end
	FeedbackController.Toast(style.text, style.color)
	if typeof(payload.position) == "Vector3" then
		FeedbackController.Burst(payload.position, style.color, 10, 6)
	end
end

handlers.Suitcase = function(payload)
	local rarity = payload.rarity
	local tier = FeedbackController.GetTier(rarity)
	local color = FeedbackController.GetRarityColor(rarity)
	-- Picked up: one clean sound of its own (Config.Feedback.SuitcasePickup), a little higher for a
	-- rarer one and never quite the same twice, instead of the tier's fanfare and sting.
	FeedbackController.Celebrate(rarity, payload.position, nil, true)
	if payload.silent ~= true then
		local pickup = Config.SuitcasePickup
		local rare = FeedbackController.GetRarityRank(rarity) >= FeedbackController.GetRarityRank(pickup.BigFrom)
		local pitch = 1 + FeedbackController.GetRarityRank(rarity) * pickup.PitchPerRank + (math.random() - 0.5) * pickup.PitchJitter
		FeedbackController.PlaySound(if rare then pickup.BigSoundId else pickup.SoundId, if rare then pickup.BigVolume else pickup.Volume, pitch)
	end
	local count = (player:GetAttribute("SuitcaseCount") :: number?) or 0
	local subtitle = `SUITCASE {count}/{AllConfig.Suitcases.MaxCarried} · bring it to EXIT`
	if tier.Banner > 0 then
		FeedbackController.Banner(`{string.upper(rarity)} SUITCASE!`, subtitle, color, tier.Banner)
	else
		FeedbackController.Toast(`+ {string.upper(rarity)} SUITCASE`, color)
	end
end

handlers.Announce = function(payload)
	if isMe(payload.owner) then
		return
	end
	local color = FeedbackController.GetRarityColor(payload.rarity)
	FeedbackController.Announce(payload.text, color)
	FeedbackController.PlaySound(Config.ReadySoundId, 0.4)
end

handlers.HatchStart = function(payload)
	local machine = payload.machine
	if typeof(machine) ~= "Instance" or not machine:IsA("BasePart") then
		return
	end
	local rarity = payload.rarity
	local color = FeedbackController.GetRarityColor(rarity)
	local model = machine:WaitForChild("Suitcase", 2) :: Model?
	FeedbackController.PlaySound(Config.HatchSoundId, if isMe(payload.owner) then 0.7 else 0.4, nil, machine)
	local from = payload.from
	if model and typeof(from) == "Vector3" then
		-- From the rack into the machine, in a little arc and a spin.
		local target = model:GetPivot()
		local start = CFrame.new(from) * target.Rotation
		local seconds = 0.7
		local began = os.clock()
		local connection: RBXScriptConnection
		connection = RunService.RenderStepped:Connect(function()
			local t = math.clamp((os.clock() - began) / seconds, 0, 1)
			if not model.Parent then
				connection:Disconnect()
				return
			end
			local eased = 1 - (1 - t) ^ 3
			local position = start.Position:Lerp(target.Position, eased) + Vector3.new(0, math.sin(t * math.pi) * 4, 0)
			model:PivotTo(CFrame.new(position) * target.Rotation * CFrame.Angles(0, (1 - eased) * math.pi * 2, 0))
			if t >= 1 then
				connection:Disconnect()
				model:PivotTo(target)
				FeedbackController.Burst(target.Position, color, FeedbackController.GetTier(rarity).Burst // 2, 10)
			end
		end)
	else
		FeedbackController.Burst(machine.Position, color, 20, 10)
	end
	if isMe(payload.owner) then
		FeedbackController.Toast(`{string.upper(rarity)} SUITCASE IS HATCHING`, color)
	end
end

local function fadeIn(ghost: Instance, seconds: number)
	local parts = {}
	for _, part in ghost:GetDescendants() do
		if part:IsA("BasePart") and part.Name ~= "HumanoidRootPart" then
			part.LocalTransparencyModifier = 1
			table.insert(parts, part)
		end
	end
	local began = os.clock()
	local connection: RBXScriptConnection
	connection = RunService.RenderStepped:Connect(function()
		local t = math.clamp((os.clock() - began) / seconds, 0, 1)
		for _, part in parts do
			part.LocalTransparencyModifier = 1 - t
		end
		if t >= 1 or not ghost.Parent then
			connection:Disconnect()
		end
	end)
end

local function lightColumn(position: Vector3, color: Color3, height: number)
	local column = Instance.new("Part")
	column.Name = "FeedbackColumn"
	column.Shape = Enum.PartType.Cylinder
	column.Anchored = true
	column.CanCollide = false
	column.CanQuery = false
	column.CanTouch = false
	column.CastShadow = false
	column.Material = Enum.Material.Neon
	column.Color = color
	column.Transparency = 0.3
	column.Size = Vector3.new(height, 0.5, 0.5)
	column.CFrame = CFrame.new(position + Vector3.new(0, height / 2, 0)) * CFrame.Angles(0, 0, math.pi / 2)
	column.Parent = workspace
	local info = TweenInfo.new(1.4, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(column, info, { Size = Vector3.new(height, 5, 5), Transparency = 1 }):Play()
	task.delay(1.5, function()
		column:Destroy()
	end)
end

handlers.Ghost = function(payload)
	local data = payload.data
	if type(data) ~= "table" then
		return
	end
	local rarity = data.rarity
	local tier = FeedbackController.GetTier(rarity)
	local color = FeedbackController.GetRarityColor(rarity)
	local pad = payload.pad
	local mine = isMe(payload.owner)
	-- The owner gets the cut scene (ReleaseCinematic); everyone else sees it come out from afar.
	if typeof(pad) == "Instance" and pad:IsA("BasePart") and not mine then
		local ghost = pad:WaitForChild("Ghost", 3)
		if ghost then
			fadeIn(ghost, 1.2 + FeedbackController.GetRarityRank(rarity) * 0.2)
		end
		lightColumn(pad.Position, color, 10 + FeedbackController.GetRarityRank(rarity) * 3)
		FeedbackController.Burst(pad.Position + Vector3.new(0, 3, 0), color, tier.Burst, tier.Flash)
		FeedbackController.PlaySound(tier.Sound, tier.Volume * 0.6, tier.Pitch, pad)
	end
	if not mine then
		return
	end
	local machine = payload.machine
	local stored = typeof(pad) ~= "Instance" and typeof(machine) == "Instance" and machine:IsA("BasePart")
	-- The STARTER PACK's ghost: its own celebration first; its button starts the cut scene.
	local fromPack = payload.source == "StarterPack"
	if (typeof(pad) == "Instance" and pad:IsA("BasePart")) or stored then
		local at = (if stored then machine else pad) :: BasePart
		local function release()
			-- A preview (/cutscene in Studio) is only the scene: nothing came out in the hangar.
			if not payload.preview then
				lightColumn(at.Position, color, 10 + FeedbackController.GetRarityRank(rarity) * 3)
			end
			ReleaseCinematic.Play(FeedbackController, data, at, payload.isNew == true, stored, fromPack)
			if payload.isNew and not payload.preview then
				FeedbackController.PlaySound(Config.NewGhostSoundId, 0.6)
				FeedbackController.Toast(`NEW GHOST: {string.upper(data.type)} · added to the Registry`, color)
			end
			-- No room in the cell: the ghost waits in storage, which opens on it.
			if stored then
				for _, callback in storedCallbacks do
					task.spawn(callback, data.id)
				end
			end
		end
		if fromPack then
			task.spawn(StarterPackCelebration.Play, FeedbackController, data, release)
		else
			release()
		end
		return
	end
	if fromPack then
		-- Bought during a run: no scene, the ghost waits in storage.
		task.spawn(StarterPackCelebration.Play, FeedbackController, data, nil)
		return
	end
	FeedbackController.Celebrate(rarity, nil)
	local name = string.upper(data.type)
	local details = { string.upper(rarity) }
	if data.mutation and data.mutation ~= "None" then
		table.insert(details, string.upper(data.mutation))
	end
	table.insert(details, Economy.FormatRate(data.rate or 0))
	-- Let go straight away (no room in the cell): no cut scene, just the news.
	FeedbackController.Toast(`{name} ({table.concat(details, " · ")}) WAS LET GO — saved in the Registry`, color)
end

handlers.Purchase = function(payload)
	FeedbackController.PlaySound(Config.PurchaseSoundId, 0.7)
	local maxed = payload.level >= payload.max
	FeedbackController.Banner(
		if maxed then "MAXED OUT!" else `LEVEL {payload.level}!`,
		`{payload.name} · {payload.level}/{payload.max}`,
		if maxed then GOLD else GREEN,
		0.9
	)
	FeedbackController.ScreenFlash(0.15, GREEN)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		FeedbackController.Burst(root.Position + Vector3.new(0, 2, 0), GOLD, 25, 8)
	end
end

-- Confetti from the two bottom corners and from the top, moved by hand so it can flutter and fall.
local function throwConfetti(parent: Frame)
	local size = parent.AbsoluteSize
	local pieces = {}
	local function piece(x: number, y: number, vx: number, vy: number)
		local frame = Instance.new("Frame")
		frame.BorderSizePixel = 0
		frame.BackgroundColor3 = CONFETTI[math.random(#CONFETTI)]
		frame.Size = UDim2.fromOffset(math.random(8, 15), math.random(12, 22))
		frame.AnchorPoint = Vector2.new(0.5, 0.5)
		frame.ZIndex = 2
		frame.Parent = parent
		table.insert(pieces, { Frame = frame, X = x, Y = y, VX = vx, VY = vy, Spin = math.random(-500, 500), Phase = math.random() * 6 })
	end
	for _ = 1, CONFETTI_COUNT do
		piece(0, size.Y, math.random(100, 900), -math.random(700, 1500))
		piece(size.X, size.Y, -math.random(100, 900), -math.random(700, 1500))
		piece(math.random() * size.X, -math.random(20, 500), math.random(-60, 60), math.random(100, 300))
	end
	local connection: RBXScriptConnection
	connection = RunService.RenderStepped:Connect(function(dt: number)
		if not parent.Parent then
			connection:Disconnect()
			return
		end
		for _, item in pieces do
			item.VY += 1100 * dt
			item.VX *= 1 - dt * 1.4
			item.VY = math.min(item.VY, 420)
			item.X += item.VX * dt
			item.Y += item.VY * dt
			item.Frame.Position = UDim2.fromOffset(item.X + math.sin(os.clock() * 5 + item.Phase) * 18, item.Y)
			item.Frame.Rotation += item.Spin * dt
		end
	end)
end

local function robuxCelebration(name: string)
	local screen = getGui()
	local old = screen:FindFirstChild("RobuxParty")
	if old then
		old:Destroy()
	end
	local party = Instance.new("Frame")
	party.Name = "RobuxParty"
	party.Size = UDim2.fromScale(1, 1)
	party.BackgroundColor3 = Color3.new(0, 0, 0)
	party.BackgroundTransparency = 0.45
	party.BorderSizePixel = 0
	party.ZIndex = 20
	party.Parent = screen
	local rays = Instance.new("ImageLabel")
	rays.AnchorPoint = Vector2.new(0.5, 0.5)
	rays.Position = UDim2.fromScale(0.5, 0.5)
	rays.Size = UDim2.fromOffset(1100, 1100)
	rays.BackgroundTransparency = 1
	rays.Image = Art.ShopRays
	rays.ImageColor3 = GOLD
	rays.ImageTransparency = 0.25
	rays.ZIndex = 1
	rays.Parent = party
	local card = Instance.new("Frame")
	card.AnchorPoint = Vector2.new(0.5, 0.5)
	card.Position = UDim2.fromScale(0.5, 0.5)
	card.Size = UDim2.fromOffset(560, 260)
	card.BackgroundColor3 = Color3.new(1, 1, 1)
	card.ZIndex = 3
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 26)
	corner.Parent = card
	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Color = Color3.fromRGB(8, 9, 16)
	stroke.Thickness = 6
	stroke.Parent = card
	local gradient = Instance.new("UIGradient")
	gradient.Rotation = 90
	gradient.Color = ColorSequence.new(Color3.fromRGB(255, 226, 90), Color3.fromRGB(255, 140, 20))
	gradient.Parent = card
	local function text(value: string, y: number, height: number, size: number, color: Color3): TextLabel
		local label = Instance.new("TextLabel")
		label.Position = UDim2.fromOffset(16, y)
		label.Size = UDim2.new(1, -32, 0, height)
		label.BackgroundTransparency = 1
		label.Font = Enum.Font.FredokaOne
		label.TextSize = size
		label.TextWrapped = true
		label.TextColor3 = color
		label.Text = value
		label.ZIndex = 5
		local outline = Instance.new("UIStroke")
		outline.Color = Color3.fromRGB(8, 9, 16)
		outline.Thickness = if size >= 40 then 5 else 3
		outline.Parent = label
		label.Parent = card
		return label
	end
	text("THANK YOU!", 22, 90, 76, Color3.new(1, 1, 1))
	text(string.upper(name), 118, 60, 40, Color3.fromRGB(255, 245, 130))
	text("It's all yours. Have fun!", 188, 40, 26, Color3.new(1, 1, 1))
	for i, offset in { -300, 300 } do
		local star = Instance.new("ImageLabel")
		star.AnchorPoint = Vector2.new(0.5, 0.5)
		star.Position = UDim2.new(0.5, offset, 0, 8)
		star.Size = UDim2.fromOffset(110, 110)
		star.BackgroundTransparency = 1
		star.Image = Art.Star
		star.Rotation = if i == 1 then -18 else 18
		star.ZIndex = 6
		star.Parent = card
	end
	local scale = Instance.new("UIScale")
	local fit = math.min(1, (party.AbsoluteSize.X - 40) / 680, (party.AbsoluteSize.Y - 40) / 300)
	scale.Scale = 0.1
	scale.Parent = card
	card.Parent = party
	TweenService:Create(scale, TweenInfo.new(0.55, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = fit }):Play()
	throwConfetti(party)
	FeedbackController.PlaySound(Config.PurchaseSoundId, 0.9)
	FeedbackController.PlaySound(Config.RecordSoundId, 0.7)
	FeedbackController.PlaySound(Config.FanfareSoundId, 0.8)
	FeedbackController.ScreenFlash(0.45, GOLD)
	FeedbackController.Shake(0.25)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		FeedbackController.Burst(root.Position + Vector3.new(0, 2, 0), GOLD, 80, 14)
	end
	local spin: RBXScriptConnection
	spin = RunService.RenderStepped:Connect(function()
		if not party.Parent then
			spin:Disconnect()
			return
		end
		rays.Rotation = (os.clock() * 40) % 360
	end)
	task.delay(CELEBRATION_SECONDS, function()
		if party.Parent then
			local info = TweenInfo.new(0.35)
			TweenService:Create(scale, info, { Scale = 0 }):Play()
			TweenService:Create(party, info, { BackgroundTransparency = 1 }):Play()
			TweenService:Create(rays, info, { ImageTransparency = 1 }):Play()
			task.wait(0.35)
			party:Destroy()
		end
	end)
end

-- Robux: a pass, a product or a boost bought.
handlers.RobuxPurchase = function(payload)
	if payload.revive == true then
		FeedbackController.Toast(tostring(payload.name or "REVIVE RECEIVED"), GREEN)
		return
	end
	robuxCelebration(tostring(payload.name or ""))
end


-- The CLEANER REPELLENT made it back off.
handlers.Repelled = function()
	FeedbackController.PlaySound(Config.RecordSoundId, 0.6, 0.8)
	FeedbackController.Toast("REPELLED! The Cleaner backs off.", GREEN)
	FeedbackController.ScreenFlash(0.2, GREEN)
end

-- Fainted, with a few seconds to buy SECOND WIND.
handlers.Downed = function(payload)
	-- The offer itself is the SECOND WIND window (SecondWindController).
	FeedbackController.PlaySound(Config.ErrorSoundId, 0.6, 0.7)
end

-- Back up (GUARDIAN ANGEL or SECOND WIND).
handlers.Revived = function(payload)
	FeedbackController.PlaySound(Config.ReviveSoundId, Config.ReviveVolume)
	local source = if payload.how == "GuardianAngel" then "GUARDIAN ANGEL" elseif payload.how == "Teammate" then "TEAMMATE REVIVE" else "SECOND WIND"
	FeedbackController.Banner("BACK ON YOUR FEET!", source, GOLD, 1.1)
	FeedbackController.ScreenFlash(0.35, Color3.new(1, 1, 1))
end

handlers.PurchaseFailed = function(payload)
	FeedbackController.PlaySound(Config.ErrorSoundId, 0.5)
	FeedbackController.Toast(payload.reason or "CAN'T BUY THAT", RED)
end

handlers.Collect = function(payload)
	local collector = payload.collector
	local amount = payload.amount or 0
	if typeof(collector) == "Instance" and collector:IsA("BasePart") then
		local size = math.clamp(0.8 + math.log10(math.max(amount, 1)) * 0.25, 0.8, 2)
		FeedbackController.FloatText(collector.Position + Vector3.new(0, 4, 0), `+${FeedbackController.FormatNumber(amount)}`, GOLD, size)
		FeedbackController.Burst(collector.Position + Vector3.new(0, 1, 0), GOLD, math.clamp(amount // 20, 6, 60), 8)
	end
	if isMe(payload.owner) then
		FeedbackController.PlaySound(Config.CoinSoundId, 0.6, math.clamp(1 + math.log10(math.max(amount, 1)) * 0.05, 1, 1.3))
	end
end

handlers.Sold = function(payload)
	local amount = payload.amount or 0
	local color = FeedbackController.GetRarityColor(payload.rarity or "Common")
	FeedbackController.PlaySound(Config.PurchaseSoundId, 0.7, 1.1)
	FeedbackController.PlaySound(Config.CoinSoundId, 0.6)
	FeedbackController.Toast(`SOLD {payload.what} · +${FeedbackController.FormatNumber(amount)}`, color)
	if typeof(payload.position) == "Vector3" then
		FeedbackController.FloatText(payload.position + Vector3.new(0, 4, 0), `+${FeedbackController.FormatNumber(amount)}`, GOLD, 1.2)
		FeedbackController.Burst(payload.position + Vector3.new(0, 2, 0), color, 30, 10)
	end
end


-- Every few gates, how deep the run has got.
handlers.Milestone = function(payload)
	FeedbackController.PlaySound(Config.ReadySoundId, 0.55, 1 + math.min((payload.gate or 0) / 100, 0.4))
	FeedbackController.Banner(`GATE {payload.gate}`, payload.subtitle, GOLD:Lerp(WHITE, 0.25), 0.9)
end

-- A suitcase in the player's cell has hatched: a reason to head back. In the hangar the machine
-- itself chimes (HatchController), so only the line is added.
handlers.HatchReady = function(payload)
	local rarity = payload.rarity or "Common"
	local color = FeedbackController.GetRarityColor(rarity)
	if RunUtil.GetMyRunId() ~= nil then
		FeedbackController.PlaySound(Config.ReadySoundId, 0.6)
		FeedbackController.Toast(`{string.upper(rarity)} SUITCASE HATCHED · a ghost waits in your cell`, color)
	else
		FeedbackController.Toast(`{string.upper(rarity)} SUITCASE HATCHED · release it!`, color)
	end
end
-- A plain line from the server (Studio test commands).
handlers.Toast = function(payload)
	FeedbackController.Toast(tostring(payload.text or ""), WHITE)
end

handlers.Record = function(payload)
	FeedbackController.PlaySound(Config.RecordSoundId, 0.8)
	FeedbackController.Banner("NEW RECORD!", `GATE {payload.gate} · your best was GATE {payload.previous}`, GOLD, 1.3)
	FeedbackController.ScreenFlash(0.3, GOLD:Lerp(WHITE, 0.5))
	FeedbackController.Shake(0.2)
end

function FeedbackController.Start()
	player = Players.LocalPlayer
	getGui()
	local remote = (ReplicatedStorage:WaitForChild("Remotes") :: Folder):WaitForChild("Feedback") :: RemoteEvent
	remote.OnClientEvent:Connect(function(kind: string, payload: any)
		local handler = handlers[kind]
		if handler and type(payload) == "table" then
			task.spawn(handler, payload)
		end
	end)
	-- Screen shake: a small turn of the camera that dies away, after the camera has moved.
	RunService:BindToRenderStep("FeedbackShake", Enum.RenderPriority.Camera.Value + 2, function(dt: number)
		if shakeAmount <= 0.001 then
			shakeAmount = 0
			return
		end
		local camera = workspace.CurrentCamera
		local t = os.clock() * 40
		local angle = shakeAmount * 0.03
		camera.CFrame *= CFrame.Angles(math.sin(t) * angle, math.cos(t * 1.3) * angle, 0)
		shakeAmount = math.max(0, shakeAmount - dt * 0.8)
	end)
end

return FeedbackController
