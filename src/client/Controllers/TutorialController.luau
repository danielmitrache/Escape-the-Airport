--!strict
-- The first-time tutorial on screen: a trail of glowing chevrons on the floor, from the player to
-- where the current step points (TutorialTarget), with a bouncing marker over the target. The path
-- comes from Pathfinding, so it goes around things. Almost no text: a big F when the flashlight is
-- the step, a small Skip button, and a banner at the end. The server owns the step and the target.

local Players = game:GetService("Players")
local PathfindingService = game:GetService("PathfindingService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AllConfig = require(Shared:WaitForChild("Config") :: ModuleScript) :: any
local Config = AllConfig.Tutorial
local Feedback = require(script.Parent:WaitForChild("FeedbackController") :: ModuleScript) :: any
local TouchButtons = require(script.Parent:WaitForChild("TouchButtons") :: ModuleScript) :: any

local CHEVRON_ARM = 2.2
local CHEVRON_ANGLE = math.rad(48)
local FLOOR_LIFT = 0.08
local STOP_SHORT = 2.5

local TutorialController = {}

local player: Player
local folder: Folder
local chevrons: { Model } = {}
local shown = 0
local marker: Part
local markerGui: BillboardGui
local gui: ScreenGui
local keyHint: Frame
local skipButton: TextButton
local pathVersion = 0
local lightHighlighted = false

local function newPart(name: string, size: Vector3, parent: Instance): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.Color = Config.ArrowColor
	part.Size = size
	part.Parent = parent
	return part
end

-- A ">" lying flat, its tip at the pivot, pointing along the pivot's LookVector.
local function makeChevron(): Model
	local model = Instance.new("Model")
	model.Name = "Chevron"
	local tip = newPart("Tip", Vector3.new(0.2, 0.2, 0.2), model)
	tip.Transparency = 1
	model.PrimaryPart = tip
	for _, side in { -1, 1 } do
		local arm = newPart("Arm", Vector3.new(0.5, 0.1, CHEVRON_ARM), model)
		-- From the tip, back and out to one side.
		arm.CFrame = CFrame.Angles(0, side * CHEVRON_ANGLE, 0) * CFrame.new(0, 0, CHEVRON_ARM / 2)
	end
	-- Arms are placed relative to the tip at the origin; PivotTo moves the whole thing.
	model.Parent = folder
	return model
end

local function getChevron(i: number): Model
	local chevron = chevrons[i]
	if not chevron then
		chevron = makeChevron()
		chevrons[i] = chevron
	end
	return chevron
end

local function floorAt(position: Vector3): Vector3?
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local exclude: { Instance } = { folder }
	if player.Character then
		table.insert(exclude, player.Character)
	end
	params.FilterDescendantsInstances = exclude
	local hit = workspace:Raycast(position + Vector3.new(0, 3, 0), Vector3.new(0, -12, 0), params)
	return hit and hit.Position + hit.Normal * FLOOR_LIFT
end

-- Points every ArrowSpacing studs along a path of positions, skipping the first stretch and
-- stopping a little before the end.
local function resample(points: { Vector3 }): { { position: Vector3, direction: Vector3 } }
	local result = {}
	local total = 0
	local lengths = {}
	for i = 2, #points do
		local length = (points[i] - points[i - 1]).Magnitude
		lengths[i] = length
		total += length
	end
	local distance = if player:GetAttribute("RunId") ~= nil then Config.ArrowStartInRun else Config.ArrowStart
	local segment = 2
	local walked = 0
	while distance < total - STOP_SHORT and #result < Config.MaxArrows and segment <= #points do
		local length = lengths[segment]
		if walked + length >= distance and length > 0 then
			local a, b = points[segment - 1], points[segment]
			local t = (distance - walked) / length
			local direction = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
			if direction.Magnitude > 0.01 then
				table.insert(result, { position = a:Lerp(b, t), direction = direction.Unit })
			end
			distance += Config.ArrowSpacing
		else
			walked += length
			segment += 1
		end
	end
	return result
end

local function hideArrows()
	for i = 1, #chevrons do
		chevrons[i]:PivotTo(CFrame.new(0, -1000, 0))
	end
	shown = 0
end

local function computePath(from: Vector3, to: Vector3): { Vector3 }
	local path = PathfindingService:CreatePath({ AgentRadius = 1.5, AgentHeight = 5, AgentCanJump = true, WaypointSpacing = 2 })
	-- A target on a door or in a hiding spot can sit inside geometry; try just in front of it too.
	local flat = Vector3.new(from.X - to.X, 0, from.Z - to.Z)
	local nearer = if flat.Magnitude > 0.1 then to + flat.Unit * 3 else to
	for _, goal in { to, nearer } do
		local ok = pcall(function()
			path:ComputeAsync(from, goal)
		end)
		if ok and path.Status == Enum.PathStatus.Success then
			local points = {}
			for _, waypoint in path:GetWaypoints() do
				table.insert(points, waypoint.Position)
			end
			table.insert(points, Vector3.new(to.X, points[#points].Y, to.Z))
			return points
		end
	end
	return { from, to }
end

local function drawPath(points: { Vector3 })
	local samples = resample(points)
	local count = 0
	for _, sample in samples do
		local floor = floorAt(sample.position)
		if floor then
			count += 1
			getChevron(count):PivotTo(CFrame.lookAt(floor, floor + sample.direction))
		end
	end
	for i = count + 1, #chevrons do
		chevrons[i]:PivotTo(CFrame.new(0, -1000, 0))
	end
	shown = count
end

local function getTarget(): Vector3?
	return player:GetAttribute("TutorialTarget") :: Vector3?
end

local function isActive(): boolean
	local step = player:GetAttribute("TutorialStep") :: string?
	return step ~= nil and step ~= "Done"
end

local function pathLoop()
	while true do
		pathVersion += 1
		local mine = pathVersion
		local target = getTarget()
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if isActive() and target and root then
			local points = computePath(root.Position - Vector3.new(0, 2.5, 0), target)
			-- Still the same target after the wait.
			if mine == pathVersion and getTarget() == target then
				drawPath(points)
			end
		else
			hideArrows()
		end
		task.wait(Config.PathInterval)
	end
end

local function refreshUi()
	local active = isActive()
	local step = player:GetAttribute("TutorialStep")
	gui.Enabled = active
	-- The flashlight's step: a big F on a computer; on a touch screen the Light button glows instead.
	local flashlightStep = active and step == "Flashlight"
	local touch = UserInputService.TouchEnabled
	keyHint.Visible = flashlightStep and not touch
	if touch and flashlightStep ~= lightHighlighted then
		lightHighlighted = flashlightStep
		TouchButtons.SetHighlight("Light", flashlightStep, Config.ArrowColor)
	end
	local target = getTarget()
	marker.Position = if active and target then target else Vector3.new(0, -1000, 0)
	markerGui.Enabled = active and target ~= nil
	if not active or not target then
		hideArrows()
	end
end

local function buildUi()
	gui = Instance.new("ScreenGui")
	gui.Name = "TutorialHUD"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 40
	gui.Enabled = false

	keyHint = Instance.new("Frame")
	keyHint.Name = "KeyHint"
	keyHint.AnchorPoint = Vector2.new(0.5, 0.5)
	keyHint.Position = UDim2.fromScale(0.5, 0.62)
	keyHint.Size = UDim2.fromOffset(96, 96)
	keyHint.BackgroundColor3 = Color3.fromRGB(25, 25, 30)
	keyHint.BackgroundTransparency = 0.2
	keyHint.Visible = false
	keyHint.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 14)
	corner.Parent = keyHint
	local stroke = Instance.new("UIStroke")
	stroke.Color = Config.ArrowColor
	stroke.Thickness = 3
	stroke.Parent = keyHint
	local key = Instance.new("TextLabel")
	key.Size = UDim2.fromScale(1, 1)
	key.BackgroundTransparency = 1
	key.Font = Enum.Font.GothamBlack
	key.TextScaled = true
	key.TextColor3 = Config.ArrowColor
	key.Text = "F"
	key.Parent = keyHint
	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, 14)
	padding.PaddingBottom = UDim.new(0, 14)
	padding.Parent = key
	local scale = Instance.new("UIScale")
	scale.Parent = keyHint
	TweenService:Create(scale, TweenInfo.new(0.5, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Scale = 1.15 }):Play()

	skipButton = Instance.new("TextButton")
	skipButton.Name = "Skip"
	-- Top right: bottom left is the thumbstick on phones.
	skipButton.AnchorPoint = Vector2.new(1, 0)
	skipButton.Position = UDim2.new(1, -16, 0, 8)
	skipButton.Size = UDim2.fromOffset(150, 30)
	skipButton.BackgroundColor3 = Color3.fromRGB(25, 25, 30)
	skipButton.BackgroundTransparency = 0.4
	skipButton.Font = Enum.Font.GothamBold
	skipButton.TextScaled = true
	skipButton.TextColor3 = Color3.fromRGB(200, 200, 195)
	skipButton.Text = "SKIP TUTORIAL"
	skipButton.Parent = gui
	local skipCorner = Instance.new("UICorner")
	skipCorner.CornerRadius = UDim.new(0, 8)
	skipCorner.Parent = skipButton
	local skipPadding = Instance.new("UIPadding")
	skipPadding.PaddingTop = UDim.new(0, 6)
	skipPadding.PaddingBottom = UDim.new(0, 6)
	skipPadding.Parent = skipButton
	-- Two clicks, so it is not skipped by accident.
	local armed = false
	skipButton.Activated:Connect(function()
		if armed then
			(ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("TutorialSkip") :: RemoteEvent):FireServer()
			return
		end
		armed = true
		skipButton.Text = "SURE? CLICK AGAIN"
		task.delay(3, function()
			armed = false
			skipButton.Text = "SKIP TUTORIAL"
		end)
	end)
	gui.Parent = player:WaitForChild("PlayerGui")

	-- The marker over the target: a bouncing arrow, seen through walls.
	marker = Instance.new("Part")
	marker.Name = "TutorialMarker"
	marker.Anchored = true
	marker.CanCollide = false
	marker.CanQuery = false
	marker.CanTouch = false
	marker.Transparency = 1
	marker.Size = Vector3.new(0.2, 0.2, 0.2)
	marker.Position = Vector3.new(0, -1000, 0)
	marker.Parent = folder
	markerGui = Instance.new("BillboardGui")
	markerGui.Size = UDim2.fromOffset(84, 84)
	markerGui.AlwaysOnTop = true
	markerGui.LightInfluence = 0
	markerGui.Enabled = false
	markerGui.Adornee = marker
	markerGui.Parent = marker
	local arrow = Instance.new("TextLabel")
	arrow.Size = UDim2.fromScale(1, 1)
	arrow.BackgroundTransparency = 1
	arrow.Font = Enum.Font.GothamBlack
	arrow.TextScaled = true
	arrow.TextColor3 = Config.ArrowColor
	arrow.TextStrokeTransparency = 0.3
	arrow.Text = "▼"
	arrow.Parent = markerGui
end

function TutorialController.Start()
	player = Players.LocalPlayer
	folder = Instance.new("Folder")
	folder.Name = "TutorialArrows"
	folder.Parent = workspace
	buildUi()

	local lastStep = player:GetAttribute("TutorialStep")
	player:GetAttributeChangedSignal("TutorialStep"):Connect(function()
		local step = player:GetAttribute("TutorialStep")
		if step == "Done" and lastStep == "Release" then
			Feedback.PlaySound(AllConfig.Feedback.RecordSoundId, 0.8)
			Feedback.Banner("TUTORIAL COMPLETE", "Go deeper. Rarer suitcases wait further in.", Config.ArrowColor, 1.3)
		elseif step ~= lastStep and step ~= "Done" and lastStep ~= nil then
			-- Each step done: a small tick.
			Feedback.PlaySound(AllConfig.Feedback.PickupSoundId, 0.4, 1.3)
		end
		lastStep = step
		refreshUi()
	end)
	player:GetAttributeChangedSignal("TutorialTarget"):Connect(function()
		refreshUi()
		pathVersion += 1
	end)
	refreshUi()
	task.spawn(pathLoop)

	-- The trail runs forward, towards the target; the marker bobs.
	RunService.RenderStepped:Connect(function()
		if not gui.Enabled then
			return
		end
		local t = os.clock()
		for i = 1, shown do
			local wave = (math.sin(i * 0.7 - t * 6) + 1) / 2
			for _, part in chevrons[i]:GetChildren() do
				if part.Name == "Arm" then
					(part :: BasePart).Transparency = 0.1 + wave * 0.65
				end
			end
		end
		markerGui.StudsOffsetWorldSpace = Vector3.new(0, 3 + math.abs(math.sin(t * 3)) * 0.8, 0)
	end)
end

return TutorialController
