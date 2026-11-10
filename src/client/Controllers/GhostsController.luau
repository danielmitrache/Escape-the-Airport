--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")
local ContextActionService = game:GetService("ContextActionService")
local RunUtil = require(ReplicatedStorage.Shared.RunUtil) :: any
local Perks = require(ReplicatedStorage.Shared.Perks) :: any
local View = require(script.Parent.GhostListView) :: any
local WindowUtil = require(script.Parent.WindowUtil) :: any
local HudButton = require(script.Parent.HudButton)
local Icons = require(ReplicatedStorage.Shared.UIAssets)
local GhostsController = {}
local player: Player
local gui: ScreenGui
local view: any
local replacing: string? = nil

local function refresh()
	local entries = View.Read()
	local active = 0
	local selected = false
	for _, entry in entries do
		if entry.active then active += 1 end
		if not entry.active and entry.key == replacing then selected = true end
	end
	if replacing and not selected then replacing = nil end
	local capacity = Perks.CellCapacity(player)
	local summary = if replacing then "SPACE FULL / CHOOSE A GHOST TO REPLACE / CLOSE TO CANCEL"
		else `{active}/{capacity} IN YOUR SPACE / {#entries - active} IN STORAGE / ONLY ACTIVE GHOSTS EARN MILES`
	if #entries == 0 then summary = "NO GHOSTS YET / HATCH A SUITCASE TO FIND YOUR FIRST GHOST" end
	if gui.AbsoluteSize.X < 800 and not replacing and #entries > 0 then
		summary = `{active}/{capacity} ACTIVE / {#entries - active} STORED`
	end
	view.Update(entries, summary, function(entry)
		return if entry.active then (if replacing then "REPLACE THIS" else "STORE GHOST") else "PLACE IN SPACE", false
	end)
end

function GhostsController.SetOpen(open: boolean)
	if open and RunUtil.GetMyRunId() ~= nil then return end
	if not gui then return end
	if open then
		WindowUtil.CloseOthers("GhostsHUD")
		refresh()
	else replacing = nil end
	view.Open(open)
end

function GhostsController.Start()
	player = Players.LocalPlayer
	gui = (StarterGui:WaitForChild("GhostBuyerHUD") :: ScreenGui):Clone()
	gui.Name = "GhostsHUD"
	gui.Enabled = false
	gui.Parent = player:WaitForChild("PlayerGui")
	gui:GetPropertyChangedSignal("Enabled"):Connect(function() if not gui.Enabled then replacing = nil end end)
	view = View.New(gui, "YOUR GHOSTS", function(entry)
		local remote = ReplicatedStorage.Remotes:WaitForChild("GhostInventory") :: RemoteEvent
		if entry.active then
			remote:FireServer(if replacing then "Equip" else "Store", replacing or entry.key, if replacing then entry.key else nil)
			replacing = nil
		else
			local active = 0
			for _, other in View.Read() do if other.active then active += 1 end end
			if active >= Perks.CellCapacity(player) then
				replacing = entry.key
				view.List.CanvasPosition = Vector2.zero
			else remote:FireServer("Equip", entry.key) end
		end
		refresh()
	end)
	view.Face.Close.Activated:Connect(function() GhostsController.SetOpen(false) end)
	view.Best.Activated:Connect(function()
		replacing = nil
		(ReplicatedStorage.Remotes:WaitForChild("GhostInventory") :: RemoteEvent):FireServer("EquipBest", "")
	end)
	player:GetAttributeChangedSignal("GhostInventory"):Connect(function() if gui.Enabled then refresh() end end)
	local menu = Instance.new("ScreenGui")
	menu.Name = "GhostsMenuHUD"
	menu.ResetOnSpawn = false
	menu.DisplayOrder = 10
	menu.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	menu.Parent = player.PlayerGui
	local button = HudButton.New(menu, "GhostsButton", "", Icons.Ghosts)
	HudButton.Place(button, "Right", 1)
	button.Activated:Connect(function() GhostsController.SetOpen(not gui.Enabled) end)
	ContextActionService:BindAction("ToggleGhosts", function(_, state)
		if state == Enum.UserInputState.Begin then GhostsController.SetOpen(not gui.Enabled) end
		return Enum.ContextActionResult.Pass
	end, false, Enum.KeyCode.G)
	RunUtil.WatchMyRun(function(run)
		button.Visible = run == nil
		if run then GhostsController.SetOpen(false) end
	end)
	task.spawn(function()
		while true do task.wait(0.5) if gui.Enabled then refresh() end end
	end)
	-- A ghost that came out with no room in the cell: storage opens on it.
	require(script.Parent.FeedbackController).OnGhostStored(function(id)
		GhostsController.SetOpen(true)
		task.wait(0.2)
		view.Highlight(id)
	end)
end
return GhostsController
