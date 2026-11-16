--!strict
-- The Audit uses the authored InspectionSweep model in ServerStorage/Rooms.
-- The server owns phases, movement checks, interactions, the deadline and the reward.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = (require(ReplicatedStorage.Shared.Config) :: any).Inspection
local Rooms = require(script.Parent.RoomService)
local Runs = require(script.Parent.RunService)
local Suitcases = require(script.Parent.SuitcaseService)
local Exits = require(script.Parent.ExitService)
local Feedback = require(script.Parent.Parent.Util.Feedback)

local InspectionService = {}
local GREEN = Color3.fromRGB(149, 255, 207)
local AMBER = Color3.fromRGB(237, 187, 94)
local RED = Color3.fromRGB(245, 71, 57)
local activators: { [BasePart]: (Player) -> boolean } = {}

local function present(player: Player, room: Model, index: number, run: any): BasePart?
	if run.ended or Runs.GetRun(player) ~= run or Runs.IsInTransition(player)
		or player:GetAttribute("InWing") ~= nil or player:GetAttribute("Downed") == true
		or Rooms.GetCurrentDoor(run) ~= index then return nil end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not root or not root:IsA("BasePart") or not humanoid or humanoid.Health <= 0 then return nil end
	return if Rooms.GetRoomAt(run, root.Position) == room then root else nil
end

local function setup(room: Model, index: number, run: any)
	local machines = room:FindFirstChild("Challenge") :: Folder
	local plinth = machines:FindFirstChild("RewardPlinth") :: BasePart
	local prompt = (room.Door.PrimaryPart :: BasePart):FindFirstChildOfClass("ProximityPrompt") :: ProximityPrompt
	prompt.ActionText = "Complete the audit first"
	room:SetAttribute("InspectionPhase", "Waiting")
	room:SetAttribute("InspectionClearances", 0)
	room:SetAttribute("InspectionViolations", 0)
	local statusLabels: { TextLabel } = {}
	local timers: { TextLabel } = {}
	for _, d in machines:GetDescendants() do
		if d:IsA("TextLabel") then
			if d.Name == "ScanStatus" then table.insert(statusLabels, d) end
			if d.Name == "ScanTimer" then table.insert(timers, d) end
		end
	end
	local function status(text: string, color: Color3)
		for _, label in statusLabels do label.Text, label.TextColor3 = text, color end
	end
	local deadline: number? = nil
	local clearances = 0
	local phase = "Waiting"
	local buttons: { ProximityPrompt } = {}
	local consoles: { BasePart } = {}
	local cleared: { [number]: boolean } = {}
	local strikes: { [Player]: number } = {}
	local fainting: { [Player]: boolean } = {}
	local attemptFailed = false
	local function setPhase(value: string, untilTime: number)
		phase = value
		room:SetAttribute("InspectionPhase", value)
		room:SetAttribute("InspectionPhaseAt", workspace:GetServerTimeNow())
		room:SetAttribute("InspectionPhaseUntil", untilTime)
		for i, button in buttons do button.Enabled = value == "Move" and not cleared[i] end
		if value == "Move" then status(`MOVE / CLEARANCE {clearances}/3`, GREEN)
		elseif value == "Warning" then status("SCAN INCOMING / STOP MOVING", AMBER)
		elseif value == "Scan" then status("RED SCAN / STAND COMPLETELY STILL", RED)
		elseif value == "Cleared" then status("AUDIT PASSED / GATE RELEASED", GREEN)
		elseif value == "Failed" then status("AUDIT EXPIRED / CLEARANCE DENIED", RED)
		elseif value == "Waiting" then status("AUDIT READY / AWAITING ENTRY", AMBER) end
	end
	local function faint(player: Player, reason: string)
		if fainting[player] or player:GetAttribute("Downed") == true then return end
		attemptFailed = true
		fainting[player] = true
		task.spawn(function()
			Exits.Faint(player, reason)
			fainting[player] = nil
		end)
	end
	for i = 1, 3 do
		local console = machines:FindFirstChild(`Clearance{i}`) :: BasePart
		consoles[i] = console
		local button = Instance.new("ProximityPrompt")
		button.Name = "AuthorizeInspection"
		button.ObjectText, button.ActionText = `CLEARANCE {string.char(64 + i)}`, "Authorize"
		button.HoldDuration, button.MaxActivationDistance = Config.ClearanceHold, 9
		button.RequiresLineOfSight, button.Enabled = false, false
		button.Exclusivity = Enum.ProximityPromptExclusivity.OnePerButton
		button.Parent = console
		buttons[i] = button
		local function activate(player: Player): boolean
			local root = present(player, room, index, run)
			if not root or phase ~= "Move" or cleared[i] or not deadline
				or workspace:GetServerTimeNow() >= deadline or (root.Position - console.Position).Magnitude > 11 then return false end
			cleared[i], clearances = true, clearances + 1
			button.Enabled = false
			console:SetAttribute("Authorized", true)
			local lamp = machines:FindFirstChild(`ConsoleLamp{i}`) :: BasePart
			lamp.Color = GREEN
			room:SetAttribute("InspectionClearances", clearances)
			status(`MOVE / CLEARANCE {clearances}/3`, GREEN)
			if clearances == 3 then
				setPhase("Cleared", workspace:GetServerTimeNow())
				room:SetAttribute("ChallengeCleared", true)
				prompt.ActionText, prompt.ObjectText = "Open", "Audit passed"
				Suitcases.PlaceReward(room, plinth.CFrame * CFrame.new(0, plinth.Size.Y / 2, 0), index, run)
			end
			return true
		end
		activators[console] = activate
		button.Triggered:Connect(activate)
	end
	room.Destroying:Connect(function()
		for _, console in consoles do activators[console] = nil end
	end)
	-- Wait for a real occupant, including on a direct departure. Generating ahead never starts it.
	task.defer(function()
		local phaseEnd = 0
		local anchors: { [Player]: Vector3 } = {}
		local detected: { [Player]: boolean } = {}
		local lastSecond = -1
		while not run.ended and room.Parent and phase ~= "Cleared" do
			local now = workspace:GetServerTimeNow()
			local occupied = false
			for _, player in run.players do
				if present(player, room, index, run) then occupied = true; break end
			end
			-- Keep the shared attempt until the last standing occupant is gone.
			if (phase == "Failed" or attemptFailed) and not occupied then
				attemptFailed = false
				deadline, clearances, lastSecond = nil, 0, -1
				table.clear(cleared)
				table.clear(strikes)
				table.clear(anchors)
				table.clear(detected)
				room:SetAttribute("InspectionDeadline", nil)
				room:SetAttribute("InspectionClearances", 0)
				room:SetAttribute("InspectionViolations", 0)
				for i, console in consoles do
					console:SetAttribute("Authorized", false)
					local lamp = machines:FindFirstChild(`ConsoleLamp{i}`) :: BasePart
					lamp.Color = AMBER
				end
				for _, timer in timers do
					timer.Text, timer.TextColor3 = string.format("%02d:%02d", math.floor(Config.TimeLimit / 60), Config.TimeLimit % 60), GREEN
				end
				setPhase("Waiting", now)
			end
			if phase == "Waiting" then
				if not occupied then task.wait(Config.Tick); continue end
				deadline = now + Config.TimeLimit
				room:SetAttribute("InspectionDeadline", deadline)
				phaseEnd = now + Config.MoveSeconds
				setPhase("Move", phaseEnd)
			end
			local seconds = math.max(0, math.ceil((deadline :: number) - now))
			if seconds ~= lastSecond then
				lastSecond = seconds
				for _, timer in timers do
					timer.Text = string.format("%02d:%02d", math.floor(seconds / 60), seconds % 60)
					timer.TextColor3 = if seconds <= 15 then RED else GREEN
				end
			end
			if now >= (deadline :: number) then
				if phase ~= "Failed" then setPhase("Failed", now) end
				for _, player in run.players do
					if present(player, room, index, run) then faint(player, "failed the inspection audit") end
				end
			elseif now >= phaseEnd then
				if phase == "Move" then
					phaseEnd = now + Config.WarningSeconds
					setPhase("Warning", phaseEnd)
				elseif phase == "Warning" then
					table.clear(anchors)
					table.clear(detected)
					for _, player in run.players do
						local root = present(player, room, index, run)
						if root then anchors[player] = root.Position end
					end
					phaseEnd = now + Config.ScanSeconds
					setPhase("Scan", phaseEnd)
				else
					phaseEnd = now + Config.MoveSeconds
					setPhase("Move", phaseEnd)
				end
			end
			if phase == "Scan" then
				for _, player in run.players do
					local root = present(player, room, index, run)
					if root and not detected[player] then
						local anchor = anchors[player]
						if not anchor then
							anchors[player] = root.Position
						elseif (root.Position - anchor).Magnitude > Config.MovementTolerance then
							detected[player] = true
							local count = (strikes[player] or 0) + 1
							strikes[player] = count
							room:SetAttribute("InspectionViolations", count)
							Feedback.Send(player, "InspectionViolation", { count = count, max = Config.MaxViolations })
							if count >= Config.MaxViolations then
								faint(player, "moved during the inspection scan")
								strikes[player] = 0
							end
						end
					end
				end
			end
			task.wait(Config.Tick)
		end
	end)
end

function InspectionService.Init()
	Rooms.OnRoomGenerated(function(room: Model, index: number, run: any)
		if room:GetAttribute("RunChallenge") == "InspectionSweep" then setup(room, index, run) end
	end)
end

function InspectionService.DebugAuthorize(player: Player, room: Model, terminal: number): boolean
	assert(game:GetService("RunService"):IsStudio(), "Studio only")
	local machines = room:FindFirstChild("Challenge")
	local console = machines and machines:FindFirstChild(`Clearance{terminal}`)
	local activate = console and activators[console :: BasePart]
	return if activate then activate(player) else false
end

function InspectionService.Start() end

return InspectionService
