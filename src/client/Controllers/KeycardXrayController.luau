--!strict
-- KEYCARD XRAY VISION (Robux): with the perk on, keycards in the player's current room show
-- through walls (a Highlight drawn on top) with a KEYCARD marker above it. Only display: the server
-- still owns where cards are and who takes them.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Perks = require(Shared:WaitForChild("Perks") :: ModuleScript) :: any
local RunUtil = require(Shared:WaitForChild("RunUtil") :: ModuleScript) :: any

local CARD_NAME = "Keycard"
local MARK = "XrayMark"
local COLOR = Color3.fromRGB(70, 225, 255)
local CHECK_INTERVAL = 0.5

local KeycardXrayController = {}

local player: Player

local function unmark(card: Instance)
	for _, child in card:GetChildren() do
		if child.Name == MARK then
			child:Destroy()
		end
	end
end

local function mark(card: Model)
	if card:FindFirstChild(MARK) then
		return
	end
	local highlight = Instance.new("Highlight")
	highlight.Name = MARK
	highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	highlight.FillColor = COLOR
	highlight.FillTransparency = 0.35
	highlight.OutlineColor = Color3.new(1, 1, 1)
	highlight.Parent = card
	local tag = Instance.new("BillboardGui")
	tag.Name = MARK
	tag.AlwaysOnTop = true
	tag.Size = UDim2.fromOffset(120, 34)
	tag.StudsOffset = Vector3.new(0, 1.6, 0)
	tag.LightInfluence = 0
	tag.MaxDistance = 120
	tag.Adornee = card.PrimaryPart
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.TextColor3 = COLOR
	label.TextStrokeTransparency = 0.2
	label.Text = "▼ KEYCARD"
	label.Parent = tag
	tag.Parent = card
end

local marked: { [Model]: boolean } = {}

-- Search only the physically occupied room, never the run's future lookahead rooms.
local function sweep()
	local runs = workspace:FindFirstChild("Runs")
	local myRun = RunUtil.GetMyRunId()
	local run = myRun and runs and runs:FindFirstChild(`Run_{myRun}`)
	local found: { [Model]: boolean } = {}
	if run and Perks.Has(player, "KeycardXray") then
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local area: Instance? = nil
		local wing = player:GetAttribute("InWing") :: number?
		if root then
			if wing then
				local wings = run:FindFirstChild("Wings")
				area = wings and wings:FindFirstChild(`Wing_{wing}`)
			else
				area = RunUtil.FindRoomAt(run, root.Position)
			end
		end
		for _, descendant in if area then area:GetDescendants() else {} do
			if descendant.Name == CARD_NAME and descendant:IsA("Model") and descendant.PrimaryPart then
				found[descendant] = true
				mark(descendant)
			end
		end
	end
	for card in marked do
		if not found[card] then
			unmark(card)
		end
	end
	marked = found
end

function KeycardXrayController.Start()
	player = Players.LocalPlayer
	task.spawn(function()
		while true do
			sweep()
			task.wait(CHECK_INTERVAL)
		end
	end)
end

return KeycardXrayController
