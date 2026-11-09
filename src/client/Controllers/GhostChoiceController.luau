--!strict
-- The window for a full cell: every pad has a ghost and a machine is releasing another one. The
-- server sends the offer (Remotes/GhostChoice); the player picks the ghost that leaves (a pad, or
-- "New" for the new one) and the server checks the answer again.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Economy = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Economy") :: ModuleScript) :: any

local GhostChoiceController = {}

local SELECTED = Color3.fromRGB(255, 205, 60)
local IDLE = Color3.fromRGB(36, 38, 44)

local function describe(data: any): string
	local parts = { string.upper(data.rarity or "?") }
	if data.mutation and data.mutation ~= "None" then
		table.insert(parts, string.upper(data.mutation))
	end
	table.insert(parts, Economy.FormatRate(data.rate or 0))
	return table.concat(parts, " · ")
end

function GhostChoiceController.Start()
	local player = Players.LocalPlayer
	local gui = player:WaitForChild("PlayerGui"):WaitForChild("GhostChoiceHUD") :: ScreenGui
	local window = gui:WaitForChild("Window") :: Frame
	local list = window:WaitForChild("List") :: ScrollingFrame
	local template = list:WaitForChild("RowTemplate") :: TextButton
	local letGo = window:WaitForChild("LetGo") :: TextButton
	local cancel = window:WaitForChild("Cancel") :: TextButton
	-- While the window is open, the mouse is free even in first person (it would be locked to the centre).
	cancel.Modal = true
	local remote = (ReplicatedStorage:WaitForChild("Remotes") :: Folder):WaitForChild("GhostChoice") :: RemoteEvent

	local machine: string? = nil
	local selected: string? = nil
	local rows: { [string]: TextButton } = {}

	local function select(key: string?)
		selected = key
		for rowKey, row in rows do
			(row:FindFirstChild("Stroke") :: UIStroke).Color = if rowKey == key then SELECTED else IDLE
		end
		letGo.AutoButtonColor = key ~= nil
		letGo.BackgroundTransparency = if key then 0 else 0.6
	end

	local function close()
		gui.Enabled = false
		machine = nil
		for _, row in rows do
			row:Destroy()
		end
		rows = {}
		select(nil)
	end

	local function addRow(key: string, data: any, order: number, isNew: boolean)
		local row = template:Clone()
		row.Name = key
		row.LayoutOrder = order
		row.Visible = true
		local name = string.upper(data.type or "?")
		;(row:FindFirstChild("Name") :: TextLabel).Text = if isNew then `NEW · {name}` else name
		;(row:FindFirstChild("Details") :: TextLabel).Text = describe(data)
		row.Activated:Connect(function()
			select(key)
		end)
		row.Parent = list
		rows[key] = row
	end

	remote.OnClientEvent:Connect(function(offer: any)
		close()
		machine = offer.Machine
		addRow("New", offer.New, 0, true)
		-- Weakest first: the usual pick is at the top.
		local pads = {}
		for pad, data in offer.Ghosts do
			table.insert(pads, { pad = pad, data = data })
		end
		table.sort(pads, function(a, b)
			return (a.data.rate or 0) < (b.data.rate or 0)
		end)
		for i, entry in pads do
			addRow(entry.pad, entry.data, i, false)
		end
		select(nil)
		gui.Enabled = true
	end)

	letGo.Activated:Connect(function()
		if machine and selected then
			remote:FireServer(machine, selected)
			close()
		end
	end)
	cancel.Activated:Connect(close)
	-- Leaving the hangar closes it; the ghost waits in its machine.
	player:GetAttributeChangedSignal("RunId"):Connect(close)
end

return GhostChoiceController
