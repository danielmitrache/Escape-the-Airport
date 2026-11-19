--!strict
-- Whether a run is one of a new player's assisted first real runs (Config.NewPlayerAssist). Decided
-- once per run, the first time it is asked (room 1 is chosen after the players are in the run), and
-- kept in run.data and on the run's folder (the "Assisted" attribute, for NewPlayerAssistController).
-- A player's count of real runs is RealRuns (NewPlayerAssistService, saved by DataService).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = (require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config") :: ModuleScript) :: any).NewPlayerAssist

local Assist = {}

-- Fewer real runs started than Config.Runs. Without a loaded profile, not new.
function Assist.IsNew(player: Player): boolean
	local started = player:GetAttribute("RealRuns") :: number?
	return player:GetAttribute("DataLoaded") == true and started ~= nil and started < Config.Runs
end

function Assist.IsAssisted(run: any): boolean
	if run.tutorial or not Config.Enabled then
		return false
	end
	local decided = run.data.Assisted
	if decided ~= nil then
		return decided
	end
	-- Detached Studio runs have nobody in them: not decided yet.
	if #run.players == 0 then
		return false
	end
	local assisted = false
	for _, player in run.players do
		if Assist.IsNew(player) then
			assisted = true
			break
		end
	end
	run.data.Assisted = assisted
	run.folder:SetAttribute("Assisted", assisted)
	return assisted
end

-- An EXIT in every room that can hold one, from ExitFromRoom to DenseThroughGate, in assisted runs
-- that start at gate 1.
function Assist.DenseExits(run: any, index: number): boolean
	return run.startGate == 1 and index >= Config.ExitFromRoom and index <= Config.DenseThroughGate
		and Assist.IsAssisted(run)
end

return Assist
