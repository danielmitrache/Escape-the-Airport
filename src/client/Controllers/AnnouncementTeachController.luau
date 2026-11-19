--!strict
-- Until a player has sat out an Announcement once (AnnouncementTaught, set by EntityService and saved
-- by DataService), its warning shows what to do: the nearest seat outlined with a trail of arrows on
-- the floor leading to it, and how to sit on this device: the Sit button lit up on a phone, a big
-- [Q] (or the controller's D-pad down) on screen otherwise. All of it goes once the player is
-- seated; PLEASE REMAIN SEATED stays at the top for as long as they must stay (BoardUIController).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local TouchButtons = require(script.Parent:WaitForChild("TouchButtons") :: ModuleScript) :: any
local WindowUtil = require(script.Parent:WaitForChild("WindowUtil") :: ModuleScript) :: any
local InputHints = require(script.Parent:WaitForChild("InputHints") :: ModuleScript) :: any

local AnnouncementTeachController = {}

local COLOR = Color3.fromRGB(255, 225, 90)
local ARROW_SPACING = 2.5
local MAX_ARROWS = 24
local SEAT_RADIUS = 70
local SEAT_RESCAN = 1

local player: Player
local folder: Folder
local arrows: { Part } = {}
local seatMark: Highlight
local keyHint: Frame
local keyLabel: TextLabel
local sitHighlighted = false
local seats: { Seat } = {}
local seatsOf: Instance? = nil
local lastScan = 0

local function myRun(): Instance?
	local id = player:GetAttribute("RunId")
	local runs = workspace:FindFirstChild("Runs")
	return if id and runs then runs:FindFirstChild(`Run_{id}`) else nil
end

local function teaching(run: Instance?): boolean
	if not run or player:GetAttribute("AnnouncementTaught") == true or player:GetAttribute("ExitBlackout") == true then
		return false
	end
	local state = run:FindFirstChild("State")
	local phase = state and state:GetAttribute("AnnouncementPhase")
	return phase == "Warning" or phase == "Wave"
end

local function arrow(i: number): Part
	local part = arrows[i]
	if not part then
		part = Instance.new("Part")
		part.Name = "SeatArrow"
		part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch = true, false, false, false
		part.CastShadow = false
		part.Material = Enum.Material.Neon
		part.Color = COLOR
		part.Size = Vector3.new(1.2, 0.08, 0.5)
		-- A wedge-ish chevron: a flat bar turned into a ">" by a second one.
		local wing = part:Clone()
		wing.Name = "Wing"
		wing.Parent = part
		part.Parent = folder
		arrows[i] = part
	end
	return part
end

local function hideArrows(from: number)
	for i = from, #arrows do
		arrows[i].CFrame = CFrame.new(0, -1000, 0)
		local wing = arrows[i]:FindFirstChild("Wing") :: BasePart?
		if wing then wing.CFrame = CFrame.new(0, -1000, 0) end
	end
end

local function nearestSeat(run: Instance, from: Vector3): Seat?
	local now = os.clock()
	if seatsOf ~= run or now - lastScan > SEAT_RESCAN then
		seatsOf, lastScan = run, now
		seats = {}
		for _, item in run:GetDescendants() do
			if item:IsA("Seat") and not item.Disabled then table.insert(seats, item) end
		end
	end
	local best, distance = nil, SEAT_RADIUS
	for _, seat in seats do
		if seat.Parent then
			local d = (seat.Position - from).Magnitude
			if d < distance then best, distance = seat, d end
		end
	end
	return best
end

local function setSitHighlight(on: boolean)
	if on ~= sitHighlighted then
		sitHighlighted = on
		TouchButtons.SetHighlight("Sit", on, COLOR)
	end
end

local function buildUi()
	local gui = Instance.new("ScreenGui")
	gui.Name = "AnnouncementTeachHUD"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 42
	keyHint = Instance.new("Frame")
	keyHint.Name = "SitKey"
	keyHint.AnchorPoint = Vector2.new(0.5, 0.5)
	keyHint.Position = UDim2.fromScale(0.5, 0.64)
	keyHint.Size = UDim2.fromOffset(260, 96)
	keyHint.BackgroundColor3 = Color3.fromRGB(20, 22, 30)
	keyHint.BackgroundTransparency = 0.15
	keyHint.Visible = false
	keyHint.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 14)
	corner.Parent = keyHint
	local stroke = Instance.new("UIStroke")
	stroke.Color, stroke.Thickness = COLOR, 3
	stroke.Parent = keyHint
	keyLabel = Instance.new("TextLabel")
	keyLabel.BackgroundTransparency = 1
	keyLabel.Size = UDim2.fromScale(1, 1)
	keyLabel.Font = Enum.Font.FredokaOne
	keyLabel.TextSize = 40
	keyLabel.TextColor3 = COLOR
	keyLabel.Text = "[Q] SIT DOWN"
	keyLabel.Parent = keyHint
	local scale = Instance.new("UIScale")
	scale.Parent = keyHint
	TweenService:Create(scale, TweenInfo.new(0.5, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Scale = 1.08 }):Play()
	gui.Parent = player:WaitForChild("PlayerGui")
end

function AnnouncementTeachController.Start()
	player = Players.LocalPlayer
	folder = Instance.new("Folder")
	folder.Name = "AnnouncementTeach"
	folder.Parent = workspace
	seatMark = Instance.new("Highlight")
	seatMark.Name = "SeatMark"
	seatMark.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	seatMark.FillColor, seatMark.FillTransparency = COLOR, 0.7
	seatMark.OutlineColor, seatMark.OutlineTransparency = COLOR, 0
	seatMark.Parent = folder
	buildUi()

	local jumpLocked: Humanoid? = nil
	RunService.RenderStepped:Connect(function()
		local run = myRun()
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		-- Seated during The Announcement (anyone, taught or not): no standing up until it has passed;
		-- the server puts anyone who does straight back (EntityService).
		local state = run and run:FindFirstChild("State")
		local phase = state and state:GetAttribute("AnnouncementPhase")
		local hold = humanoid ~= nil and humanoid.SeatPart ~= nil and (phase == "Warning" or phase == "Wave")
		if hold and jumpLocked ~= humanoid then
			jumpLocked = humanoid
			humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, false)
		elseif not hold and jumpLocked then
			if jumpLocked.Parent then jumpLocked:SetStateEnabled(Enum.HumanoidStateType.Jumping, true) end
			jumpLocked = nil
		end
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local active = teaching(run) and humanoid ~= nil and root ~= nil and humanoid.SeatPart == nil
			and humanoid.Health > 0 and player:GetAttribute("Hidden") ~= true
		local seat = if active and run and root then nearestSeat(run, root.Position) else nil
		local touch = WindowUtil.IsMobile()
		setSitHighlight(active and touch)
		keyHint.Visible = active and not touch
		if keyHint.Visible then
			local gamepad = InputHints.UsingGamepad()
			keyLabel.Text = if gamepad then `[{InputHints.ButtonName(Enum.KeyCode.DPadDown)}] SIT DOWN` else "[Q] SIT DOWN"
		end
		seatMark.Adornee = seat
		if not active or not seat or not root then
			hideArrows(1)
			return
		end
		-- A straight trail on the floor from the player's feet to the seat, running towards it.
		local feet = root.Position - Vector3.new(0, 2.9, 0)
		local target = Vector3.new(seat.Position.X, feet.Y, seat.Position.Z)
		local flat = target - feet
		local length = flat.Magnitude
		local count = 0
		if length > 2 then
			local dir = flat.Unit
			local t = os.clock()
			local shift = (t * 3) % ARROW_SPACING
			local d = 1.5 + shift
			while d < length - 1 and count < MAX_ARROWS do
				count += 1
				local p = feet + dir * d
				-- The chevron's arms trail behind its tip: built facing back, so it points at the seat.
				local base = CFrame.lookAt(p, p - dir)
				local a = arrow(count)
				a.CFrame = base * CFrame.Angles(0, math.rad(40), 0) * CFrame.new(0.4, 0, 0)
				local wing = a:FindFirstChild("Wing") :: BasePart
				wing.CFrame = base * CFrame.Angles(0, math.rad(-40), 0) * CFrame.new(-0.4, 0, 0)
				d += ARROW_SPACING
			end
		end
		hideArrows(count + 1)
	end)
end

return AnnouncementTeachController
