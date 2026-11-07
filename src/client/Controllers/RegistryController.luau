--!strict
-- The Lost & Found Registry: a catalogue card for every ghost type (LF-001...), in rarity order.
-- Until the player owns one, a card shows only a silhouette and [DATA EXPUNGED]; after, the name,
-- how many came out of suitcases and how many eras, mutations and destinations were found.
-- The server keeps the registry in the player's profile and publishes it as JSON on the Registry
-- attribute. Opens with L or the button, in the hangar only.

local ContextActionService = game:GetService("ContextActionService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AllConfig = require(Shared:WaitForChild("Config") :: ModuleScript) :: any
local RunUtil = require(Shared:WaitForChild("RunUtil") :: ModuleScript) :: any

local ACTION = "ToggleRegistry"
local UNKNOWN = Color3.fromRGB(70, 70, 76)

type Entry = { code: string, name: string, rarity: string, color: Color3, rarityColor: Color3 }

local RegistryController = {}

local player: Player
local window: Frame
local entries: { Entry } = {}
local cards: { [string]: Frame } = {}

local function countKeys(t: any): number
	local n = 0
	for _ in t or {} do
		n += 1
	end
	return n
end

local function buildEntries()
	local index = 0
	for _, rarity in AllConfig.Suitcases.Rarities do
		for _, ghost in AllConfig.Ghosts.Types[rarity.Name] or {} do
			index += 1
			table.insert(entries, {
				code = string.format("LF-%03d", index),
				name = ghost.Name,
				rarity = rarity.Name,
				color = ghost.Color,
				rarityColor = rarity.Color,
			})
		end
	end
end

local function refresh()
	local ok, registry = pcall(HttpService.JSONDecode, HttpService, (player:GetAttribute("Registry") :: string?) or "{}")
	if not ok or type(registry) ~= "table" then
		registry = {}
	end
	local found = 0
	for _, entry in entries do
		local card = cards[entry.name]
		local data = registry[entry.name]
		local stroke = card:FindFirstChild("Stroke") :: UIStroke
		local silhouette = card:FindFirstChild("Silhouette") :: TextLabel
		local nameLabel = card:FindFirstChild("Name") :: TextLabel
		local rarityLabel = card:FindFirstChild("Rarity") :: TextLabel
		local details = card:FindFirstChild("Details") :: TextLabel
		rarityLabel.Text = string.upper(entry.rarity)
		rarityLabel.TextColor3 = entry.rarityColor
		if data then
			found += 1
			stroke.Color = entry.rarityColor
			silhouette.Text = "●"
			silhouette.TextColor3 = entry.color
			nameLabel.Text = string.upper(entry.name)
			local eras = countKeys(data.Eras)
			local mutations = countKeys(data.Mutations)
			local destinations = countKeys(data.Destinations)
			details.Text = `×{data.Count or 0} · ERAS {eras}/{#AllConfig.Ghosts.Eras}\nMUT {mutations} · DEST {destinations}`
		else
			stroke.Color = UNKNOWN
			silhouette.Text = "?"
			silhouette.TextColor3 = UNKNOWN
			nameLabel.Text = "[DATA EXPUNGED]"
			details.Text = ""
		end
	end
	local progress = window:FindFirstChild("Progress") :: TextLabel
	progress.Text = `{found}/{#entries} FOUND`
end

local function setOpen(open: boolean)
	window.Visible = open
	if open then
		refresh()
	end
end

function RegistryController.Start()
	player = Players.LocalPlayer
	local gui = (player:WaitForChild("PlayerGui") :: PlayerGui):WaitForChild("RegistryHUD") :: ScreenGui
	window = gui:WaitForChild("Window") :: Frame
	local grid = window:WaitForChild("Grid")
	local template = grid:WaitForChild("CardTemplate") :: Frame
	buildEntries()
	for i, entry in entries do
		local card = template:Clone()
		card.Name = entry.code
		card.LayoutOrder = i
		card.Visible = true
		;(card:FindFirstChild("Code") :: TextLabel).Text = entry.code
		card.Parent = grid
		cards[entry.name] = card
	end

	local button = gui:WaitForChild("OpenButton") :: TextButton
	button.Activated:Connect(function()
		setOpen(not window.Visible)
	end)
	local close = window:WaitForChild("Close") :: TextButton
	-- While the window is open, the mouse is free even in first person (it would be locked to the centre).
	close.Modal = true
	close.Activated:Connect(function()
		setOpen(false)
	end)
	ContextActionService:BindAction(ACTION, function(_, state: Enum.UserInputState)
		if state == Enum.UserInputState.Begin and RunUtil.GetMyRunId() == nil then
			setOpen(not window.Visible)
		end
		return Enum.ContextActionResult.Pass
	end, false, Enum.KeyCode.L)

	-- A hangar thing: hidden in the terminal.
	RunUtil.WatchMyRun(function(run: Instance?)
		gui.Enabled = run == nil
		if run then
			window.Visible = false
		end
	end)
	player:GetAttributeChangedSignal("Registry"):Connect(function()
		if window.Visible then
			refresh()
		end
	end)
	refresh()
end

return RegistryController
