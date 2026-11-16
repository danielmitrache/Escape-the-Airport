--!strict
-- The deepest gate each player has reached (BestGate on the Player, saved by DataService). The
-- first time a run goes past the record held when it started, the player hears of it (Record
-- feedback), and the hangar's result card says so (LastRunRecord). The very first run sets the
-- record quietly: there is nothing to beat yet. Every Runs.MilestoneEvery gates the run also says
-- how deep it has got and what getting out would pay (Milestone feedback).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RunsConfig = (require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config") :: ModuleScript) :: any).Runs

local Services = script.Parent
local RunService = require(Services:WaitForChild("RunService") :: ModuleScript) :: any
local Feedback = require(Services.Parent:WaitForChild("Util"):WaitForChild("Feedback") :: ModuleScript) :: any
local Progression = require(game.ReplicatedStorage.Shared.TerminalProgression)

local RecordService = {}

type Watch = { start: number, announced: boolean, milestone: number, connection: RBXScriptConnection }
local watches: { [Player]: Watch } = {}

local function getBest(player: Player): number
	return (player:GetAttribute("BestGate") :: number?) or 0
end

local function onGate(player: Player, watch: Watch, gate: number)
	if gate > getBest(player) then
		player:SetAttribute("BestGate", gate)
	end
	if not watch.announced and watch.start > 0 and gate > watch.start then
		watch.announced = true
		watch.milestone = gate
		Feedback.Send(player, "Record", { gate = gate, previous = watch.start })
		print(`[RecordService] {player.Name}: new record, gate {gate} (was {watch.start})`)
	elseif gate > watch.milestone and gate % RunsConfig.MilestoneEvery == 0 then
		-- Every few gates, how deep the run is and what getting out now would pay.
		watch.milestone = gate
		Feedback.Send(player, "Milestone", {
			gate = gate,
			subtitle = `{Progression.RewardGates(RunService.GetRun(player).startGate, gate) * RunsConfig.MilesPerGate} BASE MILES IF YOU GET OUT NOW`,
		})
	end
end

local function stop(player: Player)
	local watch = watches[player]
	if watch then
		watch.connection:Disconnect()
		watches[player] = nil
	end
end

function RecordService.Init()
	RunService.OnPlayerEnteredRun(function(run, player: Player)
		stop(player)
		local watch: Watch = { start = getBest(player), announced = false, milestone = run.startGate, connection = nil :: any }
		-- The player's own depth (RoomService's ReachedGate), not the group's front.
		local function reached(): number
			return (player:GetAttribute("ReachedGate") :: number?) or run.startGate
		end
		watch.connection = player:GetAttributeChangedSignal("ReachedGate"):Connect(function()
			if RunService.GetRun(player) == run then onGate(player, watch, reached()) end
		end)
		watches[player] = watch
		player:SetAttribute("LastRunRecord", false)
		onGate(player, watch, reached())
	end)
	RunService.OnPlayerLeftRun(function(_run, player: Player)
		local watch = watches[player]
		if watch and player.Parent then
			player:SetAttribute("LastRunRecord", watch.announced)
		end
		stop(player)
	end)
	local function onPlayerAdded(player: Player)
		if player:GetAttribute("BestGate") == nil then
			player:SetAttribute("BestGate", 0)
		end
	end
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end
	Players.PlayerRemoving:Connect(stop)
end

function RecordService.Start() end

return RecordService
