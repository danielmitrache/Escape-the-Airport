--!strict
-- Carried pizza: G (or a button on touch screens) eats one, the HUD shows how many are left, and
-- Take prompts hide while the player cannot carry more. The server owns PizzaCount and validates.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TouchButtons = require(script.Parent:WaitForChild("TouchButtons") :: ModuleScript) :: any
local Config = (require(Shared:WaitForChild("Config") :: ModuleScript) :: any).Pizza

local ACTION = "EatPizza"
local TAKE_PROMPT_NAME = "TakePrompt"

local PizzaController = {}

local player: Player
local label: TextLabel
local eatButton: TextButton? = nil
local takePrompts: { [ProximityPrompt]: boolean } = {}

local function getCount(): number
	return (player:GetAttribute("PizzaCount") :: number?) or 0
end

local function refresh()
	local count = getCount()
	label.Visible = count > 0
	label.Text = `PIZZA x{count}  [G]`
	-- The touch button is dim with nothing to eat.
	if eatButton then
		eatButton.TextTransparency = if count > 0 then 0 else 0.6
		eatButton.Text = if count > 0 then `Eat ({count})` else "Eat"
	end
	local full = count >= Config.MaxCarried
	for prompt in takePrompts do
		prompt.Enabled = not full
	end
end

local function watchPrompt(instance: Instance)
	if instance:IsA("ProximityPrompt") and instance.Name == TAKE_PROMPT_NAME then
		takePrompts[instance] = true
		instance.Enabled = getCount() < Config.MaxCarried
		instance.Destroying:Connect(function()
			takePrompts[instance] = nil
		end)
	end
end

local function watchPrompts(folder: Instance)
	folder.DescendantAdded:Connect(watchPrompt)
	for _, descendant in folder:GetDescendants() do
		watchPrompt(descendant)
	end
end

function PizzaController.Start()
	player = Players.LocalPlayer
	local remote = (ReplicatedStorage:WaitForChild("Remotes") :: Folder):WaitForChild("EatPizza") :: RemoteEvent
	label = (player:WaitForChild("PlayerGui") :: PlayerGui):WaitForChild("PizzaHUD"):WaitForChild("Label") :: TextLabel

	local function eat()
		if getCount() > 0 then
			remote:FireServer()
		end
	end
	ContextActionService:BindAction(ACTION, function(_, state: Enum.UserInputState)
		if state == Enum.UserInputState.Begin then
			eat()
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.KeyCode.G)
	eatButton = TouchButtons.Add("Eat", 2, eat)
	refresh()

	-- Every run's rooms and wings.
	watchPrompts(workspace:WaitForChild("Runs"))
	player:GetAttributeChangedSignal("PizzaCount"):Connect(refresh)
	refresh()
end

return PizzaController
