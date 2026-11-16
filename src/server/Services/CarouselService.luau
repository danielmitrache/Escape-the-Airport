--!strict
-- The claim carousel's gamble (Server/Rooms/ClaimCarousel; vault revamp-run-uri.md, risk 2).
-- Started from its post, it drops five bags one after another, each a fresh draw from its own rich
-- odds (at least one Epic), but only one rides at a time: the next drop sends it through the flaps. Every drop
-- kills a lamp over the belt and makes the Malaise climb faster in the hall. Taking the bag stops the
-- carousel. After the fifth, if nobody takes it in time, it is swallowed and the hall goes dark.
-- The bags are real suitcases (SuitcaseService.PlaceAt), moved round the loop by the server.
local RunServiceRoblox = game:GetService("RunService")

local RoomService = require(script.Parent.RoomService)
local RunService = require(script.Parent.RunService)
local Suitcases = require(script.Parent.SuitcaseService)
local Feedback = require(script.Parent.Parent.Util.Feedback) :: any
local Carousel = require(script.Parent.Parent.Rooms.ClaimCarousel)

local CarouselService = {}

local DROPS = 5
local FIRST_DROP = 3
local BETWEEN_DROPS = 7
local LAST_CHANCE = 8
local SPEED = 4
local MALAISE_PER_DROP = 0.45
local READY = Color3.fromRGB(111, 237, 164)
local WARN = Color3.fromRGB(244, 188, 77)
local STOP = Color3.fromRGB(230, 81, 70)

local function setText(part: Instance?, text: string, color: Color3)
	local label = part and part:FindFirstChildWhichIsA("TextLabel", true)
	if label then
		label.Text, label.TextColor3 = text, color
	end
end

local Config = require(game:GetService("ReplicatedStorage").Shared.Config) :: any

local function rankOf(name: string): number
	for i, entry in Config.Suitcases.Rarities do
		if entry.Name == name then
			return i
		end
	end
	return 1
end

-- The carousel's own odds, the same for every drop: each bag is a fresh draw, so the next one can be
-- better or worse than the one riding now. That is the gamble: take what you see, or let it go.
local ODDS = {
	{ "Uncommon", 10 },
	{ "Rare", 30 },
	{ "Epic", 35 },
	{ "Legendary", 20 },
	{ "Mythic", 4.97 },
	{ "Secret", 0.03 },
}

-- The five drops, decided when it starts. At least one Epic or better among them, so a carousel is
-- never a let-down; which drop gets it is random too.
local function rollDrops(run: any, index: number): { string }
	local rng = Random.new((run.seed + index * 7919 + 17) % 2147483647)
	local total = 0
	for _, entry in ODDS do
		total += entry[2]
	end
	local rolls: { string } = {}
	local hasEpic = false
	for drop = 1, DROPS do
		local pick = rng:NextNumber() * total
		local name = ODDS[#ODDS][1]
		for _, entry in ODDS do
			pick -= entry[2]
			if pick <= 0 then
				name = entry[1]
				break
			end
		end
		rolls[drop] = name
		hasEpic = hasEpic or rankOf(name) >= rankOf("Epic")
	end
	if not hasEpic then
		rolls[rng:NextInteger(1, DROPS)] = "Epic"
	end
	return rolls
end

local function rarityColor(name: string): Color3
	for _, entry in Config.Suitcases.Rarities do
		if entry.Name == name then
			return entry.Color
		end
	end
	return Color3.new(1, 1, 1)
end

-- A tag floating over the riding bag: which drop it is and how rare.
local function label(bag: Model, text: string, color: Color3)
	local holder = bag.PrimaryPart
	if not holder then
		return
	end
	local gui = Instance.new("BillboardGui")
	gui.Name = "CarouselTag"
	gui.Size = UDim2.fromOffset(220, 40)
	gui.StudsOffset = Vector3.new(0, 2.6, 0)
	gui.AlwaysOnTop = true
	gui.MaxDistance = 60
	local text_ = Instance.new("TextLabel")
	text_.BackgroundTransparency = 1
	text_.Size = UDim2.fromScale(1, 1)
	text_.Font = Enum.Font.GothamBlack
	text_.TextScaled = true
	text_.TextColor3 = color
	text_.TextStrokeTransparency = 0.3
	text_.Text = text
	text_.Parent = gui
	gui.Parent = holder
end

local function canStart(run: any, index: number, player: Player, post: BasePart): boolean
	if run.ended or RunService.GetRun(player) ~= run or RoomService.GetCurrentDoor(run) ~= index then
		return false
	end
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	return root ~= nil and root:IsA("BasePart") and (root.Position - post.Position).Magnitude <= 11
end

local function killLamp(room: Model, i: number)
	local decor = room:FindFirstChild("Decor")
	local lamp = decor and decor:FindFirstChild(`CarouselLamp{i}`)
	if lamp and lamp:IsA("BasePart") then
		lamp.Material = Enum.Material.SmoothPlastic
		lamp.Color = Color3.fromRGB(60, 56, 50)
		local light = lamp:FindFirstChildWhichIsA("Light")
		if light then
			light.Enabled = false
		end
	end
end

local function setup(room: Model, index: number, run: any)
	local geometry = room:FindFirstChild("Geometry") :: Folder
	local post = geometry:FindFirstChild("CarouselPost") :: BasePart
	local screen = geometry:FindFirstChild("CarouselScreen")
	local board = geometry:FindFirstChild("CarouselBoard")
	-- Room space: the floor under the entrance, which is the PrimaryPart at mid-door height.
	local floor = (room.PrimaryPart :: BasePart).CFrame * CFrame.new(0, -(room.PrimaryPart :: BasePart).Size.Y / 2, 0)
	local prompt = Instance.new("ProximityPrompt")
	prompt.ObjectText, prompt.ActionText = "CAROUSEL 4 · 5 rare bags, keep ONE", "Start"
	prompt.HoldDuration, prompt.MaxActivationDistance = 1, 9
	prompt.RequiresLineOfSight = false
	prompt.Parent = post

	prompt.Triggered:Connect(function(player)
		if room:GetAttribute("CarouselStarted") or not canStart(run, index, player, post) then
			return
		end
		room:SetAttribute("CarouselStarted", true)
		for _, p in run.players do
			Feedback.Send(p, "Toast", { text = "CAROUSEL 4: 5 BAGS ARE COMING, MOSTLY RARE · AT LEAST ONE EPIC · IT STOPS AS SOON AS YOU TAKE ONE" })
		end
		prompt.Enabled = false
		setText(screen, "CAROUSEL 4 · RUNNING", WARN)
		setText(board, "BAGGAGE CLAIM 4  ·  BAGS ARRIVING", WARN)

		-- The bags on the belt: the one riding, and any older one still on its way to the flaps.
		type Rider = { Model: Model, S: number, GoneAt: number? }
		local riders: { Rider } = {}
		local current: Model? = nil
		local taken = false
		local total = Carousel.Length()
		-- Distance along the loop to the middle of the flaps on the left straight.
		local flapsAt = Carousel.Half * 2 + math.pi * Carousel.Radius + Carousel.Half
		local function alive(): boolean
			return not run.ended and room.Parent ~= nil
		end
		local function poseAt(model: Model, s: number)
			local at, dir = Carousel.PathAt(s)
			local world = floor * CFrame.lookAt(at, at + dir)
			model:PivotTo(world * CFrame.new(0, model:GetExtentsSize().Y / 2, 0) * CFrame.Angles(0, math.rad(90), 0))
		end
		-- A personal pickup remains for the others. Stop once someone claims a bag,
		-- leaving the belt's remaining models available to every other member.
		local mover = RunServiceRoblox.Heartbeat:Connect(function(dt)
			for i = #riders, 1, -1 do
				local rider = riders[i]
				if ((rider.Model:GetAttribute("TakenCount") :: number?) or 0) > 0 then taken = true end
				if taken then continue end
				if not rider.Model.Parent then
					table.remove(riders, i)
					continue
				end
				rider.S += SPEED * dt
				if rider.GoneAt and rider.S >= rider.GoneAt then
					-- Through the flaps and gone down the line.
					table.remove(riders, i)
					rider.Model:Destroy()
					continue
				end
				poseAt(rider.Model, rider.S)
			end
		end)
		-- A new bag slides down the chute onto the belt, then rides.
		local function dropBag(model: Model)
			local landing = Carousel.Half
			local at, dir = Carousel.PathAt(landing)
			local belt = floor * CFrame.lookAt(at, at + dir)
			local top = belt * CFrame.new(4.2, 5, 0)
			local t0 = os.clock()
			while os.clock() - t0 < 0.6 and model.Parent do
				local a = (os.clock() - t0) / 0.6
				model:PivotTo(top:Lerp(belt, a * a) * CFrame.new(0, model:GetExtentsSize().Y / 2, 0))
				task.wait()
			end
			if model.Parent then
				table.insert(riders, { Model = model, S = landing })
			end
		end

		local rolls = rollDrops(run, index)
		task.wait(FIRST_DROP)
		for drop = 1, DROPS do
			if not alive() or taken then
				break
			end
			-- The bag still riding is sent on to the flaps: it can be grabbed until it gets there.
			for _, rider in riders do
				if not rider.GoneAt then
					rider.GoneAt = rider.S + ((flapsAt - rider.S) % total)
				end
			end
			local at, dir = Carousel.PathAt(Carousel.Half)
			local start = floor * CFrame.lookAt(at, at + dir) * CFrame.new(4.2, 5, 0)
			local placed = Suitcases.PlaceAt(room, start, index, run, 0, rolls[drop])
			current = placed
			local rarity = placed:GetAttribute("Rarity") :: string
			local color = rarityColor(rarity)
			label(placed, `BAG {drop}/{DROPS} · {string.upper(rarity)}`, color)
			task.spawn(dropBag, placed)
			killLamp(room, drop)
			room:SetAttribute("MalaiseMult", 1 + MALAISE_PER_DROP * drop)
			setText(screen, `BAG {drop} / {DROPS}`, if drop < DROPS then WARN else STOP)
			-- Count down on the board: what rides now, and how long before it is pushed out.
			local wait = if drop < DROPS then BETWEEN_DROPS else LAST_CHANCE
			for left = wait, 1, -1 do
				if taken or not alive() then
					break
				end
				local countdown = if drop < DROPS then `NEXT BAG IN {left}` else `LAST ONE · GONE IN {left}`
				setText(board, `BAG {drop}/{DROPS}  ·  {string.upper(rarity)}  ·  {countdown}`, color)
				task.wait(1)
			end
		end
		-- The last one, if nobody took it, goes through the flaps too.
		if not taken and alive() then
			for _, rider in riders do
				rider.GoneAt = rider.GoneAt or rider.S + ((flapsAt - rider.S) % total)
			end
			while #riders > 0 and not taken and alive() do
				task.wait(0.2)
			end
		end
		local bag = current
		mover:Disconnect()
		room:SetAttribute("MalaiseMult", nil)
		if not alive() then
			return
		end
		if taken then
			setText(screen, "CAROUSEL 4 · STOPPED", READY)
			setText(board, "BAGGAGE CLAIM 4  ·  COLLECTED", READY)
		else
			if bag and bag.Parent then
				bag:Destroy()
			end
			setText(screen, "CAROUSEL 4 · JAMMED", STOP)
			setText(board, "BAGGAGE CLAIM 4  ·  LINE JAMMED", STOP)
			-- The jam takes the power with it.
			room:SetAttribute("Dark", true)
		end
	end)
end

function CarouselService.Init()
	RoomService.OnRoomGenerated(function(room, index, run)
		if room:GetAttribute("Carousel") == true then
			-- Found: the odds go back to one in ten (RoomService raised them with every run without it).
			for _, player in run.players do
				player:SetAttribute("CarouselMisses", 0)
			end
			setup(room, index, run)
		end
	end)
end

function CarouselService.Start() end

return CarouselService
