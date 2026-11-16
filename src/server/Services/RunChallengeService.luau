--!strict
local TweenService = game:GetService("TweenService")
local RoomService = require(script.Parent.RoomService)
local RunService = require(script.Parent.RunService)
local Suitcases = require(script.Parent.SuitcaseService)
local Feedback = require(script.Parent.Parent.Util.Feedback)
local Teleport = require(script.Parent.Parent.Util.Teleport)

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

-- THE COMPACTOR (gate 20, Server/Rooms/BaggageCompactor). When a player comes in, the alarm sounds
-- and the ram closes in down the hall, shoving the heaps before it. Three release valves stop it,
-- one real one among three boxes in each third of the hall (its lamp blinks green). Open all three
-- and the ram draws back to show the exit and the prize. Contact trips the safety stop:
-- the attempt resets at the entrance without ending the run or taking anyone's items.
-- All decided here: the ram's position, safety resets and which valves are real.
local RAM_DELAY = 6
local RAM_SECONDS = 110 -- from its start to the entrance end of the hall
local RAM_END = -5 -- room space z the ram's face stops at, if nobody stops it first
local COMPACTOR_TICK = 0.05
local SAFETY_RETRACT_SECONDS = 2
-- Studio tests turn a valve as its prompt would (RunTester "turnValve").
local valveTurners: { [BasePart]: (Player) -> () } = {}
local GREEN = Color3.fromRGB(80, 255, 120)
local DARK_LAMP = Color3.fromRGB(40, 50, 40)

local function setupCompactor(room: Model, index: number, run: any)
	local machines = room:FindFirstChild("Challenge") :: Folder
	local ram = machines:FindFirstChild("Ram") :: BasePart
	local plinth = machines:FindFirstChild("Plinth") :: BasePart
	local board = machines:FindFirstChild("RamBoard") :: BasePart
	local pushables = machines:FindFirstChild("Pushables") :: Folder
	local entrance = room.PrimaryPart :: BasePart
	-- Room space: floor level under the entrance, -Z down the hall.
	local origin = entrance.CFrame * CFrame.new(0, -entrance.Size.Y / 2, 0)
	local startFace = origin:PointToObjectSpace(ram.Position).Z + ram.Size.Z / 2
	local face = startFace
	local stopped = false
	local started = false
	room:SetAttribute("CompactorPhase", "Waiting")
	doorPrompt(room).ActionText = "Open the 3 release valves first"
	local originals: { [BasePart]: { CF: CFrame, Color: Color3, Material: Enum.Material } } = {}
	for _, part in machines:GetDescendants() do
		if part:IsA("BasePart") then
			originals[part] = { CF = part.CFrame, Color = part.Color, Material = part.Material }
		end
	end
	-- Keep swallowed valves outside Workspace until reset; clean them up with the room.
	local swallowed = Instance.new("Folder")
	swallowed.Name = "SwallowedValves"

	-- Everything that rides on the ram (stripes, pistons, board, beacons) keeps its place relative to it.
	local riders: { { Part: BasePart, Relative: CFrame } } = {}
	for _, part in machines:GetChildren() do
		if part:IsA("BasePart") and part:GetAttribute("Offset") ~= nil then
			table.insert(riders, { Part = part, Relative = ram.CFrame:Inverse() * part.CFrame })
		end
	end
	local beacons: { PointLight } = {}
	for _, part in machines:GetChildren() do
		if part.Name == "AlarmBeacon" then
			local light = part:FindFirstChildWhichIsA("PointLight")
			if light then
				table.insert(beacons, light)
			end
		end
	end
	local function setRam(cf: CFrame)
		ram.CFrame = cf
		for _, rider in riders do
			rider.Part.CFrame = cf * rider.Relative
		end
	end
	local function placeRam()
		setRam(origin * CFrame.new(0, ram.Size.Y / 2, face - ram.Size.Z / 2))
		-- Shove whatever stands in front of the ram along with it.
		for _, part in pushables:GetChildren() do
			if part:IsA("BasePart") then
				local p = origin:PointToObjectSpace(part.Position)
				local back = p.Z - part.Size.Z / 2
				if back < face then
					part.CFrame = part.CFrame + origin:VectorToWorldSpace(Vector3.new(0, 0, face - back))
				end
			end
		end
	end

	-- The valves: in each third, one of the three boxes is real.
	local rng = Random.new((run.seed + index * 131) % 2147483647)
	local valves: { [BasePart]: { Real: boolean, Zone: number, Open: boolean } } = {}
	local opened = 0
	local function setStatus(text: string, color: Color3)
		local l = board:FindFirstChildWhichIsA("TextLabel", true)
		if l then
			l.Text, l.TextColor3 = text, color
		end
	end
	for zone = 1, 3 do
		local real = rng:NextInteger(1, 3)
		for k = 1, 3 do
			local box = machines:FindFirstChild(`Valve{zone}_{k}`) :: BasePart?
			if not box then
				continue
			end
			valves[box] = { Real = k == real, Zone = zone, Open = false }
			local prompt = interaction(box, "RELEASE VALVE", "Turn", 0.8)
			local function turn(player: Player)
				local valve = valves[box]
				if not started or stopped or valve.Open or box.Parent ~= machines or not canInteract(run, index, player, box) then
					return
				end
				local lamp = box:FindFirstChild("StatusLamp") :: BasePart?
				if not valve.Real then
					-- Seized up: the wheel does not turn. Time lost.
					prompt.ActionText = "Seized"
					prompt.Enabled = false
					if lamp then
						lamp.Color, lamp.Material = STOP, Enum.Material.Neon
					end
					return
				end
				valve.Open = true
				prompt.Enabled = false
				opened += 1
				if lamp then
					lamp.Color, lamp.Material = GREEN, Enum.Material.Neon
				end
				local wheel = box:FindFirstChild("Wheel") :: BasePart?
				if wheel then
					wheel.CFrame = wheel.CFrame * CFrame.Angles(math.rad(120), 0, 0)
				end
				setStatus(`MOVING COMPACTOR\nVALVES {opened} / 3  ·  KEEP CLEAR`, if opened < 3 then WAIT else READY)
				if opened >= 3 then
					stopped = true
				end
			end
			prompt.Triggered:Connect(turn)
			valveTurners[box] = turn
		end
	end

	-- The real valves' lamps blink green while the ram runs; the rest stay dark.
	local function blink(now: number)
		for box, valve in valves do
			local lamp = box:FindFirstChild("StatusLamp") :: BasePart?
			if lamp and valve.Real and not valve.Open then
				local on = now % 0.9 < 0.45
				lamp.Color = if on then GREEN else DARK_LAMP
				lamp.Material = if on then Enum.Material.Neon else Enum.Material.SmoothPlastic
			end
		end
	end

	local function playersInHall(): { Player }
		local inside = {}
		for _, player in run.players do
			if RunService.GetRun(player) ~= run or RunService.IsInTransition(player)
				or player:GetAttribute("Downed") == true or player:GetAttribute("InWing") ~= nil then continue end
			local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
			if not humanoid or humanoid.Health <= 0 then continue end
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			if root and root:IsA("BasePart") then
				local p = origin:PointToObjectSpace(root.Position)
				if p.Z < -2 and p.Z > startFace - 20 and math.abs(p.X) < 20 and p.Y > -5 and p.Y < 20 then
					table.insert(inside, player)
				end
			end
		end
		return inside
	end
	room.Destroying:Connect(function()
		for box in valves do valveTurners[box] = nil end
		swallowed:Destroy()
	end)

	task.defer(function()
		while not run.ended and room.Parent do
			-- Wait for someone to come in.
			while not run.ended and room.Parent and RoomService.GetCurrentDoor(run) ~= index do
				task.wait(0.3)
			end
			while not run.ended and room.Parent and #playersInHall() == 0 do
				task.wait(0.2)
			end
			if run.ended or not room.Parent then
				return
			end
			room:SetAttribute("CompactorPhase", "Starting")
			for _, light in beacons do
				light.Brightness = 3
				light.Color = STOP
				light:SetAttribute("BaseBrightness", 3)
				light:SetAttribute("PulseSpeed", 4)
				game:GetService("CollectionService"):AddTag(light, "DistrictPulse")
			end
			local grind = Instance.new("Sound")
			grind.SoundId = "rbxassetid://9112838943"
			grind.PlaybackSpeed = 0.45
			grind.Volume = 1.2
			grind.Looped = true
			grind.RollOffMaxDistance = 120
			grind.Parent = ram
			for remaining = RAM_DELAY, 1, -1 do
				setStatus(`STARTS IN {remaining}s\nFIND THE 3 GREEN VALVES`, STOP)
				task.wait(1)
				if run.ended or not room.Parent then break end
			end
			if run.ended or not room.Parent then grind:Destroy(); return end
			started = true
			room:SetAttribute("CompactorPhase", "Running")
			grind:Play()
			setStatus("MOVING COMPACTOR\nVALVES 0 / 3  ·  KEEP CLEAR", WAIT)
			local speed = (RAM_END - startFace) / RAM_SECONDS
			local retry = false
			while not run.ended and room.Parent and not stopped do
				local now = os.clock()
				face = math.min(face + speed * COMPACTOR_TICK, RAM_END)
				placeRam()
				blink(now)
				-- A valve the ram has reached is gone under it.
				for box, valve in valves do
					if not valve.Open and box.Parent and origin:PointToObjectSpace(box.Position).Z < face + 0.5 then
						box.Parent = swallowed
					end
				end
				-- A pressure edge trips before the ram traps anyone. Touching the moving wall
				-- restarts this attempt; it never faints a player or ends their run.
				for _, player in playersInHall() do
					local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
					if root and root:IsA("BasePart") then
						local p = origin:PointToObjectSpace(root.Position)
						if p.Z < face + 1.2 and p.Z > face - ram.Size.Z - 30 and math.abs(p.X) < 18 then
							retry = true
							break
						end
					end
				end
				if face >= RAM_END then retry = true end
				if retry then break end
				task.wait(COMPACTOR_TICK)
			end
			grind:Destroy()
			for _, light in beacons do
				game:GetService("CollectionService"):RemoveTag(light, "DistrictPulse")
				light.Color = if retry then WAIT else READY
				light.Brightness = 2
			end
			if run.ended or not room.Parent then
				return
			end
			if retry then
				started = false
				room:SetAttribute("CompactorPhase", "SafetyStop")
				setStatus("SAFETY STOP\nRETURNING TO START · TRY AGAIN", WAIT)
				local inside = playersInHall()
				for _, player in inside do
					Feedback.Send(player, "Toast", {text = "SAFETY STOP · Try the 3 green valves again. Your items are safe."})
				end
				task.wait(0.8)
				if run.ended or not room.Parent then return end
				-- Clear everyone from the machinery before restoring the heaps. Returning only
				-- this room's participants also leaves players elsewhere in a co-op run alone.
				inside = playersInHall()
				for i, player in inside do
					if RunService.GetRun(player) == run and not RunService.IsInTransition(player)
						and player:GetAttribute("Downed") ~= true and player:GetAttribute("InWing") == nil then
						local character = player.Character
						if character then
							local x = ((i - 1) % 3 - 1) * 2.6
							local z = -3 - math.floor((i - 1) / 3) * 2.6
							Teleport.To(character, origin * CFrame.new(x, 3.2, z))
						end
					end
				end
				local from, resetAt = face, os.clock()
				while os.clock() - resetAt < SAFETY_RETRACT_SECONDS and not run.ended and room.Parent do
					face = from + (startFace - from) * math.clamp((os.clock() - resetAt) / SAFETY_RETRACT_SECONDS, 0, 1)
					setRam(origin * CFrame.new(0, ram.Size.Y / 2, face - ram.Size.Z / 2))
					task.wait(COMPACTOR_TICK)
				end
				if run.ended or not room.Parent then return end
				-- Restore the authored layout, including heaps, wheels and swallowed valves.
				for part, original in originals do
					part.CFrame, part.Color, part.Material = original.CF, original.Color, original.Material
				end
				for box, valve in valves do
					box.Parent, valve.Open = machines, false
					local prompt = box:FindFirstChildOfClass("ProximityPrompt") :: ProximityPrompt
					prompt.Enabled, prompt.ActionText = true, "Turn"
				end
				for _, light in beacons do light.Brightness = 0 end
				face, opened, started, stopped = startFace, 0, false, false
				room:SetAttribute("CompactorPhase", "Waiting")
				setStatus("COMPACTOR RESET\nFIND THE 3 GREEN VALVES", WAIT)
				continue
			end
			-- Released: the ram draws back to where it started, then rises into its housing in the ceiling,
			-- showing the exit and the prize behind it.
			setStatus("PRESSURE RELEASED  ·  GATE OPEN", READY)
			local from = face
			local t0 = os.clock()
			while os.clock() - t0 < 3 and room.Parent do
				face = from + (startFace - from) * math.clamp((os.clock() - t0) / 3, 0, 1)
				placeRam()
				task.wait(COMPACTOR_TICK)
			end
			local rest = origin * CFrame.new(0, ram.Size.Y / 2, startFace - ram.Size.Z / 2)
			t0 = os.clock()
			while os.clock() - t0 < 3 and room.Parent do
				setRam(rest * CFrame.new(0, ram.Size.Y * math.clamp((os.clock() - t0) / 3, 0, 1), 0))
				task.wait(COMPACTOR_TICK)
			end
			ram.CanCollide = false
			ram.Transparency = 1
			for _, rider in riders do
				rider.Part.Transparency = 1
			end
			Suitcases.PlaceReward(room, plinth.CFrame * CFrame.new(0, plinth.Size.Y / 2, 0), index, run)
			complete(room)
			room:SetAttribute("CompactorPhase", "Cleared")
			break
		end
	end)
end

function Challenges.Init()
	RoomService.OnRoomGenerated(function(room, index, run)
		local challenge = room:GetAttribute("RunChallenge")
		if challenge == "BaggageCompactor" then
			setupCompactor(room, index, run)
		elseif challenge == "BaggageSorting" then
			setupSorting(room, index, run)
		elseif challenge == "SecurityLockdown" then
			setupLockdown(room, index, run)
		end
	end)
end

-- Studio only: the first player turns the named valve of their current room, as its prompt would.
function Challenges.DebugTurnValve(player: Player, room: Model, name: string): boolean
	assert(game:GetService("RunService"):IsStudio(), "Studio only")
	local box = (room:FindFirstChild("Challenge") :: Folder):FindFirstChild(name)
	local turn = box and valveTurners[box :: BasePart]
	if not turn then
		return false
	end
	turn(player)
	return true
end

function Challenges.Start() end

return Challenges
