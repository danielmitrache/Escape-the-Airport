--!strict
-- The buyer uses exactly the collection's scrollable portrait rows, including stored ghosts.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.Config).Sell
local Economy = require(ReplicatedStorage.Shared.Economy)
local View = require(script.Parent.GhostListView) :: any
local GhostBuyerController = {}
local player: Player
local gui: ScreenGui
local view: any
local confirmKey: string? = nil
local confirmUntil = 0

local function counter(): BasePart?
    local hangar = workspace:FindFirstChild("Hangar")
    local buyer = hangar and hangar:FindFirstChild("GhostBuyer") :: Model?
    return buyer and buyer.PrimaryPart
end

local function refresh()
    if os.clock() > confirmUntil then confirmKey = nil end
    local entries = View.Read()
    view.Update(entries, if #entries > 0 then `{#entries} GHOSTS / IN YOUR SPACE AND STORAGE / TAP SELL TWICE TO CONFIRM` else "NO GHOSTS TO SELL / HATCH A SUITCASE FIRST", function(entry)
        local sure = confirmKey == entry.key
        return `{if sure then "CONFIRM SALE" else "SELL GHOST"}\n{Economy.FormatNumber(Economy.GhostPrice(entry.data))} MILES`, sure
    end)
end

function GhostBuyerController.Start()
    player = Players.LocalPlayer
    gui = player:WaitForChild("PlayerGui"):WaitForChild("GhostBuyerHUD") :: ScreenGui
    gui.Enabled = false
    view = View.New(gui, "GHOST BUYER", function(entry)
        if confirmKey == entry.key and os.clock() <= confirmUntil then
            confirmKey = nil
            (ReplicatedStorage.Remotes.SellGhost :: RemoteEvent):FireServer(entry.key)
        else
            confirmKey = entry.key
            confirmUntil = os.clock() + Config.ConfirmSeconds
        end
        refresh()
    end)
    view.Face.Close.Activated:Connect(function() view.Open(false) confirmKey = nil end)
    task.spawn(function()
        local prompt = workspace:WaitForChild("Hangar"):WaitForChild("GhostBuyer"):WaitForChild("Counter"):WaitForChild("GhostBuyerPrompt") :: ProximityPrompt
        prompt.Triggered:Connect(function()
            for _, name in {"GhostsHUD", "InventoryHUD", "ItemShopHUD"} do
                local other = player.PlayerGui:FindFirstChild(name) :: ScreenGui?
                if other then other.Enabled = false end
            end
            confirmKey = nil
            refresh()
            view.Open(true)
        end)
    end)
    task.spawn(function()
        while true do
            task.wait(0.3)
            if gui.Enabled then
                local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
                local desk = counter()
                if not root or not desk or (root.Position - desk.Position).Magnitude > Config.BuyerMaxDistance or player:GetAttribute("RunId") ~= nil then
                    view.Open(false)
                    confirmKey = nil
                else refresh() end
            end
        end
    end)
end
return GhostBuyerController
