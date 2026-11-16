--!strict
-- The unclaimed hold (Server/Rooms/MimicWing, a wing): one real suitcase among look-alikes. All of them are
-- the same model and rarity, with the same glow; the mimics differ in colour, the shell or the
-- trim, and the claim sample on the open plinth by the door shows the real one's colours. Taking the
-- real one is a normal take (two rows rarer than the room). Taking a mimic: it takes you (a faint,
-- the run ends), as The Cleaner would. Decided here, through SuitcaseService's take guard.
local TweenService = game:GetService("TweenService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = (require(ReplicatedStorage.Shared.Config) :: any).MimicHold

local RoomService = require(script.Parent.RoomService)
local Suitcases = require(script.Parent.SuitcaseService)
local Exits = require(script.Parent.ExitService)
local Runs = require(script.Parent.RunService)

local MimicService = {}
local holds: { [Model]: any } = {}
local fainting: { [Player]: boolean } = {}

local ROWS_DEEPER = 2
local SHELLS = {
	Color3.fromRGB(150, 30, 36), Color3.fromRGB(30, 46, 96), Color3.fromRGB(70, 92, 40), Color3.fromRGB(214, 170, 40),
	Color3.fromRGB(96, 40, 120), Color3.fromRGB(30, 110, 110), Color3.fromRGB(226, 222, 210), Color3.fromRGB(28, 28, 30),
	Color3.fromRGB(200, 90, 30),
}

local function distance(a: Color3, b: Color3): number
	return math.abs(a.R - b.R) + math.abs(a.G - b.G) + math.abs(a.B - b.B)
end

-- The shell (the biggest part) and the trim (the parts of the most common other colour).
local function parts(model: Model): (BasePart?, { BasePart })
	local shell: BasePart? = nil
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and d.Material ~= Enum.Material.Neon and d.Transparency < 0.5
			and (not shell or d.Size.Magnitude > shell.Size.Magnitude) then
			shell = d
		end
	end
	local groups: { [string]: { BasePart } } = {}
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and d ~= shell and d.Transparency < 0.5 and d.Material ~= Enum.Material.Neon then
			local key = d.Color:ToHex()
			groups[key] = groups[key] or {}
			table.insert(groups[key], d)
		end
	end
	local trim: { BasePart } = {}
	for _, list in groups do
		if #list > #trim then
			trim = list
		end
	end
	return shell, trim
end

local function pickColor(rng: Random, avoid: Color3): Color3
	for _ = 1, 20 do
		local c = SHELLS[rng:NextInteger(1, #SHELLS)]
		if distance(c, avoid) > 0.6 then
			return c
		end
	end
	return Color3.new(1 - avoid.R, 1 - avoid.G, 1 - avoid.B)
end

-- The look every bag in the room gets: the real one's, which the sample shows.
local function paint(model: Model, shellColor: Color3, trimColor: Color3)
	local shell, trim = parts(model)
	if shell then
		shell.Color = shellColor
	end
	for _, p in trim do
		p.Color = trimColor
	end
end

local function setup(room: Model, index: number, run: any)
	local hold = room:FindFirstChild("Hold") :: Folder
	local slots: { BasePart } = {}
	local sampleSpot: BasePart? = nil
	for _, p in hold:GetChildren() do
		if p:IsA("BasePart") and p.Name == "BagSlot" then
			table.insert(slots, p)
		elseif p:IsA("BasePart") and p:GetAttribute("Sample") then
			sampleSpot = p
		end
	end
	table.sort(slots, function(a, b)
		return (a:GetAttribute("Slot") :: number) < (b:GetAttribute("Slot") :: number)
	end)
	if #slots == 0 or not sampleSpot then
		return
	end
	local rng = Random.new((run.seed + index * 977) % 2147483647)
	local realSlot = rng:NextInteger(1, #slots)
	-- The real bag decides the rarity; every mimic copies its make and rarity.
	local function placeAt(slot: BasePart, rarity: string?): Model
		local cf = slot.CFrame * CFrame.Angles(0, math.rad(slot:GetAttribute("Yaw") :: number), 0) * CFrame.new(0, -slot.Size.Y / 2, 0)
		if rarity then
			return Suitcases.PlaceAt(room, cf, index, run, 0, rarity)
		end
		return Suitcases.PlaceAt(room, cf, index, run, ROWS_DEEPER)
	end
	local real = placeAt(slots[realSlot])
	local rarity = real:GetAttribute("Rarity") :: string
	local shellColor = pickColor(rng, Color3.new(0.5, 0.5, 0.5))
	local trimColor = pickColor(rng, shellColor)
	paint(real, shellColor, trimColor)
	for i, slot in slots do
		if i ~= realSlot then
			local mimic = placeAt(slot, rarity)
			mimic:SetAttribute("Mimic", true)
			-- Half of them get the wrong shell, the other half the wrong trim.
			if i % 2 == 0 then
				paint(mimic, pickColor(rng, shellColor), trimColor)
			else
				paint(mimic, shellColor, pickColor(rng, trimColor))
			end
		end
	end
	-- The claim sample on the plinth: a copy of the real one, nothing to take.
	local sample = real:Clone()
	for _, d in sample:GetDescendants() do
		if d:IsA("ProximityPrompt") or d:IsA("Script") then
			d:Destroy()
		elseif d:IsA("BasePart") then
			d.CanCollide, d.CanQuery, d.CanTouch = false, false, false
		end
	end
	sample:SetAttribute("Rarity", nil)
	sample.Name = "ClaimSample"
	sample:PivotTo(sampleSpot.CFrame * CFrame.new(0, sample:GetExtentsSize().Y / 2 - sampleSpot.Size.Y / 2, 0))
	sample.Parent = hold
end

-- The annex (WingService): the unclaimed baggage hold, with a deadline shared by all visits.
function MimicService.SetupWing(wing: Model, index: number, run: any)
	wing:SetAttribute("MuteSuitcases", true)
	setup(wing, index, run)
	holds[wing] = { Run = run, Index = index }
	wing.Destroying:Connect(function()
		holds[wing] = nil
	end)
end

function MimicService.CanEnterWing(wing: Model): boolean
	local deadline = wing:GetAttribute("EvacuateAt") :: number?
	return wing:GetAttribute("EvacuationExpired") ~= true
		and (deadline == nil or workspace:GetServerTimeNow() < deadline)
end

function MimicService.EnterWing(player: Player, wing: Model): boolean
	if not MimicService.CanEnterWing(wing) then return false end
	local deadline = wing:GetAttribute("EvacuateAt") :: number?
	if not deadline then
		deadline = workspace:GetServerTimeNow() + Config.Seconds
		wing:SetAttribute("EvacuateAt", deadline)
	end
	player:SetAttribute("MimicEvacuateAt", deadline)
	player:SetAttribute("InMimicHold", true)
	return true
end

function MimicService.LeaveWing(player: Player)
	player:SetAttribute("InMimicHold", nil)
	player:SetAttribute("MimicEvacuateAt", nil)
end

function MimicService.Init()
	Runs.OnPlayerLeftRun(function(_run: any, player: Player)
		MimicService.LeaveWing(player)
	end)
	RoomService.OnRoomGenerated(function(room, index, run)
		if room:GetAttribute("Mimic") == true then
			setup(room, index, run)
		end
	end)
	-- A mimic is not a bag: it leaps at whoever reaches for it.
	Suitcases.SetTakeGuard(function(player: Player, model: Model): boolean
		if model:GetAttribute("MimicTriggered") == true then return false end
		local hold = model.Parent
		if hold and hold:IsA("Model") and hold:GetAttribute("Mimic") == true then
			local deadline = hold:GetAttribute("EvacuateAt") :: number?
			if player:GetAttribute("Downed") == true or not deadline or workspace:GetServerTimeNow() >= deadline then
				return false
			end
		end
		if model:GetAttribute("Mimic") ~= true then
			return true
		end
		model:SetAttribute("MimicTriggered", true)
		model:SetAttribute("Mimic", nil)
		local root = model.PrimaryPart
		local character = player.Character
		local head = character and character:FindFirstChild("Head")
		if root and head and head:IsA("BasePart") then
			for _, d in model:GetDescendants() do
				if d:IsA("BasePart") then
					d.Color = d.Color:Lerp(Color3.fromRGB(40, 0, 0), 0.6)
				end
			end
			local lunge = CFrame.lookAt(head.Position + head.CFrame.LookVector * 1.5, head.Position)
			for _, d in model:GetDescendants() do
				if d:IsA("ProximityPrompt") then
					d.Enabled = false
				end
			end
			local value = Instance.new("CFrameValue")
			value.Value = model:GetPivot()
			value.Changed:Connect(function(cf)
				if model.Parent then
					model:PivotTo(cf)
				end
			end)
			TweenService:Create(value, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Value = lunge }):Play()
		end
		task.delay(0.3, function()
			Exits.Faint(player, "taken by a mimic")
		end)
		return false
	end)
end

function MimicService.Start()
	task.spawn(function()
		while true do
			task.wait(Config.Tick)
			local now = workspace:GetServerTimeNow()
			for wing, state in holds do
				local deadline = wing:GetAttribute("EvacuateAt") :: number?
				if deadline and now >= deadline and wing.Parent and not state.Run.ended then
					if wing:GetAttribute("EvacuationExpired") ~= true then
						wing:SetAttribute("EvacuationExpired", true)
					end
					for _, player in Players:GetPlayers() do
						if Runs.GetRun(player) == state.Run and player:GetAttribute("InWing") == state.Index
							and player:GetAttribute("Downed") ~= true and not fainting[player] then
							fainting[player] = true
							task.spawn(function()
								Exits.Faint(player, "did not evacuate the unclaimed hold")
								fainting[player] = nil
							end)
						end
					end
				end
			end
		end
	end)
end

return MimicService
