--!strict
local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config).Monetization
local Icons = require(Shared.UIAssets)
local Perks = require(Shared.Perks)
local RunUtil = require(Shared.RunUtil) :: any
local WindowUtil = require(script.Parent.WindowUtil) :: any
local HudButton = require(script.Parent.HudButton)
local ItemShopController = require(script.Parent.ItemShopController) :: any
local InventoryController = require(script.Parent.InventoryController) :: any
local IndexController = require(script.Parent.RegistryController) :: any
local BOOST_COLOR = Color3.fromRGB(120, 230, 140)
local HangarMenuController = {}

function HangarMenuController.Start()
    local player = Players.LocalPlayer
    local gui = Instance.new("ScreenGui")
    gui.Name = "HangarMenuHUD"
    gui.ResetOnSpawn = false
    gui.DisplayOrder = 10
    gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    gui.Parent = player:WaitForChild("PlayerGui")
    local index = HudButton.New(gui, "IndexButton", "INDEX", Icons.Index)
    local shop = HudButton.New(gui, "ShopButton", "SHOP", Icons.Shop)
    local inventory = HudButton.New(gui, "InventoryButton", "INVENTORY", Icons.Inventory)
    HudButton.Place(index, "Left", 1)
    HudButton.Place(shop, "Left", 2)
    HudButton.Place(inventory, "Left", 3)
    local function toggleIndex() IndexController.SetOpen(not IndexController.IsOpen()) end
    local function toggleShop() ItemShopController.SetOpen(not ItemShopController.IsOpen()) end
    local function toggleInventory() InventoryController.SetOpen(not InventoryController.IsOpen()) end
    index.Activated:Connect(toggleIndex)
    shop.Activated:Connect(toggleShop)
    inventory.Activated:Connect(toggleInventory)
    ContextActionService:BindAction("ToggleItemShop", function(_, state)
        if state == Enum.UserInputState.Begin and RunUtil.GetMyRunId() == nil then toggleShop() end
        return Enum.ContextActionResult.Pass
    end, false, Enum.KeyCode.B)
    ContextActionService:BindAction("ToggleInventory", function(_, state)
        if state == Enum.UserInputState.Begin and RunUtil.GetMyRunId() == nil then toggleInventory() end
        return Enum.ContextActionResult.Pass
    end, false, Enum.KeyCode.I)
	-- Running boosts, one line each, under the buttons.
	local boosts = Instance.new("Frame")
	boosts.Name = "Boosts"
	boosts.BackgroundTransparency = 1
	boosts.Position = UDim2.fromOffset(16, inventory.Position.Y.Offset + inventory.AbsoluteSize.Y + 18)
	boosts.Size = UDim2.fromOffset(240, 100)
	boosts.Parent = gui
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 2)
	layout.Parent = boosts
	local lines: { [string]: TextLabel } = {}
	local order = 0
	for id, boost in Config.Boosts do
		order += 1
		local line = Instance.new("TextLabel")
		line.Name = id
		line.LayoutOrder = order
		line.Size = UDim2.new(1, 0, 0, 20)
		line.BackgroundTransparency = 1
		line.Font = Enum.Font.FredokaOne
		line.TextScaled = true
		line.TextXAlignment = Enum.TextXAlignment.Left
		line.TextColor3 = BOOST_COLOR
		line.TextStrokeTransparency = 0.3
		line.Visible = false
		line:SetAttribute("BoostName", boost.Name)
		line.Parent = boosts
		lines[id] = line
	end

	local function placeBoosts(inRun: boolean)
		-- In a run, the left column belongs to the run's HUD: the boosts go under the gate board.
		if inRun then
			boosts.AnchorPoint = Vector2.new(0.5, 0)
			boosts.Position = UDim2.new(0.5, 0, 0, 108)
			layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
		else
			boosts.AnchorPoint = Vector2.zero
			boosts.Position = UDim2.fromOffset(16, inventory.Position.Y.Offset + inventory.AbsoluteSize.Y + 18)
			layout.HorizontalAlignment = Enum.HorizontalAlignment.Left
		end
		for _, line in lines do
			line.TextXAlignment = if inRun then Enum.TextXAlignment.Center else Enum.TextXAlignment.Left
		end
	end

    gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
        task.defer(function() placeBoosts(RunUtil.GetMyRunId() ~= nil) end)
    end)
    RunUtil.WatchMyRun(function(run)
        index.Visible = run == nil
        shop.Visible = run == nil
        inventory.Visible = run == nil
        placeBoosts(run ~= nil)
    end)
    task.spawn(function()
        while true do
            for id, line in lines do
                local left = Perks.BoostLeft(player, id)
                line.Visible = left > 0
                if left > 0 then line.Text = `{line:GetAttribute("BoostName")} / {WindowUtil.FormatTime(left)}` end
            end
            task.wait(1)
        end
    end)
end
return HangarMenuController
