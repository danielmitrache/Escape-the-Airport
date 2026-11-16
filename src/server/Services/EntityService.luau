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
	if not humanoid or humanoid.Health <= 0 or player:GetAttribute("ExitBlackout") == true
		or player:GetAttribute("CoopDowned") == true then
		return false
	end
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local room = if root and root:IsA("BasePart") then RoomService.GetRoomAt(run, root.Position) else nil
	local index = room and room:GetAttribute("RoomIndex") :: number?
	return humanoid.SeatPart == nil and (not index or not protectedGate(run, index))
end

-- Everyone in the run already out of the wave's reach: the announcement need not drag on.
local function everyoneSafe(run): boolean
	if #run.players == 0 then
		return false
	end
	for _, player in run.players do
		if isExposed(player, run) then
			return false
		end
	end
	return true
end

local function runWave(run)
	local started = os.clock()
	task.wait(Config.SeatGrace)
	local deadline = started + Config.WaveSeconds
	local fainted: { [Player]: boolean } = {}
	while os.clock() < deadline and not run.ended do
		local anyExposed = false
		for _, player in table.clone(run.players) do
			if not fainted[player] and isExposed(player, run) then
				anyExposed = true
				fainted[player] = true
				task.spawn(ExitService.Faint, player, "fainted in The Announcement")
			end
		end
		-- Nobody standing: the wave passes sooner (a player who stands up later still faints).
		if not anyExposed and everyoneSafe(run) then
			deadline = math.min(deadline, started + Config.SeatedWaveSeconds)
		end
		task.wait(Config.CheckInterval)
	end
end

-- A DELAY SLIP (ItemService) pushes the next announcement back, or calls off a warning.
type Delay = { extra: number, cancelWarning: boolean }

local function getDelay(run): Delay
	local delay = run.data.AnnouncementDelay :: Delay?
	if not delay then
		delay = { extra = 0, cancelWarning = false }
		run.data.AnnouncementDelay = delay
	end
	return delay :: Delay
end

local function waitWhileRunning(run, seconds: number)
	local delay = getDelay(run)
	local deadline = os.clock() + seconds + delay.extra
	delay.extra = 0
	while os.clock() < deadline and not run.ended do
		task.wait(0.25)
		if delay.extra > 0 then
			deadline += delay.extra
			delay.extra = 0
		end
	end
end

-- Returns false when the warning was called off (the announcement comes later instead).
local function announce(run): boolean
	local delay = getDelay(run)
	delay.cancelWarning = false
	setPhase(run, "Warning")
	local deadline = os.clock() + Config.WarningSeconds
	local hurried = false
	while os.clock() < deadline and not run.ended do
		task.wait(0.1)
		if delay.cancelWarning then
			delay.cancelWarning = false
			run.state:SetAttribute("AnnouncementHurry", nil)
			setPhase(run, "None")
			return false
		end
		-- Everyone seated: the wave comes soon (clients start the build-up on AnnouncementHurry).
		if not hurried and everyoneSafe(run) then
			hurried = true
			deadline = math.min(deadline, os.clock() + Config.SeatedWarningSeconds)
			run.state:SetAttribute("AnnouncementHurry", true)
			print(`[EntityService] run {run.id}: everyone seated, the wave comes sooner`)
		end
	end
	run.state:SetAttribute("AnnouncementHurry", nil)
	if not run.ended and not protectedGate(run, RoomService.GetCurrentDoor(run)) then
		setPhase(run, "Wave")
		runWave(run)
	end
	setPhase(run, "None")
	return true
end

-- Pushes the run's next announcement back by this many seconds; a warning under way is called off
-- and the announcement comes that much later. Returns false while a wave is already passing.
function EntityService.Delay(run: any, seconds: number): boolean
	local phase = run.state:GetAttribute("AnnouncementPhase")
	if phase == "Wave" or run.tutorial then
		return false
	end
	local delay = getDelay(run)
	if phase == "Warning" then
		delay.cancelWarning = true
	end
	delay.extra += seconds
	return true
end

-- Studio tests (RunTester "announce"): an announcement right now, outside the run's cycle.
function EntityService.DebugAnnounce(run: any)
	task.spawn(announce, run)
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
		if announce(run) then
			local interval = Revamp.Difficulty(RoomService.GetCurrentDoor(run)).Interval
			waitWhileRunning(run, rng:NextNumber(interval[1], interval[2]))
		else
			-- Called off by a delay slip: the extra time it added is the wait.
			waitWhileRunning(run, 0)
		end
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
