--!strict
-- The Lost & Found Registry: a card for every ghost type (LF-001...), in rarity order, each with a
-- turning 3D picture of the ghost (a black silhouette until the player has found one). A card
-- opens the type's page: the ghost large, its note, what has been found of it, and a file on each
-- of the latest ghosts caught (ID, height, weight, year it started waiting, era, mutation,
-- destination, gate, Miles/s), marked IN YOUR CELL while it still stands there.
-- The server keeps the registry in the player's profile and publishes it as JSON on the Registry
-- attribute; the pictures come from ReplicatedStorage/GhostPreviews (GhostService). Opens with L or
-- the button, in the hangar only.

local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AllConfig = require(Shared:WaitForChild("Config") :: ModuleScript) :: any
local RunUtil = require(Shared:WaitForChild("RunUtil") :: ModuleScript) :: any

local ACTION = "ToggleRegistry"
local UNKNOWN = Color3.fromRGB(80, 84, 96)
local SILHOUETTE = Color3.fromRGB(34, 38, 50)
local IN_CELL = Color3.fromRGB(110, 230, 120)
local DEPARTED = Color3.fromRGB(150, 156, 172)
-- The window's design size; it is scaled down to fit smaller screens.
local DESIGN = Vector2.new(1040, 620)
local FIT_MARGIN = 12
-- On a phone or tablet the window fills nearly the whole screen.
local TOUCH_MARGIN = 6
local TOUCH_MAX_SCALE = 1.3
-- Narrower on touch, so everything in it comes out bigger: four cards a row instead of five.
local TOUCH_WIDTH = 880
local MIN_HEIGHT = 360
local SPIN_SPEED = 0.6
local HOVER = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

type Entry = {
	code: string,
	name: string,
	rarity: string,
	note: string,
	rarityColor: Color3,
}

local RegistryController = {}

local player: Player
local gui: ScreenGui
local window: Frame
local catalog: Frame
local detail: ScrollingFrame
local entries: { Entry } = {}
local cards: { [string]: GuiButton } = {}
local registry: any = {}
local openEntry: Entry? = nil
local selectedId: string? = nil
local spin = 0
local spinCamera: Camera? = nil
local spinTarget: Vector3 = Vector3.zero
local spinDistance = 10

local function countKeys(t: any): number
	local n = 0
	for _ in t or {} do
		n += 1
	end
	return n
end

local function formatRate(rate: number?): string
	if rate == nil then
		return "?"
	end
	return `+{string.format("%g", math.floor(rate * 10 + 0.5) / 10)}/s`
end

local function buildEntries()
	local index = 0
	for _, rarity in AllConfig.Suitcases.Rarities do
		for _, ghost in AllConfig.Ghosts.Types[rarity.Name] or {} do
			index += 1
			table.insert(entries, {
				code = string.format("LF-%03d", index),
				name = ghost.Name,
				rarity = rarity.Name,
				note = ghost.Note or "",
				rarityColor = rarity.Color,
			})
		end
	end
end

-- IDs of the ghosts standing in the player's own cell right now.
local function idsInCell(): { [string]: boolean }
	local ids = {}
	local hangar = workspace:FindFirstChild("Hangar")
	local cells = hangar and hangar:FindFirstChild("Cells")
	for _, cell in (if cells then cells:GetChildren() else {}) do
		if cell:GetAttribute("OwnerUserId") == player.UserId then
			for _, descendant in cell:GetDescendants() do
				local id = descendant:IsA("Model") and descendant:GetAttribute("id")
				if typeof(id) == "string" then
					ids[id] = true
				end
			end
		end
	end
	return ids
end

-- Puts the type's ghost in a ViewportFrame, framed full length from the front. A silhouette until
-- it has been found. Returns the camera and what it looks at, for turning it.
local function showGhost(view: ViewportFrame, name: string, known: boolean): (Camera?, Vector3, number)
	for _, child in view:GetChildren() do
		if child:IsA("Model") or child:IsA("Camera") or child:IsA("WorldModel") then
			child:Destroy()
		end
	end
	local previews = ReplicatedStorage:FindFirstChild("GhostPreviews")
	local source = previews and previews:FindFirstChild(name) :: Model?
	if not source then
		return nil, Vector3.zero, 10
	end
	local model = source:Clone()
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			if not known then
				descendant.Color = SILHOUETTE
				descendant.Material = Enum.Material.SmoothPlastic
				if descendant.Transparency < 1 then
					descendant.Transparency = 0.05
				end
			end
		elseif not known and (descendant:IsA("Decal") or descendant:IsA("Highlight")) then
			descendant:Destroy()
		end
	end
	model.Parent = view
	local box, size = model:GetBoundingBox()
	local camera = Instance.new("Camera")
	camera.FieldOfView = 30
	local distance = math.max(size.Y, size.X) / (2 * math.tan(math.rad(camera.FieldOfView / 2))) * 1.15
	local target = box.Position
	camera.CFrame = CFrame.lookAt(target + box.LookVector * distance, target)
	camera.Parent = view
	view.CurrentCamera = camera
	return camera, target, distance
end

-- The window is laid out at DESIGN size. It is scaled to the screen's width (up to 1, or up to
-- TOUCH_MAX_SCALE on a touch screen, where it should fill nearly all of it), and its height is
-- whatever then fits, never under MIN_HEIGHT: the catalog and the ghost's page scroll inside.
local function fitWindow()
	local scale = window:FindFirstChild("FitScale") :: UIScale?
	if not scale then
		local newScale = Instance.new("UIScale")
		newScale.Name = "FitScale"
		newScale.Parent = window
		scale = newScale
	end
	local viewport = workspace.CurrentCamera.ViewportSize
	local touch = UserInputService.TouchEnabled
	local margin = if touch then TOUCH_MARGIN else FIT_MARGIN
	local designWidth = if touch then TOUCH_WIDTH else DESIGN.X
	local width = viewport.X - 2 * margin
	local height = viewport.Y - GuiService:GetGuiInset().Y - 2 * margin
	local s = math.min(if touch then TOUCH_MAX_SCALE else 1, width / designWidth)
	-- Too short at that scale: shrink until the minimum height fits.
	s = math.min(s, height / MIN_HEIGHT)
	local designHeight = math.clamp(height / s, MIN_HEIGHT, if touch then math.huge else DESIGN.Y)
	;(scale :: UIScale).Scale = s
	window.Size = UDim2.fromOffset(designWidth, math.floor(designHeight))
end

local function setValue(frame: Instance, key: string, text: string, color: Color3?)
	local tile = frame:FindFirstChild(key, true)
	local value = tile and tile:FindFirstChild("Value") :: TextLabel?
	if value then
		value.Text = text
		if color then
			value.TextColor3 = color
		end
	end
end

local function showSpecimen(entry: Entry, specimen: any?, inCell: { [string]: boolean })
	local file = detail:FindFirstChild("File", true) :: Frame
	local face = file:FindFirstChild("Face") :: Frame
	local idLabel = face:FindFirstChild("Id") :: TextLabel
	local status = face:FindFirstChild("Status") :: TextLabel
	local fields = face:FindFirstChild("Fields") :: Frame
	local empty = face:FindFirstChild("Empty") :: TextLabel
	fields.Visible = specimen ~= nil
	empty.Visible = specimen == nil
	if not specimen then
		idLabel.Text = "#??????"
		status.Text = ""
		return
	end
	selectedId = specimen.Id
	idLabel.Text = `#{specimen.Id}`
	local here = inCell[specimen.Id] == true
	status.Text = if here then "● IN YOUR CELL" else "DEPARTED"
	status.TextColor3 = if here then IN_CELL else DEPARTED
	setValue(fields, "Height", if specimen.Height then `{specimen.Height} cm` else "?")
	setValue(fields, "Weight", if specimen.Weight then `{specimen.Weight} kg` else "?")
	setValue(fields, "Since", if specimen.Year then tostring(specimen.Year) else "?")
	setValue(fields, "Era", specimen.Era or "?")
	local mutation = specimen.Mutation or "None"
	setValue(fields, "Mutation", if mutation == "None" then "NONE" else string.upper(mutation))
	setValue(fields, "Destination", specimen.Destination or "?")
	setValue(fields, "Gate", if specimen.Gate then `GATE {specimen.Gate}` else "?")
	setValue(fields, "Rate", formatRate(specimen.Rate), entry.rarityColor)
	setValue(fields, "Caught", if specimen.At then os.date("%d %b %Y", specimen.At) :: string else "BEFORE RECORDS")
	-- The chosen row stands out.
	local list = detail:FindFirstChild("List", true) :: ScrollingFrame
	for _, row in list:GetChildren() do
		if row:IsA("GuiButton") and row.Name ~= "RowTemplate" then
			local stroke = row:FindFirstChild("Stroke") :: UIStroke?
			if stroke then
				stroke.Color = if row:GetAttribute("Id") == specimen.Id then entry.rarityColor else UNKNOWN
			end
		end
	end
end

local function openDetail(entry: Entry)
	openEntry = entry
	detail.CanvasPosition = Vector2.zero
	catalog.Visible = false
	detail.Visible = true
	local data = registry[entry.name]
	local known = data ~= nil
	local showcase = detail:FindFirstChild("Showcase") :: Frame
	local face = showcase:FindFirstChild("Face") :: Frame
	local view = face:FindFirstChild("View") :: ViewportFrame
	spinCamera, spinTarget, spinDistance = showGhost(view, entry.name, known)
	spin = 0
	;(face:FindFirstChild("Name") :: TextLabel).Text = if known then string.upper(entry.name) else "[DATA EXPUNGED]"
	local line = face:FindFirstChild("Line") :: TextLabel
	line.Text = `{entry.code} · {string.upper(entry.rarity)}`
	line.TextColor3 = entry.rarityColor
	;(face:FindFirstChild("Note") :: TextLabel).Text = if known then entry.note else "Not yet recovered."
	local stroke = face:FindFirstChild("Stroke") :: UIStroke?
	if stroke then
		stroke.Color = if known then entry.rarityColor else UNKNOWN
	end

	local summary = detail:FindFirstChild("Summary", true) :: Frame
	local specimens = (data and data.Specimens) or {}
	local best = 0
	for _, specimen in specimens do
		best = math.max(best, specimen.Rate or 0)
	end
	setValue(summary, "Found", if data then `×{data.Count or 0}` else "×0")
	setValue(summary, "BestRate", if best > 0 then formatRate(best) else "-")
	setValue(summary, "Eras", `{countKeys(data and data.Eras)}/{#AllConfig.Ghosts.Eras}`)
	setValue(summary, "Mutations", `{countKeys(data and data.Mutations)}/{#AllConfig.Ghosts.Mutations}`)

	local list = detail:FindFirstChild("List", true) :: ScrollingFrame
	local template = list:FindFirstChild("RowTemplate") :: TextButton
	for _, row in list:GetChildren() do
		if row:IsA("GuiButton") and row ~= template then
			row:Destroy()
		end
	end
	local inCell = idsInCell()
	for i, specimen in specimens do
		local row = template:Clone()
		row.Name = `Row{i}`
		row.LayoutOrder = i
		row.Visible = true
		row:SetAttribute("Id", specimen.Id)
		;(row:FindFirstChild("Id") :: TextLabel).Text = `#{specimen.Id}`
		local parts = {}
		if specimen.Height then
			table.insert(parts, `{specimen.Height} cm`)
		end
		if specimen.Weight then
			table.insert(parts, `{specimen.Weight} kg`)
		end
		table.insert(parts, specimen.Era or "?")
		if specimen.Mutation and specimen.Mutation ~= "None" then
			table.insert(parts, string.upper(specimen.Mutation))
		end
		table.insert(parts, `→ {specimen.Destination or "?"}`)
		;(row:FindFirstChild("Summary") :: TextLabel).Text = table.concat(parts, "  ·  ")
		local here = inCell[specimen.Id] == true
		local status = row:FindFirstChild("Status") :: TextLabel
		status.Text = if here then "● IN CELL" else "DEPARTED"
		status.TextColor3 = if here then IN_CELL else DEPARTED
		row.Activated:Connect(function()
			showSpecimen(entry, specimen, idsInCell())
		end)
		row.Parent = list
	end
	list.CanvasPosition = Vector2.zero
	-- The ghost chosen last time stays chosen if it is still listed.
	local chosen = specimens[1]
	for _, specimen in specimens do
		if specimen.Id == selectedId then
			chosen = specimen
		end
	end
	showSpecimen(entry, chosen, inCell)
end

local function showCatalog()
	openEntry = nil
	spinCamera = nil
	detail.Visible = false
	catalog.Visible = true
end

local function refresh()
	local ok, decoded = pcall(HttpService.JSONDecode, HttpService, (player:GetAttribute("Registry") :: string?) or "{}")
	registry = if ok and type(decoded) == "table" then decoded else {}
	local found = 0
	for _, entry in entries do
		local card = cards[entry.name]
		local data = registry[entry.name]
		local back = card:FindFirstChild("Back") :: Frame
		local stroke = (back:FindFirstChild("Face") :: Frame):FindFirstChild("Stroke") :: UIStroke
		local bar = card:FindFirstChild("RarityBar") :: Frame
		local nameLabel = card:FindFirstChild("Name") :: TextLabel
		local rarityLabel = card:FindFirstChild("Rarity") :: TextLabel
		local countLabel = card:FindFirstChild("Count") :: TextLabel
		local hint = card:FindFirstChild("Hint") :: TextLabel
		rarityLabel.Text = string.upper(entry.rarity)
		rarityLabel.TextColor3 = entry.rarityColor
		bar.BackgroundColor3 = if data then entry.rarityColor else UNKNOWN
		local known = data ~= nil
		if known then
			found += 1
			stroke.Color = entry.rarityColor
			nameLabel.Text = string.upper(entry.name)
			nameLabel.TextColor3 = Color3.fromRGB(236, 232, 222)
			countLabel.Text = `×{data.Count or 0}`
			hint.Text = `ERAS {countKeys(data.Eras)}/{#AllConfig.Ghosts.Eras} · MUT {countKeys(data.Mutations)}`
		else
			stroke.Color = UNKNOWN
			nameLabel.Text = "[DATA EXPUNGED]"
			nameLabel.TextColor3 = UNKNOWN
			countLabel.Text = ""
			hint.Text = "NOT FOUND YET"
		end
		if card:GetAttribute("Known") ~= known then
			card:SetAttribute("Known", known)
			showGhost(card:FindFirstChild("View") :: ViewportFrame, entry.name, known)
		end
	end
	local progress = window:FindFirstChild("Progress", true) :: TextLabel
	progress.Text = `{found}/{#entries} FOUND`
	if openEntry then
		openDetail(openEntry)
	end
end

local function setOpen(open: boolean)
	window.Visible = open
	if open then
		fitWindow()
		showCatalog()
		refresh()
	else
		spinCamera = nil
	end
end

local function makeCard(entry: Entry, index: number, template: TextButton, grid: Instance)
	local card = template:Clone()
	card.Name = entry.code
	card.LayoutOrder = index
	card.Visible = true
	;(card:FindFirstChild("Code") :: TextLabel).Text = entry.code
	local hover = card:FindFirstChild("Hover") :: UIScale
	card.MouseEnter:Connect(function()
		TweenService:Create(hover, HOVER, { Scale = 1.04 }):Play()
	end)
	card.MouseLeave:Connect(function()
		TweenService:Create(hover, HOVER, { Scale = 1 }):Play()
	end)
	card.Activated:Connect(function()
		openDetail(entry)
	end)
	card.Parent = grid
	cards[entry.name] = card
end

function RegistryController.Start()
	player = Players.LocalPlayer
	gui = (player:WaitForChild("PlayerGui") :: PlayerGui):WaitForChild("RegistryHUD") :: ScreenGui
	window = gui:WaitForChild("Window") :: Frame
	catalog = window:WaitForChild("Catalog") :: Frame
	detail = window:WaitForChild("Detail") :: ScrollingFrame
	local grid = catalog:WaitForChild("Grid")
	local template = grid:WaitForChild("CardTemplate") :: TextButton
	buildEntries()
	for i, entry in entries do
		makeCard(entry, i, template, grid)
	end
	-- The pictures come from the server's previews; if they arrive later, the cards are redrawn.
	if not ReplicatedStorage:FindFirstChild("GhostPreviews") then
		task.spawn(function()
			ReplicatedStorage:WaitForChild("GhostPreviews")
			-- Its models replicate with it; give them a moment, then draw every card again.
			task.wait(1)
			for _, card in cards do
				card:SetAttribute("Known", nil)
			end
			refresh()
		end)
	end

	local button = gui:WaitForChild("OpenButton") :: TextButton
	button.Activated:Connect(function()
		setOpen(not window.Visible)
	end)
	local close = window:WaitForChild("Close") :: TextButton
	-- While the window is open, the mouse is free even in first person (it would be locked to the centre).
	close.Modal = true
	close.Activated:Connect(function()
		setOpen(false)
	end)
	;(detail:WaitForChild("Back") :: TextButton).Activated:Connect(showCatalog)
	ContextActionService:BindAction(ACTION, function(_, state: Enum.UserInputState)
		if state == Enum.UserInputState.Begin and RunUtil.GetMyRunId() == nil then
			setOpen(not window.Visible)
		end
		return Enum.ContextActionResult.Pass
	end, false, Enum.KeyCode.L)

	-- A hangar thing: hidden in the terminal.
	RunUtil.WatchMyRun(function(run: Instance?)
		gui.Enabled = run == nil
		if run then
			setOpen(false)
		end
	end)
	player:GetAttributeChangedSignal("Registry"):Connect(function()
		if window.Visible then
			refresh()
		end
	end)
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(function()
		if window.Visible then
			fitWindow()
		end
	end)
	-- The ghost on an open page turns slowly.
	RunService.RenderStepped:Connect(function(dt: number)
		local camera = spinCamera
		if camera and window.Visible and detail.Visible then
			spin += dt * SPIN_SPEED
			local offset = CFrame.Angles(0, spin, 0) * Vector3.new(0, 0, -spinDistance)
			camera.CFrame = CFrame.lookAt(spinTarget + offset, spinTarget)
		end
	end)
	refresh()
end

return RegistryController
