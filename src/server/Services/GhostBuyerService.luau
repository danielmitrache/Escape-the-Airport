--!strict
-- The GHOST BUYER counter in the hangar: the only place a ghost can be sold. Its prompt opens the
-- window on the client (GhostBuyerController), which reads the player's ghosts from their cell;
-- the SELL button asks here (Remotes/SellGhost, with the pad's name). The server checks the
-- player is in the hangar, at the counter, and that the ghost is on one of their own pads, and
-- pays its own price (shared/Economy).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = (require(Shared:WaitForChild("Config") :: ModuleScript) :: any).Sell
local HatchService = require(script.Parent:WaitForChild("HatchService") :: ModuleScript) :: any

local GhostBuyerService = {}

local lastSale: { [Player]: number } = {}

local function getCounter(): BasePart?
	local hangar = workspace:FindFirstChild("Hangar")
	local buyer = hangar and hangar:FindFirstChild("GhostBuyer") :: Model?
	return buyer and buyer.PrimaryPart
end

local function isAtCounter(player: Player): boolean
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local counter = getCounter()
	return root ~= nil
		and humanoid ~= nil
		and humanoid.Health > 0
		and counter ~= nil
		and (root.Position - counter.Position).Magnitude <= Config.BuyerMaxDistance
end

local function onSell(player: Player, padName: unknown)
	local now = os.clock()
	if now - (lastSale[player] or 0) < Config.BuyerCooldown then
		return
	end
	lastSale[player] = now
	if typeof(padName) ~= "string" or #padName > 80 then
		return
	end
	if player:GetAttribute("RunId") ~= nil or not isAtCounter(player) then
		return
	end
	local counter = getCounter() :: BasePart
	HatchService.SellGhostOnPad(player, padName, counter.Position)
end

function GhostBuyerService.Init()
	local remote = (ReplicatedStorage:WaitForChild("Remotes") :: Folder):WaitForChild("SellGhost") :: RemoteEvent
	remote.OnServerEvent:Connect(onSell)
	Players.PlayerRemoving:Connect(function(player: Player)
		lastSale[player] = nil
	end)
end

function GhostBuyerService.Start()
	-- The hangar is cloned in HangarService.Init; the counter is part of it.
	assert(getCounter(), "Hangar: GhostBuyer must be a Model with a PrimaryPart (the counter)")
end

return GhostBuyerService
