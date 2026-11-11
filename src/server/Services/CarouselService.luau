--!strict
-- The claim carousel's gamble (Server/Rooms/ClaimCarousel; vault revamp-run-uri.md, risk 2).
-- Started from its post, it drops bags one after another, each one row deeper in the rarity table
-- than the last, but only one rides at a time: the next drop sends it through the flaps. Every drop
-- kills a lamp over the belt and makes the Malaise climb faster in the hall. Taking the bag stops the
-- carousel. After the fifth, if nobody takes it in time, it is swallowed and the hall goes dark.
-- The bags are real suitcases (SuitcaseService.PlaceAt), moved round the loop by the server.
local RunServiceRoblox = game:GetService("RunService")

local RoomService = require(script.Parent.RoomService)
local RunService = require(script.Parent.RunService)
local Suitcases = require(script.Parent.SuitcaseService)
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
	prompt.ObjectText, prompt.ActionText = "CAROUSEL 4", "Start the carousel"
	prompt.HoldDuration, prompt.MaxActivationDistance = 1, 9
	prompt.RequiresLineOfSight = false
	prompt.Parent = post

	prompt.Triggered:Connect(function(player)
		if room:GetAttribute("CarouselStarted") or not canStart(run, index, player, post) then
			return
		end
		room:SetAttribute("CarouselStarted", true)
		prompt.Enabled = false
		setText(screen, "CAROUSEL 4 · RUNNING", WARN)
		setText(board, "BAGGAGE CLAIM 4  ·  BAGS ARRIVING", WARN)

		local bag: Model? = nil
		local s = 0
		local taken = false
		local function alive(): boolean
			return not run.ended and room.Parent ~= nil
		end
		-- Moves the riding bag round the loop until it is taken or replaced.
		local mover = RunServiceRoblox.Heartbeat:Connect(function(dt)
			local current = bag
			if not current then
				return
			end
			if not current.Parent then
				-- Taken (SuitcaseService destroys the model as it goes on the player's back).
				bag = nil
				taken = true
				return
			end
			s += SPEED * dt
			local at, dir = Carousel.PathAt(s)
			local world = floor * CFrame.lookAt(at, at + dir)
			current:PivotTo(world * CFrame.new(0, current:GetExtentsSize().Y / 2, 0) * CFrame.Angles(0, math.rad(90), 0))
		end)

		task.wait(FIRST_DROP)
		for drop = 1, DROPS do
			if not alive() or taken then
				break
			end
			if bag and bag.Parent then
				-- Through the flaps: whatever was riding is gone.
				bag:Destroy()
			end
			s = Carousel.Half
			local at, dir = Carousel.PathAt(s)
			bag = Suitcases.PlaceAt(room, floor * CFrame.lookAt(at, at + dir), index, run, drop - 1)
			killLamp(room, drop)
			room:SetAttribute("MalaiseMult", 1 + MALAISE_PER_DROP * drop)
			setText(screen, `BAG {drop} / {DROPS}`, if drop < DROPS then WARN else STOP)
			task.wait(if drop < DROPS then BETWEEN_DROPS else LAST_CHANCE)
		end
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
			setup(room, index, run)
		end
	end)
end

function CarouselService.Start() end

return CarouselService
