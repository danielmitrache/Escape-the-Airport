--!strict
-- Carried suitcases on the HUD, coloured by rarity, and no Take prompts while the player cannot
-- carry more. The server owns SuitcaseCount and CarriedSuitcases, and validates every pickup.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = (require(Shared:WaitForChild("Config") :: ModuleScript) :: any).Suitcases

local PROMPT_NAME = "TakeSuitcase"

local SuitcaseController = {}

local player: Player
local title: TextLabel
local items: { TextLabel } = {}
local prompts: { [ProximityPrompt]: boolean } = {}

local function getColor(name: string): Color3
	for _, rarity in Config.Rarities do
		if rarity.Name == name then
			return rarity.Color
		end
	end
	return Color3.new(1, 1, 1)
end

local function refresh()
	local count = (player:GetAttribute("SuitcaseCount") :: number?) or 0
	local names = string.split((player:GetAttribute("CarriedSuitcases") :: string?) or "", ",")
	title.Visible = count > 0
	title.Text = `SUITCASES {count}/{Config.MaxCarried}`
	for i, label in items do
		local name = names[i]
		local shown = i <= count and name ~= nil and name ~= ""
		label.Visible = shown
		if shown then
			label.Text = string.upper(name)
			label.TextColor3 = getColor(name)
		end
	end
	local full = count >= Config.MaxCarried
	for prompt in prompts do
		prompt.Enabled = not full
	end
end

local function watchPrompt(instance: Instance)
	if instance:IsA("ProximityPrompt") and instance.Name == PROMPT_NAME then
		prompts[instance] = true
		instance.Enabled = ((player:GetAttribute("SuitcaseCount") :: number?) or 0) < Config.MaxCarried
		instance.Destroying:Connect(function()
			prompts[instance] = nil
		end)
	end
end

function SuitcaseController.Start()
	player = Players.LocalPlayer
	local list = (player:WaitForChild("PlayerGui") :: PlayerGui):WaitForChild("SuitcaseHUD"):WaitForChild("List")
	title = list:WaitForChild("Title") :: TextLabel
	for i = 1, Config.MaxCarried do
		items[i] = list:WaitForChild(`Item{i}`) :: TextLabel
	end
	local runs = workspace:WaitForChild("Runs")
	runs.DescendantAdded:Connect(watchPrompt)
	for _, descendant in runs:GetDescendants() do
		watchPrompt(descendant)
	end
	player:GetAttributeChangedSignal("SuitcaseCount"):Connect(refresh)
	player:GetAttributeChangedSignal("CarriedSuitcases"):Connect(refresh)
	refresh()
end

return SuitcaseController
