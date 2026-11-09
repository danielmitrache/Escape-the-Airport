--!strict
-- The RACK FULL window (StarterGui/RackFullHUD, built by ui/build_ui.py with the roblox-ui skill).
-- Coming back with more suitcases than the rack holds, the extras wait on the server; it sends
-- every suitcase, on the rack and waiting (Remotes/RackChoice), and this window has the player sell
-- enough of them, old or new, for the rest to fit. Once they fit the server sends nil and the
-- window closes. It only opens in the hangar, and cannot be closed while a choice is due.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AllConfig = require(Shared:WaitForChild("Config") :: ModuleScript) :: any
local Economy = require(Shared:WaitForChild("Economy") :: ModuleScript) :: any
local Feedback = require(script.Parent:WaitForChild("FeedbackController") :: ModuleScript) :: any

-- Ten a page: up to 10 rack spots and 5 carried home make 15.
local CARDS = 10
local REF_SIZE = Vector2.new(1280, 720)
local GOLD = Color3.fromRGB(255, 190, 80)
local SOFT = Color3.fromRGB(180, 180, 170)
local CARD_STROKE = Color3.fromRGB(5, 7, 11)

local RackFullController = {}

local player: Player
local gui: ScreenGui
local face: Frame
local remote: RemoteEvent
-- The latest view from the server (nil: nothing waiting), and the key each card stands for.
local offer: any = nil
local cardKeys: { [number]: string } = {}
-- A tap waits for the server's answer before the next one counts.
local busy = false
local pageIndex = 1

local function fit()
	local canvas = gui:FindFirstChild("CanvasFrame") :: Frame
	local scale = canvas:FindFirstChildOfClass("UIScale") :: UIScale
	local size = gui.AbsoluteSize
	if size.X > 0 and size.Y > 0 then
		scale.Scale = math.min(size.X / REF_SIZE.X, size.Y / REF_SIZE.Y)
	end
end

local function setText(card: Instance, name: string, text: string, color: Color3?)
	local label = card:FindFirstChild(name, true) :: TextLabel?
	if label then
		label.Text = text
		if color then
			label.TextColor3 = color
		end
	end
end

local function getButton(card: Instance): (TextButton, TextLabel)
	local button = card:FindFirstChild("Sell", true) :: TextButton
	return button, (button:FindFirstChild("Face") :: Frame):FindFirstChild("Text", true) :: TextLabel
end

local function render()
	local cards = face:FindFirstChild("Cards") :: Frame
	-- The new ones first: they are what the player just brought home.
	local entries = {}
	for _, entry in offer.New do
		table.insert(entries, { entry = entry, isNew = true })
	end
	for _, entry in offer.Rack do
		table.insert(entries, { entry = entry, isNew = false })
	end
	local pages = math.max(1, math.ceil(#entries / CARDS))
	pageIndex = math.clamp(pageIndex, 1, pages)
	;(face:FindFirstChild("Prev") :: GuiButton).Visible = pageIndex > 1
	;(face:FindFirstChild("Next") :: GuiButton).Visible = pageIndex < pages
	for k = 1, CARDS do
		local card = cards:FindFirstChild(`Case{k}`) :: Frame
		local item = entries[(pageIndex - 1) * CARDS + k]
		card.Visible = item ~= nil
		cardKeys[k] = if item then item.entry.Key else nil
		if item then
			local entry = item.entry
			local color = Feedback.GetRarityColor(entry.Rarity or "Common")
			setText(card, "Rarity", string.upper(entry.Rarity or "?"), color)
			setText(card, "Tag", if item.isNew then "★ NEW" else "ON RACK", if item.isNew then GOLD else SOFT)
			local _, text = getButton(card)
			text.Text = `SELL ✈ {Economy.FormatNumber(entry.Price or 0)}`
			local stroke = (card:FindFirstChild("Face") :: Frame):FindFirstChild("Stroke") :: UIStroke?
			if stroke then
				stroke.Color = color:Lerp(CARD_STROKE, 0.35)
			end
		end
	end
	local extra = #entries - (offer.Capacity or 6)
	;(face:FindFirstChild("Summary") :: TextLabel).Text =
		`THE RACK HOLDS {offer.Capacity or 6} · SELL {extra} MORE AND THE REST GO ON THE RACK`
end

local function show()
	-- Only in the hangar: in a run (or its black screen) it waits.
	if not offer or player:GetAttribute("RunId") ~= nil then
		gui.Enabled = false
		return
	end
	fit()
	render()
	if not gui.Enabled then
		local window = (gui:FindFirstChild("CanvasFrame") :: Frame):FindFirstChild("Window") :: Frame
		local pop = window:FindFirstChildOfClass("UIScale") or Instance.new("UIScale")
		pop.Parent = window
		pop.Scale = 0.85
		TweenService:Create(pop, TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
		Feedback.PlaySound(AllConfig.Feedback.ReadySoundId, 0.6)
		gui.Enabled = true
	end
end

local function onOffer(newOffer: any)
	busy = false
	local wasOpen = gui.Enabled
	offer = if type(newOffer) == "table" and type(newOffer.New) == "table" and #newOffer.New > 0 then newOffer else nil
	if offer then
		show()
	else
		gui.Enabled = false
		if wasOpen then
			Feedback.Toast("RACK SORTED · the rest are on your rack", GOLD)
		end
	end
end

local function ask(action: string, key: string?)
	if busy or not offer then
		return
	end
	busy = true
	remote:FireServer(action, key)
	-- Never stuck if an answer is lost.
	task.delay(2, function()
		busy = false
	end)
end

function RackFullController.Start()
	player = Players.LocalPlayer
	gui = player:WaitForChild("PlayerGui"):WaitForChild("RackFullHUD") :: ScreenGui
	gui.Enabled = false
	face = gui:WaitForChild("CanvasFrame"):WaitForChild("Window"):WaitForChild("Face") :: Frame
	remote = (ReplicatedStorage:WaitForChild("Remotes") :: Folder):WaitForChild("RackChoice") :: RemoteEvent
	local cards = face:WaitForChild("Cards") :: Frame
	for k = 1, CARDS do
		local button = getButton(cards:WaitForChild(`Case{k}`))
		button.Activated:Connect(function()
			local key = cardKeys[k]
			if key then
				ask("Sell", key)
			end
		end)
	end
	;(face:WaitForChild("Prev") :: GuiButton).Activated:Connect(function()
		pageIndex -= 1
		if offer then
			render()
		end
	end)
	;(face:WaitForChild("Next") :: GuiButton).Activated:Connect(function()
		pageIndex += 1
		if offer then
			render()
		end
	end)
	local cheapest = face:WaitForChild("Cheapest") :: TextButton
	-- While the window is open, the mouse is free even in first person.
	cheapest.Modal = true
	cheapest.Activated:Connect(function()
		ask("Cheapest")
	end)
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	remote.OnClientEvent:Connect(onOffer)
	player:GetAttributeChangedSignal("RunId"):Connect(show)
	-- Anything still waiting from before this client was ready.
	remote:FireServer("Sync")
end

return RackFullController
