--!strict
-- Power cuts: some rooms lose their lights the moment the door into them opens.
-- The server decides and sets the room's Dark attribute; the client only puts the panels out.
-- Every run draws from its own bag.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = (require(Shared:WaitForChild("Config") :: ModuleScript) :: any).Power
local Services = script.Parent
local RoomService = require(Services:WaitForChild("RoomService") :: ModuleScript) :: any
local RunService = require(Services:WaitForChild("RunService") :: ModuleScript) :: any

type PowerState = {
	bagRng: Random,
	redBalls: number,
	blackBalls: number,
	draws: { [number]: boolean },
	lastDrawnIndex: number,
}

local PowerService = {}

-- Drawing without replacement keeps the rate fair: no long streaks of luck in either direction.
local function drawBall(state: PowerState): boolean
	if state.redBalls + state.blackBalls == 0 then
		state.redBalls = Config.BagRedBalls
		state.blackBalls = Config.BagRedBalls * Config.BagBlackPerRed
	end
	if state.bagRng:NextInteger(1, state.redBalls + state.blackBalls) <= state.redBalls then
		state.redBalls -= 1
		return true
	end
	state.blackBalls -= 1
	return false
end

-- Known before the room exists, so the room ahead of it can get a better chance of a battery.
-- Each room draws once, in order, so a seed always gives the same sequence.
function PowerService.WillLoseLights(run, index: number): boolean
	-- The tutorial's dark room is TutorialService's.
	if index < Config.MinRoomIndex or run.tutorial then
		return false
	end
	local state: PowerState = run.data.Power
	while state.lastDrawnIndex < index do
		state.lastDrawnIndex += 1
		state.draws[state.lastDrawnIndex] = drawBall(state)
	end
	return state.draws[index]
end

local function onDoorOpened(index: number, _player: Player, run)
	local roomIndex = index + 1
	local room = RoomService.GetRoom(run, roomIndex)
	if room and PowerService.WillLoseLights(run, roomIndex) then
		room:SetAttribute("Dark", true)
		print(`[PowerService] run {run.id}: lights out in room {roomIndex}`)
	end
end

function PowerService.Init()
	RunService.OnRunCreated(function(run)
		run.data.Power = {
			bagRng = Random.new(run.seed + 6),
			redBalls = 0,
			blackBalls = 0,
			draws = {},
			lastDrawnIndex = Config.MinRoomIndex - 1,
		} :: PowerState
	end)
	RoomService.OnDoorOpened(onDoorOpened)
end

function PowerService.Start() end

return PowerService
