--!strict
-- Displays the keycard state: the text on locked doors and who holds a card in the HUD.
-- The server owns the Locked and HasKeycard attributes and validates everything.

local Players = game:GetService("Players")

local KeycardController = {}

local player: Player
local label: TextLabel
local roomsFolder: Instance

local function refreshDoor(room: Instance)
	if room:GetAttribute("Locked") ~= true then
		return
	end
	local door = room:FindFirstChild("Door") :: Model?
	local panel = door and door.PrimaryPart
	local prompt = panel and panel:FindFirstChildOfClass("ProximityPrompt")
	if prompt then
		prompt.ActionText = if player:GetAttribute("HasKeycard") == true then "Use keycard" else "Locked"
	end
end

local function refreshDoors()
	for _, room in roomsFolder:GetChildren() do
		refreshDoor(room)
	end
end

local function refreshHud()
	local holder: Player? = nil
	for _, other in Players:GetPlayers() do
		if other:GetAttribute("HasKeycard") == true then
			holder = other
			if other == player then
				break
			end
		end
	end
	label.Visible = holder ~= nil
	if holder then
		label.Text = if holder == player then "KEYCARD" else `KEYCARD: {holder.Name}`
	end
end

local function watchPlayer(other: Player)
	other:GetAttributeChangedSignal("HasKeycard"):Connect(function()
		refreshHud()
		if other == player then
			refreshDoors()
		end
	end)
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

function KeycardController.Start()
	player = Players.LocalPlayer
	local gui = (player:WaitForChild("PlayerGui") :: PlayerGui):WaitForChild("KeycardHUD")
	label = gui:WaitForChild("Label") :: TextLabel
	roomsFolder = workspace:WaitForChild("Rooms")

	roomsFolder.ChildAdded:Connect(watchRoom)
	for _, room in roomsFolder:GetChildren() do
		watchRoom(room)
	end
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
