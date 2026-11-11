--!strict
-- Power cuts: some rooms lose their lights the moment the door into them opens.
-- The server decides and sets the room's Dark attribute; the client only puts the panels out.
-- Every run draws from its own bag.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = (require(Shared:WaitForChild("Config") :: ModuleScript) :: any).Power
local Progression = require(Shared.TerminalProgression)
local Revamp = require(Shared.RunRevamp)
local Services = script.Parent
local RoomService = require(Services:WaitForChild("RoomService") :: ModuleScript) :: any
local RunService = require(Services:WaitForChild("RunService") :: ModuleScript) :: any

type PowerState = {
	bag: Revamp.Bag,
	draws: { [number]: boolean },
	lastDrawnIndex: number,
}

local PowerService = {}

local function eligible(run: any, index: number): boolean
	return index >= Config.MinRoomIndex and not run.tutorial and not Progression.IsArrival(run, index)
		and Revamp.ChallengeAt(index) == nil
end

-- Known before the room exists, so the room ahead of it can get a better chance of a battery.
-- Each room draws once, in order, so a seed always gives the same sequence.
function PowerService.WillLoseLights(run, index: number): boolean
	-- The tutorial's dark room is TutorialService's.
	if not eligible(run, index) then
		return false
	end
	local state: PowerState = run.data.Power
	while state.lastDrawnIndex < index do
		state.lastDrawnIndex += 1
		local gate = state.lastDrawnIndex
		state.draws[gate] = eligible(run, gate) and Revamp.Draw(state.bag, Revamp.Difficulty(gate).Blackout)
	end
	return state.draws[index]
end

local function onDoorOpened(index: number, _player: Player, run)
	local roomIndex = index + 1
	local room = RoomService.GetRoom(run, roomIndex)
	-- A room that runs its own lights (the claim carousel kills its lamps one by one) is left alone.
	if room and room:GetAttribute("OwnLights") ~= true and PowerService.WillLoseLights(run, roomIndex) then
		room:SetAttribute("Dark", true)
		print(`[PowerService] run {run.id}: lights out in room {roomIndex}`)
	end
end

function PowerService.Init()
	RunService.OnRunCreated(function(run)
		run.data.Power = {
			bag = Revamp.Bag(run.seed + 6),
			draws = {},
			lastDrawnIndex = math.max(Config.MinRoomIndex, run.startGate) - 1,
		} :: PowerState
	end)
	RoomService.OnDoorOpened(onDoorOpened)
end

function PowerService.Start() end

return PowerService
