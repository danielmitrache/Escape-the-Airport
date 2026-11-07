--!strict
-- Studio-only test hook: runs without players, to check that several runs live side by side.
-- Invoke ServerStorage/RunTester (a BindableFunction) from the command bar or a test script:
--   create            -> id of a new detached run
--   generate, id, n   -> generates that run's rooms up to n; returns how many it has
--   destroy, id       -> removes it
--   report            -> one line per run: slot, origin, rooms, wings, gate
--   enter             -> the first player into a run, as through the terminal gate
--   finish, kind      -> the first player out of their run ("Extracted" or "Fainted")

local Players = game:GetService("Players")
local RunServiceRoblox = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Services = script.Parent.Parent:WaitForChild("Services")
local RunService = require(Services:WaitForChild("RunService") :: ModuleScript) :: any
local RoomService = require(Services:WaitForChild("RoomService") :: ModuleScript) :: any

local RunTester = {}

local function report(): string
	local lines = {}
	for id, run in RunService.GetRuns() do
		table.insert(
			lines,
			string.format(
				"run %d slot %d originY %d players %d rooms %d wings %d gate %d",
				id,
				run.slot,
				run.origin.Y,
				#run.players,
				#run.rooms:GetChildren(),
				#run.wings:GetChildren(),
				RunService.GetGate(run)
			)
		)
	end
	table.sort(lines)
	return table.concat(lines, "\n")
end

function RunTester.Init()
	if not RunServiceRoblox:IsStudio() then
		return
	end
	local hook = Instance.new("BindableFunction")
	hook.Name = "RunTester"
	hook.OnInvoke = function(command: string, id: number?, n: number?): any
		if command == "create" then
			local run = RunService.CreateDetached()
			return run and run.id
		elseif command == "generate" then
			local run = RunService.GetRunById(id)
			if run then
				RoomService.GenerateUpTo(run, n or 10)
				return #run.rooms:GetChildren()
			end
		elseif command == "destroy" then
			local run = RunService.GetRunById(id)
			if run then
				RunService.DestroyDetached(run)
				return true
			end
		elseif command == "report" then
			return report()
		elseif command == "enter" then
			-- The first player into a run, as through the terminal gate.
			local player = Players:GetPlayers()[1]
			return player ~= nil and RunService.Enter(player)
		elseif command == "finish" then
			-- The first player out of their run: "Extracted" or "Fainted".
			local player = Players:GetPlayers()[1]
			if player and RunService.GetRun(player) then
				RunService.End(player, (id :: any) or "Extracted", "left through RunTester")
				return true
			end
		end
		return nil
	end
	hook.Parent = ServerStorage
end

function RunTester.Start() end

return RunTester
