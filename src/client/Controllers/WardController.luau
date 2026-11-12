--!strict
-- Room-specific sound and authored fan rotors. Escape controls are validated by WardService.
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local CollectionService = game:GetService("CollectionService")
local ProximityPromptService = game:GetService("ProximityPromptService")
local RunUtil = require(RS.Shared.RunUtil)
local Bank = require(RS.Shared.WardSoundBank) :: any
local Feedback = require(script.Parent.FeedbackController)
local WardController = {}
local current: Model? = nil
local ambience: Sound? = nil
local rotors: { [Model]: CFrame } = {}
local scanLines: { [BasePart]: CFrame } = {}
local exhibitUntil: { [BasePart]: number } = {}
local nextClank = 0

local function changeRoom(room: Model?)
	if room == current then return end
	current = room
	local previous = ambience
	ambience = nil
	if previous then
		TweenService:Create(previous, TweenInfo.new(0.4), { Volume = 0 }):Play()
		task.delay(0.45, function() previous:Destroy() end)
	end
	if not room then return end
	local style = (room:GetAttribute("RoomAmbience") :: string?) or "Clinical"
	local entry = Bank.Ambience[style]
	if not entry then return end
	local sound = Instance.new("Sound")
	sound.Name, sound.SoundId = "WardRoomAmbience", entry.Id
	sound.Volume, sound.PlaybackSpeed, sound.Looped = 0, entry.Speed, true
	sound.Parent = SoundService
	local reverb = Instance.new("ReverbSoundEffect")
	reverb.DecayTime = if ((room:GetAttribute("CeilingHeight") :: number?) or 20) >= 35 then 2.8 else 1.2
	reverb.WetLevel, reverb.DryLevel = -20, 0
	reverb.Parent = sound
	ambience = sound
	sound:Play()
	TweenService:Create(sound, TweenInfo.new(0.8), { Volume = entry.Volume }):Play()
	nextClank = os.clock() + math.random(14, 26)
end

local function findRoom(run: Instance?): Model?
	local player = Players.LocalPlayer
	if not run or player:GetAttribute("InWing") ~= nil or player:GetAttribute("Downed") == true then return nil end
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local rooms = run:FindFirstChild("Rooms")
	if not root or not rooms then return nil end
	for _, room in rooms:GetChildren() do
		if room:IsA("Model") and room:GetAttribute("DistrictTier") == 3 then
			local cf, size = room:GetBoundingBox()
			local p = cf:PointToObjectSpace(root.Position)
			if math.abs(p.X) <= size.X / 2 and math.abs(p.Y) <= size.Y / 2 and math.abs(p.Z) <= size.Z / 2 then return room end
		end
	end
	return nil
end

local function rotorAdded(instance: Instance)
	if instance:IsA("Model") then rotors[instance] = instance:GetPivot() end
end

local function scanAdded(instance: Instance)
	if instance:IsA("BasePart") then scanLines[instance] = instance.CFrame end
end

-- Aquarium fish (WardDressing): each circles its column's axis at its own height and pace.
local fish: { [BasePart]: BasePart } = {}
local function fishAdded(instance: Instance)
	local model = instance.Parent
	local water = model and model:IsA("Model") and model.PrimaryPart
	if instance:IsA("BasePart") and water then fish[instance] = water end
end

local function swimFish(run: Instance, camera: Camera)
	local t = workspace:GetServerTimeNow()
	for body, water in fish do
		if body:IsDescendantOf(run) and (water.Position - camera.CFrame.Position).Magnitude < 70 then
			local orbit = (body:GetAttribute("Orbit") :: number?) or 0.8
			local speed = (body:GetAttribute("Speed") :: number?) or 0.6
			local phase = (body:GetAttribute("Phase") :: number?) or 0
			local height = (body:GetAttribute("Height") :: number?) or 3
			local angle = t * speed + phase
			-- The column's water is a cylinder 5.9 tall whose bottom is 1 stud off the floor.
			local floorY = water.Position.Y - 3.95
			local at = Vector3.new(water.Position.X + math.cos(angle) * orbit, floorY + height + math.sin(t * 0.7 + phase) * 0.25, water.Position.Z + math.sin(angle) * orbit)
			local ahead = Vector3.new(-math.sin(angle), 0, math.cos(angle))
			body.CFrame = CFrame.lookAt(at, at + ahead) * CFrame.Angles(0, math.pi / 2, 0)
		end
	end
end

local function inspectExhibit(prompt: ProximityPrompt, player: Player)
	if player ~= Players.LocalPlayer then return end
	local control = prompt.Parent
	local room = current
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not room or not control or not control:IsA("BasePart") or not root
		or not CollectionService:HasTag(control, "WardExhibit") or not control:IsDescendantOf(room)
		or (root.Position - control.Position).Magnitude > 11
		or os.clock() < (exhibitUntil[control] or 0) then return end
	exhibitUntil[control] = os.clock() + 7
	local exhibit = control.Parent :: Model
	local label = exhibit:FindFirstChildWhichIsA("TextLabel", true)
	if label then label.Text = tostring(control:GetAttribute("ResultText")) end
	Feedback.PlaySound(Bank.Switch.Id, Bank.Switch.Volume, nil, control)
	local receiver = exhibit:FindFirstChild("ReceiverAssembly")
	if receiver and receiver:IsA("Model") then
		local rest = receiver:GetPivot()
		receiver:PivotTo(rest + Vector3.new(0, 1.1, 0))
		task.delay(5, function()
			if receiver.Parent then receiver:PivotTo(rest) end
		end)
	end
end

function WardController.Start()
	for _, instance in CollectionService:GetTagged("WardFan") do rotorAdded(instance) end
	CollectionService:GetInstanceAddedSignal("WardFan"):Connect(rotorAdded)
	CollectionService:GetInstanceRemovedSignal("WardFan"):Connect(function(instance) rotors[instance :: Model] = nil end)
	for _, instance in CollectionService:GetTagged("WardScanLine") do scanAdded(instance) end
	CollectionService:GetInstanceAddedSignal("WardScanLine"):Connect(scanAdded)
	CollectionService:GetInstanceRemovedSignal("WardScanLine"):Connect(function(instance) scanLines[instance :: BasePart] = nil end)
	CollectionService:GetInstanceRemovedSignal("WardExhibit"):Connect(function(instance) exhibitUntil[instance :: BasePart] = nil end)
	for _, instance in CollectionService:GetTagged("WardFish") do fishAdded(instance) end
	CollectionService:GetInstanceAddedSignal("WardFish"):Connect(fishAdded)
	CollectionService:GetInstanceRemovedSignal("WardFish"):Connect(function(instance) fish[instance :: BasePart] = nil end)
	ProximityPromptService.PromptTriggered:Connect(inspectExhibit)
	-- Fish every frame (the loop below runs at 10 Hz), only while a ward room is around.
	RunService.RenderStepped:Connect(function()
		local run = RunUtil.GetMyRun()
		local camera = workspace.CurrentCamera
		if run and camera and next(fish) then swimFish(run, camera) end
	end)
	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt: number)
		elapsed += dt
		if elapsed < 0.1 then return end
		elapsed = 0
		local run = RunUtil.GetMyRun()
		changeRoom(findRoom(run))
		local camera = workspace.CurrentCamera
		if run and camera then
			for rotor, rest in rotors do
				if rotor:IsDescendantOf(run) and (rest.Position - camera.CFrame.Position).Magnitude < 110 then
					rotor:PivotTo(rest * CFrame.Angles(0, workspace:GetServerTimeNow() * 3, 0))
				end
			end
			for line, rest in scanLines do
				if line:IsDescendantOf(run) and (rest.Position - camera.CFrame.Position).Magnitude < 100 then
					line.CFrame = rest * CFrame.new(0, math.sin(workspace:GetServerTimeNow() * 1.4) * ((line:GetAttribute("Stroke") :: number?) or 4), 0)
				end
			end
		end
		local room = current
		if room and os.clock() >= nextClank then
			nextClank = os.clock() + math.random(18, 30)
			local style = room:GetAttribute("RoomAmbience")
			if style == "Plant" or style == "Power" then
				Feedback.PlaySound(Bank.Impact.Id, Bank.Impact.Volume, 0.85, room.PrimaryPart)
			end
		end
	end)
	RS.Remotes.Feedback.OnClientEvent:Connect(function(kind: string, payload: any)
		if kind ~= "WardMechanism" or type(payload) ~= "table" then return end
		local entry = Bank[payload.action]
		if not entry then return end
		Feedback.PlaySound(entry.Id, entry.Volume, nil, if typeof(payload.part) == "Instance" then payload.part else nil)
	end)
end

return WardController
