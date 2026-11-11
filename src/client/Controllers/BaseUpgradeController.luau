--!strict
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Config = require(RS.Shared.Config) :: any
local WindowUtil = require(script.Parent.WindowUtil)
local Controller = {}

function Controller.Start()
	local player = Players.LocalPlayer
	local gui = Instance.new("ScreenGui")
	gui.Name, gui.ResetOnSpawn, gui.Enabled = "BaseUpgradeHUD", false, false
	local window = Instance.new("Frame")
	window.Name, window.Parent = "Window", gui
	gui.Parent = player:WaitForChild("PlayerGui")
	local remote = RS.Remotes.BuyUpgrade
	local view = require(script.Parent.MilesDeskView).New(gui, Config.Cell.Upgrades, function(id: string)
		remote:FireServer(id)
	end, "Base Upgrades")
	local cells = workspace:WaitForChild("Hangar"):WaitForChild("Cells")
	local prompts: {[ProximityPrompt]: Model} = {}
	local function ownCell(): Model?
		local index = player:GetAttribute("CellIndex")
		return if index then cells:FindFirstChild(`Cell_{index}`) :: Model? else nil
	end
	local function close() gui.Enabled = false end
	local function refresh() view.Update(player) end
	view.Close.Activated:Connect(close)
	local function refreshPrompts()
		local mine = ownCell()
		for prompt, cell in prompts do
			prompt.Enabled = cell == mine and cell:GetAttribute("OwnerUserId") == player.UserId and player:GetAttribute("RunId") == nil
		end
	end
	local function watch(node: Instance)
		if not node:IsA("ProximityPrompt") or node.Name ~= "BaseUpgradePrompt" or prompts[node] then return end
		local station = node:FindFirstAncestor("UpgradeStation")
		local cell = station and station.Parent :: Model?
		if not cell then return end
		prompts[node] = cell
		cell:GetAttributeChangedSignal("OwnerUserId"):Connect(refreshPrompts)
		node.Triggered:Connect(function()
			if cell ~= ownCell() or cell:GetAttribute("OwnerUserId") ~= player.UserId or player:GetAttribute("RunId") ~= nil then return end
			WindowUtil.CloseOthers(gui.Name)
			refresh()
			view.List.CanvasPosition = Vector2.zero
			gui.Enabled = true
		end)
		refreshPrompts()
	end
	cells.DescendantAdded:Connect(watch)
	for _, node in cells:GetDescendants() do watch(node) end
	player:GetAttributeChangedSignal("CellIndex"):Connect(function() close() refreshPrompts() end)
	player:GetAttributeChangedSignal("RunId"):Connect(function() close() refreshPrompts() end)
	player:GetAttributeChangedSignal("Miles"):Connect(refresh)
	for _, product in Config.Cell.Upgrades do
		player:GetAttributeChangedSignal(`Upgrade_{product.Id}`):Connect(refresh)
	end
	RS.Remotes.Feedback.OnClientEvent:Connect(function(kind: string, payload: any)
		if type(payload) ~= "table" then return end
		local card = view.Cards[payload.id]
		if card and (kind == "Purchase" or kind == "PurchaseFailed") then
			local color = card.BackgroundColor3
			card.BackgroundColor3 = if kind == "Purchase" then Color3.fromRGB(120, 230, 140) else Color3.fromRGB(220, 70, 60)
			TweenService:Create(card, TweenInfo.new(0.6), {BackgroundColor3 = color}):Play()
		end
	end)
	task.spawn(function()
		while gui.Parent do
			task.wait(0.3)
			if gui.Enabled then
				local cell = ownCell()
				local station = cell and cell:FindFirstChild("UpgradeStation") :: Model?
				local screen = station and station.PrimaryPart
				local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
				local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
				if not screen or not root or not humanoid or humanoid.Health <= 0
					or not cell or cell:GetAttribute("OwnerUserId") ~= player.UserId
					or (root.Position - screen.Position).Magnitude > Config.Shop.BaseMaxDistance then close() end
			end
		end
	end)
	refresh()
end
return Controller
