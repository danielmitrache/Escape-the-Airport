--!strict
-- The hatching machines and ghosts as this client sees them: each machine's display counts down
-- from the server's ReadyAt (server time), only the cell's owner sees the Hatch and Release prompts,
-- and ghosts float gently (a Cancelled one flickers). The server owns every state and checks every
-- prompt.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local AllConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config") :: ModuleScript) :: any
local GhostRoam = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("GhostRoam") :: ModuleScript)
local GhostFloat = require(ReplicatedStorage.Shared:WaitForChild("GhostFloat") :: ModuleScript)
local GhostPresentation = require(ReplicatedStorage.Shared:WaitForChild("GhostPresentation") :: ModuleScript)
local FeedbackConfig = AllConfig.Feedback
local Economy = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Economy") :: ModuleScript) :: any
local Feedback = require(script.Parent:WaitForChild("FeedbackController") :: ModuleScript) :: any

local GHOST_TAG = "Ghost"
local OWN_PROMPTS = { HatchPrompt = true, ReleasePrompt = true, FinishHatchPrompt = true, SellPrompt = true }
local DISPLAY_INTERVAL = 0.25

local HatchController = {}

-- Each joint (its rest C0 kept for reference); poses go on Transform, locally.
type Motors = { [string]: { motor: Motor6D, rest: CFrame } }

local function angles(x: number, y: number, z: number): CFrame
	return CFrame.Angles(x, y, z)
end

local function set(motors: Motors, name: string, cframe: CFrame)
	local motor = motors[name]
	if motor then
		motor.motor.Transform = cframe
	end
end

-- A small idle per ghost type, posed through the rig's joints. t is seconds, with each ghost's own phase.
local IDLES: { [string]: (t: number, motors: Motors) -> () } = {
	["The Napper"] = function(t, m)
		set(m, "Neck", angles(-0.45 + math.sin(t * 0.8) * 0.06, 0, 0.2))
		set(m, "Waist", angles(-0.12, 0, 0))
	end,
	["Backpacker"] = function(t, m)
		set(m, "Neck", angles(0, math.sin(t * 0.6) * 0.7, 0))
	end,
	["Lost Kid"] = function(t, m)
		set(m, "RightShoulder", angles(0.35, 0, 0.15 + math.sin(t * 1.5) * 0.04))
		set(m, "LeftShoulder", angles(math.sin(t * 2) * 0.4, 0, 0))
		set(m, "Neck", angles(0.25, math.sin(t) * 0.3, 0))
	end,
	["Businessman"] = function(t, m)
		local checking = math.sin(t * 0.5) > 0.5
		set(m, "LeftShoulder", if checking then angles(1.3, 0, 0.7) else CFrame.identity)
		set(m, "LeftElbow", if checking then angles(1.2, 0, 0) else CFrame.identity)
		set(m, "Neck", if checking then angles(-0.4, 0.3, 0) else CFrame.identity)
	end,
	["The Surfer"] = function(t, m)
		-- Riding a wave that is not there: arms out, knees bent, swaying to keep balance.
		local sway = math.sin(t * 1.1)
		set(m, "LeftShoulder", angles(0, 0, -1.3 + sway * 0.25))
		set(m, "RightShoulder", angles(0, 0, 1.3 + sway * 0.25))
		set(m, "Waist", angles(0.15, 0.5, sway * 0.12))
		set(m, "LeftHip", angles(0.35, 0, 0))
		set(m, "RightHip", angles(0.35, 0, 0))
		set(m, "LeftKnee", angles(-0.6, 0, 0))
		set(m, "RightKnee", angles(-0.6, 0, 0))
		set(m, "Neck", angles(0, -0.4, 0))
	end,
	["Influencer"] = function(t, m)
		set(m, "RightShoulder", angles(1.55, 0, -0.15))
		set(m, "RightElbow", angles(0.20, 0, 0))
		set(m, "LeftShoulder", angles(0.40, 0, -0.22))
		set(m, "Waist", angles(0, math.sin(t * 1.4) * 0.2, 0))
		set(m, "Neck", angles(0.15, -0.3, math.sin(t * 1.4) * 0.1))
	end,
	["Flight Attendant"] = function(t, m)
		set(m, "RightShoulder", angles(0.25 + math.max(0, math.sin(t * 1.2)) * 0.55, 0, 0.08))
		set(m, "LeftShoulder", angles(0.06, 0, -0.07))
	end,
	["Pilot"] = function(t, m)
		local saluting = math.cos(t * 0.4) > 0.7
		set(m, "RightShoulder", if saluting then angles(2.2, 0, 0.7) else CFrame.identity)
		set(m, "RightElbow", if saluting then angles(2, 0, 0) else CFrame.identity)
	end,
	["The DJ"] = function(t, m)
		set(m, "Neck", angles(math.abs(math.sin(t * 4)) * 0.3, 0, 0))
		set(m, "LeftShoulder", angles(0.60, 0, -0.10))
		set(m, "LeftElbow", angles(0.20, 0, 0))
		set(m, "RightShoulder", angles(0.75 + math.sin(t * 4) * 0.08, 0, 0.10))
		set(m, "RightElbow", angles(0.40, 0, 0))
	end,
	["The Cleaner"] = function(t, m)
		local sweep = math.sin(t * 2)
		set(m, "RightShoulder", angles(0.18 + sweep * 0.12, 0, 0.12))
		set(m, "LeftShoulder", angles(0.10 + sweep * 0.05, 0, -0.07))
		set(m, "Waist", angles(0, sweep * 0.16, 0))
	end,
	["Final Call"] = function(t, m)
		set(m, "RightShoulder", angles(0.85, 0, 0.16))
		set(m, "RightElbow", angles(0.40 + math.sin(t * 1.2) * 0.08, 0, 0))
	end,
	["Still Waiting"] = function(t, m)
		set(m, "LeftHip", angles(1.57, 0, 0))
		set(m, "RightHip", angles(1.57, 0, 0))
		set(m, "LeftKnee", angles(-1.57, 0, 0))
		set(m, "RightKnee", angles(-1.57, 0, 0))
		set(m, "LeftShoulder", angles(0.7, 0, 0))
		set(m, "RightShoulder", angles(0.7, 0, 0))
		set(m, "Neck", angles(-0.2 + math.sin(t * 0.5) * 0.05, 0, 0))
	end,
	["The Shopper"] = function(t, m)
		-- Window shopping: the bags swing, the head turns from shop to shop.
		local swing = math.sin(t * 1.3)
		set(m, "LeftShoulder", angles(swing * 0.15, 0, -0.18))
		set(m, "RightShoulder", angles(-swing * 0.15, 0, 0.18))
		set(m, "Neck", angles(0, math.sin(t * 0.5) * 0.5, 0))
	end,
	["Plane Spotter"] = function(t, m)
		set(m, "Neck", angles(-0.35 + math.sin(t * 0.4) * 0.05, math.sin(t * 0.3) * 0.6, 0))
		set(m, "LeftShoulder", angles(0.95, 0, -0.15))
		set(m, "LeftElbow", angles(0.50, 0, 0))
		set(m, "RightShoulder", angles(0.80, 0, 0.20))
		set(m, "RightElbow", angles(0.60 + math.sin(t * 6) * 0.08, 0, 0))
	end,
	["Baggage Handler"] = function(t, m)
		set(m, "RightShoulder", angles(2.70, 0, 0.35))
		set(m, "RightElbow", angles(1.20, 0, 0))
		set(m, "LeftShoulder", angles(math.sin(t * 1.6) * 0.3, 0, -0.05))
		set(m, "Waist", angles(0, math.sin(t * 0.8) * 0.15, 0))
	end,
	["Security Guard"] = function(t, m)
		-- The wand sweeps side to side; the eyes follow it.
		local sweep = math.sin(t * 1.5)
		set(m, "RightShoulder", angles(0.90, 0, 0.15 + sweep * 0.35))
		set(m, "RightElbow", angles(0.20, 0, 0))
		set(m, "LeftShoulder", angles(0.70, 0, -0.10))
		set(m, "LeftElbow", angles(0.70, 0, 0))
		set(m, "Neck", angles(0.15, sweep * 0.3, 0))
	end,
	["Sky Chef"] = function(t, m)
		set(m, "LeftShoulder", angles(0, 0, -1.45 + math.sin(t * 1.1) * 0.05))
		set(m, "LeftElbow", angles(0, 0, 1.45))
		set(m, "RightShoulder", angles(0.30 + math.sin(t * 2) * 0.15, 0, 0.20))
		set(m, "Waist", angles(0.05 + math.sin(t * 0.9) * 0.04, 0, 0))
	end,
	["Air Traffic Controller"] = function(t, m)
		-- Waving a plane in: the wands go up and down in turn.
		local wave = math.sin(t * 1.6)
		set(m, "LeftShoulder", angles(0, 0, -2.30 + wave * 0.45))
		set(m, "RightShoulder", angles(0, 0, 2.30 + wave * 0.45))
		set(m, "Neck", angles(-0.15, 0, 0))
	end,
	["Lost Property"] = function(t, m)
		set(m, "Neck", angles(0.15, math.sin(t * 0.4) * 0.6, 0))
		set(m, "RightShoulder", angles(0.25, 0, 0.10))
		set(m, "LeftShoulder", angles(0.15, 0, -0.10))
	end,
	["Jet Lag"] = function(t, m)
		-- Nodding off, slowly, then snapping awake.
		local nod = (t * 0.45) % 1
		set(m, "Neck", angles(0.10 + nod ^ 2 * 0.55, 0, 0.15))
		set(m, "Waist", angles(0.12, 0, 0))
		set(m, "RightShoulder", angles(1.00, 0, 0.10))
		set(m, "RightElbow", angles(0.90, 0, 0))
	end,
	["Flight 404"] = function(t, m)
		-- Listening for the tower; now and then the picture twitches.
		local twitch = math.noise(math.floor(t * 3) * 0.37, 1.2) > 0.25
		set(m, "RightShoulder", angles(2.20, 0, 0.45))
		set(m, "RightElbow", angles(1.70, 0, 0))
		set(m, "Neck", if twitch then angles(0.30, 0.40, 0.20) else angles(0, math.sin(t * 0.5) * 0.15, 0))
		set(m, "LeftShoulder", if twitch then angles(0.6, 0, -0.5) else angles(0.05, 0, -0.08))
	end,
	["The Carousel"] = function(t, m)
		set(m, "LeftShoulder", angles(0.30, 0, -0.60))
		set(m, "RightShoulder", angles(0.30, 0, 0.60))
		set(m, "Waist", angles(0, math.sin(t * 0.35) * 0.2, 0))
	end,
	["The Gamer"] = function(t, m)
		-- Thumbs mashing, head down, leaning into the game.
		local mash = math.sin(t * 9) * 0.05
		set(m, "LeftShoulder", angles(1.10 + mash, 0, 0.35))
		set(m, "LeftElbow", angles(0.60, 0, 0))
		set(m, "RightShoulder", angles(1.10 - mash, 0, -0.35))
		set(m, "RightElbow", angles(0.60, 0, 0))
		set(m, "Neck", angles(0.35 + math.sin(t * 2) * 0.04, 0, math.sin(t * 1.3) * 0.08))
		set(m, "Waist", angles(0, math.sin(t * 1.3) * 0.12, 0))
	end,
	["Duty Free Clerk"] = function(t, m)
		-- A spritz now and then at whoever walks past.
		local spritz = math.max(0, math.sin(t * 1.4)) ^ 6
		set(m, "RightShoulder", angles(1.30 + spritz * 0.25, 0, 0.25))
		set(m, "RightElbow", angles(0.30, 0, 0))
		set(m, "LeftShoulder", angles(0.70, 0, -0.10))
		set(m, "LeftElbow", angles(0.70, 0, 0))
		set(m, "Neck", angles(0, math.sin(t * 0.6) * 0.4, 0))
	end,
	["The Honeymooners"] = function(t, m)
		set(m, "RightShoulder", angles(0.25, 0, 0.60))
		set(m, "LeftShoulder", angles(0.60, 0, -0.10))
		set(m, "LeftElbow", angles(0.60, 0, 0))
		set(m, "Neck", angles(0, -0.30 + math.sin(t * 0.8) * 0.10, math.sin(t * 0.8) * 0.06))
		set(m, "Waist", angles(0, math.sin(t * 0.8) * 0.08, 0))
	end,
	["Customs Officer"] = function(t, m)
		-- The stamp comes down hard, again and again.
		local beat = (t * 0.8) % 1
		local lift = if beat < 0.75 then beat / 0.75 else 1 - (beat - 0.75) / 0.25
		set(m, "RightShoulder", angles(1.10 + lift * 0.70, 0, 0.20))
		set(m, "RightElbow", angles(0.60, 0, 0))
		set(m, "LeftShoulder", angles(0.70, 0, -0.10))
		set(m, "LeftElbow", angles(0.70, 0, 0))
		set(m, "Neck", angles(0.20, 0, 0))
	end,
	["The Night Shift"] = function(t, m)
		local tap = math.abs(math.sin(t * 3)) * 0.25
		set(m, "RightShoulder", angles(0.50 + tap, 0, 0.15))
		set(m, "RightElbow", angles(0.40 + tap, 0, 0))
		set(m, "LeftShoulder", angles(0.05, 0, -0.10))
		set(m, "Neck", angles(0.10, math.sin(t * 0.5) * 0.3, 0))
	end,
	["The Tower"] = function(t, m)
		-- Turning slowly, watching every runway in turn.
		set(m, "LeftShoulder", angles(0.20, 0, -0.35))
		set(m, "RightShoulder", angles(0.20, 0, 0.35))
		set(m, "Waist", angles(0, math.sin(t * 0.25) * 0.5, 0))
		set(m, "Neck", angles(0, math.sin(t * 0.25 + 0.6) * 0.4, 0))
	end,
	["The Last Bus"] = function(t, m)
		local steer = math.sin(t * 0.7) * 0.15
		set(m, "LeftShoulder", angles(1.00 + steer, 0, 0.32))
		set(m, "LeftElbow", angles(0.40, 0, 0))
		set(m, "RightShoulder", angles(1.00 - steer, 0, -0.32))
		set(m, "RightElbow", angles(0.40, 0, 0))
		set(m, "Neck", angles(0, steer * 1.5, 0))
	end,
}

-- These keep their own pose while they wander: seated, holding hands, at the wheel.
local KEEP_POSE_WHEN_MOVING: { [string]: boolean } = { ["Still Waiting"] = true, ["The Honeymooners"] = true, ["The Last Bus"] = true }

local player: Player
local ghosts: { [Model]: { base: CFrame, phase: number, motors: Motors, idle: ((number, Motors) -> ())?, lastLift: number?, route: GhostRoam.Route?, moving: boolean?, motion: GhostFloat.Motion, ground: number, props: { BasePart }, effects: any, nextEffectsScan: number, nextPropsScan: number } } = {}

local function formatTime(seconds: number): string
	seconds = math.max(0, math.ceil(seconds))
	local hours = seconds // 3600
	local minutes = (seconds % 3600) // 60
	local rest = seconds % 60
	if hours > 0 then
		return string.format("%d:%02d:%02d", hours, minutes, rest)
	end
	return string.format("%02d:%02d", minutes, rest)
end

local function getCellOf(instance: Instance): Model?
	local current: Instance? = instance
	while current and not (current:IsA("Model") and string.match(current.Name, "^Cell_%d+$")) do
		current = current.Parent
	end
	return current :: Model?
end

local function isMine(instance: Instance): boolean
	local cell = getCellOf(instance)
	return cell ~= nil and cell:GetAttribute("OwnerUserId") == player.UserId
end

-- Hatch/Release prompts only for the cell's owner; the server's state decides Release on top.
local function watchPrompt(prompt: Instance)
	if not prompt:IsA("ProximityPrompt") or not OWN_PROMPTS[prompt.Name] then
		return
	end
	local function apply()
		local cell = getCellOf(prompt)
		local owned = cell ~= nil and cell:GetAttribute("OwnerUserId") == player.UserId
		if prompt.Name == "ReleasePrompt" or prompt.Name == "FinishHatchPrompt" then
			local machine = prompt.Parent :: Instance
			local enabled = owned and machine:GetAttribute("State") == (if prompt.Name == "ReleasePrompt" then "Ready" else "Running")
			if prompt.Name == "FinishHatchPrompt" then
				local step = player:GetAttribute("TutorialStep")
				if step ~= nil and step ~= "Done" then enabled = false end
			end
			prompt.Enabled = enabled
		else
			prompt.Enabled = owned
		end
	end
	local cell = getCellOf(prompt)
	if cell then
		cell:GetAttributeChangedSignal("OwnerUserId"):Connect(apply)
	end
	if (prompt.Name == "ReleasePrompt" or prompt.Name == "FinishHatchPrompt") and prompt.Parent then
		prompt.Parent:GetAttributeChangedSignal("State"):Connect(apply)
		-- Reapply local restrictions when the server changes the prompt's state.
		prompt:GetPropertyChangedSignal("Enabled"):Connect(apply)
	end
	if prompt.Name == "FinishHatchPrompt" then
		player:GetAttributeChangedSignal("TutorialStep"):Connect(apply)
	end
	apply()
end

-- The owner's portrait, name and actual hourly income, including income multipliers.
local thumbnails: { [number]: string } = {}
local function getRateSign(cell: Instance): BillboardGui?
    local floor = (cell :: Model).PrimaryPart
    if not floor then return nil end
    local existing = floor:FindFirstChild("RateSign") :: BillboardGui?
    if existing then return existing end
    local gui = Instance.new("BillboardGui")
    gui.Name = "RateSign"
    gui.Size = UDim2.fromScale(24, 5)
    gui.StudsOffsetWorldSpace = Vector3.new(0, FeedbackConfig.RateSignHeight, 0)
    gui.MaxDistance = FeedbackConfig.RateSignDistance
    gui.LightInfluence = 0
    gui.Adornee = floor
    local avatar = Instance.new("ImageLabel")
    avatar.Name = "Avatar"
    avatar.BackgroundColor3 = Color3.fromRGB(17, 21, 30)
    avatar.BackgroundTransparency = 0.15
    avatar.Position = UDim2.fromScale(0.01, 0.08)
    avatar.Size = UDim2.fromScale(0.175, 0.84)
    avatar.Parent = gui
    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0.5, 0)
    corner.Parent = avatar
    local stroke = Instance.new("UIStroke")
    stroke.Color = Color3.fromRGB(255, 190, 80)
    stroke.Thickness = 2
    stroke.Parent = avatar
    local owner = Instance.new("TextLabel")
    owner.Name = "Owner"
    owner.Position = UDim2.fromScale(0.22, 0)
    owner.Size = UDim2.fromScale(0.78, 0.38)
    owner.BackgroundTransparency = 1
    owner.Font = Enum.Font.FredokaOne
    owner.TextScaled = true
    owner.TextColor3 = Color3.fromRGB(235, 235, 225)
    owner.TextStrokeTransparency = 0.3
    owner.Parent = gui
    local rate = Instance.new("TextLabel")
    rate.Name = "Rate"
    rate.Position = UDim2.fromScale(0.22, 0.38)
    rate.Size = UDim2.fromScale(0.78, 0.62)
    rate.BackgroundTransparency = 1
    rate.Font = Enum.Font.FredokaOne
    rate.TextScaled = true
    rate.TextColor3 = Color3.fromRGB(255, 205, 60)
    rate.TextStrokeTransparency = 0.2
    rate.Parent = gui
    gui.Parent = floor
    return gui
end

local function refreshRateSign(cell: Instance)
    local sign = getRateSign(cell)
    if not sign then return end
    local name = cell:GetAttribute("OwnerName") :: string?
    local userId = cell:GetAttribute("OwnerUserId") :: number?
    sign.Enabled = name ~= nil and userId ~= nil
    if not name or not userId then
        sign:SetAttribute("PortraitOwner", nil)
        return
    end
    local avatar = sign:FindFirstChild("Avatar") :: ImageLabel
    if sign:GetAttribute("PortraitOwner") ~= userId then
        sign:SetAttribute("PortraitOwner", userId)
        avatar.Image = thumbnails[userId] or ""
        if not thumbnails[userId] then
            task.spawn(function()
                for attempt = 1, 3 do
                    local ok, content, ready = pcall(function()
                        return Players:GetUserThumbnailAsync(userId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size180x180)
                    end)
                    if ok and ready then
                        thumbnails[userId] = content
                        if sign.Parent and sign:GetAttribute("PortraitOwner") == userId then avatar.Image = content end
                        return
                    end
                    if attempt < 3 then task.wait(2) end
                end
            end)
        end
    end
    local owner = sign:FindFirstChild("Owner") :: TextLabel
    local label = sign:FindFirstChild("Rate") :: TextLabel
    owner.Text = string.upper(name)
    local perSecond = (cell:GetAttribute("IncomePerSecond") :: number?) or ((cell:GetAttribute("MilesRate") :: number?) or 0)
    local text = `{Economy.FormatCash(perSecond)}/S`
    if label.Text ~= text then
        label.Text = text
        local scale = label:FindFirstChildOfClass("UIScale") or Instance.new("UIScale")
        scale.Parent = label
        scale.Scale = 1.15
        TweenService:Create(scale, TweenInfo.new(0.5, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
    end
end

-- Capsule layout and visibility are owned by the server. The rack is local: spots not bought yet
-- (+2 RACK SPACE at the Miles Desk) are simply not there, no mark and no lock sign, and the rack
-- itself is only as long as the columns that are open (each upgrade adds a column of two).
local RACK_COLUMN = 5
local RACK_FRONT = 7.2
-- Shelves and rails stop this far inside the uprights' faces (front and sides): flush faces flicker.
local RACK_RECESS = 0.08

local function fitRack(rack: Instance, spots: BasePart, open: number)
    local extra = math.clamp(math.ceil((open - AllConfig.Cell.RackSpots) / 2), 0, 2)
    -- Along the rack (the holder's Z), from its front end to just past the last open column.
    local back = -7 - extra * RACK_COLUMN
    for _, part in rack:GetChildren() do
        if part:IsA("BasePart") and (part.Name == "Shelf" or part.Name == "TopRail" or part.Name == "Upright") then
            if part:GetAttribute("FullCFrame") == nil then
                part:SetAttribute("FullCFrame", part.CFrame)
                part:SetAttribute("FullSize", part.Size)
            end
            local full = part:GetAttribute("FullCFrame") :: CFrame
            local size = part:GetAttribute("FullSize") :: Vector3
            local localPosition = spots.CFrame:PointToObjectSpace(full.Position)
            if part.Name == "Upright" then
                -- The uprights at the far end follow it.
                if localPosition.Z < -7.5 then
                    part.CFrame = spots.CFrame * CFrame.new(localPosition.X, localPosition.Y, back - 0.2) * spots.CFrame.Rotation:Inverse() * full.Rotation
                end
            else
                local front = RACK_FRONT - RACK_RECESS
                local length = front - (back - 0.2)
                part.Size = Vector3.new(size.X - RACK_RECESS * 2, size.Y, length)
                part.CFrame = spots.CFrame * CFrame.new(localPosition.X, localPosition.Y, (front + back - 0.2) / 2) * spots.CFrame.Rotation:Inverse() * full.Rotation
            end
        end
    end
end

local function refreshLocks(cell: Instance)
    local rack = cell:FindFirstChild("LuggageRack")
    local spots = rack and rack:FindFirstChild("SpotHolder")
    if not rack or not spots or not spots:IsA("BasePart") then return end
    local open = (cell:GetAttribute("OpenSpots") :: number?) or AllConfig.Cell.RackSpots
    if rack:GetAttribute("FittedTo") ~= open then
        rack:SetAttribute("FittedTo", open)
        fitRack(rack, spots, open)
    end
    local positions: { [number]: Vector3 } = {}
    for _, slot in spots:GetChildren() do
        local index = tonumber(string.match(slot.Name, "^Spot_(%d+)$"))
        local tag = slot:FindFirstChild("LockTag") :: BillboardGui?
        if tag then tag.Enabled = false end
        if index and slot:IsA("Attachment") then positions[index] = slot.WorldPosition end
    end
    -- Each mark belongs to the spot nearest to it.
    for _, mark in rack:GetChildren() do
        if mark:IsA("BasePart") and mark.Name == "SpotMark" then
            local spot = mark:GetAttribute("Spot") :: number?
            if not spot then
                local best = math.huge
                for index, position in positions do
                    local distance = (position - mark.Position).Magnitude
                    if distance < best then best, spot = distance, index end
                end
                mark:SetAttribute("Spot", spot)
            end
            mark.LocalTransparencyModifier = if spot and spot > open then 1 else 0
        end
    end
end

local function refreshCellDisplays(hangar: Instance)
    local cells = hangar:FindFirstChild("Cells")
    if not cells then return end
    for _, cell in cells:GetChildren() do
        refreshRateSign(cell)
        refreshLocks(cell)
    end
end

-- Machines as last seen, to catch the moment one becomes Ready; Ready ones pulse.
local machineStates: { [BasePart]: string } = {}
local readyMachines: { [BasePart]: boolean } = {}

local function noteState(machine: BasePart, state: string?)
	local previous = machineStates[machine]
	machineStates[machine] = state or "Empty"
	readyMachines[machine] = if state == "Ready" then true else nil
	if state == "Ready" and previous == "Running" then
		local rarity = (machine:GetAttribute("Suitcase") :: string?) or "Common"
		local color = Feedback.GetRarityColor(rarity)
		Feedback.Burst(machine.Position + Vector3.new(0, 2, 0), color, 30, 12)
		if isMine(machine) then
			Feedback.PlaySound(FeedbackConfig.ReadySoundId, 0.8, nil, machine)
			Feedback.Toast(`{string.upper(rarity)} GHOST READY — go release it`, color)
		end
	elseif state ~= "Ready" and previous == "Ready" then
		local ring = machine:FindFirstChild("Ring") :: BasePart?
		if ring then
			ring.Color = if state == "Running" then AllConfig.Hatch.RunningColor else AllConfig.Hatch.IdleColor
		end
	end
end

local function refreshDisplays(hangar: Instance)
	refreshCellDisplays(hangar)
	local time = workspace:GetServerTimeNow()
	for _, machine in hangar:GetDescendants() do
		if machine:IsA("BasePart") and machine.Parent and machine.Parent.Name == "HatchSlots" then
			local display = machine:FindFirstChild("Display")
			local gui = display and display:FindFirstChild("TimerGui")
			local label = gui and gui:FindFirstChild("Text") :: TextLabel?
			local state = machine:GetAttribute("State")
			noteState(machine, state :: string?)
			if label then
				if state == "Running" then
					label.Text = formatTime(((machine:GetAttribute("ReadyAt") :: number?) or time) - time)
					label.TextColor3 = Color3.fromRGB(140, 190, 255)
				elseif state == "Ready" then
					label.Text = "READY"
					label.TextColor3 = Color3.fromRGB(120, 235, 130)
				else
					label.Text = "EMPTY"
					label.TextColor3 = Color3.fromRGB(160, 160, 150)
				end
			end
		end
	end
end

-- The rig's joints. A ghost's tag can arrive before its parts, so this is retried until they are in.
local function scanMotors(model: Model): Motors
	local motors: Motors = {}
	for _, motor in model:GetDescendants() do
		if motor:IsA("Motor6D") then
			motors[motor.Name] = { motor = motor, rest = motor.C0 }
		end
	end
	return motors
end

local function addGhost(instance: Instance)
	if not instance:IsA("Model") then
		return
	end
	local ghostType = instance:GetAttribute("type") :: string?
	local props: { BasePart } = {}
	for _, part in instance:GetDescendants() do
		if part:IsA("BasePart") and (part:GetAttribute("GroundProp") or part.Name == "BroomHead" or part.Name == "BroomHandle") then table.insert(props, part) end
	end
	ghosts[instance] = {
		base = instance:GetPivot(),
		motion = GhostFloat.New(instance),
		ground = (instance:GetAttribute("GroundY") :: number?) or 0,
		props = props,
		effects = GhostPresentation.New(instance),
		nextEffectsScan = 0,
		nextPropsScan = 0,
		phase = math.random() * math.pi * 2,
		motors = scanMotors(instance),
		idle = ghostType and IDLES[ghostType],
	}
end

function HatchController.Start()
	player = Players.LocalPlayer
	local hangar = workspace:WaitForChild("Hangar")
	hangar.DescendantAdded:Connect(watchPrompt)
	for _, descendant in hangar:GetDescendants() do
		watchPrompt(descendant)
	end

	task.spawn(function()
		while true do
			refreshDisplays(hangar)
			task.wait(DISPLAY_INTERVAL)
		end
	end)

	CollectionService:GetInstanceAddedSignal(GHOST_TAG):Connect(addGhost)
	CollectionService:GetInstanceRemovedSignal(GHOST_TAG):Connect(function(instance: Instance)
		ghosts[instance :: Model] = nil
	end)
	for _, ghost in CollectionService:GetTagged(GHOST_TAG) do
		addGhost(ghost)
	end
	RunService.RenderStepped:Connect(function()
		local t = os.clock()
		-- Ready machines breathe, so a finished one is seen from across the cell.
		local pulse = (math.sin(t * 5) + 1) / 2
		for machine in readyMachines do
			local ring = machine:FindFirstChild("Ring") :: BasePart?
			if ring and machine.Parent then
				ring.Color = AllConfig.Hatch.ReadyColor:Lerp(Color3.new(1, 1, 1), pulse * 0.7)
			end
		end
		for ghost, state in ghosts do
			if ghost.Parent then
				local floatLift, tilt = GhostFloat.Sample(state.motion, workspace:GetServerTimeNow())
				local lift = floatLift
				if state.idle and not state.motors.RightShoulder then
					state.motors = scanMotors(ghost)
					-- The pivot may have been read before the root arrived.
					state.base = ghost:GetPivot() * CFrame.new(0, -(state.lastLift or 0), 0)
					state.route = nil
				end
				if #state.props < ((ghost:GetAttribute("GroundPropCount") :: number?) or 2) and ghost:GetAttribute("type") == "The Cleaner" and t > state.nextPropsScan then
					table.clear(state.props)
					for _, part in ghost:GetDescendants() do
						if part:IsA("BasePart") and (part:GetAttribute("GroundProp") or part.Name == "BroomHandle" or part.Name == "BroomHead") then table.insert(state.props, part) end
					end
					state.nextPropsScan = t + 1
				end
				if not state.route then state.route = GhostRoam.Route(ghost, state.base) end
				local base = state.base
				if state.route then
					base, state.moving = GhostRoam.Sample(state.route, workspace:GetServerTimeNow())
					lift = floatLift
				end
				ghost:PivotTo(base * CFrame.new(0, lift, 0) * tilt)
                -- Safeguard the held broom even at the lowest point of its animated sweep.
                local correction = 0
                for _, part in state.props do
                    if part.Parent then
                        local cf, size = part.CFrame, part.Size
                        local halfHeight = (math.abs(cf.RightVector.Y) * size.X + math.abs(cf.UpVector.Y) * size.Y + math.abs(cf.LookVector.Y) * size.Z) / 2
                        correction = math.max(correction, state.ground + 0.12 - (cf.Y - halfHeight))
                    end
                end
                if correction > 0 then
                    lift += correction
                    ghost:PivotTo(ghost:GetPivot() + Vector3.new(0, correction, 0))
                end
				state.lastLift = lift
				if #state.effects.Motors < ((ghost:GetAttribute("AnimatedEffectCount") :: number?) or 0) and t > state.nextEffectsScan then
					state.effects = GhostPresentation.New(ghost)
					state.nextEffectsScan = t + 1
				end
				GhostPresentation.Step(state.effects, workspace:GetServerTimeNow(), if ghost:GetAttribute("QA") then nil else (ghost:GetPivot().Position - workspace.CurrentCamera.CFrame.Position).Magnitude)
				if ghost:GetAttribute("mutation") == "Cancelled" and math.random() < 0.04 then
					local hidden = math.random() < 0.5
					for _, part in ghost:GetDescendants() do
						if part:IsA("BasePart") and part.Name ~= "HumanoidRootPart" then
							part.LocalTransparencyModifier = if hidden then 0.8 else 0
						end
					end
				end
			end
		end
	end)
	-- Poses go on after the engine's own animation step, which would otherwise put the joints back.
	RunService.PreSimulation:Connect(function()
		local t = os.clock()
		for ghost, state in ghosts do
			if ghost.Parent and state.idle and state.motors.RightShoulder then
				for _, entry in state.motors do entry.motor.Transform = CFrame.identity end
				if state.moving and not KEEP_POSE_WHEN_MOVING[ghost:GetAttribute("type") :: string] then
					local swing = math.sin(t * 4 + state.phase) * 0.25
					set(state.motors, "LeftShoulder", angles(swing, 0, -0.12))
					set(state.motors, "RightShoulder", angles(-swing, 0, 0.12))
					set(state.motors, "Neck", angles(0, math.sin(t * 0.7 + state.phase) * 0.18, 0))
				else
					state.idle(t + state.phase, state.motors)
				end
			end
		end
	end)
end

return HatchController
