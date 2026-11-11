--!strict
-- Entities. For now The Announcement: a warning, then a wave of darkness that only seated players sit out.
-- Every run has its own cycle. The server owns the timing and who faints; clients only render the
-- phase on the AnnouncementPhase attribute of their run's State.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = (require(Shared:WaitForChild("Config") :: ModuleScript) :: any).Announcement
local Progression = require(Shared.TerminalProgression)
local Revamp = require(Shared.RunRevamp)
local Services = script.Parent
local RoomService = require(Services:WaitForChild("RoomService") :: ModuleScript) :: any
local RunService = require(Services:WaitForChild("RunService") :: ModuleScript) :: any
local ExitService = require(Services:WaitForChild("ExitService") :: ModuleScript) :: any

local EntityService = {}

local function protectedGate(run: any, gate: number): boolean
	return Progression.IsArrival(run, gate) or Revamp.ChallengeAt(gate) ~= nil
end

local function setPhase(run, phase: string)
	run.state:SetAttribute("AnnouncementPhase", phase)
	print(`[EntityService] run {run.id}: The Announcement: {phase}`)
end

-- A player already on the way out through a black screen is not in the wave.
local function isExposed(player: Player, run: any): boolean
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 or player:GetAttribute("ExitBlackout") == true then
		return false
	end
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local room = if root and root:IsA("BasePart") then RoomService.GetRoomAt(run, root.Position) else nil
	local index = room and room:GetAttribute("RoomIndex") :: number?
	return humanoid.SeatPart == nil and (not index or not protectedGate(run, index))
end

local function runWave(run)
	task.wait(Config.SeatGrace)
	local deadline = os.clock() + Config.WaveSeconds - Config.SeatGrace
	local fainted: { [Player]: boolean } = {}
	while os.clock() < deadline and not run.ended do
		for _, player in table.clone(run.players) do
			if not fainted[player] and isExposed(player, run) then
				fainted[player] = true
				task.spawn(ExitService.Faint, player, "fainted in The Announcement")
			end
		end
		task.wait(Config.CheckInterval)
	end
end

local function announce(run)
	setPhase(run, "Warning")
	task.wait(Config.WarningSeconds)
	if not run.ended and not protectedGate(run, RoomService.GetCurrentDoor(run)) then
		setPhase(run, "Wave")
		runWave(run)
	end
	setPhase(run, "None")
end

local function waitWhileRunning(run, seconds: number)
	local deadline = os.clock() + seconds
	while os.clock() < deadline and not run.ended do
		task.wait(1)
	end
end

local function cycle(run, rng: Random)
	if run.tutorial then
		return
	end
	while not run.ended and RoomService.GetCurrentDoor(run) < Config.MinRoomIndex do
		task.wait(1)
	end
	waitWhileRunning(run, rng:NextNumber(Config.FirstDelayMin, Config.FirstDelayMax))
	while not run.ended do
		while not run.ended and protectedGate(run, RoomService.GetCurrentDoor(run)) do
			task.wait(0.5)
		end
		if run.ended then return end
		announce(run)
		local interval = Revamp.Difficulty(RoomService.GetCurrentDoor(run)).Interval
		waitWhileRunning(run, rng:NextNumber(interval[1], interval[2]))
	end
end

function EntityService.Init()
	RunService.OnRunCreated(function(run)
		run.state:SetAttribute("AnnouncementPhase", "None")
		-- Own stream: the timing must not change which rooms a seed generates. The cycle waits
		-- for the run's rooms, which come right after this.
		local rng = Random.new(run.seed + 7)
		task.defer(cycle, run, rng)
	end)
end

function EntityService.Start() end

return EntityService
