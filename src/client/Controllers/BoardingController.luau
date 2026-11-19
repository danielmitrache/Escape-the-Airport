--!strict
-- Walk-in boarding, on screen (TerminalService decides everything): while this player is in a
-- boarding group (BoardingGroup, BoardingStartsAt in server time), "STARTING IN 5" at the bottom with
-- a red LEAVE button (also the controller's B), and every other player who is not in the same group
-- is hidden, so each group in a boarding passage only sees itself.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local InputHints = require(script.Parent:WaitForChild("InputHints") :: ModuleScript) :: any
local WindowUtil = require(script.Parent:WaitForChild("WindowUtil") :: ModuleScript) :: any

local BoardingController = {}

local LEAVE_ACTION = "BoardingLeave"
local LEAVE_COLOR = Color3.fromRGB(215, 55, 60)

local player: Player
local gui: ScreenGui
local countdown: TextLabel
local leaveButton: TextButton
local hidden: { [Model]: boolean } = {}

local function leave()
	local remotes = ReplicatedStorage:FindFirstChild("Remotes")
	local remote = remotes and remotes:FindFirstChild("BoardingLeave") :: RemoteEvent?
	if remote and player:GetAttribute("BoardingGroup") ~= nil then
		remote:FireServer()
	end
end

local function setHidden(character: Model, value: boolean)
	for _, item in character:GetDescendants() do
		if item:IsA("BasePart") or item:IsA("Decal") then
			item.LocalTransparencyModifier = if value then 1 else 0
		elseif item:IsA("BillboardGui") then
			item.Enabled = not value
		end
	end
	hidden[character] = if value then true else nil
end

-- Everyone not in this player's boarding group, hidden while boarding; shown again after.
local function refreshHidden()
	local mine = player:GetAttribute("BoardingGroup")
	local keep: { [Model]: boolean } = {}
	if mine ~= nil then
		for _, other in Players:GetPlayers() do
			local character = other.Character
			if other ~= player and character and other:GetAttribute("BoardingGroup") ~= mine then
				keep[character] = true
				setHidden(character, true)
			end
		end
	end
	for character in hidden do
		if not keep[character] then
			if character.Parent then setHidden(character, false) else hidden[character] = nil end
		end
	end
end

local function buildUi()
	gui = Instance.new("ScreenGui")
	gui.Name = "BoardingHUD"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 45
	gui.Enabled = false
	local panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.AnchorPoint = Vector2.new(0.5, 1)
	panel.Position = UDim2.new(0.5, 0, 1, -24)
	panel.Size = UDim2.fromOffset(340, 116)
	panel.BackgroundColor3 = Color3.fromRGB(16, 23, 34)
	panel.BackgroundTransparency = 0.15
	panel.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 14)
	corner.Parent = panel
	countdown = Instance.new("TextLabel")
	countdown.Name = "Countdown"
	countdown.BackgroundTransparency = 1
	countdown.Position = UDim2.fromOffset(0, 10)
	countdown.Size = UDim2.new(1, 0, 0, 40)
	countdown.Font = Enum.Font.FredokaOne
	countdown.TextSize = 30
	countdown.TextColor3 = Color3.fromRGB(240, 245, 250)
	countdown.Text = "STARTING IN 5"
	countdown.Parent = panel
	leaveButton = Instance.new("TextButton")
	leaveButton.Name = "Leave"
	leaveButton.AnchorPoint = Vector2.new(0.5, 1)
	leaveButton.Position = UDim2.new(0.5, 0, 1, -12)
	leaveButton.Size = UDim2.fromOffset(180, 44)
	leaveButton.BackgroundColor3 = LEAVE_COLOR
	leaveButton.Font = Enum.Font.FredokaOne
	leaveButton.TextSize = 24
	leaveButton.TextColor3 = Color3.new(1, 1, 1)
	leaveButton.Text = "LEAVE"
	leaveButton.Parent = panel
	local buttonCorner = Instance.new("UICorner")
	buttonCorner.CornerRadius = UDim.new(0, 10)
	buttonCorner.Parent = leaveButton
	leaveButton.Activated:Connect(leave)
	gui.Parent = player:WaitForChild("PlayerGui")
end

local function bindGamepad(active: boolean)
	if active then
		ContextActionService:BindActionAtPriority(LEAVE_ACTION, function(_, state: Enum.UserInputState)
			if state == Enum.UserInputState.Begin then
				leave()
				return Enum.ContextActionResult.Sink
			end
			return Enum.ContextActionResult.Pass
		end, false, Enum.ContextActionPriority.High.Value, Enum.KeyCode.ButtonB)
	else
		ContextActionService:UnbindAction(LEAVE_ACTION)
	end
end

function BoardingController.Start()
	player = Players.LocalPlayer
	buildUi()
	local bound = false
	RunService.Heartbeat:Connect(function()
		local startsAt = player:GetAttribute("BoardingStartsAt") :: number?
		local active = startsAt ~= nil and player:GetAttribute("BoardingGroup") ~= nil
		gui.Enabled = active
		if active ~= bound then
			bound = active
			bindGamepad(active)
		end
		if active and startsAt then
			local left = math.max(0, math.ceil(startsAt - workspace:GetServerTimeNow()))
			countdown.Text = if left > 0 then `STARTING IN {left}` else "STARTING..."
			local gamepad = InputHints.UsingGamepad() and not WindowUtil.IsMobile()
			leaveButton.Text = if gamepad then `[{InputHints.ButtonName(Enum.KeyCode.ButtonB)}] LEAVE` else "LEAVE"
		end
	end)
	task.spawn(function()
		while true do
			refreshHidden()
			task.wait(0.2)
		end
	end)
end

return BoardingController
