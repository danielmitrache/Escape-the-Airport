--!strict
-- The hangar side of the client: the run's HUD (Malaise, flashlight, keycards, pizza) only shows
-- inside a run, the camera is locked in first person there, and coming back shows how the run
-- ended. Lighting and the storm's loudness are AtmosphereController's. The server owns RunId,
-- LastRunResult and LastRunGate.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local RunUtil = require(Shared:WaitForChild("RunUtil") :: ModuleScript) :: any
local Economy = require(Shared:WaitForChild("Economy") :: ModuleScript) :: any

local RUN_HUDS = { "MalaiseHUD", "FlashlightHUD", "KeycardHUD", "PizzaHUD", "SeatHUD", "SuitcaseHUD" }
local RESULT_SECONDS = 5
local RESULT_FADE = 0.6

local RESULTS = {
	Extracted = {
		title = "EXTRACTED",
		detail = "Back in the hangar from GATE %d",
		color = Color3.fromRGB(120, 220, 140),
	},
	Fainted = {
		title = "YOU FAINTED",
		detail = "Woke up in the hangar. You reached GATE %d",
		color = Color3.fromRGB(240, 110, 90),
	},
}

local HangarController = {}

local player: Player
local playerGui: PlayerGui
local resultVersion = 0

local function setRunHud(visible: boolean)
	for _, name in RUN_HUDS do
		local gui = playerGui:FindFirstChild(name) :: ScreenGui?
		if gui then
			gui.Enabled = visible
		end
	end
end

local function showResult()
	local kind = player:GetAttribute("LastRunResult") :: string?
	local gate = (player:GetAttribute("LastRunGate") :: number?) or 0
	local style = kind and RESULTS[kind]
	if not style then
		return
	end
	local card = playerGui:WaitForChild("ResultHUD"):WaitForChild("Card") :: Frame
	local title = card:WaitForChild("Title") :: TextLabel
	local detail = card:WaitForChild("Detail") :: TextLabel
	local stroke = card:WaitForChild("Stroke") :: UIStroke
	title.Text = style.title
	title.TextColor3 = style.color
	stroke.Color = style.color
	local brought = (player:GetAttribute("LastRunSuitcases") :: number?) or 0
	local lost = (player:GetAttribute("LastRunSuitcasesLost") :: number?) or 0
	local text = string.format(style.detail, gate)
	if brought > 0 then
		text ..= ` · {brought} suitcase{if brought == 1 then "" else "s"} to your cell`
	end
	if lost > 0 then
		text ..= ` · {lost} lost`
	end
	local miles = (player:GetAttribute("LastRunMiles") :: number?) or 0
	if miles > 0 then
		text ..= ` · +${Economy.FormatNumber(miles)}`
	end
	if player:GetAttribute("LastRunRecord") == true then
		text ..= " · NEW RECORD!"
	end
	detail.Text = text
	card.BackgroundTransparency = 0.15
	title.TextTransparency = 0
	detail.TextTransparency = 0
	stroke.Transparency = 0
	card.Visible = true

	resultVersion += 1
	local mine = resultVersion
	task.delay(RESULT_SECONDS, function()
		if mine ~= resultVersion then
			return
		end
		local info = TweenInfo.new(RESULT_FADE)
		TweenService:Create(card, info, { BackgroundTransparency = 1 }):Play()
		TweenService:Create(title, info, { TextTransparency = 1 }):Play()
		TweenService:Create(detail, info, { TextTransparency = 1 }):Play()
		TweenService:Create(stroke, info, { Transparency = 1 }):Play()
		task.wait(RESULT_FADE)
		if mine == resultVersion then
			card.Visible = false
		end
	end)
end

-- The hangar's clock keeps the player's own time: the one place where time still moves.
local function runClock()
	local hangar = workspace:WaitForChild("Hangar", 30)
	if not hangar then
		return
	end
	local face: Instance? = nil
	for _, d in hangar:GetDescendants() do
		if d:IsA("BasePart") and d:GetAttribute("LiveClock") then
			face = d
			break
		end
	end
	local dial = face and face:FindFirstChild("Dial") :: SurfaceGui?
	local hourHand = dial and dial:FindFirstChild("Hour") :: Frame?
	local minuteHand = dial and dial:FindFirstChild("Minute") :: Frame?
	if not dial or not hourHand or not minuteHand then
		return
	end
	-- The face is square; a non-square canvas squashes the dial.
	dial.CanvasSize = Vector2.new(600, 600)
	-- A GUI object turns about its own centre, so each hand rides a full-size frame centred on the
	-- dial, and that frame is what turns.
	local function pivot(hand: Frame): Frame
		local holder = Instance.new("Frame")
		holder.Name = hand.Name .. "Pivot"
		holder.BackgroundTransparency = 1
		holder.Size = UDim2.fromScale(1, 1)
		holder.AnchorPoint = Vector2.new(0.5, 0.5)
		holder.Position = UDim2.fromScale(0.5, 0.5)
		holder.Parent = dial
		hand.Rotation = 0
		hand.Parent = holder
		return holder
	end
	local hour, minute = pivot(hourHand), pivot(minuteHand)
	while true do
		local now = os.date("*t")
		minute.Rotation = now.min * 6 + now.sec * 0.1
		hour.Rotation = (now.hour % 12) * 30 + now.min * 0.5
		task.wait(1)
	end
end

function HangarController.Start()
	player = Players.LocalPlayer
	playerGui = player:WaitForChild("PlayerGui") :: PlayerGui
	task.spawn(runClock)
	local wasInRun = false
	-- First person in the terminal, free zoom in the hangar. RunId changes behind the black screen
	-- of the trip, so the switch is not seen.
	local savedZoom: number? = nil
	local defaultMinZoom = player.CameraMinZoomDistance
	-- Arriving in a run: the view turns to the first room's door (the way on), level, not wherever
	-- the camera happened to point before the trip. The character owns its turn on this client and
	-- follows the camera in first person, so the camera is what is turned. Held for a few frames so
	-- the camera scripts do not turn it back.
	local function faceAhead()
		local id = player:GetAttribute("RunId")
		local runs = workspace:FindFirstChild("Runs")
		local run = id and runs and runs:FindFirstChild(`Run_{id}`)
		local state = run and run:FindFirstChild("State")
		local start = state and state:GetAttribute("StartGate") or 1
		local rooms = run and run:FindFirstChild("Rooms")
		local room = rooms and rooms:FindFirstChild(`Room_{start}`)
		local door = room and room:FindFirstChild("Door")
		local panel = door and door:IsA("Model") and door.PrimaryPart
		if not panel then return end
		local entrance = room and room.PrimaryPart
		local frames, waited = 0, 0
		local connection: RBXScriptConnection
		connection = RunService.RenderStepped:Connect(function()
			-- Not until the character is really in the room (its new place may arrive a moment later).
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
			waited += 1
			if entrance and root and (root.Position - entrance.Position).Magnitude > 40 and waited < 180 then
				return
			end
			frames += 1
			local camera = workspace.CurrentCamera
			if camera then
				local eye = camera.CFrame.Position
				local look = Vector3.new(panel.Position.X - eye.X, 0, panel.Position.Z - eye.Z)
				if look.Magnitude > 0.5 then
					camera.CFrame = CFrame.lookAt(eye, eye + look.Unit)
				end
			end
			if frames >= 8 or player:GetAttribute("RunId") ~= id then connection:Disconnect() end
		end)
	end
	local function applyCamera()
		local inRun = player:GetAttribute("RunId") ~= nil
		if inRun then
			task.defer(faceAhead)
		end
		if inRun and player.CameraMode ~= Enum.CameraMode.LockFirstPerson then
			local camera = workspace.CurrentCamera
			savedZoom = (camera.CFrame.Position - camera.Focus.Position).Magnitude
			player.CameraMode = Enum.CameraMode.LockFirstPerson
		elseif not inRun and player.CameraMode == Enum.CameraMode.LockFirstPerson then
			player.CameraMode = Enum.CameraMode.Classic
			-- Back to the zoom the player had in the hangar, not stuck at the head.
			local zoom = savedZoom
			if zoom and zoom > defaultMinZoom + 1 then
				player.CameraMinZoomDistance = math.min(zoom, player.CameraMaxZoomDistance)
				task.delay(0.1, function()
					player.CameraMinZoomDistance = defaultMinZoom
				end)
			end
		end
	end
	player:GetAttributeChangedSignal("RunId"):Connect(applyCamera)
	applyCamera()

	RunUtil.WatchMyRun(function(run: Instance?)
		setRunHud(run ~= nil)
		-- Back from a run, not just joined.
		if run == nil and wasInRun then
			-- The run's last attributes arrive with the RunId change; give them a moment.
			task.delay(0.2, showResult)
		end
		wasInRun = run ~= nil
	end)
	-- Some HUDs reset with the character and come back enabled.
	player.CharacterAdded:Connect(function()
		task.wait()
		setRunHud(RunUtil.GetMyRun() ~= nil)
	end)
end

return HangarController
