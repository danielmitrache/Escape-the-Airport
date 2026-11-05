--!strict
-- Power cuts: some rooms lose their lights a moment after the door into them opens.
-- The server decides and sets the room's Dark attribute; the client only puts the panels out.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = (require(Shared:WaitForChild("Config") :: ModuleScript) :: any).Power
local RoomService = require(script.Parent:WaitForChild("RoomService") :: ModuleScript) :: any

local PowerService = {}

local delayRng: Random
local bagRng: Random
local redBalls = 0
local blackBalls = 0
local draws: { [number]: boolean } = {}
local lastDrawnIndex = Config.MinRoomIndex - 1

-- Drawing without replacement keeps the rate fair: no long streaks of luck in either direction.
local function drawBall(): boolean
	if redBalls + blackBalls == 0 then
		redBalls = Config.BagRedBalls
		blackBalls = Config.BagRedBalls * Config.BagBlackPerRed
	end
	if bagRng:NextInteger(1, redBalls + blackBalls) <= redBalls then
		redBalls -= 1
		return true
	end
	blackBalls -= 1
	return false
end

-- Known before the room exists, so the room ahead of it can get a better chance of a battery.
-- Each room draws once, in order, so a seed always gives the same sequence.
function PowerService.WillLoseLights(index: number): boolean
	if index < Config.MinRoomIndex then
		return false
	end
	while lastDrawnIndex < index do
		lastDrawnIndex += 1
		draws[lastDrawnIndex] = drawBall()
	end
	return draws[index]
end

local function onDoorOpened(index: number)
	local roomIndex = index + 1
	if not PowerService.WillLoseLights(roomIndex) then
		return
	end
	task.delay(delayRng:NextNumber(Config.DelayMin, Config.DelayMax), function()
		local room = RoomService.GetRoom(roomIndex)
		if room then
			room:SetAttribute("Dark", true)
			print(`[PowerService] lights out in room {roomIndex}`)
		end
	end)
end

function PowerService.Init()
	local seed = RoomService.GetSeed()
	delayRng = Random.new(seed + 4)
	bagRng = Random.new(seed + 6)
	RoomService.OnDoorOpened(onDoorOpened)
end

function PowerService.Start() end

return PowerService
