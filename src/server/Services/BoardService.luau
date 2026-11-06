--!strict
-- Owns NOW SERVING, the run's score: it starts at 1, every new door adds one and every mistake
-- takes some away. There is no number to reach; the run ends once every player has left through
-- an EXIT door. Clients only read the attributes on ReplicatedStorage.RunState.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = (require(Shared:WaitForChild("Config") :: ModuleScript) :: any).Board
local RoomService = require(script.Parent:WaitForChild("RoomService") :: ModuleScript) :: any

local BoardService = {}

local runState: Instance
local nowServing = 0
local runEnded = false

local function setNowServing(value: number)
	nowServing = value
	runState:SetAttribute("NowServing", value)
end

local function advance()
	if not runEnded then
		setNowServing(nowServing + 1)
	end
end

function BoardService.IsRunEnded(): boolean
	return runEnded
end

function BoardService.GetNowServing(): number
	return nowServing
end

function BoardService.ApplyPenalty(amount: number): number
	setNowServing(math.max(nowServing - amount, Config.MinNowServing))
	return nowServing
end

function BoardService.EndRun(reason: string)
	if runEnded then
		return
	end
	runEnded = true
	runState:SetAttribute("RunEnded", true)
	RoomService.LockDoors()
	print(`[BoardService] run ended ({reason}): NOW SERVING {nowServing}`)
end

function BoardService.Init()
	runState = ReplicatedStorage:WaitForChild("RunState")
	runState:SetAttribute("RunEnded", false)
	setNowServing(Config.StartNowServing)
	RoomService.OnDoorOpened(advance)
	print(`[BoardService] NOW SERVING {nowServing}`)
end

function BoardService.Start() end

return BoardService
