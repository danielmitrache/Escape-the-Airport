--!strict
-- DELAY SLIP (shop "Delay"): a stamped slip that pushes The Announcement back DelaySlip.Seconds for
-- the whole run; a warning under way is called off (EntityService.Delay). Then it recharges:
-- BaseCooldown minus the shop's PerLevel per level. The ready time is the player's
-- DelayReadyAt attribute (server time), which the toolbelt shows.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AllConfig = require(Shared:WaitForChild("Config") :: ModuleScript) :: any
local Config = AllConfig.DelaySlip
local Services = script.Parent
local RunService = require(Services:WaitForChild("RunService") :: ModuleScript) :: any
local EntityService = require(Services:WaitForChild("EntityService") :: ModuleScript) :: any
local Feedback = require(Services.Parent:WaitForChild("Util"):WaitForChild("Feedback") :: ModuleScript) :: any

local PER_LEVEL = (function(): number
	for _, product in AllConfig.Shop.Products do
		if product.Id == "Delay" then
			return product.PerLevel
		end
	end
	return 40
end)()

local DelaySlipService = {}

function DelaySlipService.Cooldown(level: number): number
	return math.max(Config.MinCooldown, Config.BaseCooldown - PER_LEVEL * level)
end

local function onUse(player: Player)
	local level = (player:GetAttribute("Upgrade_Delay") :: number?) or 0
	local run = RunService.GetRun(player)
	local now = workspace:GetServerTimeNow()
	if level <= 0 or not run or now < ((player:GetAttribute("DelayReadyAt") :: number?) or 0) then
		return
	end
	if not EntityService.Delay(run, Config.Seconds) then
		Feedback.Send(player, "Toast", { text = "TOO LATE · THE ANNOUNCEMENT IS ALREADY HERE" })
		return
	end
	player:SetAttribute("DelayReadyAt", now + DelaySlipService.Cooldown(level))
	for _, other in run.players do
		Feedback.Send(other, "Toast", { text = `{string.upper(player.DisplayName)} JAMMED THE PA · THE ANNOUNCEMENT IS {Config.Seconds}s LATER` })
	end
end

function DelaySlipService.Init()
	local remote = (ReplicatedStorage:WaitForChild("Remotes") :: Folder):WaitForChild("UseDelaySlip") :: RemoteEvent
	remote.OnServerEvent:Connect(onUse)
	-- Every run starts with it ready.
	RunService.OnPlayerLeftRun(function(_run, player: Player)
		if player.Parent then
			player:SetAttribute("DelayReadyAt", 0)
		end
	end)
	Players.PlayerAdded:Connect(function(player: Player)
		player:SetAttribute("DelayReadyAt", 0)
	end)
end

function DelaySlipService.Start() end

return DelaySlipService
