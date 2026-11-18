--!strict
-- The faint screen. When the player faints with no free revive, the server keeps them down for a few
-- seconds (Feedback "Downed" with the deadline). The world blurs and drains of colour, the edges of
-- the screen go red, a deep hit and then a slow heartbeat; YOU FAINTED, the seconds left, and two
-- buttons of the same size: REVIVE (a heart, the Robux price) and GIVE UP.
-- REVIVE asks the server (Remotes/BuySecondWind) to open the purchase window; the server stops the
-- clock while it is open ("DownedPaused") and gets the player up when the receipt comes through.
-- GIVE UP (Remotes/GiveUp) ends the run now. Built here in code; the old SecondWindHUD stays off.

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AllConfig = require(Shared:WaitForChild("Config") :: ModuleScript) :: any
local Config = AllConfig.Monetization
local Sounds = AllConfig.Feedback
local UIAssets = require(Shared:WaitForChild("UIAssets") :: ModuleScript) :: any

local SecondWindController = {}

local RED = Color3.fromRGB(170, 18, 24)
local INK = Color3.fromRGB(236, 226, 222)
local DIM = Color3.fromRGB(150, 140, 138)
local FONT = Font.new("rbxasset://fonts/families/Oswald.json", Enum.FontWeight.Bold)
local FONT_LIGHT = Font.new("rbxasset://fonts/families/Oswald.json", Enum.FontWeight.Regular)

local player: Player
local gui: ScreenGui
local shade: Frame
local edges: { Frame } = {}
local column: Frame
local countdown: TextLabel
local status: TextLabel
local reasonLabel: TextLabel
local reviveButton: TextButton
local price: TextLabel
local blur: BlurEffect
local grade: ColorCorrectionEffect
local heartbeat: Sound
local deadline = 0
local paused = false
local product: any = nil
local duration = Config.DownedSeconds

local function tween(object: Instance, seconds: number, goal: { [string]: any })
	TweenService:Create(object, TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), goal):Play()
end

local function text(parent: Instance, name: string, value: string, font: Font, color: Color3, size: UDim2): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.BackgroundTransparency = 1
	label.Size = size
	label.FontFace = font
	label.Text = value
	label.TextColor3 = color
	label.TextScaled = true
	label.Parent = parent
	return label
end

-- A flat button: dark fill, thin outline, no shine.
local function button(parent: Instance, name: string, fill: Color3, outline: Color3, order: number): TextButton
	local b = Instance.new("TextButton")
	b.Name = name
	b.AutoButtonColor = false
	b.BackgroundColor3 = fill
	b.BorderSizePixel = 0
	b.Text = ""
	b.LayoutOrder = order
	b.Size = UDim2.new(0.5, -8, 1, 0)
	b.Parent = parent
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = b
	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Color = outline
	stroke.Thickness = 2
	stroke.Parent = b
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 10)
	layout.Parent = b
	local base = fill
	b.MouseEnter:Connect(function()
		tween(b, 0.12, { BackgroundColor3 = base:Lerp(Color3.new(1, 1, 1), 0.08) })
	end)
	b.MouseLeave:Connect(function()
		tween(b, 0.12, { BackgroundColor3 = base })
	end)
	return b
end

local function icon(parent: Instance, image: string, size: number, order: number): ImageLabel
	local i = Instance.new("ImageLabel")
	i.BackgroundTransparency = 1
	i.Image = image
	i.Size = UDim2.fromOffset(size, size)
	i.LayoutOrder = order
	i.ScaleType = Enum.ScaleType.Fit
	i.Parent = parent
	return i
end

local function inline(parent: Instance, value: string, font: Font, color: Color3, height: number, order: number): TextLabel
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.AutomaticSize = Enum.AutomaticSize.X
	label.Size = UDim2.fromOffset(0, height)
	label.FontFace = font
	label.TextSize = height
	label.Text = value
	label.TextColor3 = color
	label.LayoutOrder = order
	label.Parent = parent
	return label
end

-- Shared by solo and co-op; each screen owns placement, countdown and remote handlers.
function SecondWindController.CreateButtons(parent: Instance): (Frame, TextButton, TextButton, TextLabel)
	local row = Instance.new("Frame")
	row.Name = "Buttons"
	row.BackgroundTransparency = 1
	row.Size = UDim2.new(1, 0, 0.17, 0)
	row.LayoutOrder = 5
	row.Parent = parent
	local rowList = Instance.new("UIListLayout")
	rowList.FillDirection = Enum.FillDirection.Horizontal
	rowList.HorizontalAlignment = Enum.HorizontalAlignment.Center
	rowList.SortOrder = Enum.SortOrder.LayoutOrder
	rowList.Padding = UDim.new(0, 16)
	rowList.Parent = row
	local revive = button(row, "Revive", Color3.fromRGB(70, 14, 18), Color3.fromRGB(200, 60, 64), 1)
	icon(revive, UIAssets.Revive, 34, 1)
	local reviveLabel = inline(revive, "REVIVE", FONT, INK, 28, 2)
	reviveLabel.Name = "Label"
	local robuxIcon = icon(revive, UIAssets.Robux, 22, 3)
	robuxIcon.Name = "Robux"
	local priceLabel = inline(revive, "", FONT, INK, 26, 4)
	priceLabel.Name = "Price"
	revive.Modal = true
	-- Saved revives (ReviveTokens): the button uses one, "USE REVIVE (2 LEFT)", instead of selling
	-- one for Robux. The screens give the price through the PriceText / Available attributes.
	local localPlayer = Players.LocalPlayer
	local function applyTokens()
		local tokens = (localPlayer:GetAttribute("ReviveTokens") :: number?) or 0
		if tokens > 0 then
			reviveLabel.Text, robuxIcon.Visible, priceLabel.Text = "USE REVIVE", false, `({tokens} LEFT)`
		else
			reviveLabel.Text, robuxIcon.Visible = "REVIVE", true
			priceLabel.Text = (revive:GetAttribute("PriceText") :: string?) or ""
		end
		revive.BackgroundTransparency = if tokens > 0 or revive:GetAttribute("Available") ~= false then 0 else 0.5
	end
	revive:GetAttributeChangedSignal("PriceText"):Connect(applyTokens)
	revive:GetAttributeChangedSignal("Available"):Connect(applyTokens)
	localPlayer:GetAttributeChangedSignal("ReviveTokens"):Connect(applyTokens)
	applyTokens()
	local giveUp = button(row, "GiveUp", Color3.fromRGB(26, 24, 26), Color3.fromRGB(110, 104, 104), 2)
	inline(giveUp, "GIVE UP", FONT, DIM, 28, 1)
	return row, revive, giveUp, priceLabel
end

local function build()
	gui = Instance.new("ScreenGui")
	gui.Name = "FaintScreen"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 50
	gui.Enabled = false
	gui.Parent = player:WaitForChild("PlayerGui")

	shade = Instance.new("Frame")
	shade.Name = "Shade"
	shade.BackgroundColor3 = Color3.new(0, 0, 0)
	shade.BackgroundTransparency = 1
	shade.Size = UDim2.fromScale(1, 1)
	shade.BorderSizePixel = 0
	shade.Parent = gui

	-- Red closing in from the four sides.
	for _, side in {
		{ UDim2.fromScale(1, 0.32), UDim2.fromScale(0, 0), 90 },
		{ UDim2.fromScale(1, 0.32), UDim2.fromScale(0, 0.68), -90 },
		{ UDim2.fromScale(0.24, 1), UDim2.fromScale(0, 0), 0 },
		{ UDim2.fromScale(0.24, 1), UDim2.fromScale(0.76, 0), 180 },
	} do
		local edge = Instance.new("Frame")
		edge.Name = "Edge"
		edge.BackgroundColor3 = Color3.fromRGB(110, 0, 4)
		edge.BorderSizePixel = 0
		edge.Size, edge.Position = side[1], side[2]
		edge.BackgroundTransparency = 1
		edge.Parent = gui
		local gradient = Instance.new("UIGradient")
		gradient.Rotation = side[3]
		gradient.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.05),
			NumberSequenceKeypoint.new(0.55, 0.7),
			NumberSequenceKeypoint.new(1, 1),
		})
		gradient.Parent = edge
		table.insert(edges, edge)
	end

	column = Instance.new("Frame")
	column.Name = "Column"
	column.BackgroundTransparency = 1
	column.AnchorPoint = Vector2.new(0.5, 0.5)
	column.Position = UDim2.fromScale(0.5, 0.52)
	column.Size = UDim2.fromScale(0.9, 0.6)
	column.Parent = gui
	local limit = Instance.new("UISizeConstraint")
	limit.MaxSize = Vector2.new(620, 420)
	limit.Parent = column
	local list = Instance.new("UIListLayout")
	list.HorizontalAlignment = Enum.HorizontalAlignment.Center
	list.VerticalAlignment = Enum.VerticalAlignment.Center
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Padding = UDim.new(0.02, 0)
	list.Parent = column

	local title = text(column, "Title", "YOU FAINTED", FONT, RED, UDim2.fromScale(1, 0.26))
	title.LayoutOrder = 1
	local titleStroke = Instance.new("UIStroke")
	titleStroke.Color = Color3.fromRGB(20, 0, 0)
	titleStroke.Thickness = 2
	titleStroke.Parent = title
	reasonLabel = text(column, "Reason", "", FONT_LIGHT, DIM, UDim2.fromScale(1, 0.08))
	reasonLabel.LayoutOrder = 2
	countdown = text(column, "Countdown", "8", FONT, INK, UDim2.fromScale(1, 0.2))
	countdown.LayoutOrder = 3
	status = text(column, "Status", "", FONT_LIGHT, DIM, UDim2.fromScale(1, 0.07))
	status.LayoutOrder = 4

	local _, revive, giveUp, priceLabel = SecondWindController.CreateButtons(column)
	reviveButton, price = revive, priceLabel

	reviveButton.Activated:Connect(function()
		if paused then
			return
		end
		local remotes = ReplicatedStorage:WaitForChild("Remotes") :: Folder
		-- A saved revive first; Robux only when there is none.
		if ((player:GetAttribute("ReviveTokens") :: number?) or 0) > 0 then
			(remotes:WaitForChild("UseRevive") :: RemoteEvent):FireServer()
			return
		end
		if not product or (product.ProductId or 0) <= 0 then
			return
		end
		(remotes:WaitForChild("BuySecondWind") :: RemoteEvent):FireServer()
	end)
	giveUp.Activated:Connect(function()
		((ReplicatedStorage:WaitForChild("Remotes") :: Folder):WaitForChild("GiveUp") :: RemoteEvent):FireServer()
		SecondWindController.Close()
	end)

	blur = Instance.new("BlurEffect")
	blur.Name = "FaintBlur"
	blur.Size = 0
	blur.Enabled = false
	blur.Parent = Lighting
	grade = Instance.new("ColorCorrectionEffect")
	grade.Name = "FaintGrade"
	grade.Enabled = false
	grade.Parent = Lighting

	heartbeat = Instance.new("Sound")
	heartbeat.Name = "FaintHeartbeat"
	heartbeat.SoundId = Sounds.DownedHeartbeatId
	heartbeat.Volume = Sounds.DownedHeartbeatVolume
	heartbeat.Looped = true
	heartbeat.PlaybackSpeed = 0.85
	heartbeat.Parent = SoundService
end

function SecondWindController.Close()
	deadline = 0
	paused = false
	if not gui.Enabled then
		return
	end
	heartbeat:Stop()
	tween(blur, 0.4, { Size = 0 })
	tween(grade, 0.4, { Saturation = 0, Brightness = 0, TintColor = Color3.new(1, 1, 1) })
	tween(shade, 0.4, { BackgroundTransparency = 1 })
	for _, edge in edges do
		tween(edge, 0.4, { BackgroundTransparency = 1 })
	end
	task.delay(0.4, function()
		if deadline == 0 then
			gui.Enabled = false
			blur.Enabled, grade.Enabled = false, false
		end
	end)
end

local function open(endsAt: number, reason: string?, seconds: number?, teammate: boolean?)
	deadline = endsAt
	paused = false
	duration = seconds or (player:GetAttribute("DownedDuration") :: number?) or Config.DownedSeconds
	status.Text = if teammate then `A teammate can hold REVIVE nearby for {AllConfig.Coop.ReviveHoldSeconds} seconds` else ""
	local available = product ~= nil and (product.ProductId or 0) > 0
	reviveButton:SetAttribute("PriceText", if available then tostring(product.Price) else "—")
	reviveButton:SetAttribute("Available", available)
	if reason and reason ~= "" then
		reasonLabel.Text = string.upper(string.sub(reason, 1, 1)) .. string.sub(reason, 2)
	end
	if gui.Enabled then
		return
	end
	reasonLabel.Text = if reason and reason ~= "" then reasonLabel.Text else "Everything goes dark."
	gui.Enabled = true
	blur.Enabled, grade.Enabled = true, true
	-- Going down: the world drains and blurs, the edges go red.
	column.Position = UDim2.fromScale(0.5, 0.56)
	tween(column, 0.8, { Position = UDim2.fromScale(0.5, 0.52) })
	tween(blur, 1.2, { Size = 18 })
	tween(grade, 1.2, { Saturation = -0.75, Brightness = -0.08, Contrast = 0.15, TintColor = Color3.fromRGB(255, 196, 196) })
	tween(shade, 1.2, { BackgroundTransparency = 0.45 })
	for _, edge in edges do
		tween(edge, 0.9, { BackgroundTransparency = 0 })
	end
	local hit = Instance.new("Sound")
	hit.SoundId = Sounds.DownedSoundId
	hit.Volume = Sounds.DownedVolume
	hit.Parent = SoundService
	hit:Play()
	hit.Ended:Once(function()
		hit:Destroy()
	end)
	task.delay(0.8, function()
		if gui.Enabled then
			heartbeat:Play()
		end
	end)
end

function SecondWindController.Start()
	player = Players.LocalPlayer
	local old = player:WaitForChild("PlayerGui"):FindFirstChild("SecondWindHUD") :: ScreenGui?
	if old then
		old.Enabled = false
	end
	for _, entry in Config.Products do
		if entry.Id == "SecondWind" then
			product = entry
			break
		end
	end
	build()
	;((ReplicatedStorage:WaitForChild("Remotes") :: Folder):WaitForChild("Feedback") :: RemoteEvent).OnClientEvent:Connect(
		function(kind: string, payload: any)
			if kind == "Downed" and type(payload) == "table" and type(payload.deadline) == "number" then
				if payload.duration == AllConfig.Coop.DownedSeconds then return end
				open(payload.deadline, payload.reason, payload.duration, payload.teammate)
			elseif kind == "DownedPaused" then
				paused = true
				status.Text = "TIME STOPPED  ·  finish the purchase"
			elseif kind == "Revived" then
				SecondWindController.Close()
			end
		end
	)
	-- Counts down (stops while the purchase window is open); closes when the player is up again or
	-- the run is over.
	RunService.Heartbeat:Connect(function()
		if deadline == 0 or not gui.Enabled then
			return
		end
		if player:GetAttribute("Downed") ~= true and (workspace:GetServerTimeNow() > deadline - duration + 1) then
			SecondWindController.Close()
			return
		end
		local left = if paused
			then ((player:GetAttribute("DownedUntil") :: number?) or deadline) - workspace:GetServerTimeNow()
			else deadline - workspace:GetServerTimeNow()
		if not paused and left <= 0 then
			SecondWindController.Close()
			return
		end
		countdown.Text = tostring(math.max(1, math.ceil(left)))
		-- The heart slows as the seconds run out.
		heartbeat.PlaybackSpeed = 0.7 + 0.25 * math.clamp(left / duration, 0, 1)
	end)
end

return SecondWindController
