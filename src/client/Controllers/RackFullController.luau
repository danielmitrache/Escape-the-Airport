--!strict
-- The RACK FULL window. Coming back with more suitcases than the rack holds, the extras wait on the
-- server; it sends every suitcase, on the rack and waiting (Remotes/RackChoice), and this window has
-- the player sell enough of them, old or new, for the rest to fit. Once they fit the server sends nil
-- and the window closes. It only opens in the hangar, and cannot be closed while a choice is due.
--
-- Built like YOUR GHOSTS (CollectionView): one scrolling list, the suitcases just brought home first,
-- then the rack cheapest first, each row a portrait of the real suitcase with its own SELL, and one
-- big SELL CHEAPEST at the bottom.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AllConfig = require(Shared:WaitForChild("Config") :: ModuleScript) :: any
local Economy = require(Shared:WaitForChild("Economy") :: ModuleScript) :: any
local Art = require(Shared:WaitForChild("UIAssets") :: ModuleScript) :: any
local Feedback = require(script.Parent:WaitForChild("FeedbackController") :: ModuleScript) :: any
local V = require(script.Parent.ShopVisuals) :: any
local M = require(script.Parent.MenuVisuals) :: any
local Style = require(script.Parent.UIStyle) :: any

local GOLD = Color3.fromRGB(255, 205, 60)
local SOFT = Color3.fromRGB(190, 192, 200)
local RED = Color3.fromRGB(255, 80, 96)
local ROW_H = 118

local RackFullController = {}

local player: Player
local gui: ScreenGui
local remote: RemoteEvent
-- The latest view from the server (nil: nothing waiting).
local offer: any = nil
-- A tap waits for the server's answer before the next one counts.
local busy = false

-- The real suitcase, still, in a portrait (ReplicatedStorage.SuitcasePreviews).
local function portrait(view: ViewportFrame, rarity: string)
	for _, old in view:GetChildren() do old:Destroy() end
	local folder = ReplicatedStorage:FindFirstChild("SuitcasePreviews")
	local source = folder and folder:FindFirstChild(rarity)
	if not source or not source:IsA("Model") then return end
	local model = source:Clone()
	for _, node in model:GetDescendants() do
		if node:IsA("Script") or node:IsA("LocalScript") or node:IsA("ProximityPrompt") or node:IsA("BillboardGui") then
			node:Destroy()
		elseif node:IsA("BasePart") then
			node.Anchored = true
		end
	end
	local world = Instance.new("WorldModel")
	world.Parent = view
	model:PivotTo(CFrame.Angles(0, math.rad(-28), 0))
	model.Parent = world
	local box, size = model:GetBoundingBox()
	local reach = math.max(size.X, size.Y, size.Z)
	local camera = Instance.new("Camera")
	camera.FieldOfView = 30
	camera.CFrame = CFrame.lookAt(box.Position + Vector3.new(0, reach * 0.3, reach * 2.4), box.Position)
	camera.Parent = view
	view.CurrentCamera = camera
end

local list: ScrollingFrame
local fitScale: UIScale
local counter: any
local subtitle: TextLabel
local newHeader: TextLabel
local rackHeader: TextLabel
local cheapest: any
local rows: { [string]: any } = {}

local function fit()
	local size = gui.AbsoluteSize
	if size.X <= 0 or size.Y <= 0 then return end
	local window = gui:FindFirstChild("Window") :: Frame
	local width = if size.X < size.Y then 620 else 720
	local scale = math.min(1, math.max(1, size.X - 20) / width, math.max(1, size.Y - 24) / 520)
	fitScale.Scale = scale
	window.Size = UDim2.fromOffset(width, math.min(if size.X < size.Y then math.huge else 760, math.max(520, (size.Y - 24) / scale)))
end

local function ask(action: string, key: string?)
	if busy or not offer then return end
	busy = true
	remote:FireServer(action, key)
	-- Never stuck if an answer is lost.
	task.delay(2, function() busy = false end)
end

local function makeRow(key: string): any
	local card = V.Frame(list, `Case_{key}`, UDim2.new(1, 0, 0, ROW_H), UDim2.new(), M.Ink, 3)
	V.Corner(card, 18)
	local outline = V.Stroke(card, Color3.fromRGB(70, 74, 86), 3)
	local view = Instance.new("ViewportFrame")
	view.Name, view.Position, view.Size = "Portrait", UDim2.fromOffset(8, 8), UDim2.fromOffset(ROW_H - 16, ROW_H - 16)
	view.BackgroundTransparency, view.Ambient, view.LightColor, view.LightDirection = 1, Color3.fromRGB(215, 215, 225), Color3.new(1, 1, 1), Vector3.new(-0.5, -1, -0.7)
	view.ZIndex = 4
	view.Parent = card
	local rarity = V.Text(card, "Rarity", "", UDim2.new(1, -300, 0, 40), UDim2.fromOffset(ROW_H + 8, 16), 32, nil, true)
	local tag = V.Text(card, "Tag", "", UDim2.new(1, -300, 0, 26), UDim2.fromOffset(ROW_H + 8, 62), 20, SOFT, true)
	local sell = M.Action(card, "Sell", "SELL", M.Green, UDim2.fromOffset(170, 74), UDim2.new(1, -182, 0.5, -37), 26)
	local cap = Instance.new("UITextSizeConstraint")
	cap.MaxTextSize, cap.Parent = 28, sell.Price
	local row = { Card = card, Outline = outline, Portrait = view, Rarity = rarity, Tag = tag, Sell = sell, Key = key, Pictured = nil :: string? }
	sell.Root.Activated:Connect(function() ask("Sell", row.Key) end)
	return row
end

local function render()
	-- The suitcases just brought home first; the rack after them, cheapest first.
	local rack = table.clone(offer.Rack)
	table.sort(rack, function(a, b)
		if (a.Price or 0) ~= (b.Price or 0) then return (a.Price or 0) < (b.Price or 0) end
		return a.Key < b.Key
	end)
	local total = #offer.New + #rack
	local capacity = offer.Capacity or 6
	local extra = math.max(0, total - capacity)
	M.SetProgress(counter, math.min(1, total / math.max(1, capacity)), `{total}/{capacity}`)
	counter.Fill.BackgroundColor3 = RED
	subtitle.Text = if extra == 1 then "Sell 1 suitcase to make room" else `Sell {extra} suitcases to make room`
	newHeader.Text, newHeader.TextColor3 = `JUST BROUGHT HOME  {#offer.New}`, GOLD
	rackHeader.Text, rackHeader.TextColor3 = `ON YOUR RACK  {#rack}`, SOFT
	rackHeader.Visible = #rack > 0
	newHeader.LayoutOrder, rackHeader.LayoutOrder = 0, #offer.New + 1
	local keep = {}
	local lowest: any = nil
	local function draw(entry: any, order: number, isNew: boolean)
		keep[entry.Key] = true
		local row = rows[entry.Key] or makeRow(entry.Key)
		rows[entry.Key] = row
		row.Card.LayoutOrder = order
		local rarity = entry.Rarity or "Common"
		local color = Feedback.GetRarityColor(rarity)
		Style.Portrait(row.Portrait, color)
		if row.Pictured ~= rarity then
			portrait(row.Portrait, rarity)
			row.Pictured = rarity
		end
		row.Outline.Color = if isNew then GOLD else Color3.fromRGB(70, 74, 86)
		row.Rarity.Text, row.Rarity.TextColor3 = string.upper(rarity), color:Lerp(Color3.new(1, 1, 1), 0.15)
		local gate = tonumber(entry.Gate)
		row.Tag.Text = (if isNew then "★ NEW" else "ON RACK") .. (if gate then ` · GATE {gate}` else "")
		row.Tag.TextColor3 = if isNew then GOLD else SOFT
		row.Sell.Price.Text = `SELL {Economy.FormatCash(entry.Price or 0)}`
		if not lowest or (entry.Price or 0) < (lowest.Price or 0) then lowest = entry end
	end
	for k, entry in offer.New do draw(entry, k, true) end
	for k, entry in rack do draw(entry, #offer.New + 1 + k, false) end
	for key, row in rows do
		if not keep[key] then row.Card:Destroy(); rows[key] = nil end
	end
	cheapest.Price.Text = if lowest then `SELL CHEAPEST · {Economy.FormatCash(lowest.Price or 0)}` else "SELL CHEAPEST"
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
		local target = fitScale.Scale
		fitScale.Scale = target * 0.9
		TweenService:Create(fitScale, TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = target }):Play()
		list.CanvasPosition = Vector2.zero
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

local function build()
	-- The old StarterGui layout is replaced by this one (the ScreenGui keeps its name for the others).
	for _, child in gui:GetChildren() do child:Destroy() end
	gui.DisplayOrder, gui.ResetOnSpawn, gui.ZIndexBehavior = 30, false, Enum.ZIndexBehavior.Sibling
	local dim = Instance.new("Frame")
	dim.Name, dim.Size, dim.BackgroundColor3, dim.BackgroundTransparency, dim.BorderSizePixel = "Backdrop", UDim2.fromScale(1, 1), Color3.fromRGB(8, 12, 22), 0.4, 0
	dim.Active = true
	dim.Parent = gui
	local window = V.Frame(gui, "Window", UDim2.fromOffset(720, 760), UDim2.fromScale(0.5, 0.5), M.Ink)
	window.AnchorPoint = Vector2.new(0.5, 0.5)
	local header = M.Header(gui, window, "RACK FULL", M.Gold, Art.Inventory)
	-- Nothing to close: a choice is due.
	header.Close.Visible = false
	counter = M.Progress(header.Header, "Capacity", RED, UDim2.fromOffset(170, 54), UDim2.new(1, -186, 0, 15))
	subtitle = V.Text(window, "Subtitle", "", UDim2.new(1, -36, 0, 36), UDim2.fromOffset(18, 96), 28, Color3.new(1, 1, 1))
	list = Instance.new("ScrollingFrame")
	list.Name, list.Size, list.Position = "CaseList", UDim2.new(1, -28, 1, -246), UDim2.fromOffset(14, 138)
	list.BackgroundTransparency, list.BorderSizePixel, list.ScrollBarThickness = 1, 0, 7
	list.ScrollBarImageColor3, list.ScrollingDirection = Color3.fromRGB(159, 165, 175), Enum.ScrollingDirection.Y
	list.AutomaticCanvasSize, list.CanvasSize, list.ZIndex, list.Parent = Enum.AutomaticSize.Y, UDim2.new(), 3, window
	local padding = Instance.new("UIPadding")
	padding.PaddingLeft, padding.PaddingRight, padding.PaddingTop, padding.PaddingBottom = UDim.new(0, 9), UDim.new(0, 18), UDim.new(0, 4), UDim.new(0, 12)
	padding.Parent = list
	local layout = Instance.new("UIListLayout")
	layout.SortOrder, layout.Padding, layout.Parent = Enum.SortOrder.LayoutOrder, UDim.new(0, 12), list
	newHeader = V.Text(list, "NewHeader", "", UDim2.new(1, 0, 0, 34), UDim2.new(), 26, nil, true)
	rackHeader = V.Text(list, "RackHeader", "", UDim2.new(1, 0, 0, 34), UDim2.new(), 26, nil, true)
	cheapest = M.Action(window, "Cheapest", "SELL CHEAPEST", M.Gold, UDim2.new(1, -40, 0, 82), UDim2.new(0, 20, 1, -98), 36)
	local cap = Instance.new("UITextSizeConstraint")
	cap.MaxTextSize, cap.Parent = 38, cheapest.Price
	-- While the window is open, the mouse is free even in first person.
	cheapest.Root.Modal = true
	cheapest.Root.Activated:Connect(function() ask("Cheapest") end)
	fitScale = Instance.new("UIScale")
	fitScale.Name, fitScale.Parent = "FitScale", window
	M.Animate(gui, list)
end

function RackFullController.Start()
	player = Players.LocalPlayer
	gui = player:WaitForChild("PlayerGui"):WaitForChild("RackFullHUD") :: ScreenGui
	gui.Enabled = false
	remote = (ReplicatedStorage:WaitForChild("Remotes") :: Folder):WaitForChild("RackChoice") :: RemoteEvent
	build()
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	remote.OnClientEvent:Connect(onOffer)
	player:GetAttributeChangedSignal("RunId"):Connect(show)
	-- Anything still waiting from before this client was ready.
	remote:FireServer("Sync")
end

return RackFullController
