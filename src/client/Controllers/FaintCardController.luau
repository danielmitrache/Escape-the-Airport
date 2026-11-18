--!strict
-- The card after every faint for good (ReviveService sends Feedback "FaintCard"): a slow
-- cinematic shot of where the player fell, darkened, with black bars and dark edges like high
-- Malaise, and over it what got them, why, and how to beat it (shared/FaintCauses). CONTINUE tells
-- the server to finish the run (Remotes/FaintCardDone); it works after a moment so a tap meant for
-- GIVE UP does not dismiss it unread. A Studio preview (/faintcard) tells the server nothing.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = (require(Shared:WaitForChild("Config") :: ModuleScript) :: any).FaintCard
local FaintCauses = require(Shared:WaitForChild("FaintCauses") :: ModuleScript) :: any
local InputHints = require(script.Parent.InputHints) :: any
local SecondWind = require(script.Parent.SecondWindController) :: any

local FaintCardController = {}

local player = Players.LocalPlayer
local gui: ScreenGui
local root: Frame
local fader: Frame
local caption: TextLabel
local title: TextLabel
local whyLabel: TextLabel
local whyText: TextLabel
local counterLabel: TextLabel
local counterText: TextLabel
local continueButton: TextButton
local bars: { Frame } = {}

local showing = false
local version = 0
local preview = false
local readyAt = 0
local savedCamera: { type: Enum.CameraType, subject: Instance?, cframe: CFrame }? = nil

-- The card's music (looped, faded in and out) and the low hit as it opens (Config.FaintCard).
local music: Sound
local hit: Sound
local musicTween: Tween? = nil

local WHITE = Color3.fromRGB(240, 240, 235)
local DIM = Color3.fromRGB(165, 165, 160)

local function label(parent: Instance, name: string, font: Enum.Font, size: number, color: Color3, height: number): TextLabel
	local l = Instance.new("TextLabel")
	l.Name, l.BackgroundTransparency, l.Font, l.TextSize, l.TextColor3 = name, 1, font, size, color
	l.Size, l.TextWrapped, l.TextXAlignment = UDim2.new(1, 0, 0, height), true, Enum.TextXAlignment.Center
	l.AutomaticSize = Enum.AutomaticSize.Y
	l.Parent = parent
	return l
end

local function edge(parent: Instance, size: UDim2, position: UDim2, anchor: Vector2, rotation: number)
	-- A black band fading inwards: the dark edges high Malaise draws.
	local f = Instance.new("Frame")
	f.BackgroundColor3, f.BorderSizePixel = Color3.new(0, 0, 0), 0
	f.Size, f.Position, f.AnchorPoint = size, position, anchor
	f.Parent = parent
	local g = Instance.new("UIGradient")
	g.Rotation = rotation
	g.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) })
	g.Parent = f
end

local function build()
	gui = Instance.new("ScreenGui")
	gui.Name, gui.ResetOnSpawn, gui.DisplayOrder, gui.IgnoreGuiInset, gui.Enabled = "FaintCardHUD", false, 120, true, false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	-- Edge to edge on phones too (notch and rounded corners included); the words keep a margin.
	gui.ScreenInsets = Enum.ScreenInsets.None
	-- A plain Frame, not a CanvasGroup: a CanvasGroup draws into a texture and blurs the text. The
	-- fades are a black layer over everything instead (fader).
	root = Instance.new("Frame")
	root.Name, root.Size, root.BackgroundTransparency, root.Active = "Root", UDim2.fromScale(1, 1), 1, true
	root.Parent = gui
	-- Darker than the world behind it.
	local shade = Instance.new("Frame")
	shade.Name, shade.Size, shade.BackgroundColor3, shade.BackgroundTransparency, shade.BorderSizePixel = "Shade", UDim2.fromScale(1, 1), Color3.new(0, 0, 0), 0.45, 0
	shade.Parent = root
	edge(root, UDim2.fromScale(0.28, 1), UDim2.fromScale(0, 0), Vector2.zero, 0)
	edge(root, UDim2.fromScale(0.28, 1), UDim2.fromScale(1, 0), Vector2.new(1, 0), 180)
	edge(root, UDim2.fromScale(1, 0.3), UDim2.fromScale(0, 0), Vector2.zero, 90)
	edge(root, UDim2.fromScale(1, 0.3), UDim2.fromScale(0, 1), Vector2.new(0, 1), -90)
	-- Cinema bars, slid in when the card opens.
	for i, anchor in { Vector2.new(0, 0), Vector2.new(0, 1) } do
		local bar = Instance.new("Frame")
		bar.Name, bar.BackgroundColor3, bar.BorderSizePixel = "Bar", Color3.new(0, 0, 0), 0
		bar.AnchorPoint, bar.Position = anchor, UDim2.fromScale(0, if i == 1 then 0 else 1)
		bar.Size = UDim2.fromScale(1, 0)
		bar.Parent = root
		table.insert(bars, bar)
	end
	-- The words, in the middle.
	local column = Instance.new("Frame")
	column.Name, column.BackgroundTransparency = "Column", 1
	column.AnchorPoint, column.Position, column.Size = Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.5), UDim2.fromOffset(760, 0)
	column.AutomaticSize = Enum.AutomaticSize.Y
	column.Parent = root
	local layout = Instance.new("UIListLayout")
	layout.SortOrder, layout.Padding, layout.HorizontalAlignment = Enum.SortOrder.LayoutOrder, UDim.new(0, 10), Enum.HorizontalAlignment.Center
	layout.Parent = column
	local scale = Instance.new("UIScale")
	scale.Parent = column
	caption = label(column, "Caption", Enum.Font.GothamBold, 18, DIM, 22)
	caption.Text, caption.LayoutOrder = "YOU FAINTED", 1
	title = label(column, "Title", Enum.Font.FredokaOne, 58, WHITE, 62)
	title.LayoutOrder, title.TextStrokeTransparency = 2, 0.4
	whyLabel = label(column, "WhyLabel", Enum.Font.GothamBold, 17, DIM, 20)
	whyLabel.Text, whyLabel.LayoutOrder = "WHY IT HAPPENED", 3
	whyText = label(column, "Why", Enum.Font.GothamMedium, 22, WHITE, 26)
	whyText.LayoutOrder = 4
	counterLabel = label(column, "CounterLabel", Enum.Font.GothamBold, 17, DIM, 20)
	counterLabel.Text, counterLabel.LayoutOrder = "HOW TO SURVIVE IT", 5
	counterText = label(column, "Counter", Enum.Font.GothamMedium, 22, WHITE, 26)
	counterText.LayoutOrder = 6
	-- CONTINUE, under the words in the same column, so the two never overlap at any size.
	local gap = Instance.new("Frame")
	gap.Name, gap.BackgroundTransparency, gap.Size, gap.LayoutOrder = "Gap", 1, UDim2.fromOffset(1, 12), 7
	gap.Parent = column
	continueButton = Instance.new("TextButton")
	continueButton.Name, continueButton.AutoButtonColor, continueButton.LayoutOrder = "Continue", false, 8
	continueButton.Size = UDim2.fromOffset(260, 58)
	continueButton.BackgroundColor3, continueButton.BackgroundTransparency = Color3.fromRGB(18, 18, 22), 0.15
	continueButton.Font, continueButton.TextSize, continueButton.TextColor3 = Enum.Font.FredokaOne, 28, WHITE
	continueButton.Parent = column
	local corner = Instance.new("UICorner")
	corner.CornerRadius, corner.Parent = UDim.new(0, 12), continueButton
	local stroke = Instance.new("UIStroke")
	stroke.Name, stroke.Thickness, stroke.Color = "Outline", 2, WHITE
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = continueButton
	-- Sized to the screen from what the words actually take: as large as fits between the cinema
	-- bars (with a margin), never wider than the screen. On a phone the column spans almost the
	-- whole width, so the text wraps less and can be bigger.
	local fitting = false
	local function fit()
		if fitting then return end
		fitting = true
		local size = gui.AbsoluteSize
		local current = scale.Scale
		local width = math.max(1, size.X - 64)
		local tall = math.max(1, column.AbsoluteSize.Y / current)
		local target = math.clamp(math.min(size.Y * 0.74 / tall, width / 560, 1.25), 0.5, 1.25)
		column.Size = UDim2.fromOffset(math.min(760, width / target), 0)
		if math.abs(target - current) > 0.02 then scale.Scale = target end
		fitting = false
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	column:GetPropertyChangedSignal("AbsoluteSize"):Connect(function() task.defer(fit) end)
	fader = Instance.new("Frame")
	fader.Name, fader.Size, fader.BackgroundColor3, fader.BorderSizePixel = "Fader", UDim2.fromScale(1, 1), Color3.new(0, 0, 0), 0
	fader.ZIndex, fader.BackgroundTransparency = 50, 1
	fader.Parent = root
	gui.Parent = player:WaitForChild("PlayerGui")
	fit()
	music = Instance.new("Sound")
	music.Name, music.SoundId, music.Looped, music.Volume = "FaintCardMusic", Config.MusicId, true, 0
	music.Parent = SoundService
	hit = Instance.new("Sound")
	hit.Name, hit.SoundId, hit.Volume = "FaintCardHit", Config.HitId, Config.HitVolume
	hit.Parent = SoundService
end

local function fadeMusic(volume: number, seconds: number)
	if musicTween then musicTween:Cancel() end
	local tween = TweenService:Create(music, TweenInfo.new(seconds), { Volume = volume })
	musicTween = tween
	if volume <= 0 then
		tween.Completed:Connect(function(state)
			if state == Enum.PlaybackState.Completed then music:Stop() end
		end)
	end
	tween:Play()
end

------------------------------------------------------------------ camera
-- A slow shot of where the player fell: from the most open side, a little above, drifting and
-- pushing in. Raycasts keep it inside the room.
local shot: { focus: Vector3, heading: number, distance: number, started: number }? = nil

local function rayParams(): RaycastParams
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local exclude = {}
	for _, other in Players:GetPlayers() do
		if other.Character then table.insert(exclude, other.Character) end
	end
	params.FilterDescendantsInstances = exclude
	return params
end

local function freeDistance(from: Vector3, direction: Vector3, limit: number, params: RaycastParams): number
	local hit = workspace:Raycast(from, direction * limit, params)
	return if hit then (hit.Position - from).Magnitude else limit
end

local function planShot(at: Vector3)
	local params = rayParams()
	local eye = at + Vector3.new(0, 1.5, 0)
	local best, bestFree = 0, -1
	for i = 0, 15 do
		local heading = i / 16 * math.pi * 2
		local free = freeDistance(eye, Vector3.new(math.cos(heading), 0, math.sin(heading)), 12, params)
		if free > bestFree then best, bestFree = heading, free end
	end
	shot = { focus = at - Vector3.new(0, 1.2, 0), heading = best, distance = math.clamp(bestFree - 1.5, 3.5, 10), started = os.clock() }
end

local function updateCamera()
	local plan = shot
	if not plan then return end
	local camera = workspace.CurrentCamera
	local t = os.clock() - plan.started
	local heading = plan.heading + math.sin(t * 0.22) * 0.25
	local direction = Vector3.new(math.cos(heading), 0, math.sin(heading))
	local wanted = plan.distance * (1 - 0.18 * math.min(t / 10, 1))
	local params = rayParams()
	local from = plan.focus + Vector3.new(0, 2.7, 0)
	local distance = math.min(wanted, freeDistance(from, direction, wanted + 1, params) - 0.8)
	local position = from + direction * math.max(1.5, distance) + Vector3.new(0, 1.3 + math.sin(t * 0.35) * 0.15, 0)
	camera.CameraType = Enum.CameraType.Scriptable
	camera.CFrame = CFrame.lookAt(position, plan.focus + Vector3.new(0, 0.6, 0))
end

------------------------------------------------------------------ other screens
-- While the card is up, every other screen is hidden (the faint window with its REVIVE / GIVE UP,
-- the toolbelt, the run HUD...), and anything switched on meanwhile too; they come back with the
-- card's end, like ReleaseCinematic does. Their own controllers then update them as the run ends.
local hidden: { ScreenGui } = {}
-- The faint window and spectating are over once the card is up: hidden, and never brought back
-- (their controllers already consider them closed, so nothing would close them again in the hangar).
local FINISHED = { FaintScreen = true, SpectateHUD = true }
local function suppressOthers()
	for _, child in player.PlayerGui:GetChildren() do
		if child:IsA("ScreenGui") and child ~= gui and child.Name ~= "FeedbackHUD" and child.Enabled then
			child.Enabled = false
			if not FINISHED[child.Name] and not table.find(hidden, child) then table.insert(hidden, child) end
		end
	end
end
local function restoreOthers()
	for _, screen in hidden do
		if screen.Parent then screen.Enabled = true end
	end
	table.clear(hidden)
end

------------------------------------------------------------------ show / hide
local function setContinueReady(ready: boolean)
	continueButton.Active = ready
	continueButton.TextTransparency = if ready then 0 else 0.6
	local stroke = continueButton:FindFirstChild("Outline") :: UIStroke?
	if stroke then stroke.Transparency = if ready then 0 else 0.6 end
	if ready and InputHints.UsingGamepad() then GuiService.SelectedObject = continueButton end
end

local function hide(tell: boolean)
	if not showing then return end
	showing = false
	version += 1
	if tell and not preview then
		(ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("FaintCardDone") :: RemoteEvent):FireServer()
	end
	if GuiService.SelectedObject == continueButton then GuiService.SelectedObject = nil end
	RunService:UnbindFromRenderStep("FaintCardCamera")
	RunService:UnbindFromRenderStep("FaintCardScreens")
	restoreOthers()
	shot = nil
	local camera = workspace.CurrentCamera
	local saved = savedCamera
	savedCamera = nil
	if saved then
		camera.CameraType = saved.type
		camera.CameraSubject = saved.subject
		if saved.type == Enum.CameraType.Scriptable then camera.CFrame = saved.cframe end
	end
	fadeMusic(0, 0.8)
	-- Out through black: the run's own blackout follows right after.
	local fade = TweenService:Create(fader, TweenInfo.new(0.3), { BackgroundTransparency = 0 })
	local mine = version
	fade.Completed:Connect(function()
		if version == mine then gui.Enabled = false end
	end)
	fade:Play()
end

local function show(payload: any)
	local cause = FaintCauses.Causes[payload.cause]
	if not cause then return end
	version += 1
	local mine = version
	showing, preview = true, payload.preview == true
	caption.Text = "YOU FAINTED"
	title.Text, title.TextColor3 = cause.Name, cause.Color
	whyText.Text, counterText.Text = cause.Why, cause.Counter
	counterLabel.TextColor3 = cause.Color
	local gamepad = InputHints.UsingGamepad()
	continueButton.Text = if gamepad then `[{InputHints.ButtonName(Enum.KeyCode.ButtonA)}] CONTINUE` else "CONTINUE"
	readyAt = os.clock() + Config.MinSeconds
	setContinueReady(false)
	-- The camera: kept to put back, then the shot.
	local camera = workspace.CurrentCamera
	if not savedCamera then
		savedCamera = { type = camera.CameraType, subject = camera.CameraSubject, cframe = camera.CFrame }
	end
	if typeof(payload.at) == "Vector3" then
		planShot(payload.at)
		RunService:BindToRenderStep("FaintCardCamera", Enum.RenderPriority.Last.Value, updateCamera)
	end
	gui.Enabled = true
	-- The faint window is over (they gave up or ran out of time): close it, with its blur, colour
	-- grade and heartbeat, so the shot is clear.
	if not preview then SecondWind.Close() end
	suppressOthers()
	RunService:BindToRenderStep("FaintCardScreens", Enum.RenderPriority.Last.Value, suppressOthers)
	-- The hit as it opens, then the music rising under the words.
	hit.TimePosition = 0
	hit:Play()
	if not music.IsPlaying then
		music.Volume, music.TimePosition = 0, 0
		music:Play()
	end
	fadeMusic(Config.MusicVolume, Config.MusicFadeIn)
	-- In from black.
	fader.BackgroundTransparency = 0
	TweenService:Create(fader, TweenInfo.new(0.7, Enum.EasingStyle.Quad), { BackgroundTransparency = 1 }):Play()
	for _, bar in bars do
		bar.Size = UDim2.fromScale(1, 0)
		TweenService:Create(bar, TweenInfo.new(0.8, Enum.EasingStyle.Quint), { Size = UDim2.fromScale(1, 0.1) }):Play()
	end
	task.delay(Config.MinSeconds, function()
		if version == mine and showing then setContinueReady(true) end
	end)
	-- Left alone: the card closes itself a little before the server would stop waiting, and tells it,
	-- so the other screens always come back while the run is still on (their controllers then hide
	-- the run's ones as it ends). After the run, a toolbelt or touch button brought back would stay.
	task.delay(if preview then Config.MaxSeconds else math.max(Config.MinSeconds, Config.MaxSeconds - 2), function()
		if version == mine then hide(true) end
	end)
end

function FaintCardController.IsShowing(): boolean
	return showing
end

function FaintCardController.Start()
	build()
	continueButton.Activated:Connect(function()
		if showing and os.clock() >= readyAt then hide(true) end
	end)
	-- Left the run some other way (or it ended for the group): nothing to wait for.
	player:GetAttributeChangedSignal("RunId"):Connect(function()
		if showing and not preview and player:GetAttribute("RunId") == nil then hide(false) end
	end)
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Feedback") :: RemoteEvent
	remote.OnClientEvent:Connect(function(kind: string, payload: any)
		if kind == "FaintCard" and typeof(payload) == "table" then show(payload) end
	end)
end

return FaintCardController
