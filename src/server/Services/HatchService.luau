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
local SellConfig = AllConfig.Sell
local Services = script.Parent
local HangarService = require(Services:WaitForChild("HangarService") :: ModuleScript) :: any
local GhostService = require(Services:WaitForChild("GhostService") :: ModuleScript) :: any
local Feedback = require(Services.Parent:WaitForChild("Util"):WaitForChild("Feedback") :: ModuleScript) :: any

local HATCH_PROMPT = "HatchPrompt"
local SELL_PROMPT = "SellPrompt"
local RELEASE_PROMPT = "ReleasePrompt"

export type Suitcase = {
	rarity: string,
	gate: number,
}

local HatchService = {}

local templates: { [string]: Model } = {}
local releasedCallbacks: { (player: Player, data: any, pad: BasePart?) -> () } = {}
-- A ghost rolled for a Ready machine, waiting for its owner to choose where it goes.
local pendingGhosts: { [BasePart]: any } = {}
local choiceRemote: RemoteEvent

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

-- The Faster Hatching upgrade: the share of the time it takes off, from the player's
-- Upgrade_HatchSpeed level and Config.Shop (no need for ShopService).
local function hatchSpeed(player: Player): number
	for _, product in AllConfig.Shop.Products do
		if product.Id == "HatchSpeed" then
			return math.min(0.9, ((player:GetAttribute("Upgrade_HatchSpeed") :: number?) or 0) * product.PerLevel)
		end
	end
	return 0
end

local function getSeconds(rarity: string, player: Player): number
	-- The tutorial's hatch is quick, whatever the rarity.
	if player:GetAttribute("TutorialStep") == "Hatch" then
		return AllConfig.Tutorial.HatchSeconds
	end
	local seconds = (Config.Seconds[rarity] or Config.Seconds.Common) * (1 - hatchSpeed(player))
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
	local from = handle.Position
	model:Destroy()
	spot:SetAttribute("Suitcase", nil)
	spot:SetAttribute("SuitcaseGate", nil)
	local top = machine:FindFirstChild("Top") :: Attachment
	placeModel(suitcase.rarity, top.WorldCFrame, machine)
	Feedback.Broadcast("HatchStart", { rarity = suitcase.rarity, from = from, machine = machine, owner = player })
	setMachine(machine, "Running", suitcase, now() + getSeconds(suitcase.rarity, player))
	print(`[HatchService] {player.Name} put a {suitcase.rarity} suitcase in {machine.Name}`)
end

local function emptyMachine(machine: BasePart)
	local suitcase = machine:FindFirstChild("Suitcase")
	if suitcase then
		suitcase:Destroy()
	end
	pendingGhosts[machine] = nil
	setMachine(machine, "Empty", nil, nil)
end

local function withRate(data: any): any
	local copy = table.clone(data)
	copy.rate = GhostService.GetRate(data)
	return copy
end

local function finishRelease(player: Player, cell: Model, machine: BasePart, data: any, pad: BasePart)
	emptyMachine(machine)
	HatchService.PlaceGhost(cell, pad, data, player)
	HatchService.RefreshRate(cell)
	print(`[HatchService] {player.Name} released {data.type} ({data.rarity}, {data.era}, {data.mutation}, → {data.destination})`)
	for _, callback in releasedCallbacks do
		callback(player, data, pad)
	end
end

local function onRelease(player: Player, cell: Model, machine: BasePart)
	if machine:GetAttribute("State") ~= "Ready" or not canUse(player, cell, machine) then
		return
	end
	-- Rolled once per suitcase: backing out of the choice below does not give a new roll.
	local data = pendingGhosts[machine]
	if not data then
		local rarity = machine:GetAttribute("Suitcase") :: string
		local gate = (machine:GetAttribute("SuitcaseGate") :: number?) or 1
		data = GhostService.Roll(rarity, gate)
		pendingGhosts[machine] = data
	end
	local pad = freePad(cell)
	if pad then
		finishRelease(player, cell, machine, data :: any, pad)
		return
	end
	-- Every pad is taken: the owner picks who leaves, the new ghost included.
	local offer = { Machine = machine.Name, New = withRate(data), Ghosts = {} }
	for _, other in (cell:FindFirstChild("GhostSlots") :: Instance):GetChildren() do
		local ghost = other:FindFirstChild("Ghost")
		if ghost then
			offer.Ghosts[other.Name] = withRate(GhostService.ReadData(ghost))
		end
	end
	choiceRemote:FireClient(player, offer)
end

-- The answer to the offer: a pad whose ghost leaves, or "New" to let the new one go.
local function onChoice(player: Player, machineName: unknown, choice: unknown)
	local cell = getCell(player)
	if not cell or typeof(machineName) ~= "string" or typeof(choice) ~= "string" then
		return
	end
	local machine = getMachines(cell):FindFirstChild(machineName) :: BasePart?
	local data = machine and pendingGhosts[machine]
	if not machine or not data or machine:GetAttribute("State") ~= "Ready" or not canUse(player, cell, machine) then
		return
	end
	if choice == "New" then
		-- Seen, then let go: it still goes in the registry.
		emptyMachine(machine)
		print(`[HatchService] {player.Name} let the new {data.type} go`)
		for _, callback in releasedCallbacks do
			callback(player, data)
		end
		return
	end
	local pad = (cell:FindFirstChild("GhostSlots") :: Instance):FindFirstChild(choice) :: BasePart?
	local old = pad and pad:FindFirstChild("Ghost")
	if not pad or not old then
		return
	end
	print(`[HatchService] {player.Name} let {old:GetAttribute("type")} go from {pad.Name}`)
	old:Destroy()
	finishRelease(player, cell, machine, data, pad)
end

-- A ghost on a pad, facing the aisle like the cell itself.
-- Selling -----------------------------------------------------------------------------------------
-- Only the cell's owner, close enough; the price is the server's, from Config.Sell.

function HatchService.GetSuitcasePrice(rarity: string): number
	return SellConfig.SuitcasePrices[rarity] or SellConfig.SuitcasePrices.Common
end

function HatchService.GetGhostPrice(data: any): number
	return math.floor(GhostService.GetRate(data) * SellConfig.GhostSecondsOfProduction)
end

local function addSellPrompt(part: BasePart, objectText: string, price: number): ProximityPrompt
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = SELL_PROMPT
	prompt.ActionText = `Sell for {price} Miles`
	prompt.ObjectText = objectText
	prompt.KeyboardKeyCode = SellConfig.KeyCode
	prompt.GamepadKeyCode = Enum.KeyCode.ButtonY
	prompt.HoldDuration = SellConfig.HoldSeconds
	prompt.MaxActivationDistance = 9
	prompt.RequiresLineOfSight = false
	-- Below the other prompt on the same thing, rather than on top of it.
	prompt.UIOffset = Vector2.new(0, 80)
	prompt.Parent = part
	return prompt
end

local function payOut(player: Player, amount: number, what: string, rarity: string, position: Vector3)
	player:SetAttribute("Miles", ((player:GetAttribute("Miles") :: number?) or 0) + amount)
	Feedback.Send(player, "Sold", { what = what, rarity = rarity, amount = amount, position = position })
	print(`[HatchService] {player.Name} sold {what} ({rarity}) for {amount} Miles`)
end

local function onSellSuitcase(player: Player, cell: Model, spot: Attachment, model: Model)
	local handle = model.PrimaryPart
	local rarity = spot:GetAttribute("Suitcase") :: string?
	if not model.Parent or not handle or not rarity or not canUse(player, cell, handle) then
		return
	end
	local position = handle.Position
	model:Destroy()
	spot:SetAttribute("Suitcase", nil)
	spot:SetAttribute("SuitcaseGate", nil)
	payOut(player, HatchService.GetSuitcasePrice(rarity), `a {rarity} suitcase`, rarity, position)
end

local function onSellGhost(player: Player, cell: Model, pad: BasePart, ghost: Model)
	if ghost.Parent ~= pad or not canUse(player, cell, pad) then
		return
	end
	local data = GhostService.ReadData(ghost)
	local position = pad.Position
	ghost:Destroy()
	HatchService.RefreshRate(cell)
	payOut(player, HatchService.GetGhostPrice(data), string.upper(data.type), data.rarity, position)
end

function HatchService.PlaceGhost(cell: Model, pad: BasePart, data: any, owner: Player)
	local stand = pad:FindFirstChild("Stand") :: Attachment
	local aisle = (cell.PrimaryPart :: BasePart).CFrame.LookVector
	local ghost = GhostService.Spawn(data, CFrame.lookAt(stand.WorldPosition, stand.WorldPosition + aisle), pad, owner)
	ghost.Name = "Ghost"
	local root = ghost.PrimaryPart :: BasePart
	local prompt = addSellPrompt(root, `{string.upper(data.type)} ({data.rarity})`, HatchService.GetGhostPrice(data))
	prompt.UIOffset = Vector2.zero
	prompt.MaxActivationDistance = SellConfig.GhostPromptDistance
	prompt.Triggered:Connect(function(who: Player)
		onSellGhost(who, cell, pad, ghost)
	end)
end

-- A ghost came out of a suitcase (for the registry); pad is where it stands, nil if it was let go.
function HatchService.OnGhostReleased(callback: (player: Player, data: any, pad: BasePart?) -> ())
	table.insert(releasedCallbacks, callback)
end

-- A suitcase on one rack spot, with the owner's Hatch prompt.
local function placeOnRack(cell: Model, spot: Attachment, suitcase: Suitcase)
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
	local sell = addSellPrompt(model.PrimaryPart :: BasePart, `{suitcase.rarity} suitcase`, HatchService.GetSuitcasePrice(suitcase.rarity))
	sell.Triggered:Connect(function(who: Player)
		onSellSuitcase(who, cell, spot, model)
	end)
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
				placeOnRack(cell, spot, suitcase)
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
		pendingGhosts[machine :: BasePart] = nil
		setMachine(machine :: BasePart, "Empty", nil, nil)
	end
	for _, pad in (cell:FindFirstChild("GhostSlots") :: Instance):GetChildren() do
		local ghost = pad:FindFirstChild("Ghost")
		if ghost then
			ghost:Destroy()
		end
	end
	cell:SetAttribute("Unclaimed", 0)
	cell:SetAttribute("MilesRate", 0)
end

-- Saving (DataService) ----------------------------------------------------------------------------
-- Plain tables keyed by spot or slot name, so the DataStore can hold them. Times are server time
-- (Unix seconds), so machines keep counting while the player is away.

function HatchService.Export(player: Player): any
	local cell = getCell(player)
	local data = { Rack = {}, Machines = {}, Ghosts = {}, Unclaimed = 0 }
	if not cell then
		return data
	end
	local spots = getSpots(cell)
	if spots then
		for _, spot in spots:GetChildren() do
			local rarity = spot:GetAttribute("Suitcase")
			if rarity then
				data.Rack[spot.Name] = { Rarity = rarity, Gate = spot:GetAttribute("SuitcaseGate") }
			end
		end
	end
	for _, machine in getMachines(cell):GetChildren() do
		local state = machine:GetAttribute("State")
		if state == "Running" or state == "Ready" then
			data.Machines[machine.Name] = {
				Rarity = machine:GetAttribute("Suitcase"),
				Gate = machine:GetAttribute("SuitcaseGate"),
				ReadyAt = machine:GetAttribute("ReadyAt"),
			}
		end
	end
	for _, pad in (cell:FindFirstChild("GhostSlots") :: Instance):GetChildren() do
		local ghost = pad:FindFirstChild("Ghost")
		if ghost then
			local ghostData = GhostService.ReadData(ghost)
			data.Ghosts[pad.Name] = {
				Type = ghostData.type,
				Rarity = ghostData.rarity,
				Era = ghostData.era,
				Mutation = ghostData.mutation,
				Destination = ghostData.destination,
				Gate = ghostData.gate,
				Id = ghostData.id,
				Height = ghostData.height,
				Weight = ghostData.weight,
				Year = ghostData.year,
			}
		end
	end
	data.Unclaimed = (cell:GetAttribute("Unclaimed") :: number?) or 0
	return data
end

-- Puts a saved cell back. Machines whose time ran out while away come back Ready.
function HatchService.Import(player: Player, data: any)
	local cell = getCell(player)
	if not cell or not data then
		return
	end
	clearCell(cell)
	local spots = getSpots(cell)
	for name, entry in data.Rack or {} do
		local spot = spots and spots:FindFirstChild(name) :: Attachment?
		if spot and templates[entry.Rarity] then
			placeOnRack(cell, spot, { rarity = entry.Rarity, gate = entry.Gate or 1 })
		end
	end
	for name, entry in data.Machines or {} do
		local machine = getMachines(cell):FindFirstChild(name) :: BasePart?
		if machine and templates[entry.Rarity] then
			local suitcase = { rarity = entry.Rarity, gate = entry.Gate or 1 }
			placeModel(suitcase.rarity, (machine:FindFirstChild("Top") :: Attachment).WorldCFrame, machine)
			local readyAt = entry.ReadyAt or now()
			setMachine(machine, if now() >= readyAt then "Ready" else "Running", suitcase, readyAt)
		end
	end
	local pads = cell:FindFirstChild("GhostSlots") :: Instance
	for name, entry in data.Ghosts or {} do
		local pad = pads:FindFirstChild(name) :: BasePart?
		if pad then
			HatchService.PlaceGhost(cell, pad, GhostService.FillSpecimen({
				type = entry.Type,
				rarity = entry.Rarity,
				era = entry.Era,
				mutation = entry.Mutation,
				destination = entry.Destination,
				gate = entry.Gate or 1,
				id = entry.Id,
				height = entry.Height,
				weight = entry.Weight,
				year = entry.Year,
			}), player)
		end
	end
	HatchService.RefreshRate(cell)
	cell:SetAttribute("Unclaimed", data.Unclaimed or 0)
end

function HatchService.ClearCell(player: Player)
	local cell = getCell(player)
	if cell then
		clearCell(cell)
	end
end

-- Miles per second of all the ghosts in a cell, kept on the cell for its display.
local function refreshRate(cell: Model)
	local rate = 0
	for _, pad in (cell:FindFirstChild("GhostSlots") :: Instance):GetChildren() do
		local ghost = pad:FindFirstChild("Ghost")
		if ghost then
			rate += GhostService.GetRate(GhostService.ReadData(ghost))
		end
	end
	cell:SetAttribute("MilesRate", rate)
end
HatchService.RefreshRate = refreshRate

-- Stepping on the collector: its owner takes the Miles that piled up.
local function collect(cell: Model, hit: BasePart)
	local character = hit:FindFirstAncestorOfClass("Model")
	local player = character and Players:GetPlayerFromCharacter(character)
	if not player or getCell(player) ~= cell then
		return
	end
	local unclaimed = (cell:GetAttribute("Unclaimed") :: number?) or 0
	local whole = math.floor(unclaimed)
	if whole <= 0 then
		return
	end
	cell:SetAttribute("Unclaimed", unclaimed - whole)
	player:SetAttribute("Miles", ((player:GetAttribute("Miles") :: number?) or 0) + whole)
	Feedback.Broadcast("Collect", { amount = whole, collector = cell:FindFirstChild("Collector"), owner = player })
end

function HatchService.Init()
	local folder = ServerStorage:WaitForChild("Suitcases") :: Folder
	for _, rarity in SuitcaseConfig.Rarities do
		templates[rarity.Name] = folder:WaitForChild(rarity.Name) :: Model
	end
	choiceRemote = (ReplicatedStorage:WaitForChild("Remotes") :: Folder):WaitForChild("GhostChoice") :: RemoteEvent
	choiceRemote.OnServerEvent:Connect(onChoice)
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
		local collector = cell:FindFirstChild("Collector") :: BasePart
		assert(collector, `Hangar: {cell.Name} has no Collector`)
		collector.CanTouch = true
		collector.Touched:Connect(function(hit: BasePart)
			collect(cell, hit)
		end)
		cell:SetAttribute("Unclaimed", 0)
		cell:SetAttribute("MilesRate", 0)
	end
	-- Ghosts make Miles only while their owner is on the server; the pile waits on the collector.
	task.spawn(function()
		local interval: number = AllConfig.Ghosts.ProductionInterval
		while true do
			local seconds = task.wait(interval)
			for index = 1, AllConfig.Runs.MaxRuns do
				local cell = HangarService.GetCell(index) :: Model
				local rate = (cell:GetAttribute("MilesRate") :: number?) or 0
				if rate > 0 and cell:GetAttribute("OwnerUserId") ~= nil then
					cell:SetAttribute("Unclaimed", ((cell:GetAttribute("Unclaimed") :: number?) or 0) + rate * seconds)
				end
			end
		end
	end)
	-- A leaving player's cell is cleared by DataService, once it has been saved.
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
						-- The owner hears of it wherever they are, even deep in a run.
						local owner = Players:GetPlayerByUserId((cell:GetAttribute("OwnerUserId") :: number?) or 0)
						if owner then
							Feedback.Send(owner, "HatchReady", { rarity = rarity })
						end
					end
				end
			end
		end
	end)
end

return HatchService
