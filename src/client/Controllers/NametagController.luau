--!strict
-- The tag over every player's head in the hangar: their Miles, how many ghosts they have let out
-- of suitcases and the deepest gate they have reached. All come from attributes the server keeps on
-- the Player (Miles, GhostsSaved, BestGate); the tag hides while that player is in a run.

local Players = game:GetService("Players")
local Economy = require(game:GetService("ReplicatedStorage").Shared.Economy)

local NametagController = {}

local TAG_NAME = "HangarTag"
local AMBER = Color3.fromRGB(255, 205, 60)
local GHOST = Color3.fromRGB(170, 230, 255)
local BEST = Color3.fromRGB(255, 140, 90)

local formatNumber = Economy.FormatNumber

local function makeLine(name: string, order: number, color: Color3, parent: Instance): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.LayoutOrder = order
	label.Size = UDim2.fromScale(1, 1 / 3)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.TextColor3 = color
	label.TextStrokeTransparency = 0.4
	label.Parent = parent
	return label
end

local function attach(player: Player, character: Model)
	local head = character:WaitForChild("Head", 10) :: BasePart?
	if not head or not character.Parent then
		return
	end
	local old = head:FindFirstChild(TAG_NAME)
	if old then
		old:Destroy()
	end
	local tag = Instance.new("BillboardGui")
	tag.Name = TAG_NAME
	tag.Size = UDim2.fromScale(5, 1.65)
	tag.StudsOffset = Vector3.new(0, 2.9, 0)
	tag.MaxDistance = 60
	tag.LightInfluence = 0
	-- Drawn over everything: ghosts' hats and auras stood in front of it.
	tag.AlwaysOnTop = true
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = tag
	local miles = makeLine("Miles", 1, AMBER, tag)
	local ghosts = makeLine("Ghosts", 2, GHOST, tag)
	local best = makeLine("Best", 3, BEST, tag)

	local function refresh()
		miles.Text = `✈ {formatNumber((player:GetAttribute("Miles") :: number?) or 0)} MILES`
		local saved = (player:GetAttribute("GhostsSaved") :: number?) or 0
		ghosts.Text = `👻 {formatNumber(saved)} {if saved == 1 then "GHOST" else "GHOSTS"} SAVED`
		local gate = (player:GetAttribute("BestGate") :: number?) or 0
		best.Text = if gate > 0 then `🚪 BEST: GATE {gate}` else "🚪 BEST: —"
		tag.Enabled = player:GetAttribute("RunId") == nil
		local lines = 3
		tag.Size = UDim2.fromScale(5, 0.55 * lines)
		for _, line in tag:GetChildren() do
			if line:IsA("TextLabel") then
				line.Size = UDim2.fromScale(1, 1 / lines)
			end
		end
	end
	local connections = {
		player:GetAttributeChangedSignal("Miles"):Connect(refresh),
		player:GetAttributeChangedSignal("GhostsSaved"):Connect(refresh),
		player:GetAttributeChangedSignal("BestGate"):Connect(refresh),
		player:GetAttributeChangedSignal("RunId"):Connect(refresh),
	}
	tag.Destroying:Connect(function()
		for _, connection in connections do
			connection:Disconnect()
		end
	end)
	refresh()
	tag.Parent = head
end

local function watch(player: Player)
	player.CharacterAdded:Connect(function(character: Model)
		attach(player, character)
	end)
	if player.Character then
		task.spawn(attach, player, player.Character)
	end
end

function NametagController.Start()
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
end

return NametagController
