--!strict
-- Hatching, in each player's holding cell. Suitcases brought back through EXIT go on the cell's
-- luggage rack. The owner puts one into a free hatching machine ("Hatch"); the machine runs on
-- server time for as long as the suitcase's rarity says, and when it is done the owner lets the
-- ghost out ("Release") onto a free pad. Everything here belongs to the cell's owner alone.
-- Not yet (M6B): saving, so a player's rack, machines and ghosts go when they leave.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunServiceRoblox = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AllConfig = require(Shared:WaitForChild("Config") :: ModuleScript) :: any
local Config = AllConfig.Hatch
local SuitcaseConfig = AllConfig.Suitcases
local Services = script.Parent
local HangarService = require(Services:WaitForChild("HangarService") :: ModuleScript) :: any
local GhostService = require(Services:WaitForChild("GhostService") :: ModuleScript) :: any

local HATCH_PROMPT = "HatchPrompt"
local RELEASE_PROMPT = "ReleasePrompt"

export type Suitcase = {
	rarity: string,
	gate: number,
}

local HatchService = {}

local templates: { [string]: Model } = {}

local function getAliveRoot(player: Player): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not humanoid or humanoid.Health <= 0 or not root then
		return nil
	end
	return root
end

local function getCell(player: Player): Model?
	local index = player:GetAttribute("CellIndex") :: number?
	return index and HangarService.GetCell(index)
end

-- Only the cell's owner, close enough.
local function canUse(player: Player, cell: Model, part: BasePart): boolean
	local root = getAliveRoot(player)
	return root ~= nil
		and getCell(player) == cell
		and (root.Position - part.Position).Magnitude <= Config.MaxDistance
end

local function getRarityColor(name: string): (Color3, number)
	for _, rarity in SuitcaseConfig.Rarities do
		if rarity.Name == name then
			return rarity.Color, rarity.Glow
		end
	end
	return Color3.new(1, 1, 1), 0
end

local function now(): number
	return workspace:GetServerTimeNow()
end

local function getSeconds(rarity: string): number
	local seconds = Config.Seconds[rarity] or Config.Seconds.Common
	return if RunServiceRoblox:IsStudio() then seconds / Config.StudioTimeScale else seconds
end

local function placeModel(rarity: string, cframe: CFrame, parent: Instance): Model
	local model = templates[rarity]:Clone()
	model:PivotTo(cframe * CFrame.new(0, model:GetExtentsSize().Y / 2, 0))
	local color, glow = getRarityColor(rarity)
	if glow > 0 then
		local light = Instance.new("PointLight")
		light.Name = "Glow"
		light.Color = color
		light.Range = glow
		light.Brightness = SuitcaseConfig.GlowBrightness
		light.Parent = model.PrimaryPart
	end
	model.Name = "Suitcase"
	model.Parent = parent
	return model
end

local function getSpots(cell: Model): Instance?
	local rack = cell:FindFirstChild("LuggageRack")
	return rack and rack:FindFirstChild("SpotHolder")
end

local function getMachines(cell: Model): Instance
	return cell:FindFirstChild("HatchSlots") :: Instance
end

local function setRing(machine: BasePart, color: Color3)
	local ring = machine:FindFirstChild("Ring") :: BasePart?
	if ring then
		ring.Color = color
	end
end

local function setMachine(machine: BasePart, state: string, suitcase: Suitcase?, readyAt: number?)
	machine:SetAttribute("State", state)
	machine:SetAttribute("Suitcase", suitcase and suitcase.rarity)
	machine:SetAttribute("SuitcaseGate", suitcase and suitcase.gate)
	machine:SetAttribute("ReadyAt", readyAt)
	setRing(
		machine,
		if state == "Running" then Config.RunningColor elseif state == "Ready" then Config.ReadyColor else Config.IdleColor
	)
	local prompt = machine:FindFirstChild(RELEASE_PROMPT) :: ProximityPrompt?
	if prompt then
		prompt.Enabled = state == "Ready"
		prompt.ObjectText = if suitcase then `{suitcase.rarity} suitcase` else ""
	end
end

local function freeMachine(cell: Model): BasePart?
	local machines = getMachines(cell)
	for k = 1, #machines:GetChildren() do
		local machine = machines:FindFirstChild(`Slot_{k}`) :: BasePart?
		if machine and (machine:GetAttribute("State") or "Empty") == "Empty" then
			return machine
		end
	end
	return nil
end

local function freePad(cell: Model): BasePart?
	local pads = cell:FindFirstChild("GhostSlots") :: Instance
	for k = 1, #pads:GetChildren() do
		local pad = pads:FindFirstChild(`Slot_{k}`) :: BasePart?
		if pad and not pad:FindFirstChild("Ghost") then
			return pad
		end
	end
	return nil
end

local function onHatch(player: Player, cell: Model, spot: Attachment, model: Model)
	local handle = model.PrimaryPart
	if not model.Parent or not handle or not canUse(player, cell, handle) then
		return
	end
	local machine = freeMachine(cell)
	if not machine then
		return
	end
	local suitcase: Suitcase = {
		rarity = spot:GetAttribute("Suitcase") :: string,
		gate = spot:GetAttribute("SuitcaseGate") :: number,
	}
	model:Destroy()
	spot:SetAttribute("Suitcase", nil)
	spot:SetAttribute("SuitcaseGate", nil)
	local top = machine:FindFirstChild("Top") :: Attachment
	placeModel(suitcase.rarity, top.WorldCFrame, machine)
	setMachine(machine, "Running", suitcase, now() + getSeconds(suitcase.rarity))
	print(`[HatchService] {player.Name} put a {suitcase.rarity} suitcase in {machine.Name}`)
end

local function onRelease(player: Player, cell: Model, machine: BasePart)
	if machine:GetAttribute("State") ~= "Ready" or not canUse(player, cell, machine) then
		return
	end
	local pad = freePad(cell)
	if not pad then
		return
	end
	local rarity = machine:GetAttribute("Suitcase") :: string
	local gate = (machine:GetAttribute("SuitcaseGate") :: number?) or 1
	local suitcase = machine:FindFirstChild("Suitcase")
	if suitcase then
		suitcase:Destroy()
	end
	setMachine(machine, "Empty", nil, nil)
	local data = GhostService.Roll(rarity, gate)
	local stand = pad:FindFirstChild("Stand") :: Attachment
	-- Facing the aisle, like the cell itself.
	local facing = CFrame.lookAt(stand.WorldPosition, stand.WorldPosition + (cell.PrimaryPart :: BasePart).CFrame.LookVector)
	local ghost = GhostService.Spawn(data, facing, pad, player)
	ghost.Name = "Ghost"
	print(`[HatchService] {player.Name} released {data.type} ({data.rarity}, {data.era}, {data.mutation}, → {data.destination})`)
end

-- Suitcases brought back go on the rack's free spots; returns how many found a place.
function HatchService.Deliver(player: Player, suitcases: { Suitcase }): number
	local cell = getCell(player)
	local spots = cell and getSpots(cell)
	if not cell or not spots then
		return 0
	end
	local delivered = 0
	for _, suitcase in suitcases do
		for k = 1, #spots:GetChildren() do
			local spot = spots:FindFirstChild(`Spot_{k}`) :: Attachment?
			if spot and spot:GetAttribute("Suitcase") == nil then
				spot:SetAttribute("Suitcase", suitcase.rarity)
				spot:SetAttribute("SuitcaseGate", suitcase.gate)
				local model = placeModel(suitcase.rarity, spot.WorldCFrame, cell:FindFirstChild("LuggageRack") :: Instance)
				model:SetAttribute("Spot", spot.Name)
				local prompt = Instance.new("ProximityPrompt")
				prompt.Name = HATCH_PROMPT
				prompt.ActionText = "Hatch"
				prompt.ObjectText = `{suitcase.rarity} suitcase`
				prompt.HoldDuration = 0.5
				prompt.MaxActivationDistance = 9
				prompt.RequiresLineOfSight = false
				prompt.Parent = model.PrimaryPart
				prompt.Triggered:Connect(function(who: Player)
					onHatch(who, cell, spot, model)
				end)
				delivered += 1
				break
			end
		end
	end
	return delivered
end

local function clearCell(cell: Model)
	local spots = getSpots(cell)
	if spots then
		for _, spot in spots:GetChildren() do
			spot:SetAttribute("Suitcase", nil)
			spot:SetAttribute("SuitcaseGate", nil)
		end
	end
	local rack = cell:FindFirstChild("LuggageRack")
	if rack then
		for _, child in rack:GetChildren() do
			if child.Name == "Suitcase" then
				child:Destroy()
			end
		end
	end
	for _, machine in getMachines(cell):GetChildren() do
		local suitcase = machine:FindFirstChild("Suitcase")
		if suitcase then
			suitcase:Destroy()
		end
		setMachine(machine :: BasePart, "Empty", nil, nil)
	end
	for _, pad in (cell:FindFirstChild("GhostSlots") :: Instance):GetChildren() do
		local ghost = pad:FindFirstChild("Ghost")
		if ghost then
			ghost:Destroy()
		end
	end
end

function HatchService.Init()
	local folder = ServerStorage:WaitForChild("Suitcases") :: Folder
	for _, rarity in SuitcaseConfig.Rarities do
		templates[rarity.Name] = folder:WaitForChild(rarity.Name) :: Model
	end
end

function HatchService.Start()
	-- The cells exist once HangarService has run its Init.
	for index = 1, AllConfig.Runs.MaxRuns do
		local cell = HangarService.GetCell(index) :: Model
		assert(getSpots(cell), `Hangar: Cell_{index} has no LuggageRack/SpotHolder`)
		for _, machine in getMachines(cell):GetChildren() do
			local part = machine :: BasePart
			assert(part:FindFirstChild("Top"), `Hangar: {cell.Name}/{part.Name} has no Top`)
			local prompt = Instance.new("ProximityPrompt")
			prompt.Name = RELEASE_PROMPT
			prompt.ActionText = "Release"
			prompt.HoldDuration = 0.5
			prompt.MaxActivationDistance = 9
			prompt.RequiresLineOfSight = false
			prompt.Parent = part
			prompt.Triggered:Connect(function(player: Player)
				onRelease(player, cell, part)
			end)
			setMachine(part, "Empty", nil, nil)
		end
	end
	Players.PlayerRemoving:Connect(function(player: Player)
		local cell = getCell(player)
		if cell then
			clearCell(cell)
		end
	end)
	task.spawn(function()
		while true do
			task.wait(Config.CheckInterval)
			local time = now()
			for index = 1, AllConfig.Runs.MaxRuns do
				local cell = HangarService.GetCell(index) :: Model
				for _, machine in getMachines(cell):GetChildren() do
					local readyAt = machine:GetAttribute("ReadyAt") :: number?
					if machine:GetAttribute("State") == "Running" and readyAt and time >= readyAt then
						local rarity = machine:GetAttribute("Suitcase") :: string
						local gate = machine:GetAttribute("SuitcaseGate") :: number
						setMachine(machine :: BasePart, "Ready", { rarity = rarity, gate = gate }, readyAt)
					end
				end
			end
		end
	end)
end

return HatchService
