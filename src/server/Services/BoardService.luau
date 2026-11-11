--!strict
-- The departure boards show how deep a run is: its gate, the newest room reached. Every run has its
-- own, on the Gate attribute of the run's State; clients only read it.

local Services = script.Parent
local RoomService = require(Services:WaitForChild("RoomService") :: ModuleScript) :: any
local RunService = require(Services:WaitForChild("RunService") :: ModuleScript) :: any

local BoardService = {}

function BoardService.Init()
	RunService.OnRunCreated(function(run)
		run.state:SetAttribute("Gate", run.startGate)
	end)
	RoomService.OnDoorOpened(function(index: number, _player: Player, run)
		run.state:SetAttribute("Gate", index + 1)
	end)
end

function BoardService.Start() end

return BoardService
