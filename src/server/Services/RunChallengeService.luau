--!strict
local TweenService = game:GetService("TweenService")
local RoomService = require(script.Parent.RoomService)
local RunService = require(script.Parent.RunService)

local Challenges = {}
local READY = Color3.fromRGB(111, 237, 164)
local WAIT = Color3.fromRGB(244, 188, 77)
local STOP = Color3.fromRGB(230, 81, 70)

local function label(model: Instance, name: string): TextLabel
	return model:FindFirstChild(name, true) :: TextLabel
end

local function interaction(part: BasePart, object: string, action: string, hold: number): ProximityPrompt
	local prompt = Instance.new("ProximityPrompt")
	prompt.ObjectText, prompt.ActionText = object, action
	prompt.HoldDuration, prompt.MaxActivationDistance = hold, 9
	prompt.RequiresLineOfSight = false
	prompt.Parent = part
	return prompt
end

local function canInteract(run: any, index: number, player: Player, part: BasePart): boolean
	if run.ended or RunService.GetRun(player) ~= run or RunService.IsInTransition(player)
		or RoomService.GetCurrentDoor(run) ~= index or player:GetAttribute("Downed") == true then return false end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return root ~= nil and root:IsA("BasePart") and humanoid ~= nil and humanoid.Health > 0
		and humanoid.SeatPart == nil and (root.Position - part.Position).Magnitude <= 11
end

local function doorPrompt(room: Model): ProximityPrompt
	return (room.Door.PrimaryPart :: BasePart):FindFirstChildOfClass("ProximityPrompt") :: ProximityPrompt
end

local function complete(room: Model)
	room:SetAttribute("ChallengeCleared", true)
	local prompt = doorPrompt(room)
	prompt.ObjectText, prompt.ActionText = "Gate cleared", "Open"
end

local function move(part: BasePart, to: CFrame, duration: number)
	TweenService:Create(part, TweenInfo.new(duration, Enum.EasingStyle.Sine), {CFrame = to}):Play()
end

local function setupSorting(room: Model, index: number, run: any)
	local machines = room.Challenge
	local bag = machines.TaggedBag :: BasePart
	local origin = bag.CFrame
	local status = label(machines, "Status")
	local target = Random.new((run.seed + index * 73) % 2147483647):NextInteger(1, 3)
	local code = string.char(64 + target)
	local prompts: {ProximityPrompt} = {}
	local busy = false
	room:SetAttribute("TargetBelt", target)
	doorPrompt(room).ActionText = "Route the bag first"
	label(bag, "Tag").Text = `BELT {code}`
	status.Text = `BAG TAG     /     BELT {code}`
	for i = 1, 3 do
		local console = machines:FindFirstChild(`Route{i}`) :: BasePart
		local belt = machines:FindFirstChild(`Belt{i}`) :: BasePart
		local scanner = machines:FindFirstChild(`Scanner{i}`) :: BasePart
		local lane = string.char(64 + i)
		local prompt = interaction(console, `BELT {lane}`, "Route bag", 0.4)
		table.insert(prompts, prompt)
		prompt.Triggered:Connect(function(player)
			if busy or room:GetAttribute("ChallengeCleared") == true or not canInteract(run, index, player, console) then return end
			busy = true
			for _, button in prompts do button.Enabled = false end
			status.Text, status.TextColor3 = `ROUTING TO BELT {lane}`, WAIT
			-- Use the room's local axes because the generator can rotate the hall.
			local localOrigin = belt.CFrame:PointToObjectSpace(origin.Position)
			local toLane = origin + belt.CFrame:VectorToWorldSpace(Vector3.new(-localOrigin.X, 0, 22 - localOrigin.Z))
			move(bag, toLane, 0.45)
			task.wait(0.45)
			if run.ended or not room.Parent then return end
			local destination = origin + Vector3.new(scanner.Position.X - origin.X, 0, scanner.Position.Z - origin.Z)
			move(bag, destination, 2.25)
			task.wait(2.25)
			if run.ended or not room.Parent then return end
			if i == target then
				scanner.Color = READY
				status.Text, status.TextColor3 = "BAG ACCEPTED   /   GATE OPEN", READY
				complete(room)
			else
				scanner.Color = STOP
				status.Text, status.TextColor3 = `TRY BELT {code}  /  BAG RETURNING`, STOP
				move(bag, origin, 1.1)
				task.wait(1.1)
				if run.ended or not room.Parent then return end
				scanner.Color = WAIT
				for _, button in prompts do button.Enabled = true end
				busy = false
			end
		end)
	end
end

type Lane = {Shutter: BasePart, Rest: CFrame, Signal: BasePart, Readout: TextLabel, Open: boolean, Tween: Tween?}

local function inOpening(run: any, lane: Lane): boolean
	for _, player in run.players do
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			local offset = lane.Rest:PointToObjectSpace(root.Position)
			if math.abs(offset.X) < lane.Shutter.Size.X / 2 + 1.25 and math.abs(offset.Z) < 2.25
				and math.abs(offset.Y) < lane.Shutter.Size.Y / 2 + 1 then return true end
		end
	end
	return false
end

local function setLane(lane: Lane, open: boolean, closingSoon: boolean)
	if lane.Open ~= open then
		lane.Open = open
		if lane.Tween then lane.Tween:Cancel() end
		lane.Shutter.CanCollide = false
		local goal = lane.Rest * CFrame.new(0, if open then 10.4 else 0, 0)
		local tween = TweenService:Create(lane.Shutter, TweenInfo.new(0.4, Enum.EasingStyle.Sine), {CFrame = goal})
		lane.Tween = tween
		tween:Play()
	end
	if not open and (lane.Shutter.Position - lane.Rest.Position).Magnitude < 0.04 then
		lane.Shutter.CanCollide = true
	end
	lane.Signal.Color = if closingSoon then WAIT elseif open then READY else STOP
	lane.Readout.Text, lane.Readout.TextColor3 = if closingSoon then "CLOSING" elseif open then "GO" else "STAND BY", lane.Signal.Color
end

local function setupLockdown(room: Model, index: number, run: any)
	local machines = room.Challenge
	local reset = machines.Checkpoint :: BasePart
	local status = label(machines, "Status")
	local prompt = interaction(reset, "SECURITY CONSOLE", "Release lockdown", 0.65)
	doorPrompt(room).ActionText = "Release lockdown first"
	local lanes: {Lane} = {}
	for i = 1, 2 do
		local shutter = machines:FindFirstChild(`Shutter{i}`) :: BasePart
		local signal = machines:FindFirstChild(`Signal{i}`) :: BasePart
		lanes[i] = {Shutter = shutter, Rest = shutter.CFrame, Signal = signal, Readout = label(machines, `LaneStatus{i}`), Open = false, Tween = nil}
		setLane(lanes[i], false, false)
	end
	prompt.Triggered:Connect(function(player)
		if room:GetAttribute("ChallengeCleared") == true or not canInteract(run, index, player, reset) then return end
		prompt.Enabled = false
		status.Text, status.TextColor3 = "LOCKDOWN LIFTED   /   GATE OPEN", READY
		complete(room)
		for _, lane in lanes do setLane(lane, true, false) end
	end)
	task.defer(function()
		while not run.ended and room.Parent and RoomService.GetCurrentDoor(run) < index do
			task.wait(0.4)
		end
		local started = os.clock()
		local offset = Random.new((run.seed + index) % 2147483647):NextInteger(0, 1)
		while not run.ended and room.Parent and room:GetAttribute("ChallengeCleared") ~= true do
			local elapsed = os.clock() - started
			local activeLane = (math.floor(elapsed / 5) + offset) % 2 + 1
			for i, lane in lanes do
				local hold = not lane.Shutter.CanCollide and inOpening(run, lane)
				setLane(lane, i == activeLane or hold, i == activeLane and elapsed % 5 > 4)
			end
			task.wait(0.15)
		end
	end)
end

function Challenges.Init()
	RoomService.OnRoomGenerated(function(room, index, run)
		local challenge = room:GetAttribute("RunChallenge")
		if challenge == "BaggageSorting" then
			setupSorting(room, index, run)
		elseif challenge == "SecurityLockdown" then
			setupLockdown(room, index, run)
		end
	end)
end

function Challenges.Start() end

return Challenges
