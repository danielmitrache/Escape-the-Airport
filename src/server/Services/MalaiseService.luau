--!strict
-- Malaise: a per-player value that the server owns and writes on the Player's Malaise attribute.
-- It rises with time and in the dark, only inside a run; only pizza brings it down. Every run
-- starts from 0, and the hangar is free of it.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = (require(Shared:WaitForChild("Config") :: ModuleScript) :: any).Malaise
local Revamp = require(Shared.RunRevamp)
local GodMode = require(Shared.GodMode)
local Services = script.Parent
local RoomService = require(Services:WaitForChild("RoomService") :: ModuleScript) :: any
local RunService = require(Services:WaitForChild("RunService") :: ModuleScript) :: any
local ShopService = require(Services:WaitForChild("ShopService") :: ModuleScript) :: any
local ExitService = require(Services:WaitForChild("ExitService") :: ModuleScript) :: any
local Perks = require(Shared:WaitForChild("Perks") :: ModuleScript) :: any

local MalaiseService = {}

local function getMalaise(player: Player): number
	return (player:GetAttribute("Malaise") :: number?) or 0
end

local function setMalaise(player: Player, value: number)
	player:SetAttribute("Malaise", math.clamp(value, 0, Config.Max))
end

local function isInDarkness(player: Player, room: Model?, run): boolean
	if player:GetAttribute("FlashlightOn") == true then
		return false
	end
	if run.state:GetAttribute("AnnouncementPhase") == "Wave" or player:GetAttribute("InWing") ~= nil then
		return true
	end
	return room ~= nil and room:GetAttribute("Dark") == true
end

local function faint(player: Player)
	setMalaise(player, Config.Max)
	local attacked = ((player:GetAttribute("MalaisePress") :: number?) or 0) > 0
		or ((player:GetAttribute("MalaiseSurge") :: number?) or 0) > 0
	local separated = ((player:GetAttribute("CoopPressure") :: number?) or 0) > 0
	local gassed = player:GetAttribute("InGas") == true
	local reason = if separated then "did not stay together with the group" elseif attacked then "was taken by the Entity"
		elseif gassed then "fainted in the purge gas" else "fainted from Malaise"
	task.spawn(ExitService.Faint, player, reason)
end

local function stepPlayer(player: Player, seconds: number)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local run = RunService.GetRun(player)
	-- Nothing presses in the tutorial.
	if not run or run.tutorial or not humanoid or humanoid.Health <= 0 or not root then
		return
	end
	if player:GetAttribute("ExitBlackout") == true or player:GetAttribute("CoopDowned") == true then
		return
	end
	if GodMode.IsActive(player) then
		setMalaise(player, 0)
		return
	end

	local change: number = Config.RisePerSecond
	local room = RoomService.GetRoomAt(run, root.Position) :: Model?
	if isInDarkness(player, room, run) then
		change += Config.DarkRisePerSecond
	end
	-- Breathing the ward's purge gas (PurgeService, or a Sealed Lab wing: LabService), flashlight or
	-- not; the RESPIRATOR MASK filters it.
	local wingIndex = player:GetAttribute("InWing") :: number?
	local gasPlace: Instance? = if wingIndex then run.wings:FindFirstChild(`Wing_{wingIndex}`) else room
	if gasPlace then
		local gas = (gasPlace:GetAttribute("PurgeRise") :: number?) or 0
		change += gas * math.max(0, 1 - ShopService.GetBonus(player, "Respirator"))
	end
	-- Something close presses on the player (THE BLIND SPOT: BlindSpotService), per second.
	change += (player:GetAttribute("MalaisePress") :: number?) or 0
	local gate = (player:GetAttribute("InWing") :: number?) or (room and room:GetAttribute("RoomIndex") :: number?) or RunService.GetGate(run)
	change *= Revamp.Difficulty(gate).Malaise
	-- A room can press harder for a while (the carousel, as it runs: CarouselService).
	change *= (room and room:GetAttribute("MalaiseMult") :: number?) or 1
	-- Malaise resistance (shop) slows the whole rise.
	change *= math.max(0, 1 - ShopService.GetBonus(player, "Malaise"))
	-- ANTI-MALAISE (Robux) and gear.
	change *= Perks.Get(player, "MalaiseMult")
	-- A surge nothing softens (THE BLIND SPOT right beside the player: BlindSpotService).
	change += (player:GetAttribute("MalaiseSurge") :: number?) or 0
	-- Separation pressure is added after resistance so an AFK player cannot retain rooms forever.
	change += (player:GetAttribute("CoopPressure") :: number?) or 0

	local value = getMalaise(player) + change * seconds
	if value >= Config.Max then
		faint(player)
	else
		setMalaise(player, value)
	end
end

-- Sets Malaise outright (a revive gets the player back up with some of it).
function MalaiseService.Set(player: Player, value: number)
	setMalaise(player, math.clamp(value, 0, Config.Max - 1))
end

-- Returns false when there is nothing to relieve, so a pickup is not wasted.
function MalaiseService.Relieve(player: Player, amount: number): boolean
	local value = getMalaise(player)
	if value <= 0 then
		return false
	end
	setMalaise(player, value - amount)
	return true
end

function MalaiseService.DebugStep(player: Player, seconds: number)
	assert(game:GetService("RunService"):IsStudio() and seconds > 0 and seconds <= 1, "Studio step only")
	stepPlayer(player, seconds)
end

function MalaiseService.Init()
	local function onPlayerAdded(player: Player)
		setMalaise(player, 0)
	end
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end
	-- Back in the hangar there is none, and the next run starts fresh.
	RunService.OnPlayerLeftRun(function(_run, player: Player)
		if player.Parent then
			setMalaise(player, 0)
		end
	end)
end

function MalaiseService.Start()
	task.spawn(function()
		while true do
			local seconds = task.wait(Config.Tick)
			for _, player in Players:GetPlayers() do
				stepPlayer(player, seconds)
			end
		end
	end)
end

return MalaiseService
