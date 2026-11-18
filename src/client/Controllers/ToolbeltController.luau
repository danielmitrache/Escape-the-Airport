--!strict
-- The toolbelt: what the player carries into a run that can be used, in a row at the bottom of the
-- screen. On a computer 1-4 or the mouse wheel pick one and a left click uses it; on a phone a
-- tap on the slot picks it and the USE button uses it. F (flashlight) and R (sensor) still work
-- directly, and pick what they switch on.
--   FLASHLIGHT: always there; on and off. Drawn into the hand while on (Viewmodels/Flashlight);
--   others see it in the character's hand (FlashlightService).
--   HEARTBEAT SENSOR: once bought; picking it is holding it up, picking something else puts it
--   away (BlindSpotController draws it). Nothing to click.
--   PA JAMMER (shop "Delay"): once bought; held in the hand while picked, jams the PA so The
--   Announcement comes later, then recharges (DelayReadyAt).
-- The server decides whether any of it happens; this only asks.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AllConfig = require(Shared:WaitForChild("Config") :: ModuleScript) :: any
local RunUtil = require(Shared:WaitForChild("RunUtil") :: ModuleScript) :: any
local Art = require(Shared.UIAssets)
local M = require(script.Parent.MenuVisuals)
local TouchButtons = require(script.Parent:WaitForChild("TouchButtons") :: ModuleScript) :: any
local FlashlightController = require(script.Parent:WaitForChild("FlashlightController") :: ModuleScript) :: any
local Viewmodel = require(script.Parent:WaitForChild("Viewmodel") :: ModuleScript) :: any
local AdrenalineModel = require(script.Parent.AdrenalineModel)
local SoundService = game:GetService("SoundService")

local SLOT = 78
local GAP = 10
local KEYS = { Enum.KeyCode.One, Enum.KeyCode.Two, Enum.KeyCode.Three, Enum.KeyCode.Four }

type Tool = {
	id: string,
	name: string,
	icon: string,
	color: Color3,
	owned: () -> boolean,
	use: () -> (),
	-- Nothing to use: picking it is all (the sensor).
	passive: boolean?,
	-- A short line under the name: battery, ON, or the recharge countdown.
	status: () -> (string, boolean),
}

type Slot = { tool: Tool, frame: Frame, stroke: UIStroke, key: TextLabel, label: TextLabel, state: TextLabel, icon: ImageLabel }

local ToolbeltController = {}

local player: Player
local gui: ScreenGui
local row: Frame
local tools: { Tool } = {}
local slots: { Slot } = {}
local selected = "Flashlight"
local useButton: TextButton
local inRun = false
local sensorRemote: RemoteEvent
-- The sensor follows what is picked; the server may refuse or be slow, so a few asks at most.
local sensorAsks = 0
local lastSensorAsk = 0
local SENSOR_ASK_EVERY = 0.4
local SENSOR_MAX_ASKS = 3

local function level(id: string): number
	return (player:GetAttribute(`Upgrade_{id}`) :: number?) or 0
end

local function shown(): { Tool }
	local list = {}
	for _, tool in tools do
		if tool.owned() then
			table.insert(list, tool)
		end
	end
	return list
end

local function useSelected()
	if not inRun then
		return
	end
	for _, tool in shown() do
		if tool.id == selected then
			tool.use()
			return
		end
	end
end

local function pick(id: string)
	if selected ~= id then
		sensorAsks = 0
	end
	selected = id
end

function ToolbeltController.GetSelected(): string
	return selected
end

-- Holding the sensor is having it picked: ask the server to match, a few times at most.
local function syncSensor()
	if not inRun or level("Sensor") <= 0 then
		return
	end
	local want = selected == "Sensor"
	local on = player:GetAttribute("SensorOn") == true
	if want == on then
		sensorAsks = 0
		return
	end
	local now = os.clock()
	if now - lastSensorAsk < SENSOR_ASK_EVERY then
		return
	end
	if sensorAsks >= SENSOR_MAX_ASKS then
		-- Refused (dead, out of the run): it stays in the pocket and the flashlight is picked.
		if want then
			pick("Flashlight")
		end
		return
	end
	sensorAsks += 1
	lastSensorAsk = now
	sensorRemote:FireServer()
end

-- One step along the row, wrapping round (the mouse wheel).
local function cycle(step: number)
	local list = shown()
	if #list < 2 then
		return
	end
	local index = 1
	for i, tool in list do
		if tool.id == selected then
			index = i
		end
	end
	pick(list[(index - 1 + step) % #list + 1].id)
end

-- The controller's bumpers and right trigger (GamepadController): the same as the wheel and a click.
function ToolbeltController.Cycle(step: number)
	if inRun then
		cycle(step)
	end
end

function ToolbeltController.Use()
	useSelected()
end

-- PA JAMMER, in the hand while it is the picked tool (ReplicatedStorage/Viewmodels/PAJammer,
-- authored in Studio): held level and low, the display on its top tipped towards you.
local JAMMER_HOLD = CFrame.new(0.95, -0.82, -2.45) * CFrame.Angles(math.rad(42), math.rad(-16), math.rad(4))
-- FLASHLIGHT, in the hand only while it is on (ReplicatedStorage/Viewmodels/Flashlight, authored in
-- Studio): low on the right and close, pointing a little inwards, where the beam goes. Switching it
-- on brings it up from below (DRAW_SECONDS); switching it off puts it away (STOW_SECONDS).
local FLASHLIGHT_HOLD = CFrame.new(1.3, -1.2, -1.85) * CFrame.Angles(math.rad(5), math.rad(9), 0)
local FLASHLIGHT_AWAY = CFrame.new(0.35, -1.6, 0.9) * CFrame.Angles(math.rad(-75), math.rad(10), math.rad(30))
local DRAW_SECONDS = 0.32
local STOW_SECONDS = 0.22
local flashlight: Model? = nil
local flashBob = 0
-- 0 = put away, 1 = held up.
local flashOut = 0
local adrenaline: Model? = nil
local lastAdrenalineUntil = 0
local adrenalineUsedAt = -math.huge

local function updateAdrenaline(camera: Camera, dt: number)
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	local holding = inRun and selected == "Adrenaline" and level("Adrenaline") > 0
		and humanoid ~= nil and humanoid.Health > 0 and player:GetAttribute("Downed") ~= true
	if not holding then
		if adrenaline then adrenaline:Destroy(); adrenaline = nil end
		return
	end
	if not adrenaline then
		local prefab = AdrenalineModel.Build()
		adrenaline = Viewmodel.Make(prefab, camera)
		prefab:Destroy()
	end
	local untilTime = (player:GetAttribute("AdrenalineUntil") :: number?) or 0
	if untilTime > lastAdrenalineUntil then adrenalineUsedAt = os.clock() end
	lastAdrenalineUntil = untilTime
	local elapsed = os.clock() - adrenalineUsedAt
	local use = if elapsed < 0.55 then math.sin(elapsed / 0.55 * math.pi) else 0
	local hold = CFrame.new(1.15 - use * 0.35, -1.05 - use * 0.2, -2.65 + use * 0.4)
		* CFrame.Angles(math.rad(-12), math.rad(8), math.rad(-25 - use * 25))
	local model = adrenaline :: Model
	model:PivotTo(Viewmodel.Place(camera, hold, dt))
end

-- Overshoots a little and settles: the hand coming up with some weight.
local function easeOutBack(t: number): number
	local c = 1.4
	return 1 + (c + 1) * (t - 1) ^ 3 + c * (t - 1) ^ 2
end
local JAM_SECONDS = 2.6
local jammer: Model? = nil
local jammedAt = -math.huge
local jamSounds: { Sound } = {}

local function jammerReady(): boolean
	return workspace:GetServerTimeNow() >= ((player:GetAttribute("DelayReadyAt") :: number?) or 0)
end

-- The slip goes off: the PA is jammed. Sounds and the display; the server decides if it worked.
local function jam()
	if not jammerReady() then
		return
	end
	jammedAt = os.clock()
	for _, sound in jamSounds do
		sound.TimePosition = 0
		sound:Play()
	end
	task.delay(JAM_SECONDS, function()
		for _, sound in jamSounds do
			sound:Stop()
		end
	end)
end

local function updateFlashlight(camera: Camera, deltaTime: number)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local on = player:GetAttribute("FlashlightOn") == true
	-- The jammer takes the same hand while it is picked; the beam stays on.
	local holding = inRun and on and selected ~= "Delay" and selected ~= "Adrenaline" and humanoid ~= nil and humanoid.Health > 0
	if holding then
		flashOut = math.min(1, flashOut + deltaTime / DRAW_SECONDS)
	else
		flashOut = math.max(0, flashOut - deltaTime / STOW_SECONDS)
	end
	if flashOut <= 0 or not humanoid then
		if flashlight then
			flashlight:Destroy()
			flashlight = nil
		end
		return
	end
	if not flashlight then
		local prefab = (ReplicatedStorage:WaitForChild("Viewmodels") :: Folder):FindFirstChild("Flashlight") :: Model?
		if not prefab then
			return
		end
		flashlight = Viewmodel.Make(prefab, camera)
	end
	local model = flashlight :: Model
	-- Swaying as you walk, like the sensor.
	local moving = (humanoid :: Humanoid).MoveDirection.Magnitude > 0.1
	flashBob += deltaTime * (if moving then 7 else 1.5)
	local amount = if moving then 0.05 else 0.012
	local bob = CFrame.new(math.cos(flashBob) * amount, math.abs(math.sin(flashBob)) * amount, 0)
	local shown = if holding then easeOutBack(flashOut) else flashOut * flashOut
	model:PivotTo(Viewmodel.Place(camera, FLASHLIGHT_AWAY:Lerp(FLASHLIGHT_HOLD, shown) * bob, deltaTime))
	local lens = model:FindFirstChild("Lens") :: BasePart?
	if lens then
		lens.Material = if on then Enum.Material.Neon else Enum.Material.Glass
		lens.Color = if on then Color3.fromRGB(255, 240, 200) else Color3.fromRGB(120, 120, 110)
		local glow = lens:FindFirstChildOfClass("PointLight")
		if glow then
			glow.Enabled = on
		end
	end
end

local function updateJammer(camera: Camera, deltaTime: number)
	local holding = inRun and selected == "Delay" and level("Delay") > 0
	if not holding then
		if jammer then
			jammer:Destroy()
			jammer = nil
		end
		return
	end
	if not jammer then
		local prefab = (ReplicatedStorage:WaitForChild("Viewmodels") :: Folder):FindFirstChild("PAJammer") :: Model?
		if not prefab then
			return
		end
		jammer = Viewmodel.Make(prefab, camera)
	end
	local model = jammer :: Model
	local now = os.clock()
	local jamming = now - jammedAt < JAM_SECONDS
	local shake = if jamming then CFrame.new(math.sin(now * 61) * 0.02, math.sin(now * 47) * 0.02, 0) else CFrame.new()
	model:PivotTo(Viewmodel.Place(camera, JAMMER_HOLD * shake, deltaTime))
	local display = model:FindFirstChild("Display", true)
	local line1 = display and display:FindFirstChild("Line1", true) :: TextLabel?
	local line2 = display and display:FindFirstChild("Line2", true) :: TextLabel?
	local tx = model:FindFirstChild("TXLamp") :: BasePart?
	local left = ((player:GetAttribute("DelayReadyAt") :: number?) or 0) - workspace:GetServerTimeNow()
	if line1 and line2 then
		if jamming then
			line1.Text = if (now % 0.4) < 0.25 then "JAMMING" else ""
			line2.Text = "PA SIGNAL LOST"
		elseif left > 0 then
			line1.Text = "COOLDOWN"
			line2.Text = `{math.ceil(left)} SECONDS`
		else
			line1.Text = "READY"
			line2.Text = "PRESS TO JAM THE PA"
		end
	end
	if tx then
		local lit = jamming and (now % 0.16) < 0.08
		tx.Material = if lit then Enum.Material.Neon else Enum.Material.SmoothPlastic
		tx.Color = if lit then Color3.fromRGB(255, 60, 40) elseif left > 0 then Color3.fromRGB(80, 20, 20) else Color3.fromRGB(60, 160, 60)
	end
end

-- Rebuilds the row when what is owned changes.
local function rebuild()
	for _, slot in slots do
		slot.frame:Destroy()
	end
	table.clear(slots)
	local list = shown()
	local found = false
	for _, tool in list do
		if tool.id == selected then
			found = true
		end
	end
	if not found and list[1] then
		selected = list[1].id
	end
	for index, tool in list do
		local frame = Instance.new("TextButton")
		frame.Name = tool.id
		frame.AutoButtonColor = false
		frame.Text = ""
		frame.Size = UDim2.fromOffset(SLOT, SLOT)
		frame.LayoutOrder = index
		frame.BackgroundColor3 = M.Ink
		frame.BackgroundTransparency = 0.18
		Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 14)
		local stroke = Instance.new("UIStroke")
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		stroke.Thickness = 3
		stroke.Color = Color3.fromRGB(60, 66, 80)
		stroke.Parent = frame
		local icon = Instance.new("ImageLabel")
		icon.BackgroundTransparency = 1
		icon.Image = tool.icon
		icon.Size = UDim2.fromOffset(38, 38)
		icon.Position = UDim2.new(0.5, -19, 0, 6)
		icon.ImageColor3 = Color3.new(1, 1, 1)
		icon.Parent = frame
		local key = Instance.new("TextLabel")
		key.BackgroundTransparency = 1
		key.Size = UDim2.fromOffset(20, 20)
		key.Position = UDim2.fromOffset(5, 3)
		key.Text = tostring(index)
		key.Font = Enum.Font.FredokaOne
		key.TextSize = 16
		key.TextColor3 = Color3.fromRGB(200, 200, 210)
		key.Visible = not UserInputService.TouchEnabled
		-- No number keys on a controller: the bumpers walk the row instead (GamepadController).
		key:SetAttribute("HideOnGamepad", true)
		key.Parent = frame
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.Size = UDim2.new(1, -6, 0, 14)
		label.Position = UDim2.new(0, 3, 0, 44)
		label.Text = tool.name
		label.TextScaled = true
		label.Font = Enum.Font.FredokaOne
		label.TextColor3 = Color3.fromRGB(240, 240, 235)
		label.Parent = frame
		local state = Instance.new("TextLabel")
		state.BackgroundTransparency = 1
		state.Size = UDim2.new(1, -6, 0, 14)
		state.Position = UDim2.new(0, 3, 0, 59)
		state.TextScaled = true
		state.Font = Enum.Font.FredokaOne
		state.TextColor3 = tool.color
		state.Parent = frame
		frame.Activated:Connect(function()
			pick(tool.id)
		end)
		frame.Parent = row
		table.insert(slots, { tool = tool, frame = frame :: any, stroke = stroke, key = key, label = label, state = state, icon = icon })
	end
	row.Size = UDim2.fromOffset(#list * SLOT + math.max(0, #list - 1) * GAP, SLOT)
end

local function refresh()
	gui.Enabled = inRun and #slots > 0
	for _, slot in slots do
		local active = slot.tool.id == selected
		slot.stroke.Color = if active then M.Gold else Color3.fromRGB(60, 66, 80)
		slot.frame.Size = UDim2.fromOffset(SLOT, if active then SLOT + 6 else SLOT)
		local text, ready = slot.tool.status()
		slot.state.Text = text
		slot.icon.ImageTransparency = if ready then 0 else 0.5
	end
	local current: Tool? = nil
	for _, tool in shown() do
		if tool.id == selected then
			current = tool
		end
	end
	if useButton then
		local ready = false
		if current and not current.passive then
			local _, isReady = current.status()
			ready = isReady
		end
		TouchButtons.SetEnabled(useButton, ready)
	end
end

function ToolbeltController.Start()
	player = Players.LocalPlayer
	local remotes = ReplicatedStorage:WaitForChild("Remotes") :: Folder
	local flashRemote = remotes:WaitForChild("ToggleFlashlight") :: RemoteEvent
	sensorRemote = remotes:WaitForChild("ToggleSensor") :: RemoteEvent
	local delayRemote = remotes:WaitForChild("UseDelaySlip") :: RemoteEvent
	local adrenalineRemote = remotes:WaitForChild("UseAdrenaline") :: RemoteEvent
	-- The jam: a broken radio over a burst of static (both verified in Studio).
	for _, spec in { { "rbxassetid://1567316915", 0.65 }, { "rbxassetid://101950628492250", 0.5 } } do
		local sound = Instance.new("Sound")
		sound.Name = "PAJam"
		sound.SoundId = spec[1]
		sound.Volume = spec[2]
		sound.Parent = SoundService
		table.insert(jamSounds, sound)
	end

	tools = {
		{
			id = "Flashlight", name = "FLASHLIGHT", icon = Art.Energy, color = Color3.fromRGB(255, 200, 70),
			owned = function() return true end,
			use = function()
				-- Through the flashlight's own toggle, so it clicks the same as F.
				local toggle = FlashlightController.Toggle
				if toggle then toggle() else flashRemote:FireServer() end
			end,
			status = function()
				local battery = (player:GetAttribute("FlashlightBattery") :: number?) or 0
				local on = player:GetAttribute("FlashlightOn") == true
				return (if on then "ON · " else "") .. `{math.floor(battery / AllConfig.Flashlight.MaxBattery * 100 + 0.5)}%`, battery > 0
			end,
		},
		{
			id = "Sensor", name = "SENSOR", icon = Art.HeartbeatSensor, color = Color3.fromRGB(90, 255, 130),
			owned = function() return level("Sensor") > 0 end,
			use = function() end,
			passive = true,
			status = function()
				return if player:GetAttribute("SensorOn") == true then "IN HAND" else "READY", true
			end,
		},
		{
			id = "Delay", name = "JAMMER", icon = Art.PAJammer, color = Color3.fromRGB(255, 160, 60),
			owned = function() return level("Delay") > 0 end,
			use = function()
				jam()
				delayRemote:FireServer()
			end,
			status = function()
				local left = ((player:GetAttribute("DelayReadyAt") :: number?) or 0) - workspace:GetServerTimeNow()
				if left > 0 then
					return `{math.ceil(left)}s`, false
				end
				return "READY", true
			end,
		},
	}

	table.insert(tools, {
		id = "Adrenaline", name = "ADRENALINE", icon = Art.Adrenaline, color = Color3.fromRGB(225, 231, 183),
		owned = function() return level("Adrenaline") > 0 end,
		use = function() adrenalineRemote:FireServer() end,
		status = function()
			local now = workspace:GetServerTimeNow()
			local active = ((player:GetAttribute("AdrenalineUntil") :: number?) or 0) - now
			if active > 0 then return `2x · {math.ceil(active)}s`, false end
			local left = ((player:GetAttribute("AdrenalineReadyAt") :: number?) or 0) - now
			if left > 0 then return `{math.ceil(left)}s`, false end
			return "READY", true
		end,
	})

	gui = Instance.new("ScreenGui")
	gui.Name = "ToolbeltHUD"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 6
	gui.Enabled = false
	gui.Parent = player:WaitForChild("PlayerGui")
	row = Instance.new("Frame")
	row.Name = "Row"
	row.AnchorPoint = Vector2.new(0.5, 1)
	row.Position = UDim2.new(0.5, 0, 1, -14)
	row.BackgroundTransparency = 1
	row.Parent = gui
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.Padding = UDim.new(0, GAP)
	layout.VerticalAlignment = Enum.VerticalAlignment.Bottom
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = row
	local scale = Instance.new("UIScale")
	scale.Parent = row
	local function fit()
		local viewport = workspace.CurrentCamera.ViewportSize
		scale.Scale = math.clamp(viewport.Y / 720, 0.7, 1.1)
	end
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fit)
	fit()

	-- 1-4 pick; a left click (not on the interface) uses.
	ContextActionService:BindAction("ToolbeltSelect", function(_, state: Enum.UserInputState, input: InputObject)
		if state ~= Enum.UserInputState.Begin or not inRun then
			return Enum.ContextActionResult.Pass
		end
		local list = shown()
		for index, key in KEYS do
			if input.KeyCode == key and list[index] then
				pick(list[index].id)
				return Enum.ContextActionResult.Sink
			end
		end
		return Enum.ContextActionResult.Pass
	end, false, table.unpack(KEYS))
	-- The mouse wheel walks along the row (and does not zoom while in a run).
	ContextActionService:BindAction("ToolbeltWheel", function(_, state: Enum.UserInputState, input: InputObject)
		if state ~= Enum.UserInputState.Change or not inRun or #shown() < 2 then
			return Enum.ContextActionResult.Pass
		end
		if input.Position.Z > 0 then
			cycle(-1)
		elseif input.Position.Z < 0 then
			cycle(1)
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.UserInputType.MouseWheel)
	-- F and R pick what they switch on; the sensor put away (R, or the server) leaves the flashlight.
	player:GetAttributeChangedSignal("FlashlightOn"):Connect(function()
		if player:GetAttribute("FlashlightOn") == true then
			pick("Flashlight")
		end
	end)
	player:GetAttributeChangedSignal("SensorOn"):Connect(function()
		if player:GetAttribute("SensorOn") == true then
			pick("Sensor")
		elseif selected == "Sensor" and os.clock() - lastSensorAsk > SENSOR_ASK_EVERY then
			pick("Flashlight")
		end
	end)
	UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		if not processed and input.UserInputType == Enum.UserInputType.MouseButton1 then
			useSelected()
		end
	end)
	useButton = TouchButtons.Add("USE", 1, useSelected)
	-- Named USE (other controllers look it up by that name); it reads "Use" like the other buttons.
	useButton.Text = "Use"

	for _, id in { "Upgrade_Sensor", "Upgrade_Delay", "Upgrade_Adrenaline" } do
		player:GetAttributeChangedSignal(id):Connect(rebuild)
	end
	RunUtil.WatchMyRun(function(run: Instance?)
		inRun = run ~= nil
		rebuild()
	end)
	rebuild()
	RunService.Heartbeat:Connect(function()
		refresh()
		syncSensor()
	end)
	RunService.RenderStepped:Connect(function(deltaTime: number)
		local camera = workspace.CurrentCamera
		if camera then
			updateJammer(camera, deltaTime)
			updateFlashlight(camera, deltaTime)
			updateAdrenaline(camera, deltaTime)
		end
	end)
end

return ToolbeltController
