--!strict
-- What the server says about EXITs and suitcases, drawn on screen (NewPlayerAssistService keeps
-- AssistRoom, ExitIn and ExitInAtLeast on the player; an assisted run's folder has Assisted = true).
--   * Every real run: a small "NEXT EXIT: 3 ROOMS AHEAD" at the top. It only says where the next
--     way out is; leaving stays the player's choice.
--   * Every run, the tutorial's too: EXIT doors' look (Config.ExitDoor.Look). The sign stays a
--     steady green with its text lit so it always reads, a thin neon line runs along the door's
--     frame and the sign's edges, and a green light spills into the room; lines and light breathe
--     slowly, and flare up a few times on walking into the room.
--   * Assisted runs (a new player's first real runs) and the tutorial's run, in the room the player
--     is in only: suitcases they can still take are outlined through walls with a bobbing marker.
--     In assisted runs, "BRING IT HOME" while carrying a suitcase.
-- Nothing here changes the game; it only draws (the sign's look is changed on this client only).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = (require(Shared:WaitForChild("Config") :: ModuleScript) :: any).NewPlayerAssist
local ExitLook = (require(Shared:WaitForChild("Config") :: ModuleScript) :: any).ExitDoor.Look
local PersonalPickup = require(Shared.PersonalPickup)

local NewPlayerAssistController = {}

local REFRESH_SECONDS = 0.25
-- How far in front of the part's face a neon line sits, so it shows instead of fighting it.
local LINE_OUT = 0.03

local player: Player
local gui: ScreenGui
local exitLabel: TextLabel
local hintLabel: TextLabel
local marksFolder: Folder

type SuitcaseMark = { parts: { Instance }, board: BillboardGui }
type ExitMark = {
	parts: { Instance },
	lines: { BasePart },
	light: PointLight,
	room: number?,
	flashStart: number?,
}
local suitcases: { [Model]: SuitcaseMark } = {}
local exits: { [Model]: ExitMark } = {}
local lastRoom: number? = nil

local function currentRun(): Instance?
	local id = player:GetAttribute("RunId")
	local runs = workspace:FindFirstChild("Runs")
	return if id and runs then runs:FindFirstChild(`Run_{id}`) else nil
end

local function inTutorial(): boolean
	local step = player:GetAttribute("TutorialStep")
	return step ~= nil and step ~= "Done"
end

local function anchoredPart(name: string, size: Vector3, cframe: CFrame): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch = true, false, false, false
	part.CastShadow = false
	part.Size = size
	part.CFrame = cframe
	return part
end

-- Suitcases ------------------------------------------------------------------------------------

local function markSuitcase(model: Model): SuitcaseMark?
	local part = model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart", true)
	if not part then
		return nil
	end
	local highlight = Instance.new("Highlight")
	highlight.Name = "AssistOutline"
	highlight.Adornee = model
	highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	highlight.FillTransparency = 1
	highlight.OutlineColor = Config.SuitcaseColor
	highlight.OutlineTransparency = 0
	highlight.Parent = marksFolder
	local board = Instance.new("BillboardGui")
	board.Name = "AssistMarker"
	board.Adornee = part
	board.AlwaysOnTop = true
	board.Size = UDim2.fromOffset(40, 40)
	board.StudsOffset = Vector3.new(0, 3, 0)
	board.MaxDistance = 200
	board.LightInfluence = 0
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.TextColor3 = Config.SuitcaseColor
	label.TextStrokeTransparency = 0.2
	label.Text = "▼"
	label.Parent = board
	board.Parent = marksFolder
	return { parts = { highlight, board }, board = board }
end

local function dropSuitcase(model: Model)
	local mark = suitcases[model]
	if mark then
		for _, part in mark.parts do part:Destroy() end
		suitcases[model] = nil
	end
end

-- The suitcases this player can still take in one room (taken ones stay there for the others).
local function suitcasesIn(run: Instance, index: number): { [Model]: boolean }
	local found: { [Model]: boolean } = {}
	local rooms = run:FindFirstChild("Rooms")
	local room = rooms and rooms:FindFirstChild(`Room_{index}`)
	for _, item in if room then room:GetChildren() else {} do
		if item:IsA("Model") and item.Name == "Suitcase" and item:GetAttribute("Rarity") ~= nil
			and not PersonalPickup.IsHidden(item, player.UserId) then
			found[item] = true
		end
	end
	return found
end

-- EXIT doors -----------------------------------------------------------------------------------

-- A thin neon line on a part's front face (-Z, where the door faces): along its length, or along
-- its top or bottom edge (edge = 1 / -1) for the sign.
local function neonLine(piece: BasePart, edge: number?): Part
	local size = piece.Size
	local thickness = ExitLook.LineThickness
	local front = -(size.Z / 2 + LINE_OUT)
	local lineSize, offset
	if edge then
		lineSize = Vector3.new(size.X, thickness, thickness)
		offset = CFrame.new(0, edge * (size.Y / 2 - thickness / 2), front)
	elseif size.Y >= size.X then
		lineSize = Vector3.new(thickness, size.Y, thickness)
		offset = CFrame.new(0, 0, front)
	else
		lineSize = Vector3.new(size.X, thickness, thickness)
		offset = CFrame.new(0, 0, front)
	end
	local line = anchoredPart("ExitNeonLine", lineSize, piece.CFrame * offset)
	line.Material = Enum.Material.Neon
	line.Color = ExitLook.LineColor
	line.Transparency = ExitLook.LineTransparency[1]
	return line
end

local function markExit(model: Model): ExitMark?
	local panel = model.PrimaryPart
	if not panel then
		return nil
	end
	local parts: { Instance } = {}
	local lines: { BasePart } = {}
	local function add(line: Part)
		line.Parent = marksFolder
		table.insert(parts, line)
		table.insert(lines, line)
	end
	for _, piece in model:GetChildren() do
		if piece:IsA("BasePart") and string.sub(piece.Name, 1, 5) == "Frame" then
			add(neonLine(piece))
		end
	end
	-- The sign keeps its own look, a steadier green with its text lit (this client only).
	local sign = model:FindFirstChild("Sign") :: BasePart?
	if sign then
		sign.Color = ExitLook.SignColor
		local signGui = sign:FindFirstChildOfClass("SurfaceGui")
		if signGui then
			signGui.Brightness = ExitLook.SignTextBrightness
		end
		add(neonLine(sign, 1))
		add(neonLine(sign, -1))
	end
	local at = if sign then sign.CFrame * CFrame.new(0, 0, -1.5) else panel.CFrame * CFrame.new(0, 0, -1.5)
	local holder = anchoredPart("ExitGlow", Vector3.new(0.2, 0.2, 0.2), at)
	holder.Transparency = 1
	local light = Instance.new("PointLight")
	light.Color = ExitLook.LightColor
	light.Range = ExitLook.LightRange
	light.Brightness = ExitLook.LightBrightness[1]
	-- Shadows keep the glow in its own room instead of shining through the walls.
	light.Shadows = true
	light.Parent = holder
	holder.Parent = marksFolder
	table.insert(parts, holder)
	local room = model.Parent and model.Parent:GetAttribute("RoomIndex") :: number?
	return { parts = parts, lines = lines, light = light, room = room }
end

local function dropExit(model: Model)
	local mark = exits[model]
	if mark then
		for _, part in mark.parts do part:Destroy() end
		exits[model] = nil
	end
end

-- Every EXIT door in the run's rooms (each sits directly in its room).
local function exitsIn(run: Instance): { [Model]: boolean }
	local found: { [Model]: boolean } = {}
	local rooms = run:FindFirstChild("Rooms")
	for _, room in if rooms then rooms:GetChildren() else {} do
		local door = room:FindFirstChild("ExitDoor")
		if door and door:IsA("Model") then
			found[door] = true
		end
	end
	return found
end

-- HUD ------------------------------------------------------------------------------------------

local function exitText(exitIn: number): string
	if player:GetAttribute("ExitInAtLeast") == true then
		return `NEXT EXIT: {exitIn}+ ROOMS AHEAD`
	elseif exitIn == 0 then
		return "NEXT EXIT: THIS ROOM"
	elseif exitIn == 1 then
		return "NEXT EXIT: 1 ROOM AHEAD"
	end
	return `NEXT EXIT: {exitIn} ROOMS AHEAD`
end

local function refresh()
	local run = currentRun()
	local exitIn = player:GetAttribute("ExitIn") :: number?
	local blackout = player:GetAttribute("ExitBlackout") == true
	-- During The Announcement the top of the screen says PLEASE REMAIN SEATED instead.
	local state = run and run:FindFirstChild("State")
	local phase = state and state:GetAttribute("AnnouncementPhase")
	local announcing = phase == "Warning" or phase == "Wave"
	gui.Enabled = run ~= nil and exitIn ~= nil and not blackout and not announcing
	if exitIn then
		exitLabel.Text = exitText(exitIn)
	end
	local assisted = run ~= nil and run:GetAttribute("Assisted") == true
	hintLabel.Visible = assisted and ((player:GetAttribute("SuitcaseCount") :: number?) or 0) > 0
	local room = player:GetAttribute("AssistRoom") :: number?

	-- EXIT doors: every run.
	local doors = if run then exitsIn(run) else {}
	for door in doors do
		if not exits[door] then
			local mark = markExit(door)
			if mark then exits[door] = mark end
		end
	end
	for door in exits do
		if not doors[door] or not door.Parent then dropExit(door) end
	end
	if room and lastRoom and room ~= lastRoom then
		for _, mark in exits do
			if mark.room == room then mark.flashStart = os.clock() end
		end
	end
	lastRoom = if run then room else nil

	-- Suitcases: assisted runs and the tutorial's, in the current room.
	local wanted = if run and room and not blackout and (assisted or inTutorial()) then suitcasesIn(run, room) else {}
	for model in wanted do
		if not suitcases[model] then
			local mark = markSuitcase(model)
			if mark then suitcases[model] = mark end
		end
	end
	for model in suitcases do
		if not wanted[model] then dropSuitcase(model) end
	end
end

local function buildUi()
	gui = Instance.new("ScreenGui")
	gui.Name = "AssistHUD"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 35
	gui.Enabled = false
	local frame = Instance.new("Frame")
	frame.Name = "ExitIn"
	frame.AnchorPoint = Vector2.new(0.5, 0)
	frame.Position = UDim2.new(0.5, 0, 0, 6)
	frame.Size = UDim2.fromOffset(320, 40)
	frame.BackgroundTransparency = 1
	frame.Parent = gui
	exitLabel = Instance.new("TextLabel")
	exitLabel.Name = "Count"
	exitLabel.BackgroundTransparency = 1
	exitLabel.Size = UDim2.new(1, 0, 0, 20)
	exitLabel.Font = Enum.Font.FredokaOne
	exitLabel.TextSize = 17
	exitLabel.TextColor3 = Color3.fromRGB(190, 225, 200)
	exitLabel.TextTransparency = 0.1
	exitLabel.TextStrokeTransparency = 0.5
	exitLabel.Text = ""
	exitLabel.Parent = frame
	hintLabel = Instance.new("TextLabel")
	hintLabel.Name = "Hint"
	hintLabel.BackgroundTransparency = 1
	hintLabel.Position = UDim2.fromOffset(0, 20)
	hintLabel.Size = UDim2.new(1, 0, 0, 16)
	hintLabel.Font = Enum.Font.FredokaOne
	hintLabel.TextSize = 14
	hintLabel.TextColor3 = Color3.fromRGB(220, 220, 212)
	hintLabel.TextTransparency = 0.2
	hintLabel.TextStrokeTransparency = 0.6
	hintLabel.Text = "BRING IT HOME"
	hintLabel.Visible = false
	hintLabel.Parent = frame
	gui.Parent = player:WaitForChild("PlayerGui")
end

-- A flare after walking into the EXIT's room, 0..1 (0 when none is going on).
local function exitFlare(mark: ExitMark, t: number): number
	local start = mark.flashStart
	if start then
		local elapsed = t - start
		if elapsed < ExitLook.Flashes * ExitLook.FlashSeconds then
			-- One full flare per FlashSeconds.
			return math.abs(math.sin(elapsed * math.pi / ExitLook.FlashSeconds))
		end
		mark.flashStart = nil
	end
	return 0
end

function NewPlayerAssistController.Start()
	player = Players.LocalPlayer
	marksFolder = Instance.new("Folder")
	marksFolder.Name = "AssistMarks"
	marksFolder.Parent = workspace
	buildUi()
	task.spawn(function()
		while true do
			refresh()
			task.wait(REFRESH_SECONDS)
		end
	end)
	RunService.RenderStepped:Connect(function()
		local t = os.clock()
		for _, mark in suitcases do
			mark.board.StudsOffset = Vector3.new(0, 3 + math.abs(math.sin(t * 3)) * 0.6, 0)
		end
		-- A slow, soft breath.
		local breath = (math.sin(t * 2 * math.pi / ExitLook.PulseSeconds) + 1) / 2
		local low, high = ExitLook.LightBrightness[1], ExitLook.LightBrightness[2]
		local lineRest, lineLit = ExitLook.LineTransparency[1], ExitLook.LineTransparency[2]
		for _, mark in exits do
			local flare = exitFlare(mark, t)
			local brightness = low + (high - low) * breath
			mark.light.Brightness = brightness + (ExitLook.FlashBrightness - brightness) * flare
			local glow = math.max(breath, flare)
			for _, line in mark.lines do
				line.Transparency = lineRest + (lineLit - lineRest) * glow
			end
		end
	end)
end

return NewPlayerAssistController
