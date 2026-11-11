--!strict
-- The Lost & Found Registry: a card for every ghost type (LF-001...), in rarity order, each with a
-- turning 3D picture of the ghost (a black silhouette until the player has found one). A card
-- opens the type's page: the ghost large on a background in its rarity's colour, its note, what has
-- been found of it, and a small card for each of the latest captures (era, destination, mutation,
-- Miles/s), marked IN CELL while it still stands there.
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
local Economy = require(Shared:WaitForChild("Economy") :: ModuleScript) :: any

local WindowUtil = require(script.Parent.WindowUtil) :: any
local V = require(script.Parent.ShopVisuals)
local M = require(script.Parent.MenuVisuals)
local Style = require(script.Parent.UIStyle)
local Art = require(Shared.UIAssets)
local indexProgress: any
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
local TOUCH_HEADER = 70
local MIN_HEIGHT = 360
local SPIN_SPEED = 0.6
local HOVER = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
-- Rarer ghosts' cards: an aura around the border (rarity.Glow wide), and a richer background whose
-- hue drifts slowly. Inner layer first; the aura has to fit in the grid's gaps.
local MAX_GLOW = 12
local AURA_PER_GLOW = 0.65
local AURA_TRANSPARENCY = { 0.55, 0.7, 0.82 }
local AURA_PULSE = 0.06
local HUE_DRIFT = 0.05
local HUE_SPEED = 0.7

type Entry = {
	code: string,
	name: string,
	rarity: string,
	note: string,
	rarityColor: Color3,
	glow: number,
}

local RegistryController = {}

local player: Player
local gui: ScreenGui
local window: Frame
local catalog: Frame
local detail: ScrollingFrame
local entries: { Entry } = {}
local cards: { [string]: GuiButton } = {}
local looks: { [string]: any } = {}
local showcaseLook: any = nil
local showcaseRays: ImageLabel? = nil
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
	return Economy.FormatRate(rate)
end

-- From today's rates, not the one saved at hatching (the economy changes; the ghost does not).
local function specimenRate(entry: any, specimen: any): number
	return Economy.GhostRate({ type = entry.name, rarity = entry.rarity, mutation = specimen.Mutation or "None", destination = specimen.Destination })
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
				glow = rarity.Glow,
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
	local expected = source:GetAttribute("PreviewDescendantCount") :: number?
	if not expected or #source:GetDescendants() < expected then
		return nil, Vector3.zero, 10
	end
	local model = source:Clone()
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			if not known then
				descendant.Color = SILHOUETTE
				descendant.Material = Enum.Material.SmoothPlastic
				descendant.MaterialVariant = ""
				if descendant.Transparency < 1 then
					descendant.Transparency = 0
				end
			end
		elseif not known and (descendant:IsA("Decal") or descendant:IsA("Highlight") or descendant:IsA("SurfaceGui")
			or descendant:IsA("ParticleEmitter") or descendant:IsA("Beam") or descendant:IsA("Trail") or descendant:IsA("Light")) then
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
	local designWidth = DESIGN.X
	local width = viewport.X - 2 * margin
	local height = viewport.Y - GuiService:GetGuiInset().Y - 2 * margin
	local s = math.min(if touch then TOUCH_MAX_SCALE else 1, width / designWidth)
	-- Too short at that scale: shrink until the minimum height fits.
	s = math.min(s, height / MIN_HEIGHT)
	local designHeight = math.clamp(height / s, MIN_HEIGHT, if touch then math.huge else DESIGN.Y)
	;(scale :: UIScale).Scale = s
	window.Size = UDim2.fromOffset(designWidth, math.floor(designHeight))
end

local function vivid(color: Color3, strength: number, hue: number): Color3
	local h, s, v = color:ToHSV()
	return Color3.fromHSV((h + hue) % 1, math.min(1, s + 0.12 + 0.35 * strength), math.min(1, v + 0.08))
end

-- The aura's layers behind a card or the showcase, hidden until its look is switched on.
local function makeAuras(parent: Instance, glow: number, color: Color3): { Frame }
	local auras = {}
	local width = glow * AURA_PER_GLOW
	for i = 1, #AURA_TRANSPARENCY do
		local spread = width * i / #AURA_TRANSPARENCY
		local aura = V.Frame(parent, `Aura{i}`, UDim2.new(1, 2 * spread, 1, 2 * spread), UDim2.fromOffset(-spread, -spread), color, -1)
		V.Corner(aura, math.floor(12 + spread))
		aura.Visible = false
		auras[i] = aura
	end
	return auras
end

local function paintGlow(look: any, color: Color3, t: number)
	local strength = look.Strength
	local hue = math.sin(t * HUE_SPEED + look.Phase) * HUE_DRIFT * (0.4 + 0.6 * strength)
	local one, other = vivid(color, strength, hue), vivid(color, strength, -hue)
	look.Backdrop.Color = ColorSequence.new(one:Lerp(Color3.new(1, 1, 1), 0.1), other:Lerp(Color3.new(0, 0, 0), 0.2))
	look.Face.Color = ColorSequence.new(one:Lerp(M.Ink, 0.35), other:Lerp(M.Ink, 0.65))
	look.Stroke.Color = one
	local pulse = math.sin(t * 2 + look.Phase) * AURA_PULSE
	for i, aura in look.Auras do
		aura.BackgroundColor3 = one
		aura.BackgroundTransparency = AURA_TRANSPARENCY[i] + pulse
	end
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
	local status = face:FindFirstChild("Status") :: TextLabel
	local fields = face:FindFirstChild("Fields") :: Frame
	local empty = face:FindFirstChild("Empty") :: TextLabel
	fields.Visible = specimen ~= nil
	empty.Visible = specimen == nil
	if not specimen then
		status.Text = ""
		return
	end
	selectedId = specimen.Id
	local here = inCell[specimen.Id] == true
	status.Text = if here then "● IN YOUR CELL" else "DEPARTED"
	status.TextColor3 = if here then IN_CELL else DEPARTED
	setValue(fields, "Era", specimen.Era or "?")
	local mutation = specimen.Mutation or "None"
	setValue(fields, "Mutation", if mutation == "None" then "NONE" else string.upper(mutation))
	setValue(fields, "Destination", specimen.Destination or "?")
	setValue(fields, "Rate", formatRate(specimenRate(entry, specimen)), entry.rarityColor)
	-- The chosen card stands out.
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
	-- The ghost's background, like its card in the catalog.
	local look = showcaseLook
	Style.Portrait(view, if known then entry.rarityColor else Color3.fromRGB(84, 88, 98))
	local backdrop = face:FindFirstChild("ViewBackdrop") :: Frame
	backdrop.ClipsDescendants = true
	if not showcaseRays then
		local rays = V.Image(backdrop, "Rays", Art.ShopRays, UDim2.fromOffset(560, 560), UDim2.fromScale(0.5, 0.5), 1)
		rays.AnchorPoint, rays.ImageTransparency = Vector2.new(0.5, 0.5), 0.45
		showcaseRays = rays
	end
	look.Backdrop = backdrop:FindFirstChildOfClass("UIGradient")
	look.Glowing = known and entry.glow > 0
	look.Strength = entry.glow / MAX_GLOW
	for _, aura in look.Auras do
		aura:Destroy()
	end
	look.Auras = if look.Glowing then makeAuras(showcase, entry.glow, entry.rarityColor) else {}
	for _, aura in look.Auras do
		aura.Visible = true
	end
	look.Stroke.Thickness = if look.Glowing then 2 + 1.5 * look.Strength else 2
	;(showcaseRays :: ImageLabel).Visible = look.Glowing
	if not look.Glowing then
		look.Face.Color = look.FaceColor
	end

	local summary = detail:FindFirstChild("Summary", true) :: Frame
	local specimens = (data and data.Specimens) or {}
	local best = 0
	for _, specimen in specimens do
		best = math.max(best, specimenRate(entry, specimen))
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
		local mutation = if specimen.Mutation and specimen.Mutation ~= "None" then ` · {string.upper(specimen.Mutation)}` else ""
		;(row:FindFirstChild("Summary") :: TextLabel).Text = `{specimen.Era or "?"}{mutation}\n→ {specimen.Destination or "?"}`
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
		local nameLabel = card:FindFirstChild("Name") :: TextLabel
		local rarityLabel = card:FindFirstChild("Rarity") :: TextLabel
		local countLabel = card:FindFirstChild("Count") :: TextLabel
		local hint = card:FindFirstChild("Hint") :: TextLabel
		rarityLabel.Text = string.upper(entry.rarity)
		rarityLabel.TextColor3 = entry.rarityColor
		local known = data ~= nil
		local portrait = card:FindFirstChild("View") :: ViewportFrame
		require(script.Parent.UIStyle).Portrait(portrait, if known then entry.rarityColor else Color3.fromRGB(84, 88, 98))
		local look = looks[entry.name]
		look.Glowing = known and entry.glow > 0
		look.Backdrop = (card:FindFirstChild("ViewBackdrop") :: Frame):FindFirstChildOfClass("UIGradient")
		look.Stroke = stroke
		stroke.Thickness = if look.Glowing then 2 + 1.5 * look.Strength else 2
		for _, aura in look.Auras do
			aura.Visible = look.Glowing
		end
		if not look.Glowing then
			look.Face.Color = look.FaceColor
		end
		if known then
			found += 1
			stroke.Color = entry.rarityColor
			nameLabel.Text = string.upper(entry.name)
			nameLabel.TextColor3 = Color3.fromRGB(236, 232, 222)
			countLabel.Text = `×{data.Count or 0}`
			hint.Text = `ERAS {countKeys(data.Eras)}/{#AllConfig.Ghosts.Eras} · MUT {countKeys(data.Mutations)}`
		else
			stroke.Color = UNKNOWN
			nameLabel.Text = "???"
			nameLabel.TextColor3 = UNKNOWN
			countLabel.Text = ""
			hint.Text = "NOT FOUND YET"
		end
		if card:GetAttribute("Known") ~= known then
			local camera = showGhost(portrait, entry.name, known)
			-- Retry incomplete previews when their remaining descendants replicate.
			card:SetAttribute("Known", if camera then known else nil)
		end
	end
	M.SetProgress(indexProgress, found / math.max(1, #entries), `Discovered: {found}/{#entries}`)
	if openEntry then
		openDetail(openEntry)
	end
end

local function setOpen(open: boolean)
	window.Visible = open
	if open then
		WindowUtil.CloseOthers("RegistryHUD")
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
	for _, node in card:GetDescendants() do
		if node:IsA("TextLabel") then
			node.Font = Enum.Font.FredokaOne
			require(script.Parent.UIStyle).Stroke(node, M.Ink, 1.5)
		end
	end
	;(card:FindFirstChild("Code") :: TextLabel).Text = entry.code
	-- The picture takes the room of the rarity bar the template still has.
	local bar = card:FindFirstChild("RarityBar")
	if bar then
		bar:Destroy()
	end
	local view = card:FindFirstChild("View") :: ViewportFrame
	view.Position, view.Size = UDim2.fromOffset(8, 8), UDim2.new(1, -16, 0, 160)
	for _, name in { "Code", "Count" } do
		local label = card:FindFirstChild(name) :: TextLabel
		label.Position = UDim2.new(label.Position.X, UDim.new(0, 14))
	end
	local back = card:FindFirstChild("Back") :: Frame
	local face = back:FindFirstChild("Face") :: Frame
	local faceGradient = face:FindFirstChildOfClass("UIGradient") :: UIGradient
	looks[entry.name] = {
		Face = faceGradient,
		FaceColor = faceGradient.Color,
		Auras = makeAuras(back, entry.glow, entry.rarityColor),
		Strength = entry.glow / MAX_GLOW,
		Phase = index * 1.3,
		Glowing = false,
	}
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

-- The ghost's page as the designer left it holds a long file and a list of IDs: down to what a
-- player cares about, and the list becomes a grid of small cards.
local function simplifyDetail()
	local showcase = detail:WaitForChild("Showcase") :: Frame
	local showFace = showcase:WaitForChild("Face") :: Frame
	local showGradient = showFace:FindFirstChildOfClass("UIGradient") :: UIGradient
	showcaseLook = {
		Face = showGradient,
		FaceColor = showGradient.Color,
		Stroke = showFace:FindFirstChild("Stroke"),
		Auras = {},
		Strength = 0,
		Phase = 0,
		Glowing = false,
	}
	local right = detail:WaitForChild("Right") :: Frame
	local file = right:WaitForChild("File") :: Frame
	local face = file:WaitForChild("Face") :: Frame
	local fields = face:WaitForChild("Fields") :: Frame
	for _, name in { "Height", "Weight", "Since", "Gate", "Caught" } do
		local tile = fields:FindFirstChild(name)
		if tile then
			tile:Destroy()
		end
	end
	for order, name in { "Era", "Destination", "Mutation", "Rate" } do
		(fields:FindFirstChild(name) :: Frame).LayoutOrder = order
	end
	local rateCaption = fields:FindFirstChild("Rate") and (fields:FindFirstChild("Rate") :: Frame):FindFirstChild("Caption") :: TextLabel?
	if rateCaption then
		rateCaption.Text = "MILES/S"
	end
	local fieldGrid = fields:FindFirstChildOfClass("UIGridLayout") :: UIGridLayout
	fieldGrid.SortOrder = Enum.SortOrder.LayoutOrder
	fieldGrid.CellSize = UDim2.new(0.5, -8, 0, 44)
	local id = face:FindFirstChild("Id")
	if id then
		id:Destroy()
	end
	;(face:FindFirstChild("Caption") :: TextLabel).Text = "THIS CAPTURE"
	fields.Position, fields.Size = UDim2.fromOffset(16, 36), UDim2.new(1, -32, 0, 100)
	;(face:FindFirstChild("Empty") :: TextLabel).Position = UDim2.fromOffset(16, 60)
	file.Size = UDim2.new(1, 0, 0, 150)
	local bestCaption = (detail:FindFirstChild("BestRate", true) :: Frame):FindFirstChild("Caption") :: TextLabel?
	if bestCaption then
		bestCaption.Text = "BEST MILES/S"
	end
	local caption = right:WaitForChild("ListCaption") :: TextLabel
	caption.Text = "YOUR CAPTURES"
	caption.Position = UDim2.fromOffset(4, 238)
	local list = right:WaitForChild("List") :: ScrollingFrame
	list.Position, list.Size = UDim2.fromOffset(0, 258), UDim2.new(1, 0, 1, -260)
	local oldLayout = list:FindFirstChildOfClass("UIListLayout")
	if oldLayout then
		oldLayout:Destroy()
	end
	local grid = Instance.new("UIGridLayout")
	grid.CellSize, grid.CellPadding = UDim2.new(1 / 3, -8, 0, 92), UDim2.fromOffset(8, 8)
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.Parent = list
	local template = list:WaitForChild("RowTemplate") :: TextButton
	local rowId = template:FindFirstChild("Id")
	if rowId then
		rowId:Destroy()
	end
	local summary = template:FindFirstChild("Summary") :: TextLabel
	summary.Position, summary.Size = UDim2.fromOffset(10, 8), UDim2.new(1, -20, 0, 56)
	summary.TextWrapped, summary.TextSize = true, 15
	summary.TextXAlignment, summary.TextYAlignment = Enum.TextXAlignment.Left, Enum.TextYAlignment.Top
	local status = template:FindFirstChild("Status") :: TextLabel
	status.Position, status.Size = UDim2.new(0, 10, 1, -24), UDim2.new(1, -20, 0, 18)
	status.TextXAlignment = Enum.TextXAlignment.Left
end

function RegistryController.SetOpen(open: boolean)
    if open and RunUtil.GetMyRunId() ~= nil then return end
    setOpen(open)
end

function RegistryController.IsOpen(): boolean
    return window ~= nil and window.Visible and gui.Enabled
end

function RegistryController.Start()
	player = Players.LocalPlayer
	gui = (player:WaitForChild("PlayerGui") :: PlayerGui):WaitForChild("RegistryHUD") :: ScreenGui
	-- Keep the index window above the hangar menu and Your Ghosts buttons (order 10).
	gui.DisplayOrder = 20
	window = gui:WaitForChild("Window") :: Frame
	catalog = window:WaitForChild("Catalog") :: Frame
	detail = window:WaitForChild("Detail") :: ScrollingFrame
	simplifyDetail()
	for _, name in {"Panel", "Title", "Subtitle", "ProgressChip", "Close", "CloseBack", "Divider", "ReferenceHeader"} do
		local old = window:FindFirstChild(name)
		if old then old:Destroy() end
	end
	local menuHeader = M.Header(gui, window, "Ghost Index", M.Pink, Art.Index)
	menuHeader.Close.Parent, menuHeader.Close.Name = window, "Close"
	menuHeader.Close.Position = UDim2.new(1, -82, 0, 12)
	local touch = UserInputService.TouchEnabled
	if touch then
		menuHeader.SetHeight(TOUCH_HEADER)
		menuHeader.Close.Position = UDim2.new(1, -66, 0, 12)
	end
	indexProgress = M.Progress(window, "DiscoveryProgress", M.Green, UDim2.new(1, if touch then -102 else -146, 0, if touch then 40 else 54), UDim2.new(0, if touch then 86 else 124, 1, if touch then -50 else -68))
	if touch then indexProgress.Text.TextSize = 22 end
	local book = V.Image(window, "IndexBook", Art.Index, if touch then UDim2.fromOffset(64, 56) else UDim2.fromOffset(100, 86), UDim2.new(0, if touch then 14 else 17, 1, if touch then -62 else -92), 12)
	V.Float(book, 3)
	catalog.Position, catalog.Size = UDim2.fromOffset(18, if touch then 84 else 103), UDim2.new(1, -36, 1, if touch then -142 else -187)
	detail.Position, detail.Size = catalog.Position, catalog.Size
	M.Animate(gui, catalog:WaitForChild("Grid") :: ScrollingFrame)
	local grid = catalog:WaitForChild("Grid")
	local template = grid:WaitForChild("CardTemplate") :: TextButton
	buildEntries()
	for i, entry in entries do
		makeCard(entry, i, template, grid)
	end
	-- Retry larger previews as their pieces arrive, instead of relying on a fixed delay.
	task.spawn(function()
		local previews = ReplicatedStorage:WaitForChild("GhostPreviews")
		local queued = false
		local function schedule()
			if queued then return end
			queued = true
			task.delay(0.1, function() queued = false refresh() end)
		end
		local function watch(model: Instance)
			model:GetAttributeChangedSignal("PreviewDescendantCount"):Connect(schedule)
		end
		previews.DescendantAdded:Connect(schedule)
		previews.ChildAdded:Connect(watch)
		for _, model in previews:GetChildren() do watch(model) end
		schedule()
	end)

	local title = window:FindFirstChild("Title") :: TextLabel
	if title then
		title.Text = "Ghost Index"
		title.TextSize = 36
		title.Size = UDim2.new(0.55, 0, 0, 48)
	end
	local button = gui:WaitForChild("OpenButton") :: TextButton
	button.Text = "INDEX"
	button.Visible = false
	local back = gui:FindFirstChild("OpenButtonBack") :: GuiObject?
	if back then back.Visible = false end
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
		if window.Visible and catalog.Visible then
			local t = os.clock()
			for _, entry in entries do
				local look = looks[entry.name]
				if look.Glowing then
					paintGlow(look, entry.rarityColor, t)
				end
			end
		end
		if window.Visible and detail.Visible and openEntry and showcaseLook.Glowing then
			local t = os.clock()
			paintGlow(showcaseLook, openEntry.rarityColor, t)
			if showcaseRays then
				showcaseRays.Rotation = (t * 6) % 360
			end
		end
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
