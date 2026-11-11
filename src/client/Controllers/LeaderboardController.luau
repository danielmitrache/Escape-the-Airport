--!strict
-- The four boards in the hangar: a screen part tagged with a Board attribute ("Gate", "Earners",
-- "Rarest" or "Collectors")
-- gets a list of the top players from LeaderboardService's JSON on ReplicatedStorage, and a line
-- with this player's own place under it.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AllConfig = require(Shared:WaitForChild("Config") :: ModuleScript) :: any
local Config = AllConfig.Leaderboards
local Economy = require(Shared:WaitForChild("Economy") :: ModuleScript) :: any
local GhostOdds = require(Shared:WaitForChild("GhostOdds") :: ModuleScript) :: any

local INK = Color3.fromRGB(11, 12, 19)
local ROW_COLORS = { Color3.fromRGB(255, 205, 60), Color3.fromRGB(215, 222, 235), Color3.fromRGB(230, 150, 90) }

local function rarityColor(name: string?): Color3
	for _, rarity in AllConfig.Suitcases.Rarities do
		if rarity.Name == name then return rarity.Color end
	end
	return Color3.fromRGB(200, 200, 210)
end

local typeCount = 0
for _, rarity in AllConfig.Suitcases.Rarities do
	typeCount += #(AllConfig.Ghosts.Types[rarity.Name] or {})
end

-- Rows: how many lines (default Config.Shown); Detail: a second, smaller line under the name.
local STYLE: { [string]: any } = {
	Gate = { Title = "FURTHEST GATE", Color = Color3.fromRGB(70, 170, 255), Format = function(value: number): string return `GATE {value}` end },
	Earners = { Title = "TOP EARNERS", Color = Color3.fromRGB(90, 225, 120), Format = function(value: number): string return `{Economy.FormatNumber(value)}/s` end },
	Rarest = {
		Title = "RAREST GHOST",
		Color = Color3.fromRGB(190, 110, 255),
		Rows = 7,
		Format = function(value: number): string return `1 IN {Economy.FormatNumber(GhostOdds.Decode(value).oneIn)}` end,
		Detail = function(value: number): (string, Color3)
			local ghost = GhostOdds.Decode(value)
			local parts = { string.upper(ghost.type or "?") }
			if ghost.mutation and ghost.mutation ~= "None" then table.insert(parts, string.upper(ghost.mutation)) end
			if ghost.destination then table.insert(parts, ghost.destination) end
			return table.concat(parts, " · "), rarityColor(ghost.rarity)
		end,
	},
	Collectors = { Title = "COLLECTORS", Color = Color3.fromRGB(255, 170, 60), Format = function(value: number): string return `{value}/{typeCount} GHOSTS` end },
}

local LeaderboardController = {}

local player: Player

local function label(parent: Instance, name: string, text: string, size: UDim2, position: UDim2, textSize: number, color: Color3, align: Enum.TextXAlignment?): TextLabel
	local l = Instance.new("TextLabel")
	l.Name, l.Text, l.Size, l.Position = name, text, size, position
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.FredokaOne
	l.TextSize, l.TextColor3 = textSize, color
	l.TextXAlignment = align or Enum.TextXAlignment.Center
	l.TextTruncate = Enum.TextTruncate.AtEnd
	local stroke = Instance.new("UIStroke")
	stroke.Color, stroke.Thickness = INK, 3
	stroke.Parent = l
	l.Parent = parent
	return l
end

local function build(screen: BasePart, id: string): any
	local style = STYLE[id]
	local gui = Instance.new("SurfaceGui")
	gui.Name = "LeaderboardGui"
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 50
	gui.LightInfluence = 0
	gui.Brightness = 1.4
	gui.Parent = screen
	local back = Instance.new("Frame")
	back.Size = UDim2.fromScale(1, 1)
	back.BackgroundColor3 = Color3.fromRGB(24, 27, 38)
	back.BorderSizePixel = 0
	back.Parent = gui
	local header = Instance.new("Frame")
	header.Size = UDim2.new(1, 0, 0.16, 0)
	header.BackgroundColor3 = Color3.new(1, 1, 1)
	header.BorderSizePixel = 0
	header.Parent = back
	local gradient = Instance.new("UIGradient")
	gradient.Rotation = 90
	gradient.Color = ColorSequence.new(style.Color:Lerp(Color3.new(1, 1, 1), 0.25), style.Color:Lerp(Color3.new(0, 0, 0), 0.25))
	gradient.Parent = header
	label(header, "Title", style.Title, UDim2.fromScale(1, 1), UDim2.new(), 64, Color3.new(1, 1, 1))
	local rows = {}
	local count = style.Rows or Config.Shown
	-- The rows share the space between the header and the YOU line.
	local step = 0.66 / count
	for i = 1, count do
		local y = 0.18 + (i - 1) * step
		local color = ROW_COLORS[i] or Color3.fromRGB(235, 235, 240)
		local line = if style.Detail then 0.055 else 0.06
		rows[i] = {
			Place = label(back, `Place{i}`, `#{i}`, UDim2.fromScale(0.12, line), UDim2.fromScale(0.03, y), 36, color, Enum.TextXAlignment.Left),
			Name = label(back, `Name{i}`, "", UDim2.fromScale(0.5, line), UDim2.fromScale(0.16, y), 36, color, Enum.TextXAlignment.Left),
			Value = label(back, `Value{i}`, "", UDim2.fromScale(0.36, line), UDim2.fromScale(0.61, y), 36, color, Enum.TextXAlignment.Right),
			Detail = if style.Detail then label(back, `Detail{i}`, "", UDim2.fromScale(0.81, 0.04), UDim2.fromScale(0.16, y + 0.052), 24, color, Enum.TextXAlignment.Left) else nil,
		}
	end
	local you = label(back, "You", "", UDim2.fromScale(0.94, 0.08), UDim2.fromScale(0.03, 0.89), 40, style.Color:Lerp(Color3.new(1, 1, 1), 0.3))
	return { Id = id, Rows = rows, You = you, Style = style }
end

local function refresh(board: any)
	local raw = ReplicatedStorage:GetAttribute(`Leaderboard_{board.Id}`) :: string?
	local ok, entries = pcall(HttpService.JSONDecode, HttpService, raw or "[]")
	if not ok or type(entries) ~= "table" then
		entries = {}
	end
	for i, row in board.Rows do
		local entry = entries[i]
		row.Name.Text = if entry then entry.Name else "—"
		row.Value.Text = if entry then board.Style.Format(entry.Value) else ""
		if row.Detail then
			local text, color = "", Color3.new(1, 1, 1)
			if entry then text, color = board.Style.Detail(entry.Value) end
			row.Detail.Text, row.Detail.TextColor3 = text, color
		end
	end
	local place: number? = nil
	for i, entry in entries do
		if entry.Id == player.UserId then
			place = i
		end
	end
	board.You.Text = if place then `YOU: #{place} · {board.Style.Format(entries[place].Value)}`
		elseif #entries == 0 then "LOADING…"
		else `YOU: NOT IN THE TOP {Config.Size} YET`
end

local function watch(screen: Instance)
	if not screen:IsA("BasePart") then
		return
	end
	local id = screen:GetAttribute("Board") :: string?
	if not id or not STYLE[id] or screen:FindFirstChild("LeaderboardGui") then
		return
	end
	local board = build(screen, id)
	ReplicatedStorage:GetAttributeChangedSignal(`Leaderboard_{id}`):Connect(function()
		refresh(board)
	end)
	refresh(board)
end

function LeaderboardController.Start()
	player = Players.LocalPlayer
	local hangar = workspace:WaitForChild("Hangar")
	hangar.DescendantAdded:Connect(watch)
	for _, descendant in hangar:GetDescendants() do
		watch(descendant)
	end
end

return LeaderboardController
