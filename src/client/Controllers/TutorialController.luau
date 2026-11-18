--!strict
-- The first-time tutorial on screen: a trail of glowing chevrons on the floor, from the player to
-- where the current step points (TutorialTarget), with a bouncing marker over the target. The path
-- comes from Pathfinding, so it goes around things; it is worked out in the background and the trail
-- is drawn again every frame from where the player stands. Instructions, key prompts and UI/world
-- outlines explain the current lesson. The server owns progress and validates Continue requests.

local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local PathfindingService = game:GetService("PathfindingService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AllConfig = require(Shared:WaitForChild("Config") :: ModuleScript) :: any
local Config = AllConfig.Tutorial
local Feedback = require(script.Parent:WaitForChild("FeedbackController") :: ModuleScript) :: any
local TouchButtons = require(script.Parent:WaitForChild("TouchButtons") :: ModuleScript) :: any
local ReleaseCinematic = require(script.Parent:WaitForChild("ReleaseCinematic") :: ModuleScript) :: any
local WindowUtil = require(script.Parent:WaitForChild("WindowUtil") :: ModuleScript) :: any
local InputHints = require(script.Parent:WaitForChild("InputHints") :: ModuleScript) :: any
local TutorialFocus = require(script.Parent:WaitForChild("TutorialFocus") :: ModuleScript)
local Toolbelt = require(script.Parent:WaitForChild("ToolbeltController") :: ModuleScript)

local CHEVRON_ARM = 2.2
local CHEVRON_ANGLE = math.rad(48)
local FLOOR_LIFT = 0.08
local STOP_SHORT = 2.5

local TutorialController = {}

local player: Player
local folder: Folder
local chevrons: { Model } = {}
local shown = 0
local targetArrow: TextLabel
local gui: ScreenGui
local keyHint: Frame
local skipButton: TextButton
local useHighlighted = false
local eatHighlighted = false
local keyText: TextLabel
local instruction: Frame
local instructionTitle: TextLabel
local instructionBody: TextLabel
local nextButton: TextButton
local uiFocus = TutorialFocus.New(Config.ArrowColor)
local fitInstructions: () -> ()
local focusTarget: GuiObject? = nil
local stepBegan = 0
local worldMarks: { [Instance]: Highlight } = {}
local INFO_STEPS = { FirstDoor = true, Income = true, UpgradeShop = true, OtherDoors = true, Collection = true }
local MESSAGES = {
	Terminal = { "YOUR FIRST RUN", "Enter the first terminal to search for lost suitcases." },
	Door1 = { "OPEN THE DOOR", "Follow the arrows and open the next door." },
	Flashlight = { "IT'S DARK IN HERE", "Turn on your flashlight to see where you are going." },
	PizzaPickup = { "EAT PIZZA TO REDUCE MALAISE", "Take the pizza slice on the floor. Save it for when you need it." },
	PizzaEat = { "EAT PIZZA TO REDUCE MALAISE", "Press G to eat the slice you are carrying." },
	Door2 = { "FEELING BETTER? KEEP GOING", "Pizza lowers Malaise. Follow the arrows to the next door." },
	Keycard = { "FIND THE KEYCARD", "The STAFF ONLY door is locked. Find its keycard." },
	Suitcase = { "TAKE THE SUITCASE", "Bring suitcases home to hatch your own ghosts." },
	Door3 = { "UNLOCK THE DOOR", "Use the keycard to open the way to EXIT." },
	Exit = { "EXTRACT WITH YOUR LOOT", "Use EXIT to bring your suitcase safely back to the hangar." },
	UpgradeBattery = { "YOUR FIRST UPGRADE", "You have $6,000 for upgrades. Buy Bigger Battery for $3,000." },
	UpgradeMalaise = { "PREPARE FOR LONGER RUNS", "Buy Malaise Resistance for $3,000." },
	Hatch = { "HATCH YOUR FIRST GHOST", "Follow the arrows to your suitcase and place it in an incubator." },
	Release = { "RELEASE YOUR GHOST", "Your first hatch takes only 10 seconds. Release it when it is ready." },
	FirstDoor = { "THIS IS WHERE YOU FIND GHOSTS", "Enter this terminal, find suitcases and extract to bring new ghosts home." },
	Income = { "GHOSTS PRODUCE CASH", "Active ghosts in your cell earn cash automatically. Better ghosts produce more." },
	UpgradeShop = { "UPGRADE TO GO FURTHER", "Buy upgrades at this desk to survive longer and reach deeper rooms." },
	OtherDoors = { "GO DEEPER FOR RARER GHOSTS", "Reach deeper gates to unlock these terminals and find rarer ghosts." },
	Collection = { "COLLECT EVERY GHOST", "Open the Index to see your collection. Find them all!" },
}
local MOBILE_MESSAGES = {
	Terminal = { "YOUR FIRST RUN", "Enter the first terminal to find suitcases." },
	Door1 = { "OPEN THE DOOR", "Follow the arrows to the next door." },
	Flashlight = { "USE YOUR FLASHLIGHT", "Tap Use to turn on your flashlight." },
	PizzaPickup = { "PICK UP THE PIZZA", "Tap TAKE on the slice to pick it up." },
	PizzaEat = { "EAT PIZZA", "Tap EAT to reduce Malaise." },
	Door2 = { "KEEP GOING", "Pizza lowers Malaise. Open the next door." },
	Keycard = { "FIND THE KEYCARD", "Use it to unlock the STAFF ONLY door." },
	Suitcase = { "TAKE THE SUITCASE", "Extract with it to hatch a ghost." },
	Door3 = { "UNLOCK THE DOOR", "Use the keycard and head to EXIT." },
	Exit = { "EXTRACT YOUR LOOT", "Use EXIT to bring the suitcase home." },
	UpgradeBattery = { "BUY BIGGER BATTERY", "Buy the highlighted $3,000 upgrade." },
	UpgradeMalaise = { "BUY MALAISE RESISTANCE", "Spend your remaining $3,000 here." },
	Hatch = { "HATCH YOUR GHOST", "Put your suitcase in an incubator." },
	Release = { "RELEASE YOUR GHOST", "Wait 10 seconds, then release it." },
	FirstDoor = { "FIND MORE GHOSTS", "Enter here. Find suitcases and extract." },
	Income = { "GHOSTS EARN CASH", "Active ghosts earn cash automatically." },
	UpgradeShop = { "GO FURTHER", "Buy upgrades here to survive longer." },
	OtherDoors = { "FIND RARER GHOSTS", "Go deeper to unlock rarer ghosts and terminals." },
	Collection = { "COLLECT THEM ALL", "Check the Index and find every ghost." },
}
-- The last path worked out (PathfindingService), for which target, and whether a new one is due.
local cachedPath: { Vector3 }? = nil
local pathTarget: Vector3? = nil
local pathDirty = true
-- Further than this from the path (studs, flat), the player has left it: a new path is worked out.
local OFF_PATH = 6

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

local function feetOf(root: BasePart): Vector3
	return root.Position - Vector3.new(0, 2.5, 0)
end

-- The cached path from where the player stands now: their feet, then the rest of the path after
-- the stretch nearest to them. nil when they have wandered off it (a new path is due).
local function trailFrom(points: { Vector3 }, feet: Vector3): { Vector3 }?
	local best, bestIndex = math.huge, #points
	for i = 2, #points do
		local a, b = points[i - 1], points[i]
		local ab = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
		local ap = Vector3.new(feet.X - a.X, 0, feet.Z - a.Z)
		local t = if ab.Magnitude > 0.01 then math.clamp(ap:Dot(ab) / ab:Dot(ab), 0, 1) else 0
		local distance = (ap - ab * t).Magnitude
		if distance < best then
			best, bestIndex = distance, i
		end
	end
	if best > OFF_PATH then
		return nil
	end
	local trail = { feet }
	for i = bestIndex, #points do
		table.insert(trail, points[i])
	end
	return trail
end

-- Pathfinding is too slow for every frame: the path is worked out here, in the background (on a
-- new target, when the player leaves it, and every PathInterval), and drawn every frame from where
-- the player stands (RenderStepped in Start).
local function pathLoop()
	local last = -math.huge
	while true do
		local target = getTarget()
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if isActive() and target and root and (pathDirty or target ~= pathTarget or os.clock() - last >= Config.PathInterval) then
			pathDirty = false
			last = os.clock()
			local points = computePath(feetOf(root), target)
			-- Still the same target after the wait.
			if getTarget() == target then
				cachedPath, pathTarget = points, target
			end
		end
		task.wait(0.05)
	end
end

local function drawTrail()
	local target = getTarget()
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not isActive() or not target or not root or not cachedPath or pathTarget ~= target then
		if shown > 0 then
			hideArrows()
		end
		return
	end
	local trail = trailFrom(cachedPath, feetOf(root))
	if trail then
		drawPath(trail)
	else
		pathDirty = true
	end
end

local function getUiTarget(step: string): GuiObject?
	local playerGui = player:FindFirstChildOfClass("PlayerGui")
	if not playerGui then return nil end
	if step == "Flashlight" and WindowUtil.IsMobile() then
		if Toolbelt.GetSelected() == "Flashlight" then return TouchButtons.GetButton("USE") end
		local belt = playerGui:FindFirstChild("ToolbeltHUD")
		local row = belt and belt:FindFirstChild("Row")
		return row and row:FindFirstChild("Flashlight") :: GuiObject?
	elseif step == "Income" then
		local hud = playerGui:FindFirstChild("MilesHUD")
		return hud and hud:FindFirstChild("Wallet") :: GuiObject?
	elseif step == "Collection" then
		local hud = playerGui:FindFirstChild("HangarMenuHUD")
		return hud and hud:FindFirstChild("IndexButton") :: GuiObject?
	elseif step == "UpgradeBattery" or step == "UpgradeMalaise" then
		local shop = playerGui:FindFirstChild("ShopHUD") :: ScreenGui?
		local window = shop and shop.Enabled and shop:FindFirstChild("Window")
		local list = window and window:FindFirstChild("List")
		local card = list and list:FindFirstChild(if step == "UpgradeBattery" then "Card_Battery" else "Card_Malaise")
		return card and card:FindFirstChild("Buy") :: GuiObject?
	end
	return nil
end

local function refreshWorldFocus(step: string, active: boolean)
	local found: { [Instance]: boolean } = {}
	local hangar = workspace:FindFirstChild("Hangar")
	if active and hangar then
		for _, model in hangar:GetChildren() do
			local start = model:GetAttribute("TerminalStartGate")
			if model:IsA("Model") and ((step == "FirstDoor" and start == 1)
				or (step == "OtherDoors" and typeof(start) == "number" and start > 1)
				or ((step == "UpgradeShop" or step == "UpgradeBattery" or step == "UpgradeMalaise") and model.Name == "Shop")) then
				found[model] = true
			end
		end
	end
	if active and step == "PizzaPickup" then
		local runs = workspace:FindFirstChild("Runs")
		local id = player:GetAttribute("RunId")
		local run = runs and id and runs:FindFirstChild(`Run_{id}`)
		for _, item in if run then run:GetDescendants() else {} do
			if item:IsA("Model") and item:GetAttribute("TutorialPizza") == true then found[item] = true end
		end
	end
	for model in found do
		if not worldMarks[model] then
			local highlight = Instance.new("Highlight")
			highlight.Name = "TutorialFocus"
			highlight.Adornee, highlight.DepthMode = model, Enum.HighlightDepthMode.AlwaysOnTop
			highlight.FillTransparency, highlight.OutlineTransparency = 1, 0
			highlight.OutlineColor = Config.ArrowColor
			highlight.Parent = folder
			worldMarks[model] = highlight
		end
	end
	for model, highlight in worldMarks do
		if not found[model] then highlight:Destroy(); worldMarks[model] = nil end
	end
end

-- SKIP TUTORIAL takes two presses (a click, a tap, or the controller's Select / View / Create), so
-- it is never skipped by accident.
local skipArmed = false
local function skipLabel(): string
	local gamepad = InputHints.UsingGamepad() and not WindowUtil.IsMobile()
	if skipArmed then
		return if gamepad then "SURE? PRESS AGAIN" else "SURE? CLICK AGAIN"
	end
	return if gamepad then `SKIP TUTORIAL [{InputHints.ButtonName(Enum.KeyCode.ButtonSelect)}]` else "SKIP TUTORIAL"
end
local function pressSkip()
	if skipArmed then
		(ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("TutorialSkip") :: RemoteEvent):FireServer()
		return
	end
	skipArmed = true
	skipButton.Text = skipLabel()
	task.delay(3, function()
		skipArmed = false
		skipButton.Text = skipLabel()
	end)
end

local function refreshUi()
	local active = isActive() and not ReleaseCinematic.IsPlaying() and player:GetAttribute("ExitBlackout") ~= true
	local step = player:GetAttribute("TutorialStep") or ""
	gui.Enabled = active
	-- On a controller, Select skips the tutorial (above) instead of Roblox's own "select a button";
	-- GamepadController picks the buttons of open windows itself. Back to Roblox's default after.
	if GuiService.AutoSelectGuiEnabled == active then GuiService.AutoSelectGuiEnabled = not active end
	local gamepad = InputHints.UsingGamepad() and not WindowUtil.IsMobile()
	skipButton.Text = skipLabel()
	nextButton.Text = if gamepad then `[{InputHints.ButtonName(Enum.KeyCode.ButtonA)}] CONTINUE` else "CONTINUE"
	local flashlightStep = active and step == "Flashlight"
	local eatStep = active and step == "PizzaEat"
	local touch = WindowUtil.IsMobile()
	keyHint.Visible = (flashlightStep or eatStep) and not touch
	keyText.Text = InputHints.Key(if eatStep then "G" else "F")
	local use, eat = touch and flashlightStep and Toolbelt.GetSelected() == "Flashlight", touch and eatStep
	if use ~= useHighlighted then
		useHighlighted = use
		TouchButtons.SetHighlight("USE", use, Config.ArrowColor)
	end
	if eat ~= eatHighlighted then
		eatHighlighted = eat
		TouchButtons.SetHighlight("Eat", eat, Config.ArrowColor)
	end
	local message = if touch then MOBILE_MESSAGES[step] else MESSAGES[step]
	instruction.Visible = active and message ~= nil
	if message then
		instructionTitle.Text, instructionBody.Text = message[1], message[2]
		if InputHints.UsingGamepad() and not touch then
			-- The controller's buttons (GamepadController; the slice's TAKE prompt is on Y / Triangle).
			local name = InputHints.ButtonName
			if step == "Flashlight" then
				instructionBody.Text = `Press {name(Enum.KeyCode.ButtonL2)} to turn on your flashlight.`
			elseif step == "PizzaPickup" then
				instructionBody.Text = `Press {name(Enum.KeyCode.ButtonY)} near the slice to pick it up. Then eat it to lower Malaise.`
			elseif step == "PizzaEat" then
				instructionBody.Text = `Press {name(Enum.KeyCode.ButtonB)} to eat the slice you are carrying.`
			elseif step == "Collection" then
				instructionBody.Text = `Press {name(Enum.KeyCode.DPadLeft)} to open the Index. Find them all!`
			elseif step == "UpgradeBattery" or step == "UpgradeMalaise" then
				instructionBody.Text = message[2] .. ` Press {name(Enum.KeyCode.ButtonX)} at the desk, then {name(Enum.KeyCode.ButtonA)} to buy.`
			end
		elseif step == "PizzaPickup" and not touch then
			instructionBody.Text = "Press R near the slice to pick it up. Then eat it to lower Malaise."
		end
	end
	nextButton.Visible = active and INFO_STEPS[step] == true
	fitInstructions()
	focusTarget = if active then getUiTarget(step) else nil
	-- On a controller the upgrade to buy is the selected button as soon as the desk window is open,
	-- not whichever card happens to be first.
	if gamepad and focusTarget and focusTarget:IsA("GuiButton") and (step == "UpgradeBattery" or step == "UpgradeMalaise")
		and GuiService.SelectedObject ~= focusTarget then
		GuiService.SelectedObject = focusTarget
	end
	refreshWorldFocus(step, active)
	local target = getTarget()
	targetArrow.Visible = active and target ~= nil and focusTarget == nil
	if not active then uiFocus.Clear() end
	if not active or not target then hideArrows() end
end

local function buildUi()
	gui = Instance.new("ScreenGui")
	gui.Name = "TutorialHUD"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 40
	gui.Enabled = false
	gui.IgnoreGuiInset = false

	instruction = Instance.new("Frame")
	instruction.Name = "Instructions"
	instruction.AnchorPoint = Vector2.new(0.5, 1)
	instruction.Position = UDim2.new(0.5, 0, 1, -16)
	instruction.Size = UDim2.fromOffset(650, 126)
	instruction.BackgroundColor3 = Color3.fromRGB(16, 23, 34)
	instruction.BackgroundTransparency = 0.08
	instruction.Parent = gui
	local instructionCorner = Instance.new("UICorner")
	instructionCorner.CornerRadius = UDim.new(0, 14)
	instructionCorner.Parent = instruction
	local instructionStroke = Instance.new("UIStroke")
	instructionStroke.Color, instructionStroke.Thickness = Config.ArrowColor, 2
	instructionStroke.Parent = instruction
	instructionTitle = Instance.new("TextLabel")
	instructionTitle.Name = "Title"
	instructionTitle.BackgroundTransparency = 1
	instructionTitle.Position, instructionTitle.Size = UDim2.fromOffset(12, 8), UDim2.new(1, -24, 0, 28)
	instructionTitle.Font = Enum.Font.FredokaOne
	instructionTitle.TextColor3, instructionTitle.TextSize, instructionTitle.TextScaled = Config.ArrowColor, 23, false
	instructionTitle.Parent = instruction
	local titleLimit = Instance.new("UITextSizeConstraint")
	titleLimit.MinTextSize, titleLimit.MaxTextSize, titleLimit.Parent = 13, 23, instructionTitle
	instructionBody = Instance.new("TextLabel")
	instructionBody.Name = "Body"
	instructionBody.BackgroundTransparency = 1
	instructionBody.Position, instructionBody.Size = UDim2.fromOffset(14, 40), UDim2.new(1, -28, 0, 37)
	instructionBody.Font, instructionBody.TextSize = Enum.Font.GothamMedium, 17
	instructionBody.TextColor3, instructionBody.TextWrapped = Color3.fromRGB(242, 247, 255), true
	instructionBody.Parent = instruction
	nextButton = Instance.new("TextButton")
	nextButton.Name, nextButton.Text = "Continue", "CONTINUE"
	nextButton.AnchorPoint = Vector2.new(0.5, 1)
	nextButton.Position, nextButton.Size = UDim2.new(0.5, 0, 1, -8), UDim2.fromOffset(150, 32)
	nextButton.BackgroundColor3, nextButton.TextColor3 = Config.ArrowColor, Color3.fromRGB(14, 24, 34)
	nextButton.Font, nextButton.TextSize = Enum.Font.FredokaOne, 18
	nextButton.Parent = instruction
	local nextCorner = Instance.new("UICorner")
	nextCorner.CornerRadius, nextCorner.Parent = UDim.new(0, 8), nextButton
	nextButton.Activated:Connect(function()
		local step = player:GetAttribute("TutorialStep")
		if nextButton.Active and INFO_STEPS[step] then
			(ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("TutorialContinue") :: RemoteEvent):FireServer(step)
		end
	end)
	fitInstructions = function()
		local size = gui.AbsoluteSize
		local mobile = WindowUtil.IsMobile()
		local portrait = size.X < size.Y
		if mobile then
			-- Phones: a compact panel (tested and fine as it is).
			local width = math.min(if portrait then 390 else 460, if portrait then size.X - 32 else size.X * 0.54)
			instruction.Size = UDim2.fromOffset(math.max(240, width), if nextButton.Visible then 116 else 84)
			instructionTitle.Position, instructionTitle.Size = UDim2.fromOffset(12, 4), UDim2.new(1, -24, 0, 26)
			instructionBody.Position, instructionBody.Size = UDim2.fromOffset(12, 32), UDim2.new(1, -24, 0, 40)
			instructionTitle.TextSize, instructionBody.TextSize = 23, 17
			nextButton.Size = UDim2.fromOffset(138, 28)
			nextButton.TextSize = 18
		else
			-- Desktop: larger copy filling the panel, the panel only as tall as its content, and the whole
			-- thing growing with taller screens (k = 1 at 900 px, up to 1.5).
			local k = math.clamp(size.Y / 900, 1, 1.5)
			instruction.Size = UDim2.fromOffset(math.min(760 * k, size.X - 32), math.floor((if nextButton.Visible then 156 else 116) * k))
			instructionTitle.Position, instructionTitle.Size = UDim2.fromOffset(16 * k, 10 * k), UDim2.new(1, -32 * k, 0, 38 * k)
			instructionBody.Position, instructionBody.Size = UDim2.fromOffset(16 * k, 50 * k), UDim2.new(1, -32 * k, 0, 58 * k)
			instructionTitle.TextSize, instructionBody.TextSize = math.floor(32 * k), math.floor(24 * k)
			-- Wider on a controller, for its "[A] CONTINUE" / "[CROSS] CONTINUE".
			nextButton.Size = UDim2.fromOffset((if InputHints.UsingGamepad() then 240 else 160) * k, 36 * k)
			nextButton.TextSize = math.floor(20 * k)
		end
		-- The title's size constraint caps TextSize too: keep its ceiling at the size chosen above.
		titleLimit.MaxTextSize = instructionTitle.TextSize
		local bottom = if mobile then 12 else 16
		local inRun = player:GetAttribute("RunId") ~= nil
		-- Portrait phones: the full-width panel would cover the stick and the action buttons in a run,
		-- so it rises above them. Everywhere else it keeps the bottom centre.
		if mobile and portrait and inRun then bottom = 178 end
		instruction.AnchorPoint, instruction.Position = Vector2.new(0.5, 1), UDim2.new(0.5, 0, 1, -bottom)
		-- While the tutorial is on in a run, the toolbelt (flashlight, pizza...) moves to the panel's left
		-- instead of sitting under it. Everything goes back once the tutorial is over.
		local playerGui = player:FindFirstChildOfClass("PlayerGui")
		local beltGui = playerGui and playerGui:FindFirstChild("ToolbeltHUD")
		local belt = beltGui and beltGui:FindFirstChild("Row") :: Frame?
		if belt then
			local tutorialRun = inRun and gui.Enabled
			local beltWidth = belt.AbsoluteSize.X
			if tutorialRun and mobile and not portrait then
				-- Landscape phones, left to right: the movement stick, the toolbelt, the panel, then the
				-- action buttons (the panel ends just before Use).
				local useButton = TouchButtons.GetButton("USE")
				local right = size.X * 0.77
				if useButton and useButton.AbsoluteSize.X > 0 then right = math.min(right, useButton.AbsolutePosition.X - 8) end
				local beltLeft = size.X * 0.2
				local panelLeft = beltLeft + beltWidth + 10
				instruction.AnchorPoint = Vector2.new(0, 1)
				instruction.Position = UDim2.new(0, panelLeft, 1, -bottom)
				instruction.Size = UDim2.fromOffset(math.max(240, right - panelLeft), instruction.Size.Y.Offset)
				belt.Visible, belt.AnchorPoint = true, Vector2.new(0, 1)
				belt.Position = UDim2.new(0, beltLeft, 1, -bottom)
			elseif tutorialRun and not mobile then
				-- Desktop: beside the centred panel, or hidden on a window too narrow for it.
				local room = (size.X - instruction.Size.X.Offset) / 2 - 12 - beltWidth >= 8
				belt.Visible, belt.AnchorPoint = room, Vector2.new(1, 1)
				belt.Position = UDim2.new(0.5, -(instruction.Size.X.Offset / 2 + 12), 1, -bottom)
			else
				-- Portrait phones (the panel rises above the belt) and outside the tutorial: as usual.
				belt.Visible = true
				belt.AnchorPoint, belt.Position = Vector2.new(0.5, 1), UDim2.new(0.5, 0, 1, -14)
			end
		end
		-- The big key hint (F / G) floats just above the panel, wherever the panel is.
		if keyHint then
			keyHint.AnchorPoint = Vector2.new(0.5, 1)
			keyHint.Position = UDim2.new(0.5, 0, 1, -(bottom + instruction.Size.Y.Offset + 24))
		end
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitInstructions)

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
	keyText = key
	key.Size = UDim2.fromScale(1, 1)
	key.BackgroundTransparency = 1
	key.Font = Enum.Font.FredokaOne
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
	skipButton.Font = Enum.Font.FredokaOne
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
	skipButton.Activated:Connect(pressSkip)
	ContextActionService:BindActionAtPriority("TutorialSkipGamepad", function(_, state: Enum.UserInputState)
		if state ~= Enum.UserInputState.Begin or not gui.Enabled then
			return Enum.ContextActionResult.Pass
		end
		pressSkip()
		return Enum.ContextActionResult.Sink
	end, false, Enum.ContextActionPriority.High.Value, Enum.KeyCode.ButtonSelect)
	gui.Parent = player:WaitForChild("PlayerGui")
	fitInstructions()

	-- Screen projection keeps the arrow readable at any distance without adding world geometry.
	targetArrow = Instance.new("TextLabel")
	targetArrow.Name = "TargetArrow"
	targetArrow.AnchorPoint, targetArrow.Size = Vector2.new(0.5, 1), UDim2.fromOffset(54, 54)
	targetArrow.BackgroundTransparency = 1
	targetArrow.Font, targetArrow.TextScaled = Enum.Font.FredokaOne, true
	targetArrow.TextColor3, targetArrow.TextStrokeTransparency = Config.ArrowColor, 0.2
	targetArrow.Text, targetArrow.ZIndex, targetArrow.Visible = "▼", 9, false
	targetArrow.Parent = gui
end

function TutorialController.Start()
	player = Players.LocalPlayer
	folder = Instance.new("Folder")
	folder.Name = "TutorialArrows"
	folder.Parent = workspace
	buildUi()

	local lastStep = player:GetAttribute("TutorialStep")
	stepBegan = os.clock()
	player:GetAttributeChangedSignal("TutorialStep"):Connect(function()
		local step = player:GetAttribute("TutorialStep")
		stepBegan = os.clock()
		if step == "Done" and lastStep == "Collection" then
			task.spawn(function()
				while ReleaseCinematic.IsPlaying() do
					task.wait(0.1)
				end
				task.wait(0.4)
				Feedback.PlaySound(AllConfig.Feedback.RecordSoundId, 0.8)
				Feedback.Banner("TUTORIAL COMPLETE", "Go deeper. Find rarer ghosts. Complete your collection!", Config.ArrowColor, 1.3)
			end)
		elseif step ~= lastStep and step ~= "Done" and lastStep ~= nil then
			-- Each step done: a small tick.
			Feedback.PlaySound(AllConfig.Feedback.PickupSoundId, 0.4, 1.3)
		end
		lastStep = step
		refreshUi()
	end)
	player:GetAttributeChangedSignal("TutorialTarget"):Connect(function()
		refreshUi()
		pathDirty = true
	end)
	refreshUi()
	task.spawn(pathLoop)
	task.spawn(function()
		while true do task.wait(0.25); refreshUi() end
	end)

	-- The trail runs forward, towards the target; the marker bobs.
	RunService.RenderStepped:Connect(function()
		if not gui.Enabled then
			uiFocus.Clear()
			if shown > 0 then hideArrows() end
			return
		end
		if focusTarget then
			if shown > 0 then hideArrows() end
		else drawTrail() end
		local t = os.clock()
		nextButton.Active = t - stepBegan >= Config.InfoReadSeconds
		nextButton.BackgroundTransparency = if nextButton.Active then 0 else 0.6
		uiFocus.Update(focusTarget, true, t)
		for i = 1, shown do
			local wave = (math.sin(i * 0.7 - t * 6) + 1) / 2
			for _, part in chevrons[i]:GetChildren() do
				if part.Name == "Arm" then
					(part :: BasePart).Transparency = 0.1 + wave * 0.65
				end
			end
		end
		local target = getTarget()
		if target and not focusTarget then
			local point, onScreen = workspace.CurrentCamera:WorldToScreenPoint(target + Vector3.new(0, 0.6 + math.abs(math.sin(t * 3)) * 0.15, 0))
			targetArrow.Visible = onScreen and point.Z > 0
			targetArrow.Position = UDim2.fromOffset(point.X, point.Y)
		else targetArrow.Visible = false end
	end)
end

return TutorialController
