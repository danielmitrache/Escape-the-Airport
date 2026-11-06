--!strict
-- Displays the keycard state: the text on locked doors, who holds a keycard or a master key in the
-- HUD, and no master key prompts for a player who already holds one. The server owns the Locked,
-- HasKeycard and HasMasterKey attributes and validates everything.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RunUtil = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("RunUtil") :: ModuleScript) :: any

local MASTER_KEY_NAME = "MasterKey"

local KeycardController = {}

local player: Player
local keycardLabel: TextLabel
local masterLabel: TextLabel
local roomsFolders: { [Instance]: boolean } = {}
local masterPrompts: { [ProximityPrompt]: boolean } = {}

local function holds(other: Player, attribute: string): boolean
	return other:GetAttribute(attribute) == true
end

local function refreshDoor(room: Instance)
	if room:GetAttribute("Locked") ~= true then
		return
	end
	local door = room:FindFirstChild("Door") :: Model?
	local panel = door and door.PrimaryPart
	local prompt = panel and panel:FindFirstChildOfClass("ProximityPrompt")
	if prompt then
		-- The server spends the room's keycard first, so the text follows the same order.
		prompt.ActionText = if holds(player, "HasKeycard")
			then "Use keycard"
			elseif holds(player, "HasMasterKey") then "Use master key"
			else "Locked"
	end
end

local function refreshDoors()
	for roomsFolder in roomsFolders do
		if not roomsFolder:IsDescendantOf(workspace) then
			roomsFolders[roomsFolder] = nil
			continue
		end
		for _, room in roomsFolder:GetChildren() do
			refreshDoor(room)
		end
	end
end

local function refreshMasterPrompts()
	local full = holds(player, "HasMasterKey")
	for prompt in masterPrompts do
		prompt.Enabled = not full
	end
end

-- The local player first, then whoever else holds one.
local function describeHolder(attribute: string, title: string): string?
	local holder: Player? = nil
	for _, other in Players:GetPlayers() do
		if holds(other, attribute) then
			holder = other
			if other == player then
				break
			end
		end
	end
	if not holder then
		return nil
	end
	return if holder == player then title else `{title}: {holder.Name}`
end

local function showLabel(label: TextLabel, text: string?)
	label.Visible = text ~= nil
	label.Text = text or ""
end

local function refreshHud()
	showLabel(keycardLabel, describeHolder("HasKeycard", "KEYCARD"))
	showLabel(masterLabel, describeHolder("HasMasterKey", "MASTER KEY"))
end

local function watchPlayer(other: Player)
	for _, attribute in { "HasKeycard", "HasMasterKey" } do
		other:GetAttributeChangedSignal(attribute):Connect(function()
			refreshHud()
			if other == player then
				refreshDoors()
				refreshMasterPrompts()
			end
		end)
	end
end

local function watchRoom(room: Instance)
	room:GetAttributeChangedSignal("Locked"):Connect(function()
		refreshDoor(room)
	end)
	task.spawn(function()
		-- Children replicate after the room itself.
		local door = room:WaitForChild("Door", 5)
		if door then
			refreshDoor(room)
		end
	end)
end

local function watchPrompt(instance: Instance)
	if not instance:IsA("ProximityPrompt") then
		return
	end
	local key = instance:FindFirstAncestorOfClass("Model")
	if key and key.Name == MASTER_KEY_NAME then
		masterPrompts[instance] = true
		instance.Enabled = not holds(player, "HasMasterKey")
		instance.Destroying:Connect(function()
			masterPrompts[instance] = nil
		end)
	end
end

local function watchPrompts(folder: Instance)
	folder.DescendantAdded:Connect(watchPrompt)
	for _, descendant in folder:GetDescendants() do
		watchPrompt(descendant)
	end
end

function KeycardController.Start()
	player = Players.LocalPlayer
	local gui = (player:WaitForChild("PlayerGui") :: PlayerGui):WaitForChild("KeycardHUD")
	keycardLabel = gui:WaitForChild("Label") :: TextLabel
	masterLabel = gui:WaitForChild("MasterLabel") :: TextLabel
	-- Every run's rooms, and the prompts of every run (rooms and wings).
	RunUtil.WatchRunChild("Rooms", function(roomsFolder: Instance)
		roomsFolders[roomsFolder] = true
		roomsFolder.ChildAdded:Connect(watchRoom)
		for _, room in roomsFolder:GetChildren() do
			watchRoom(room)
		end
	end)
	watchPrompts(RunUtil.GetRunsFolder())

	Players.PlayerAdded:Connect(function(other: Player)
		watchPlayer(other)
		refreshHud()
	end)
	Players.PlayerRemoving:Connect(function()
		task.defer(refreshHud)
	end)
	for _, other in Players:GetPlayers() do
		watchPlayer(other)
	end
	refreshHud()
end

return KeycardController
