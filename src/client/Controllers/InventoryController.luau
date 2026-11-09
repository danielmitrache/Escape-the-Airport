--!strict
-- The INVENTORY (StarterGui/InventoryHUD, from ui/build_ui.py with the roblox-ui skill): gear and passes. Ghosts have their own collection.
-- Gear (Miles) goes into the run's slots or out of them; passes that act in a run
-- (Toggle in Config.Monetization) turn off and on; the rest are always on. Everything is asked of
-- the server through Remotes/Locker, which checks it and sets the attributes this reads back.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AllConfig = require(Shared:WaitForChild("Config") :: ModuleScript) :: any
local Perks = require(Shared:WaitForChild("Perks") :: ModuleScript) :: any
local RunUtil = require(Shared:WaitForChild("RunUtil") :: ModuleScript) :: any
local WindowUtil = require(script.Parent:WaitForChild("WindowUtil") :: ModuleScript) :: any

local CARDS = 6
local REFRESH_INTERVAL = 0.5
local ON = Color3.fromRGB(120, 230, 140)
local OFF = Color3.fromRGB(180, 180, 170)
local GOLD = Color3.fromRGB(255, 190, 80)

local InventoryController = {}

type Entry = { kind: string, data: any }

local player: Player
local gui: ScreenGui
local face: Frame
local pageIndex = 1
local shown: { [number]: Entry } = {}
local function split(name: string): { string }
	local value = (player:GetAttribute(name) :: string?) or ""
	return if value == "" then {} else string.split(value, ",")
end

-- Gear first (equipped before the rest), then passes.
local function list(): { Entry }
	local entries: { Entry } = {}
	local owned = split("Items")
	local loadout = split("Loadout")
	for _, item in AllConfig.Locker.Items do
		if table.find(owned, item.Id) then
			table.insert(entries, { kind = "Gear", data = item })
		end
	end
	table.sort(entries, function(a, b)
		local ea, eb = table.find(loadout, a.data.Id) ~= nil, table.find(loadout, b.data.Id) ~= nil
		if ea ~= eb then
			return ea
		end
		return a.data.Name < b.data.Name
	end)
	for _, pass in AllConfig.Monetization.Passes do
		if player:GetAttribute(`Pass_{pass.Id}`) == true then
			table.insert(entries, { kind = "Pass", data = pass })
		end
	end
	return entries
end

local function pageCount(entries: { Entry }): number
	return math.max(1, math.ceil(#entries / CARDS))
end

local function refresh()
	local entries = list()
	pageIndex = math.clamp(pageIndex, 1, pageCount(entries))
	local loadout = split("Loadout")
	local slots = Perks.LoadoutSlots(player)
	local cards = face:FindFirstChild("Cards") :: Frame
	for k = 1, CARDS do
		local card = cards:FindFirstChild(`Item{k}`) :: Frame
		local entry = entries[(pageIndex - 1) * CARDS + k]
		card.Visible = entry ~= nil
		shown[k] = entry
		if entry then
			local cardFace = WindowUtil.Face(card)
			local data = entry.data
			local button = cardFace:FindFirstChild("Toggle") :: GuiButton
			WindowUtil.SetText(cardFace, "Name", data.Name)
			if entry.kind == "Gear" then
				local equipped = table.find(loadout, data.Id) ~= nil
				WindowUtil.SetText(cardFace, "Kind", `GEAR · {data.Short or ""}`)
				WindowUtil.SetText(cardFace, "State", if equipped then "● EQUIPPED" else "○ IN THE LOCKER", if equipped then ON else OFF)
				if equipped then
					WindowUtil.SetButton(button, "UNEQUIP", WindowUtil.Colors.Grey)
				else
					WindowUtil.SetButton(button, if #loadout < slots then "EQUIP" else "SLOTS FULL", if #loadout < slots then WindowUtil.Colors.Green else WindowUtil.Colors.Grey)
				end
			elseif data.Toggle then
				local off = player:GetAttribute(`PassOff_{data.Id}`) == true
				WindowUtil.SetText(cardFace, "Kind", `PASS · {data.Short or ""}`)
				WindowUtil.SetText(cardFace, "State", if off then "○ OFF" else "● ON", if off then OFF else ON)
				WindowUtil.SetButton(button, if off then "TURN ON" else "TURN OFF", if off then WindowUtil.Colors.Green else WindowUtil.Colors.Grey)
			else
				WindowUtil.SetText(cardFace, "Kind", `PASS · {data.Short or ""}`)
				WindowUtil.SetText(cardFace, "State", "★ ALWAYS ON", GOLD)
				WindowUtil.SetButton(button, "", nil, false)
			end
		end
	end
	local summary = if #entries == 0
		then "NOTHING YET · YOUR OWNED GEAR AND PASSES APPEAR HERE"
		else `GEAR SLOTS {#loadout}/{slots} · TURN ANYTHING ON OR OFF BEFORE A RUN`
	WindowUtil.SetText(face, "Summary", summary)
	WindowUtil.SetText(face, "Page", `PAGE {pageIndex}/{pageCount(entries)} · {#entries} ITEM{if #entries == 1 then "" else "S"}`)
	;(face:FindFirstChild("Prev") :: GuiButton).Visible = pageIndex > 1
	;(face:FindFirstChild("Next") :: GuiButton).Visible = pageIndex < pageCount(entries)
end

local function toggle(k: number)
	local entry = shown[k]
	if not entry then
		return
	end
	local remote = (ReplicatedStorage:WaitForChild("Remotes") :: Folder):WaitForChild("Locker") :: RemoteEvent
	local id = entry.data.Id
	if entry.kind == "Gear" then
		local equipped = table.find(split("Loadout"), id) ~= nil
		remote:FireServer(if equipped then "Unequip" else "Equip", id)
	elseif entry.data.Toggle then
		remote:FireServer("Toggle", id)
	end
end

function InventoryController.SetOpen(open: boolean)
	if open and RunUtil.GetMyRunId() ~= nil then
		return
	end
	if open then
		WindowUtil.CloseOthers("InventoryHUD")
		refresh()
		WindowUtil.Open(gui)
	else
		gui.Enabled = false
	end
end

function InventoryController.IsOpen(): boolean
	return gui ~= nil and gui.Enabled
end

function InventoryController.Start()
	player = Players.LocalPlayer
	gui = player:WaitForChild("PlayerGui"):WaitForChild("InventoryHUD") :: ScreenGui
	gui.Enabled = false
	face = WindowUtil.Face(WindowUtil.Window(gui))
	local cards = face:WaitForChild("Cards") :: Frame
	for k = 1, CARDS do
		local button = WindowUtil.Face(cards:WaitForChild(`Item{k}`)):WaitForChild("Toggle") :: GuiButton
		button.Activated:Connect(function()
			toggle(k)
		end)
	end
	;(face:WaitForChild("Prev") :: GuiButton).Activated:Connect(function()
		pageIndex -= 1
		refresh()
	end)
	;(face:WaitForChild("Next") :: GuiButton).Activated:Connect(function()
		pageIndex += 1
		refresh()
	end)
	local close = face:WaitForChild("Close") :: TextButton
	close.Modal = true
	close.Activated:Connect(function()
		InventoryController.SetOpen(false)
	end)
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		WindowUtil.Fit(gui)
	end)
	RunUtil.WatchMyRun(function(run: Instance?)
		if run then
			InventoryController.SetOpen(false)
		end
	end)
	task.spawn(function()
		while true do
			task.wait(REFRESH_INTERVAL)
			if gui.Enabled then
				refresh()
			end
		end
	end)
end

return InventoryController
