--!strict
-- Malaise: a per-player value that the server owns and writes on the Player's Malaise attribute.
-- It rises with time and in the dark; only pizza brings it down.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = (require(Shared:WaitForChild("Config") :: ModuleScript) :: any).Malaise
local Services = script.Parent
local RoomService = require(Services:WaitForChild("RoomService") :: ModuleScript) :: any
local BoardService = require(Services:WaitForChild("BoardService") :: ModuleScript) :: any
local ExitService = require(Services:WaitForChild("ExitService") :: ModuleScript) :: any

local MalaiseService = {}

local runState: Instance

local function getMalaise(player: Player): number
	return (player:GetAttribute("Malaise") :: number?) or 0
end

local function setMalaise(player: Player, value: number)
	player:SetAttribute("Malaise", math.clamp(value, 0, Config.Max))
end

local function isInDarkness(player: Player, root: BasePart): boolean
	if player:GetAttribute("FlashlightOn") == true then
		return false
	end
	if runState:GetAttribute("AnnouncementPhase") == "Wave" or player:GetAttribute("InWing") ~= nil then
		return true
	end
	local room = RoomService.GetRoomAt(root.Position)
	return room ~= nil and room:GetAttribute("Dark") == true
end

local function faint(player: Player)
	setMalaise(player, Config.AfterFaint)
	task.spawn(ExitService.SendBack, player, "fainted from Malaise")
end

local function stepPlayer(player: Player, seconds: number)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not humanoid or humanoid.Health <= 0 or not root or player:GetAttribute("ExitBlackout") == true then
		return
	end

	local change: number = Config.RisePerSecond
	if isInDarkness(player, root) then
		change += Config.DarkRisePerSecond
	end

	local value = getMalaise(player) + change * seconds
	if value >= Config.Max then
		faint(player)
	else
		setMalaise(player, value)
	end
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

function MalaiseService.Init()
	runState = ReplicatedStorage:WaitForChild("RunState")
	local function onPlayerAdded(player: Player)
		setMalaise(player, 0)
	end
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end
	ExitService.OnTookExit(function(player: Player)
		setMalaise(player, getMalaise(player) + Config.ExitRise)
	end)
end

function MalaiseService.Start()
	task.spawn(function()
		while not BoardService.IsRunEnded() do
			local seconds = task.wait(Config.Tick)
			for _, player in Players:GetPlayers() do
				stepPlayer(player, seconds)
			end
		end
	end)
end

return MalaiseService
