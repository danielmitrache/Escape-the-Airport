--!strict
-- Parties in the hangar (PartyService decides everything): an INVITE TO RUN prompt on other players,
-- the invite card (ACCEPT / DECLINE, with the time left), the party panel (members, the leader's ★,
-- LEAVE, and ✕ to remove someone for the leader) and the INVITE window: everyone on the server, and
-- INVITE FRIENDS for the Roblox invite. Notices from the server come as toasts.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SocialService = game:GetService("SocialService")
local RunServiceRoblox = game:GetService("RunService")

local Config = (require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config") :: ModuleScript) :: any).Coop
local Style = require(script.Parent.UIStyle) :: any
local Feedback = require(script.Parent.FeedbackController) :: any
local InputHints = require(script.Parent.InputHints) :: any

local PartyController = {}

local GREEN = Color3.fromRGB(76, 200, 40)
local GREY = Color3.fromRGB(84, 90, 104)
local RED = Color3.fromRGB(220, 52, 70)
local BLUE = Color3.fromRGB(40, 150, 235)
local CARD = Color3.fromRGB(28, 31, 38)
local GOLD = Color3.fromRGB(255, 196, 40)

local player = Players.LocalPlayer
local remote: RemoteEvent
local windowGui: ScreenGui
local refreshWindow: () -> () = function() end

local function screen(name: string, order: number): ScreenGui
	local gui = Instance.new("ScreenGui")
	gui.Name, gui.ResetOnSpawn, gui.DisplayOrder = name, false, order
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = player:WaitForChild("PlayerGui")
	return gui
end

-- Phones and other small screens (the same test as HudButton's compact layout).
local function compact(gui: ScreenGui): boolean
	local size = gui.AbsoluteSize
	return size.Y < 560 or size.X < 800
end

-- Smaller on phones; 1 on a desktop screen. Without a design size the old rule (a 900×620 screen)
-- applies; with one, the target is scaled to fill at most 95% of the screen.
local function fit(gui: ScreenGui, target: GuiObject, design: (() -> Vector2)?): () -> ()
	local scale = Instance.new("UIScale")
	scale.Parent = target
	local function layout()
		local size = gui.AbsoluteSize
		if size.X <= 0 then return end
		if design then
			local d = design()
			scale.Scale = math.clamp(math.min(size.X * 0.95 / d.X, size.Y * 0.95 / d.Y), 0.55, 1)
		else
			scale.Scale = math.clamp(math.min(size.X / 900, size.Y / 620), 0.55, 1)
		end
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)
	layout()
	return layout
end

local function card(parent: Instance, name: string, size: UDim2): Frame
	local frame = Instance.new("Frame")
	frame.Name, frame.Size = name, size
	frame.BackgroundColor3, frame.BackgroundTransparency, frame.BorderSizePixel = CARD, 0.08, 0
	Style.Corner(frame, 14)
	Style.Stroke(frame, Style.Ink, 3)
	frame.Parent = parent
	return frame
end

local function members(): { Player }
	local list = {}
	for id in string.gmatch((player:GetAttribute("PartyMembers") :: string?) or "", "[^,]+") do
		local member = Players:GetPlayerByUserId(tonumber(id) :: number)
		if member then table.insert(list, member) end
	end
	return list
end

local function isLeader(): boolean
	local leader = player:GetAttribute("PartyLeader")
	return leader == nil or leader == player.UserId
end

local function inHangar(p: Player): boolean
	return p:GetAttribute("RunId") == nil
end

local function canInvite(target: Player): boolean
	return target ~= player and isLeader() and inHangar(player) and inHangar(target)
		and not table.find(members(), target) and math.max(#members(), 1) < Config.MaxGroup
end

local function sendInvite(target: Player)
	remote:FireServer("Invite", target)
end

------------------------------------------------------------------ invite card
local function buildInviteCard()
	local gui = screen("PartyInviteHUD", 22)
	local frame = card(gui, "Card", UDim2.fromOffset(400, 132))
	frame.AnchorPoint, frame.Visible = Vector2.new(0.5, 0), false
	-- On a phone the card sits near the top (215 would push it off a short screen) and stays large
	-- enough to tap ACCEPT / DECLINE.
	fit(gui, frame, function() return Vector2.new(520, 360) end)
	local function placeCard()
		frame.Position = UDim2.new(0.5, 0, 0, if compact(gui) then 12 else 215)
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(placeCard)
	placeCard()
	local title = Style.Label(frame, "Title", "", UDim2.new(1, -24, 0, 30), UDim2.fromOffset(12, 10), 22)
	local sub = Style.Label(frame, "Sub", "INVITED YOU TO A RUN", UDim2.new(1, -24, 0, 20), UDim2.fromOffset(12, 40), 16)
	sub.TextColor3 = Color3.fromRGB(185, 196, 214)
	local bar = Instance.new("Frame")
	bar.Name, bar.BorderSizePixel, bar.BackgroundColor3 = "Time", 0, GOLD
	bar.Position, bar.Size = UDim2.fromOffset(12, 64), UDim2.new(1, -24, 0, 4)
	bar.Parent = frame
	local accept = Style.Button(frame, "Accept", "ACCEPT", GREEN, UDim2.new(0.5, -18, 0, 46), UDim2.fromOffset(12, 76))
	local decline = Style.Button(frame, "Decline", "DECLINE", GREY, UDim2.new(0.5, -18, 0, 46), UDim2.new(0.5, 6, 0, 76))

	-- The newest invite first; older ones come back when it is answered or runs out.
	local pending: { { from: Player, expires: number } } = {}
	local function show()
		local now = workspace:GetServerTimeNow()
		for i = #pending, 1, -1 do
			if pending[i].expires <= now or not pending[i].from.Parent then table.remove(pending, i) end
		end
		local top = pending[#pending]
		frame.Visible = top ~= nil and inHangar(player)
		if top then
			title.Text = string.upper(top.from.DisplayName)
			bar.Size = UDim2.new(math.clamp((top.expires - now) / Config.InviteSeconds, 0, 1), -24, 0, 4)
		end
	end
	local function answer(ok: boolean)
		local top = table.remove(pending)
		if top then remote:FireServer("Respond", top.from, ok) end
		show()
	end
	-- On a controller the card is answered with the D-pad (GamepadController), not by selecting it:
	-- it shows up while the player walks.
	PartyController.AnswerInvite = answer
	PartyController.InviteShown = function(): boolean return frame.Visible end
	local acceptText = accept:FindFirstChild("Text") :: TextLabel
	local declineText = decline:FindFirstChild("Text") :: TextLabel
	local function labelButtons()
		local pad = InputHints.UsingGamepad()
		acceptText.Text = if pad then "↑ ACCEPT" else "ACCEPT"
		declineText.Text = if pad then "↓ DECLINE" else "DECLINE"
	end
	InputHints.Changed:Connect(labelButtons)
	labelButtons()
	accept.Activated:Connect(function() answer(true) end)
	decline.Activated:Connect(function() answer(false) end)
	remote.OnClientEvent:Connect(function(kind: string, from: any, expires: any)
		if kind == "Invited" and typeof(from) == "Instance" then
			for i = #pending, 1, -1 do
				if pending[i].from == from then table.remove(pending, i) end
			end
			table.insert(pending, { from = from, expires = expires })
			show()
		elseif kind == "InviteGone" then
			for i = #pending, 1, -1 do
				if pending[i].from == from then table.remove(pending, i) end
			end
			show()
		end
	end)
	RunServiceRoblox.Heartbeat:Connect(function()
		if frame.Visible or #pending > 0 then show() end
	end)
end

------------------------------------------------------------------ party panel
local function buildPanel()
	local gui = screen("PartyHUD", 8)
	local frame = card(gui, "Panel", UDim2.fromOffset(250, 60))
	frame.AnchorPoint, frame.Position, frame.Visible = Vector2.new(1, 0), UDim2.new(1, -16, 0, 16), false
	frame.AutomaticSize = Enum.AutomaticSize.Y
	-- On a phone the right-hand HUD button sits at mid-height, so the panel moves left of that
	-- column (HudButton: 10 from the edge, at most 0.52 × 124 wide) and keeps a readable size.
	local panelScale = Instance.new("UIScale")
	panelScale.Parent = frame
	local function placePanel()
		if gui.AbsoluteSize.X <= 0 then return end
		if compact(gui) then
			panelScale.Scale = 0.72
			frame.Position = UDim2.new(1, -84, 0, 8)
		else
			panelScale.Scale = 1
			frame.Position = UDim2.new(1, -16, 0, 16)
		end
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(placePanel)
	placePanel()
	local pad = Instance.new("UIPadding")
	pad.PaddingTop, pad.PaddingBottom, pad.PaddingLeft, pad.PaddingRight = UDim.new(0, 10), UDim.new(0, 10), UDim.new(0, 10), UDim.new(0, 10)
	pad.Parent = frame
	local layout = Instance.new("UIListLayout")
	layout.SortOrder, layout.Padding = Enum.SortOrder.LayoutOrder, UDim.new(0, 6)
	layout.Parent = frame
	local header = Style.Label(frame, "Header", "PARTY", UDim2.new(1, 0, 0, 24), UDim2.new(), 20)
	header.LayoutOrder = 0
	header.TextXAlignment = Enum.TextXAlignment.Left
	local rows = Instance.new("Frame")
	rows.Name, rows.BackgroundTransparency, rows.LayoutOrder = "Rows", 1, 1
	rows.Size, rows.AutomaticSize = UDim2.new(1, 0, 0, 0), Enum.AutomaticSize.Y
	rows.Parent = frame
	local rowLayout = Instance.new("UIListLayout")
	rowLayout.SortOrder, rowLayout.Padding = Enum.SortOrder.LayoutOrder, UDim.new(0, 4)
	rowLayout.Parent = rows
	local leave = Style.Button(frame, "Leave", "LEAVE", RED, UDim2.new(1, 0, 0, 36), UDim2.new())
	leave.LayoutOrder = 2
	;(leave:FindFirstChild("Text") :: TextLabel).TextSize = 18
	leave.Activated:Connect(function() remote:FireServer("Leave") end)

	local function refresh()
		local list = members()
		frame.Visible = #list > 1 and inHangar(player)
		for _, child in rows:GetChildren() do
			if child:IsA("Frame") then child:Destroy() end
		end
		header.Text = `PARTY {#list}/{Config.MaxGroup}`
		local leaderId = player:GetAttribute("PartyLeader")
		for i, member in list do
			local row = Instance.new("Frame")
			row.Name, row.LayoutOrder, row.BackgroundTransparency = member.Name, i, 1
			row.Size = UDim2.new(1, 0, 0, 30)
			row.Parent = rows
			local lead = member.UserId == leaderId
			local canKick = leaderId == player.UserId and member ~= player
			local name = Style.Label(row, "Name", `{if lead then "★ " else ""}{member.DisplayName}{if member == player then " (YOU)" else ""}{if inHangar(member) then "" else " · IN A RUN"}`,
				UDim2.new(1, if canKick then -76 else 0, 1, 0), UDim2.new(), 17)
			name.TextXAlignment, name.TextTruncate = Enum.TextXAlignment.Left, Enum.TextTruncate.AtEnd
			name.TextWrapped = false
			if lead then name.TextColor3 = GOLD end
			if canKick then
				-- A small red pill with a word: FredokaOne has no ✕, and a tiny round button read as a dot.
				local kick = Style.Button(row, "Kick", "KICK", RED, UDim2.fromOffset(70, 30), UDim2.new(1, -70, 0, 0))
				local corner = kick:FindFirstChildOfClass("UICorner")
				if corner then corner.CornerRadius = UDim.new(0, 8) end
				local label = kick:FindFirstChild("Text") :: TextLabel
				label.TextSize, label.Size, label.Position = 17, UDim2.fromScale(1, 1), UDim2.new()
				kick.Activated:Connect(function() remote:FireServer("Kick", member) end)
			end
		end
	end
	player:GetAttributeChangedSignal("PartyMembers"):Connect(refresh)
	player:GetAttributeChangedSignal("PartyLeader"):Connect(refresh)
	player:GetAttributeChangedSignal("RunId"):Connect(refresh)
	task.spawn(function()
		while true do
			task.wait(1)
			if frame.Visible then refresh() end
		end
	end)
	refresh()
end

------------------------------------------------------------------ invite window
-- A sent invite greys its button for the cooldown of the invite itself.
local function markSent(button: TextButton)
	local label = button:FindFirstChild("Text") :: TextLabel
	label.Text = "SENT"
	button.BackgroundColor3 = GREY
	button.Active = false
end

local function buildWindow()
	windowGui = screen("PartyWindowHUD", 21)
	windowGui.Enabled = false
	local dim = Instance.new("TextButton")
	dim.Name, dim.Text, dim.AutoButtonColor = "Dim", "", false
	dim.Size, dim.BackgroundColor3, dim.BackgroundTransparency = UDim2.fromScale(1, 1), Color3.new(0, 0, 0), 0.5
	dim.Parent = windowGui
	local frame = card(windowGui, "Window", UDim2.fromOffset(440, 470))
	frame.AnchorPoint, frame.Position = Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.5)
	Style.Label(frame, "Title", "INVITE TO RUN", UDim2.new(1, -24, 0, 36), UDim2.fromOffset(12, 12), 30)
	local hint = Style.Label(frame, "Hint", `Up to {Config.MaxGroup} in a party. The leader's ENTER takes everyone in the hangar.`, UDim2.new(1, -24, 0, 36), UDim2.fromOffset(12, 50), 15)
	hint.TextColor3 = Color3.fromRGB(185, 196, 214)
	local list = Instance.new("ScrollingFrame")
	list.Name, list.BackgroundTransparency, list.BorderSizePixel = "List", 1, 0
	list.Position, list.Size = UDim2.fromOffset(12, 92), UDim2.new(1, -24, 1, -212)
	list.AutomaticCanvasSize, list.CanvasSize, list.ScrollBarThickness = Enum.AutomaticSize.Y, UDim2.new(), 6
	list.Parent = frame
	local layout = Instance.new("UIListLayout")
	layout.SortOrder, layout.Padding = Enum.SortOrder.Name, UDim.new(0, 6)
	layout.Parent = list
	local empty = Style.Label(frame, "Empty", "NOBODY ELSE IS HERE YET", UDim2.new(1, -24, 0, 30), UDim2.fromOffset(12, 110), 18)
	empty.TextColor3 = Color3.fromRGB(150, 158, 172)

	-- Why bring friends: shown only while the player is not in a party yet.
	local PERK_HEIGHT = 104
	local perk = Instance.new("Frame")
	perk.Name, perk.BorderSizePixel = "Perk", 0
	perk.BackgroundColor3, perk.BackgroundTransparency = Color3.fromRGB(30, 62, 40), 0.05
	perk.Position, perk.Size = UDim2.fromOffset(12, 92), UDim2.new(1, -24, 0, PERK_HEIGHT - 8)
	Style.Corner(perk, 10)
	Style.Stroke(perk, GREEN, 2)
	perk.Parent = frame
	local perkTitle = Style.Label(perk, "Title", "BETTER WITH FRIENDS", UDim2.new(1, -24, 0, 24), UDim2.fromOffset(12, 8), 19)
	perkTitle.TextXAlignment, perkTitle.TextColor3 = Enum.TextXAlignment.Left, Color3.fromRGB(140, 235, 110)
	local perkBody = Style.Label(perk, "Body",
		"1 FREE REVIVE every run: when you faint, a teammate can pick you up. Watch each other's backs and get further than you ever could solo!",
		UDim2.new(1, -24, 0, 60), UDim2.fromOffset(12, 32), 16)
	perkBody.TextXAlignment, perkBody.TextYAlignment = Enum.TextXAlignment.Left, Enum.TextYAlignment.Top
	perkBody.TextColor3 = Color3.fromRGB(220, 232, 222)

	-- On a phone the hint line goes and the list is shorter, so the window can be drawn larger
	-- (readable text, buttons big enough to tap) instead of shrinking everything to fit.
	local solo = true
	local function windowHeight(): number
		local top = if compact(windowGui) then 52 else 92
		local listHeight = if compact(windowGui) then 130 else 258
		return top + (if solo then PERK_HEIGHT else 0) + listHeight + 120
	end
	local rescale = fit(windowGui, frame, function() return Vector2.new(440, windowHeight()) end)
	local function layoutWindow(isSolo: boolean)
		solo = isSolo
		local small = compact(windowGui)
		local top = if small then 52 else 92
		hint.Visible = not small
		perk.Visible = solo
		perk.Position = UDim2.fromOffset(12, top)
		local shift = if solo then PERK_HEIGHT else 0
		frame.Size = UDim2.fromOffset(440, windowHeight())
		list.Position = UDim2.fromOffset(12, top + shift)
		empty.Position = UDim2.fromOffset(12, top + 18 + shift)
		rescale()
	end
	windowGui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function() layoutWindow(solo) end)
	local friends = Style.Button(frame, "Friends", "INVITE FRIENDS", BLUE, UDim2.new(1, -24, 0, 46), UDim2.new(0, 12, 1, -112))
	local close = Style.Button(frame, "Close", "CLOSE", GREY, UDim2.new(1, -24, 0, 46), UDim2.new(0, 12, 1, -58))
	local function shut() windowGui.Enabled = false end
	close.Activated:Connect(shut)
	dim.Activated:Connect(shut)
	friends.Activated:Connect(function()
		task.spawn(function()
			local ok, can = pcall(SocialService.CanSendGameInviteAsync, SocialService, player)
			if ok and can then
				pcall(SocialService.PromptGameInvite, SocialService, player)
			else
				Feedback.Toast("INVITES ARE NOT AVAILABLE HERE", RED)
			end
		end)
	end)

	refreshWindow = function()
		if not windowGui.Enabled then return end
		for _, child in list:GetChildren() do
			if child:IsA("Frame") then child:Destroy() end
		end
		local mine = members()
		layoutWindow(#mine <= 1)
		local count = 0
		for _, other in Players:GetPlayers() do
			if other == player then continue end
			count += 1
			local row = Instance.new("Frame")
			row.Name, row.BackgroundColor3, row.BackgroundTransparency = other.DisplayName, Color3.fromRGB(44, 48, 58), 0.1
			row.Size = UDim2.new(1, -8, 0, 48)
			Style.Corner(row, 10)
			row.Parent = list
			local name = Style.Label(row, "Name", other.DisplayName, UDim2.new(1, -150, 1, 0), UDim2.fromOffset(12, 0), 18)
			name.TextXAlignment, name.TextTruncate, name.TextWrapped = Enum.TextXAlignment.Left, Enum.TextTruncate.AtEnd, false
			local state = if table.find(mine, other) then "IN PARTY" elseif not inHangar(other) then "IN A RUN" elseif not isLeader() then "LEADER ONLY" elseif #mine >= Config.MaxGroup then "FULL" else nil
			local button = Style.Button(row, "Invite", state or "INVITE", if state then GREY else GREEN, UDim2.fromOffset(124, 38), UDim2.new(1, -130, 0, 5))
			;(button:FindFirstChild("Text") :: TextLabel).TextSize = 17
			button.Active = state == nil
			button.Activated:Connect(function()
				if canInvite(other) then
					sendInvite(other)
					markSent(button)
				end
			end)
		end
		empty.Visible = count == 0
	end
end

function PartyController.OpenInvite()
	windowGui.Enabled = true
	refreshWindow()
end

------------------------------------------------------------------ prompts on other players
local function watchCharacter(other: Player, character: Model)
	local root = character:WaitForChild("HumanoidRootPart", 10)
	if not root then return end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name, prompt.ActionText, prompt.ObjectText = "PartyInvite", "INVITE TO RUN", other.DisplayName
	prompt.MaxActivationDistance, prompt.HoldDuration, prompt.RequiresLineOfSight = Config.InvitePromptDistance, 0.3, false
	prompt.KeyboardKeyCode = Enum.KeyCode.F
	prompt.Enabled = false
	prompt.Parent = root
	prompt.Triggered:Connect(function()
		if canInvite(other) then sendInvite(other) end
	end)
	local function refresh()
		if prompt.Parent then prompt.Enabled = canInvite(other) end
	end
	for _, signal in {
		other:GetAttributeChangedSignal("RunId"), player:GetAttributeChangedSignal("RunId"),
		player:GetAttributeChangedSignal("PartyMembers"), player:GetAttributeChangedSignal("PartyLeader"),
	} do
		signal:Connect(refresh)
	end
	refresh()
end

local function watchPlayer(other: Player)
	if other == player then return end
	other.CharacterAdded:Connect(function(character) watchCharacter(other, character) end)
	if other.Character then task.spawn(watchCharacter, other, other.Character) end
end

function PartyController.Start()
	remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Party") :: RemoteEvent
	remote.OnClientEvent:Connect(function(kind: string, text: any)
		if kind == "Notice" then
			Feedback.Toast(text, Color3.fromRGB(150, 210, 255))
			refreshWindow()
		end
	end)
	buildInviteCard()
	buildPanel()
	buildWindow()
	for _, other in Players:GetPlayers() do watchPlayer(other) end
	Players.PlayerAdded:Connect(watchPlayer)
	Players.PlayerAdded:Connect(function() refreshWindow() end)
	player:GetAttributeChangedSignal("PartyMembers"):Connect(function() refreshWindow() end)
	Players.PlayerRemoving:Connect(function() task.defer(refreshWindow) end)
	player:GetAttributeChangedSignal("RunId"):Connect(function()
		if player:GetAttribute("RunId") ~= nil then windowGui.Enabled = false end
	end)
end

return PartyController
