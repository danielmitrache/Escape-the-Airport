--!strict
-- Owns NOW SERVING / YOUR NUMBER. Clients only read the attributes on ReplicatedStorage.RunState.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = (require(Shared:WaitForChild("Config") :: ModuleScript) :: any).Board
local RoomService = require(script.Parent:WaitForChild("RoomService") :: ModuleScript) :: any

local BoardService = {}

local runState: Instance
local yourNumber = 0
local nowServing = 0
local runEnded = false

local function setNowServing(value: number)
	nowServing = value
	runState:SetAttribute("NowServing", value)
end

local function advance()
	if runEnded then
		return
	end
	setNowServing(nowServing + 1)
	if nowServing >= yourNumber then
		runEnded = true
		runState:SetAttribute("RunEnded", true)
		RoomService.LockDoors()
		print(`[BoardService] run ended: NOW SERVING {nowServing} = YOUR NUMBER {yourNumber}`)
	end
end

function BoardService.IsRunEnded(): boolean
	return runEnded
end

function BoardService.ApplyPenalty(amount: number): number
	setNowServing(math.max(nowServing - amount, Config.MinNowServing))
	return nowServing
end

function BoardService.Init()
	runState = ReplicatedStorage:WaitForChild("RunState")
	-- Own stream: the room sequence stays the same for a seed whatever the board does.
	local rng = Random.new(RoomService.GetSeed() + 1)
	yourNumber = rng:NextInteger(Config.YourNumberMin, Config.YourNumberMax)
	runState:SetAttribute("YourNumber", yourNumber)
	runState:SetAttribute("RunEnded", false)
	setNowServing(yourNumber - Config.StartOffset)
	RoomService.OnDoorOpened(advance)
	print(`[BoardService] NOW SERVING {nowServing}, YOUR NUMBER {yourNumber}`)
end

function BoardService.Start() end

return BoardService
