--!strict
-- Reusable Miles-desk equipment: the server owns activation, expiry and recharge.
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local Shared = RS:WaitForChild("Shared")
local Config = require(Shared.Config).Adrenaline
local Rules = require(Shared.AdrenalineRules)
local Runs = require(script.Parent.RunService)
local Movement = require(script.Parent.Parent.Util.Movement)
local Service = {}
local active: {[Player]: number} = {}

local function clear(player: Player)
	active[player] = nil
	player:SetAttribute("AdrenalineUntil", 0)
	Movement.Refresh(player)
end

function Service.Use(player: Player): boolean
	local run = Runs.GetRun(player)
	local level = (player:GetAttribute("Upgrade_Adrenaline") :: number?) or 0
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	local now = workspace:GetServerTimeNow()
	if not run or run.tutorial or level <= 0 or not humanoid or humanoid.Health <= 0
		or player:GetAttribute("Downed") == true or player:GetAttribute("Hidden") == true
		or player:GetAttribute("ExitBlackout") == true
		or now < ((player:GetAttribute("AdrenalineReadyAt") :: number?) or 0) then
		return false
	end
	local duration, cooldown = Rules.Timing(level)
	active[player] = now + duration
	player:SetAttribute("AdrenalineUntil", now + duration)
	player:SetAttribute("AdrenalineReadyAt", now + duration + cooldown)
	Movement.Refresh(player)
	return true
end

function Service.Init()
	(RS:WaitForChild("Remotes"):WaitForChild("UseAdrenaline") :: RemoteEvent).OnServerEvent:Connect(Service.Use)
	local function setup(player: Player)
		player:SetAttribute("AdrenalineUntil", 0)
		player:SetAttribute("AdrenalineReadyAt", 0)
		player.CharacterRemoving:Connect(function() clear(player) end)
	end
	Players.PlayerAdded:Connect(setup)
	for _, player in Players:GetPlayers() do setup(player) end
	Players.PlayerRemoving:Connect(function(player) active[player] = nil end)
	Runs.OnPlayerLeftRun(function(_run, player: Player)
		clear(player)
		player:SetAttribute("AdrenalineReadyAt", 0)
	end)
	Runs.OnPlayerEnteredRun(function(_run, player: Player)
		clear(player)
		player:SetAttribute("AdrenalineReadyAt", 0)
	end)
end

function Service.Start()
	task.spawn(function()
		while true do
			local now = workspace:GetServerTimeNow()
			for player, expires in active do
				local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
				if not player.Parent then
					active[player] = nil
				elseif now >= expires or not Runs.GetRun(player) or not humanoid or humanoid.Health <= 0
					or player:GetAttribute("Downed") == true then
					clear(player)
				end
			end
			task.wait(Config.Tick)
		end
	end)
end

return Service
