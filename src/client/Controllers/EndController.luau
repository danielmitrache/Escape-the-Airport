--!strict
-- After the player leaves through EXIT: the end screen with the score they left with. While
-- teammates are still inside, the camera follows one of them behind a darkened screen; with nobody
-- left, the screen is black. The server owns the Exited and ExitScore attributes.

local Players = game:GetService("Players")

local WATCH_INTERVAL = 0.5
local WATCHING_TRANSPARENCY = 0.55

local EndController = {}

local player: Player

local function findTeammate(): (Player?, Humanoid?)
	for _, other in Players:GetPlayers() do
		if other ~= player and other:GetAttribute("Exited") ~= true then
			local humanoid = other.Character and other.Character:FindFirstChildOfClass("Humanoid")
			if humanoid and humanoid.Health > 0 then
				return other, humanoid
			end
		end
	end
	return nil, nil
end

local function showEnd(playerGui: PlayerGui)
	local gui = playerGui:WaitForChild("EndHUD") :: ScreenGui
	local back = gui:WaitForChild("Back") :: Frame
	local score = gui:WaitForChild("Score") :: TextLabel
	local watching = gui:WaitForChild("Watching") :: TextLabel

	-- Only the end screen: the run's HUD no longer concerns this player.
	for _, other in playerGui:GetChildren() do
		if other:IsA("ScreenGui") and other ~= gui then
			other.Enabled = false
		end
	end
	score.Text = `NOW SERVING {player:GetAttribute("ExitScore") or 0}`
	gui.Enabled = true

	local camera = workspace.CurrentCamera
	while true do
		local teammate, humanoid = findTeammate()
		if teammate and humanoid then
			camera.CameraType = Enum.CameraType.Custom
			camera.CameraSubject = humanoid
			back.BackgroundTransparency = WATCHING_TRANSPARENCY
			watching.Text = `watching {teammate.DisplayName}`
		else
			back.BackgroundTransparency = 0
			watching.Text = ""
		end
		task.wait(WATCH_INTERVAL)
	end
end

function EndController.Start()
	player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui") :: PlayerGui
	local function check()
		if player:GetAttribute("Exited") == true then
			task.spawn(showEnd, playerGui)
			return true
		end
		return false
	end
	if not check() then
		local connection: RBXScriptConnection
		connection = player:GetAttributeChangedSignal("Exited"):Connect(function()
			if check() then
				connection:Disconnect()
			end
		end)
	end
end

return EndController
