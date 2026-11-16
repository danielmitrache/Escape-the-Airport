--!strict
-- THE SEALED LAB, on the server (the wing is built by Rooms/SealedLab, placed by WingService).
-- Per wing: the code, A, B and C in a shuffled order (blinked in Morse once each time START is pressed:
-- LabController reads the wing's MorseCode and MorseStartedAt), three valves A, B, C, the gas, the sealed
-- return door and the case with the prize. First entry seals the door and starts the purge. A right
-- valve in order takes a third off the gas; a wrong one restarts the sequence, brings the gas back in
-- full and costs a gulp of Malaise. The third right valve clears the gas, opens the case and the door.
-- Everything is validated here: the run, the wing the player is in, the distance, the order.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = (require(Shared:WaitForChild("Config") :: ModuleScript) :: any).Lab
local MalaiseConfig = (require(Shared:WaitForChild("Config") :: ModuleScript) :: any).Malaise
local Services = script.Parent
local RunService = require(Services:WaitForChild("RunService") :: ModuleScript) :: any
local Suitcases = require(Services:WaitForChild("SuitcaseService") :: ModuleScript) :: any
local Feedback = require(Services.Parent:WaitForChild("Util"):WaitForChild("Feedback") :: ModuleScript) :: any
local GasKit = require(Services.Parent:WaitForChild("Util"):WaitForChild("GasKit") :: ModuleScript) :: any

local LabService = {}

local AMBER = Color3.fromRGB(240, 170, 60)
local GREEN = Color3.fromRGB(110, 240, 150)
local RED = Color3.fromRGB(240, 70, 60)

type Lab = {
	wing: Model,
	index: number,
	run: any,
	code: { string },
	stage: number,
	sealed: boolean,
	started: boolean,
	vented: boolean,
	sealing: boolean,
	lamps: { [number]: BasePart },
	letters: { [number]: string },
	prize: Model?,
}

local labs: { [Model]: Lab } = {}
local activators: { [BasePart]: (Player) -> boolean } = {}

local function setStatus(lab: Lab, top: string, bottom: string, color: Color3)
	local status = lab.wing:FindFirstChild("LabStatus", true)
	if status then
		local a = status:FindFirstChild("Line1", true) :: TextLabel?
		local b = status:FindFirstChild("Line2", true) :: TextLabel?
		if a then a.Text, a.TextColor3 = top, color end
		if b then b.Text = bottom end
	end
end

local function returnPrompt(lab: Lab): ProximityPrompt?
	local door = lab.wing:FindFirstChild("ReturnDoor") :: Model?
	local panel = door and door.PrimaryPart
	return if panel then panel:FindFirstChildOfClass("ProximityPrompt") else nil
end

local function setSealed(lab: Lab, sealed: boolean)
	lab.sealed = sealed
	lab.wing:SetAttribute("Sealed", sealed)
	local prompt = returnPrompt(lab)
	if prompt then
		prompt.Enabled = not sealed
	end
end

-- The gas follows the stage: full at 0, a third less per right valve, gone once vented.
local function setGas(lab: Lab)
	local share = if lab.vented then 0 else 1 - lab.stage / 3
	lab.wing:SetAttribute("PurgeRise", Config.RisePerSecond * share)
	lab.wing:SetAttribute("Purging", lab.started and not lab.vented)
	lab.wing:SetAttribute("VentStage", if lab.vented then 3 else lab.stage)
	local gas = lab.wing:FindFirstChild("PurgeVents")
	if gas and lab.started then
		for _, d in gas:GetDescendants() do
			if d:IsA("ParticleEmitter") and d.Name == "Fog" then
				d.Rate = ((d:GetAttribute("FullRate") :: number?) or d.Rate) * math.max(share, 0)
				d.Enabled = share > 0
			elseif d:IsA("ParticleEmitter") and d.Name == "Jet" then
				d.Enabled = share > 0
			elseif d:IsA("Sound") and d.Name == "PurgeHiss" then
				d.Volume = 0.55 * share
			end
		end
	end
end

local function resetLamps(lab: Lab)
	for _, lamp in lab.lamps do
		lamp.Color = AMBER
	end
end

local function vent(lab: Lab)
	lab.vented = true
	setGas(lab)
	setSealed(lab, false)
	lab.wing:SetAttribute("Vented", true)
	setStatus(lab, "VENTILATION RESTORED", "CASE UNSEALED · DOOR RELEASED", GREEN)
	local front = lab.wing:FindFirstChild("CaseFront", true)
	if front and front:IsA("BasePart") then
		front.CanCollide = false
		TweenService:Create(front, TweenInfo.new(1.6), { CFrame = front.CFrame + Vector3.new(0, 4.4, 0) }):Play()
	end
end

local function inLab(player: Player, lab: Lab, part: BasePart): boolean
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	return not lab.run.ended and lab.wing.Parent ~= nil and RunService.GetRun(player) == lab.run
		and player:GetAttribute("InWing") == lab.index and player:GetAttribute("Downed") ~= true
		and root ~= nil and humanoid ~= nil and humanoid.Health > 0
		and (root.Position - part.Position).Magnitude <= Config.ValveDistance + 2
end

local function turn(lab: Lab, slot: number, wheel: BasePart, player: Player): boolean
	if lab.vented or not lab.started or not inLab(player, lab, wheel) then
		return false
	end
	local letter = lab.letters[slot]
	if letter == lab.code[lab.stage + 1] then
		lab.stage += 1
		lab.lamps[slot].Color = GREEN
		Feedback.Send(player, "WardMechanism", { action = "Switch", part = wheel })
		TweenService:Create(wheel, TweenInfo.new(0.8), { CFrame = wheel.CFrame * CFrame.Angles(math.rad(180), 0, 0) }):Play()
		if lab.stage >= #lab.code then
			vent(lab)
			Feedback.Send(player, "WardMechanism", { action = "Gate", part = wheel })
		else
			setGas(lab)
			setStatus(lab, `VENTILATION {lab.stage}/3`, "PRESS START · TURN A, B, C IN THE LIGHT'S ORDER", AMBER)
		end
		return true
	end
	-- Wrong: back to the start, the gas in full, and a gulp of it.
	lab.stage = 0
	resetLamps(lab)
	lab.lamps[slot].Color = RED
	task.delay(1.2, function()
		if not lab.vented and lab.stage == 0 then lab.lamps[slot].Color = AMBER end
	end)
	setGas(lab)
	setStatus(lab, "WRONG VALVE · PRESSURE SURGE", "PRESS START TO HEAR THE CODE AGAIN", RED)
	for _, p in Players:GetPlayers() do
		if RunService.GetRun(p) == lab.run and p:GetAttribute("InWing") == lab.index and p:GetAttribute("DebugGodMode") ~= true then
			local value = ((p:GetAttribute("Malaise") :: number?) or 0) + Config.WrongPenalty
			p:SetAttribute("Malaise", math.min(value, MalaiseConfig.Max - 0.01))
		end
	end
	local burst = lab.wing:FindFirstChild("PurgeBurst", true)
	if burst and burst:IsA("Sound") then burst:Play() end
	Feedback.Send(player, "WardMechanism", { action = "Reset", part = wheel })
	return false
end

-- WingService: a new Sealed Lab for a run.
function LabService.SetupWing(wing: Model, index: number, run: any)
	local rng = Random.new((run.seed * 7 + index * 131) % 2147483647)
	-- The code is A, B and C in a shuffled order; the valves get the three letters in another.
	local function shuffled(): { string }
		local list = table.clone(Config.Letters)
		for i = #list, 2, -1 do
			local j = rng:NextInteger(1, i)
			list[i], list[j] = list[j], list[i]
		end
		return list
	end
	local code = shuffled()
	local labels = shuffled()
	local lab: Lab = {
		wing = wing, index = index, run = run, code = code, stage = 0,
		sealed = false, started = false, vented = false, sealing = false, lamps = {}, letters = {}, prize = nil,
	}
	labs[wing] = lab
	wing:SetAttribute("MorseCode", table.concat(code))
	wing:SetAttribute("VentStage", 0)
	wing:SetAttribute("PurgeRise", 0)
	local folder = wing:FindFirstChild("Lab") :: Folder
	for slot = 1, #labels do
		lab.letters[slot] = labels[slot]
	end
	-- START: the lamp blinks the code once, from now (LabController reads MorseStartedAt).
	local button = folder:FindFirstChild("StartButton") :: BasePart?
	if button then
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "LabStart"
		prompt.ActionText, prompt.ObjectText = "Play the code", "VENT CODE"
		prompt.HoldDuration, prompt.MaxActivationDistance = 0, Config.ValveDistance
		prompt.RequiresLineOfSight = false
		prompt.Parent = button
		local lastPress = 0
		prompt.Triggered:Connect(function(player: Player)
			if lab.vented or not inLab(player, lab, button) or os.clock() - lastPress < Config.ReplayCooldown then
				return
			end
			lastPress = os.clock()
			wing:SetAttribute("MorseStartedAt", workspace:GetServerTimeNow())
			Feedback.Send(player, "WardMechanism", { action = "Switch", part = button })
		end)
	end
	for _, d in folder:GetChildren() do
		local slot = d:GetAttribute("Slot") :: number?
		if slot and d:IsA("BasePart") then
			if d.Name == "ValvePlate" then
				local label = d:FindFirstChild("Letter", true) :: TextLabel?
				if label then label.Text = lab.letters[slot] end
			elseif d.Name == "ValveLamp" then
				lab.lamps[slot] = d
			elseif d.Name == "ValveWheel" then
				local prompt = Instance.new("ProximityPrompt")
				prompt.Name = "LabValve"
				prompt.ActionText, prompt.ObjectText = "Turn valve", `VENT VALVE {lab.letters[slot]}`
				prompt.HoldDuration, prompt.MaxActivationDistance = Config.ValveHold, Config.ValveDistance
				prompt.RequiresLineOfSight = false
				prompt.Exclusivity = Enum.ProximityPromptExclusivity.OnePerButton
				prompt.Parent = d
				local wheel = d
				local function activate(player: Player): boolean
					return turn(lab, slot, wheel, player)
				end
				activators[d] = activate
				prompt.Triggered:Connect(activate)
			end
		end
	end
	-- The prize: two rows rarer than the room, behind glass until the lab is vented.
	local point = (wing:FindFirstChild("Spawns") :: Folder):FindFirstChild("Suitcase") :: Attachment
	lab.prize = Suitcases.PlaceAt(wing, CFrame.new(point.WorldPosition), index, run, Config.RowsDeeper)
	if lab.prize then lab.prize:SetAttribute("LabPrize", true) end
	setStatus(lab, "SPECIMEN STORE · SEALED", "PRESS START · TURN A, B, C IN THE LIGHT'S ORDER", AMBER)
	wing.Destroying:Connect(function()
		labs[wing] = nil
		for _, d in folder:GetChildren() do activators[d :: any] = nil end
	end)
end

-- Someone of the run is inside, on their feet.
local function anyoneInside(lab: Lab): boolean
	for _, p in lab.run.players do
		local humanoid = p.Character and p.Character:FindFirstChildOfClass("Humanoid")
		if p:GetAttribute("InWing") == lab.index and p:GetAttribute("Downed") ~= true and humanoid and humanoid.Health > 0 then
			return true
		end
	end
	return false
end

-- The door seals Config.SealDelay after someone is inside, so a group can come in together. A sealed
-- lab with nobody left inside on their feet (they fainted or left the run) opens its door again, with
-- its gas and its progress as they are, for the rest of the group; it seals again once someone is in.
local function sealSoon(lab: Lab)
	if lab.sealing or lab.sealed then
		return
	end
	lab.sealing = true
	setStatus(lab, "DOOR SEALING", "PRESS START · TURN A, B, C IN THE LIGHT'S ORDER", AMBER)
	task.delay(Config.SealDelay, function()
		lab.sealing = false
		if lab.vented or lab.run.ended or not lab.wing.Parent or not anyoneInside(lab) then
			return
		end
		setSealed(lab, true)
		setStatus(lab, "DOOR SEALED · GAS PURGE", "PRESS START · TURN A, B, C IN THE LIGHT'S ORDER", AMBER)
	end)
end

local function watchDoor(lab: Lab)
	while not lab.vented and not lab.run.ended and lab.wing.Parent do
		local inside = anyoneInside(lab)
		if lab.sealed and not inside then
			setSealed(lab, false)
			setStatus(lab, "DOOR RELEASED", "NOBODY INSIDE · THE PURGE GOES ON", RED)
		elseif not lab.sealed and inside then
			sealSoon(lab)
		end
		task.wait(0.5)
	end
end

-- WingService, after a player arrives: the first arrival starts the purge and the door's watch.
function LabService.EnterWing(_player: Player, wing: Model)
	local lab = labs[wing]
	if not lab or lab.vented or lab.started then
		return
	end
	lab.started = true
	wing:SetAttribute("Dark", true)
	setGas(lab)
	local gas = wing:FindFirstChild("PurgeVents")
	if gas then GasKit.Start(gas) end
	sealSoon(lab)
	task.spawn(watchDoor, lab)
end

function LabService.IsSealed(wing: Model): boolean
	local lab = labs[wing]
	return lab ~= nil and lab.sealed
end

function LabService.Init()
	-- The case stays shut until the lab is vented.
	Suitcases.SetTakeGuard(function(_player: Player, model: Model): boolean
		if model:GetAttribute("LabPrize") ~= true then
			return true
		end
		local wing = model:FindFirstAncestorOfClass("Model")
		while wing and not labs[wing] do
			wing = wing:FindFirstAncestorOfClass("Model")
		end
		return wing ~= nil and labs[wing].vented
	end)
end

function LabService.Start() end

-- Studio QA: turn a valve as the player would (same checks).
function LabService.DebugTurn(player: Player, wing: Model, letter: string): boolean
	assert(game:GetService("RunService"):IsStudio(), "Studio only")
	local lab = labs[wing]
	if not lab then return false end
	for slot, l in lab.letters do
		if l == letter then
			for wheel, fn in activators do
				if wheel:IsDescendantOf(wing) and wheel:GetAttribute("Slot") == slot then
					return fn(player)
				end
			end
		end
	end
	return false
end

return LabService
