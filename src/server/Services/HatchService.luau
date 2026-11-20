--!strict
-- Hatching, in each player's holding cell. Suitcases brought back through EXIT go on the cell's
-- luggage rack. The owner puts one into a free hatching machine ("Hatch"); the machine runs on
-- server time for as long as the suitcase's rarity says, and when it is done the owner lets the
-- ghost out ("Release") into the cell, or inventory when full. The inventory chooses active ghosts.
-- Suitcases that do not fit on the rack wait as the player's overflow until the RACK FULL window
-- (Remotes/RackChoice) has them sell enough, old or new; they are saved with the cell meanwhile.
-- Ghosts are sold only at the GHOST BUYER counter (GhostBuyerService calls SellGhostOnPad).

local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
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
local Economy = require(Shared:WaitForChild("Economy") :: ModuleScript) :: any
local Perks = require(Shared:WaitForChild("Perks") :: ModuleScript) :: any
local PerkEvents = require(Services.Parent:WaitForChild("Util"):WaitForChild("PerkEvents") :: ModuleScript) :: any
local CellLayout = require(Services.Parent.Util.CellLayout)

local HATCH_PROMPT = "HatchPrompt"
local SELL_PROMPT = "SellPrompt"
local RELEASE_PROMPT = "ReleasePrompt"

export type Suitcase = {
	rarity: string,
	gate: number,
}

local HatchService = {}

local templates: { [string]: Model } = {}
local releasedCallbacks: { (player: Player, data: any, pad: BasePart?, machine: BasePart?, source: string?) -> () } = {}
local finishRequested: ((Player, BasePart) -> ())? = nil
-- The player's droughts of rare things, from their profile (DataService), for the roll.
local pitySource: ((Player) -> any?)? = nil
-- A ghost rolled once for a Ready machine; failed avatar requests keep the same roll.
local pendingGhosts: { [BasePart]: any } = {}
local inventoryRemote: RemoteEvent
local storedGhosts: { [Player]: { [string]: any } } = {}
local ghostBusy: { [Player]: boolean } = {}
local rackRemote: RemoteEvent? = nil
-- Suitcases brought back that did not fit on the rack, per player, in the order they came.
local overflow: { [Player]: { Suitcase } } = {}
local settleRack: (player: Player) -> ()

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

local function getSeconds(rarity: string, player: Player): number
	-- The tutorial's hatch is quick, whatever the rarity.
	if player:GetAttribute("TutorialStep") == "Hatch" then
		return AllConfig.Tutorial.HatchSeconds
	end
	local seconds = (Config.Seconds[rarity] or Config.Seconds.Common) * Perks.Get(player, "HatchMult")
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
	local finish = machine:FindFirstChild("FinishHatchPrompt") :: ProximityPrompt?
	if finish then
		finish.Enabled = state == "Running"
		finish.ObjectText = if suitcase then `{suitcase.rarity} suitcase` else ""
	end
	local cell = machine.Parent and machine.Parent.Parent
	if cell and cell:IsA("Model") then CellLayout.Refresh(cell) end
end

-- The cell's owner, while there is one.
local function getOwner(cell: Model): Player?
	local userId = cell:GetAttribute("OwnerUserId") :: number?
	return if userId then Players:GetPlayerByUserId(userId) else nil
end

-- How many pads, machines and rack spots of a cell are open: the base, plus what the owner's
-- passes add, no more than the cell was built with (the rest show as locked).
local function capacity(cell: Model): (number, number, number)
	local owner = getOwner(cell)
	local pads, machines, spots = AllConfig.Cell.Pads, AllConfig.Cell.Machines, AllConfig.Cell.RackSpots
	if owner then
		pads, machines, spots = Perks.CellCapacity(owner)
	end
	local rack = getSpots(cell)
	return math.min(pads, #(cell:FindFirstChild("GhostSlots") :: Instance):GetChildren()),
		math.min(machines, #getMachines(cell):GetChildren()),
		math.min(spots, if rack then #rack:GetChildren() else 0)
end

local function freeMachine(cell: Model): BasePart?
	local machines = getMachines(cell)
	local _, open = capacity(cell)
	for k = 1, open do
		local machine = machines:FindFirstChild(`Slot_{k}`) :: BasePart?
		if machine and (machine:GetAttribute("State") or "Empty") == "Empty" then
			return machine
		end
	end
	return nil
end

local function freePad(cell: Model): BasePart?
	local pads = cell:FindFirstChild("GhostSlots") :: Instance
	local open = capacity(cell)
	for k = 1, open do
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
	settleRack(player)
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
	HatchService.PlaceGhost(cell, pad, data, player)
	emptyMachine(machine)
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
		data = GhostService.Roll(rarity, gate, if pitySource then pitySource(player) else nil)
		pendingGhosts[machine] = data
	end
	local pad = freePad(cell)
	if pad then
		finishRelease(player, cell, machine, data :: any, pad)
		return
	end
	storedGhosts[player] = storedGhosts[player] or {}
	storedGhosts[player][HttpService:GenerateGUID(false)] = data
	emptyMachine(machine)
	HatchService.RefreshRate(cell)
	for _, callback in releasedCallbacks do
		callback(player, data, nil, machine)
	end
end

-- Avatar creation yields, so serialize all changes to a player's ghosts.
local function changeGhosts(player: Player, operation: () -> ())
	if ghostBusy[player] or player:GetAttribute("DataLoaded") ~= true or player:GetAttribute("RunId") ~= nil then return end
	ghostBusy[player] = true
	local ok, message = pcall(operation)
	ghostBusy[player] = nil
	if not ok then warn(`[HatchService] Ghost change failed: {message}`) end
end

-- Build every replacement first, then commit. Retained winners keep their pad and model.
local function equipBest(player: Player, cell: Model, stored: {[string]: any}): number
	local pads = cell:FindFirstChild("GhostSlots") :: Instance
	local items, keptPads, winners = {}, {}, {}
	local open = capacity(cell)
	for _, pad in pads:GetChildren() do
		local ghost = pad:FindFirstChild("Ghost")
		if ghost then table.insert(items, {Key = pad.Name, Pad = pad, Model = ghost, Data = GhostService.ReadData(ghost)}) end
	end
	for key, data in stored do table.insert(items, {Key = key, Data = data}) end
	table.sort(items, function(a, b)
		local ar, br = GhostService.GetRate(a.Data), GhostService.GetRate(b.Data)
		if ar ~= br then return ar > br end
		if (a.Model ~= nil) ~= (b.Model ~= nil) then return a.Model ~= nil end
		return a.Key < b.Key
	end)
	for i = 1, math.min(open, #items) do
		local item = items[i]
		winners[item] = true
		local index = item.Pad and tonumber(string.match(item.Pad.Name, "^Slot_(%d+)$"))
		if index and index <= open then keptPads[item.Pad], item.Retained = true, true end
	end
	local staging = Instance.new("Folder")
	local replacements = {}
	local ok, message = pcall(function()
		local nextPad = 1
		for i = 1, math.min(open, #items) do
			local item = items[i]
			if not (item.Pad and keptPads[item.Pad]) then
				while nextPad <= open and keptPads[pads:FindFirstChild(`Slot_{nextPad}`)] do nextPad += 1 end
				local pad = pads:FindFirstChild(`Slot_{nextPad}`) :: BasePart
				assert(pad, "Missing ghost space")
				local stand = pad:FindFirstChild("Stand") :: Attachment
				local aisle = (cell.PrimaryPart :: BasePart).CFrame.LookVector
				local ghost = GhostService.Spawn(item.Data, CFrame.lookAt(stand.WorldPosition, stand.WorldPosition + aisle), staging, player)
				ghost.Name = "Ghost"
				table.insert(replacements, {Model = ghost, Pad = pad})
				keptPads[pad], nextPad = true, nextPad + 1
			end
		end
	end)
	if not ok then staging:Destroy() error(tostring(message)) end
	if cell:GetAttribute("OwnerUserId") ~= player.UserId or player.Parent ~= Players then staging:Destroy() return 0 end
	for _, item in items do
		if item.Model and not winners[item] then
			stored[HttpService:GenerateGUID(false)] = item.Data
			item.Model:Destroy()
		elseif winners[item] then
			if not item.Model then stored[item.Key] = nil
			elseif not item.Retained then item.Model:Destroy() end
		end
	end
	for _, replacement in replacements do replacement.Model.Parent = replacement.Pad end
	staging:Destroy()
	return #replacements
end

local lastEquipBest: {[Player]: number} = setmetatable({}, {__mode = "k"}) :: any
-- Runs the production selection/commit against a disposable cell and separate storage.
function HatchService.DebugTestEquipBest(player: Player): any
	assert(RunServiceRoblox:IsStudio(), "Studio only")
	local cell = Instance.new("Model")
	cell:SetAttribute("OwnerUserId", player.UserId)
	local floor = Instance.new("Part")
	floor.Anchored, floor.Parent, cell.PrimaryPart = true, cell, floor
	local slots = Instance.new("Folder")
	slots.Name, slots.Parent = "GhostSlots", cell
	local machines = Instance.new("Folder")
	machines.Name, machines.Parent = "HatchSlots", cell
	local stored, original = {}, {}
	local function data(id: string, rarity: string): any
		local d = {id = id, type = AllConfig.Ghosts.Types[rarity][1].Name, rarity = rarity, mutation = "None", era = "Modern", destination = "TOKYO", gate = 1, height = 180, weight = 75, year = 2020}
		original[id] = true
		return d
	end
	local ok, report = pcall(function()
		-- Capacity is capped by the three pads regardless of the player's purchased upgrades.
		for i = 1, 3 do
			local pad = Instance.new("Part")
			pad.Name, pad.Anchored, pad.Parent = `Slot_{i}`, true, slots
			local stand = Instance.new("Attachment")
			stand.Name, stand.Parent = "Stand", pad
			local m = GhostService.Spawn(data(`active{i}`, "Common"), CFrame.new(), pad, nil)
			m.Name = "Ghost"
		end
		stored.best, stored.second, stored.third = data("best", "Secret"), data("second", "Mythic"), data("third", "Legendary")
		stored.low = data("low", "Common")
		assert(equipBest(player, cell, stored) == 3, "Did not replace weakest ghosts")
		local seen, income = {}, 0
		for _, pad in slots:GetChildren() do
			local ghost = pad:FindFirstChild("Ghost") :: Model
			local d = GhostService.ReadData(ghost)
			assert(d.id == "best" or d.id == "second" or d.id == "third", "Wrong income order")
			assert(not seen[d.id], "Duplicated active ghost")
			seen[d.id] = true
			income += GhostService.GetRate(d)
		end
		for _, d in stored do assert(not seen[d.id], "Ghost exists in both storage and space") seen[d.id] = true end
		for id in original do assert(seen[id], "Lost ghost " .. id) end
		assert(equipBest(player, cell, stored) == 0, "Repeated equip rebuilt optimal ghosts")
		-- Equal income keeps existing active ghosts instead of shuffling them on every click.
		for key in stored do stored[key] = nil end
		stored.tie = data("tie", "Legendary")
		assert(equipBest(player, cell, stored) == 0 and stored.tie, "Unstable equal-rate selection")
		return {Capacity = 3, Preserved = 7, Income = income, RepeatedChanges = 0, TiesStable = true}
	end)
	cell:Destroy()
	assert(ok, tostring(report))
	return report
end

local function onInventory(player: Player, action: unknown, key: unknown, target: unknown)
	if typeof(action) ~= "string" or typeof(key) ~= "string" then return end
	if action == "EquipBest" then
		local t = os.clock()
		if t - (lastEquipBest[player] or -math.huge) < 0.75 then return end
		lastEquipBest[player] = t
	end
	changeGhosts(player, function()
		local cell = getCell(player)
		if not cell then return end
		local pads = cell:FindFirstChild("GhostSlots") :: Instance
		storedGhosts[player] = storedGhosts[player] or {}
		local stored = storedGhosts[player]
		if action == "EquipBest" then
			equipBest(player, cell, stored)
		elseif action == "Store" then
			local pad = pads:FindFirstChild(key)
			local ghost = pad and pad:FindFirstChild("Ghost")
			if not ghost then return end
			stored[HttpService:GenerateGUID(false)] = GhostService.ReadData(ghost)
			ghost:Destroy()
		elseif action == "Equip" then
			local data = stored[key]
			if not data then return end
			local pad = freePad(cell)
			if not pad and typeof(target) == "string" then
				local index = tonumber(string.match(target, "^Slot_(%d+)$"))
				if index and index <= capacity(cell) then pad = pads:FindFirstChild(target) :: BasePart? end
			end
			if not pad then return end
			local old = pad:FindFirstChild("Ghost")
			HatchService.PlaceGhost(cell, pad, data, player)
			stored[key] = nil
			if old then
				stored[HttpService:GenerateGUID(false)] = GhostService.ReadData(old)
				old:Destroy()
			end
		else
			return
		end
		HatchService.RefreshRate(cell)
	end)
end

-- A ghost on a pad, facing the aisle like the cell itself.
-- Selling -----------------------------------------------------------------------------------------
-- Only the cell's owner, close enough; the price is the server's, from Config.Sell.

function HatchService.GetSuitcasePrice(rarity: string): number
	return Economy.SuitcasePrice(rarity)
end

function HatchService.GetGhostPrice(data: any): number
	return Economy.GhostPrice(data)
end

local function addSellPrompt(part: BasePart, objectText: string, price: number): ProximityPrompt
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = SELL_PROMPT
	prompt.ActionText = `Sell for ${price}`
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

local function payOut(player: Player, amount: number, what: string, rarity: string, position: Vector3?)
	player:SetAttribute("Miles", ((player:GetAttribute("Miles") :: number?) or 0) + amount)
	Feedback.Send(player, "Sold", { what = what, rarity = rarity, amount = amount, position = position })
	print(`[HatchService] {player.Name} sold {what} ({rarity}) for {amount} Miles`)
end

-- During the tutorial its suitcase is there to be hatched, not sold.
local function inTutorial(player: Player): boolean
	local step = player:GetAttribute("TutorialStep")
	return step ~= nil and step ~= "Done"
end

local function onSellSuitcase(player: Player, cell: Model, spot: Attachment, model: Model)
	local handle = model.PrimaryPart
	local rarity = spot:GetAttribute("Suitcase") :: string?
	if not model.Parent or not handle or not rarity or not canUse(player, cell, handle) or inTutorial(player) then
		return
	end
	local position = handle.Position
	model:Destroy()
	spot:SetAttribute("Suitcase", nil)
	spot:SetAttribute("SuitcaseGate", nil)
	payOut(player, HatchService.GetSuitcasePrice(rarity), `a {rarity} suitcase`, rarity, position)
	settleRack(player)
end

-- The GHOST BUYER: the ghost on one of the player's own pads, by the pad's name. The caller has
-- already checked the player is at the counter. Returns whether it sold.
function HatchService.SellGhostOnPad(player: Player, padName: string, position: Vector3?): boolean
	if ghostBusy[player] or player:GetAttribute("DataLoaded") ~= true then return false end
	local cell = getCell(player)
	local stored = storedGhosts[player]
	local reserved = stored and stored[padName]
	if cell and reserved then
		stored[padName] = nil
		HatchService.RefreshRate(cell)
		payOut(player, HatchService.GetGhostPrice(reserved), string.upper(reserved.type), reserved.rarity, position)
		return true
	end
	local pads = cell and cell:FindFirstChild("GhostSlots")
	local pad = pads and pads:FindFirstChild(padName)
	local ghost = pad and pad:FindFirstChild("Ghost")
	if not cell or not pad or not pad:IsA("BasePart") or not ghost then
		return false
	end
	local data = GhostService.ReadData(ghost)
	ghost:Destroy()
	HatchService.RefreshRate(cell)
	payOut(player, HatchService.GetGhostPrice(data), string.upper(data.type), data.rarity, position)
	return true
end

function HatchService.PlaceGhost(cell: Model, pad: BasePart, data: any, owner: Player)
	local stand = pad:FindFirstChild("Stand") :: Attachment
	local aisle = (cell.PrimaryPart :: BasePart).CFrame.LookVector
	local ghost = GhostService.Spawn(data, CFrame.lookAt(stand.WorldPosition, stand.WorldPosition + aisle), pad, owner)
	-- Avatar creation can finish after the owner left and their cell was reassigned.
	if owner.Parent ~= Players or cell:GetAttribute("OwnerUserId") ~= owner.UserId then
		ghost:Destroy()
		error("Ghost owner left while creating avatar")
	end
	ghost.Name = "Ghost"
end

-- Where a player's droughts of rare destinations and mutations are kept (DataService's profiles).
function HatchService.SetPitySource(source: (Player) -> any?)
	pitySource = source
end

-- A ghost came out of a suitcase (for the registry); pad is where it stands, nil if it went to
-- storage (then machine is the one it came out of, when there was one).
function HatchService.OnGhostReleased(callback: (player: Player, data: any, pad: BasePart?, machine: BasePart?, source: string?) -> ())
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
	-- No SELL while the owner is in the tutorial (skipping it brings the prompt back).
	local owner = getOwner(cell)
	if owner then
		sell.Enabled = not inTutorial(owner)
		local watch = owner:GetAttributeChangedSignal("TutorialStep"):Connect(function()
			sell.Enabled = not inTutorial(owner)
		end)
		model.Destroying:Connect(function() watch:Disconnect() end)
	end
end

local function freeSpot(cell: Model): Attachment?
	local spots = getSpots(cell)
	if not spots then
		return nil
	end
	local _, _, open = capacity(cell)
	for k = 1, open do
		local spot = spots:FindFirstChild(`Spot_{k}`) :: Attachment?
		if spot and spot:GetAttribute("Suitcase") == nil then
			return spot
		end
	end
	return nil
end

-- The RACK FULL window's view: every suitcase, on the rack and waiting, with its price, and how
-- many the rack holds. nil closes the window.
local function rackOffer(player: Player, cell: Model): any
	local waiting = overflow[player]
	if not waiting or #waiting == 0 then
		return nil
	end
	local spots = getSpots(cell) :: Instance
	local _, _, open = capacity(cell)
	local offer = { Capacity = open, Rack = {}, New = {} }
	for k = 1, #spots:GetChildren() do
		local spot = spots:FindFirstChild(`Spot_{k}`)
		local rarity = spot and spot:GetAttribute("Suitcase") :: string?
		if spot and rarity then
			table.insert(offer.Rack, {
				Key = spot.Name,
				Rarity = rarity,
				Gate = spot:GetAttribute("SuitcaseGate"),
				Price = HatchService.GetSuitcasePrice(rarity),
			})
		end
	end
	for k, suitcase in waiting do
		table.insert(offer.New, {
			Key = `New_{k}`,
			Rarity = suitcase.rarity,
			Gate = suitcase.gate,
			Price = HatchService.GetSuitcasePrice(suitcase.rarity),
		})
	end
	return offer
end

local function sendRack(player: Player, cell: Model)
	if rackRemote and player.Parent then
		rackRemote:FireClient(player, rackOffer(player, cell))
	end
end

-- Waiting suitcases take any free spot; whatever is still waiting is shown to the player again.
settleRack = function(player: Player)
	local cell = getCell(player)
	local waiting = overflow[player]
	if not cell or not waiting then
		return
	end
	while #waiting > 0 do
		local spot = freeSpot(cell)
		if not spot then
			break
		end
		placeOnRack(cell, spot, table.remove(waiting, 1) :: Suitcase)
	end
	if #waiting == 0 then
		overflow[player] = nil
	end
	sendRack(player, cell)
end

-- Suitcases brought back go on the rack's free spots; the rest wait for the RACK FULL window, so
-- none is lost. Returns how many came back.
function HatchService.Deliver(player: Player, suitcases: { Suitcase }): number
	local cell = getCell(player)
	if not cell or not getSpots(cell) then
		return 0
	end
	local waiting = overflow[player] or {}
	for _, suitcase in suitcases do
		table.insert(waiting, { rarity = suitcase.rarity, gate = suitcase.gate })
	end
	overflow[player] = waiting
	-- Those that fit go up at once; the window waits for the black screen, so it opens in the hangar.
	settleRack(player)
	task.delay(AllConfig.Runs.BlackSeconds + AllConfig.Runs.FadeSeconds * 2, function()
		if player.Parent and overflow[player] then
			sendRack(player, cell)
		end
	end)
	return #suitcases
end

-- One suitcase from the rack, sold wherever its owner is (the RACK FULL window).
local function sellSpot(player: Player, cell: Model, spot: Attachment)
	local rarity = spot:GetAttribute("Suitcase") :: string
	local rack = cell:FindFirstChild("LuggageRack") :: Instance
	for _, model in rack:GetChildren() do
		if model.Name == "Suitcase" and model:GetAttribute("Spot") == spot.Name then
			model:Destroy()
		end
	end
	spot:SetAttribute("Suitcase", nil)
	spot:SetAttribute("SuitcaseGate", nil)
	payOut(player, HatchService.GetSuitcasePrice(rarity), `a {rarity} suitcase`, rarity, nil)
end

local function sellWaiting(player: Player, waiting: { Suitcase }, index: number)
	local suitcase = table.remove(waiting, index) :: Suitcase
	payOut(player, HatchService.GetSuitcasePrice(suitcase.rarity), `a {suitcase.rarity} suitcase`, suitcase.rarity, nil)
end

-- The cheapest suitcase of all, on the rack or waiting (the shallowest when prices tie).
local function sellCheapest(player: Player, cell: Model, waiting: { Suitcase })
	local bestPrice, bestGate = math.huge, math.huge
	local bestIndex: number?, bestSpot: Attachment? = nil, nil
	local function consider(price: number, gate: number, index: number?, spot: Attachment?)
		if price < bestPrice or (price == bestPrice and gate < bestGate) then
			bestPrice, bestGate, bestIndex, bestSpot = price, gate, index, spot
		end
	end
	for index, suitcase in waiting do
		consider(HatchService.GetSuitcasePrice(suitcase.rarity), suitcase.gate, index, nil)
	end
	for _, spot in (getSpots(cell) :: Instance):GetChildren() do
		local rarity = spot:GetAttribute("Suitcase") :: string?
		if rarity then
			consider(HatchService.GetSuitcasePrice(rarity), (spot:GetAttribute("SuitcaseGate") :: number?) or 1, nil, spot :: Attachment)
		end
	end
	if bestIndex then
		sellWaiting(player, waiting, bestIndex)
	elseif bestSpot then
		sellSpot(player, cell, bestSpot)
	end
end

-- RACK FULL: ("Sell", key) sells one suitcase, on the rack ("Spot_k") or waiting ("New_k");
-- ("Cheapest") sells the cheapest until the rest fit; ("Sync") asks for the window again. Only in
-- the hangar, and only while something is waiting.
local function onRackChoice(player: Player, action: unknown, key: unknown)
	local cell = getCell(player)
	if not cell or typeof(action) ~= "string" then
		return
	end
	local waiting = overflow[player]
	if action == "Sync" or not waiting or #waiting == 0 or player:GetAttribute("RunId") ~= nil then
		sendRack(player, cell)
		return
	end
	if action == "Sell" and typeof(key) == "string" then
		local index = tonumber(string.match(key, "^New_(%d+)$"))
		if index and waiting[index] then
			sellWaiting(player, waiting, index)
		elseif string.match(key, "^Spot_%d+$") then
			local spot = (getSpots(cell) :: Instance):FindFirstChild(key) :: Attachment?
			if spot and spot:GetAttribute("Suitcase") then
				sellSpot(player, cell, spot)
			end
		end
	elseif action == "Cheapest" then
		-- One sale makes room for one waiting suitcase.
		for _ = 1, #waiting do
			sellCheapest(player, cell, waiting)
		end
	end
	settleRack(player)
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
	cell:SetAttribute("IncomePerSecond", 0)
end

-- Saving (DataService) ----------------------------------------------------------------------------
-- Plain tables keyed by spot or slot name, so the DataStore can hold them. Times are server time
-- (Unix seconds), so machines keep counting while the player is away.

function HatchService.Export(player: Player): any
	local cell = getCell(player)
	local data = { Rack = {}, Machines = {}, Ghosts = {}, Unclaimed = 0, Overflow = {}, GhostInventory = {} }
	for key, ghost in storedGhosts[player] or {} do
		data.GhostInventory[key] = table.clone(ghost)
	end
	if not cell then
		return data
	end
	for _, suitcase in overflow[player] or {} do
		table.insert(data.Overflow, { Rarity = suitcase.rarity, Gate = suitcase.gate })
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
	storedGhosts[player] = {}
	for key, ghost in data.GhostInventory or {} do
		storedGhosts[player][key] = GhostService.FillSpecimen(table.clone(ghost))
	end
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
		local ghostData = GhostService.FillSpecimen({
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
			})
		local index = tonumber(string.match(name, "^Slot_(%d+)$"))
		if pad and index and index <= capacity(cell) then
			HatchService.PlaceGhost(cell, pad, ghostData, player)
		else
			storedGhosts[player][HttpService:GenerateGUID(false)] = ghostData
		end
	end
	HatchService.RefreshRate(cell)
	cell:SetAttribute("Unclaimed", data.Unclaimed or 0)
	CellLayout.Refresh(cell)
	-- Still waiting from last time: the window opens again.
	local waiting: { Suitcase } = {}
	for _, entry in data.Overflow or {} do
		if templates[entry.Rarity] then
			table.insert(waiting, { rarity = entry.Rarity, gate = entry.Gate or 1 })
		end
	end
	overflow[player] = if #waiting > 0 then waiting else nil
	settleRack(player)
end

function HatchService.ClearCell(player: Player)
	storedGhosts[player] = nil
	ghostBusy[player] = nil
	overflow[player] = nil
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
	local owner = getOwner(cell)
	cell:SetAttribute("IncomePerSecond", rate * (if owner then Perks.Get(owner, "MilesMult") else 1))
	if owner then
		local entries = {}
		for _, pad in (cell:FindFirstChild("GhostSlots") :: Instance):GetChildren() do
			local ghost = pad:FindFirstChild("Ghost")
			if ghost then table.insert(entries, { key = pad.Name, active = true, data = withRate(GhostService.ReadData(ghost)) }) end
		end
		for key, data in storedGhosts[owner] or {} do
			table.insert(entries, { key = key, active = false, data = withRate(data) })
		end
		owner:SetAttribute("GhostInventory", HttpService:JSONEncode(entries))
	end
end
HatchService.RefreshRate = refreshRate

-- Capture the exact suitcase before opening a purchase. A receipt must never select a different hatch.
function HatchService.GetFinishTarget(player: Player, machine: BasePart): any
	local cell = getCell(player)
	if not cell or machine.Parent ~= getMachines(cell) or not canUse(player, cell, machine)
		or player:GetAttribute("DataLoaded") ~= true or player:GetAttribute("RunId") ~= nil
		or inTutorial(player)
		or machine:GetAttribute("State") ~= "Running" then return nil end
	if ((machine:GetAttribute("ReadyAt") :: number?) or 0) <= now() then return nil end
	return { Machine = machine.Name, ReadyAt = machine:GetAttribute("ReadyAt") }
end

function HatchService.FinishHatch(player: Player, target: any): boolean
	local cell = getCell(player)
	if not cell or not target then return false end
	local machine = getMachines(cell):FindFirstChild(target.Machine) :: BasePart?
	if not machine or machine:GetAttribute("State") ~= "Running"
		or machine:GetAttribute("ReadyAt") ~= target.ReadyAt then return false end
	if target.ReadyAt <= now() then return false end
	machine:SetAttribute("ReadyAt", now())
	return true
end

function HatchService.OnFinishRequested(callback: (Player, BasePart) -> ())
	finishRequested = callback
end

-- Reversible Studio regression test: no profile changes, no yields, temporary machines only.
function HatchService.DebugTestShop(player: Player): any
	assert(RunServiceRoblox:IsStudio(), "Studio only")
	local cell = getCell(player)
	assert(cell, "Player needs a cell")
	local machines = getMachines(cell :: Model)
	local a, b = Instance.new("Part"), Instance.new("Part")
	a.Name, b.Name = "QA_SelectedHatch", "QA_LongerHatch"
	a.Anchored, b.Anchored = true, true
	a.CanCollide, b.CanCollide = false, false
	a.Parent, b.Parent = machines, machines
	local deadline = now() + 600
	a:SetAttribute("State", "Running")
	a:SetAttribute("ReadyAt", deadline)
	b:SetAttribute("State", "Running")
	b:SetAttribute("ReadyAt", deadline + 600)
	local fake = { GetAttribute = function(_self: any, _name: string): any return nil end } :: any
	local ok, result = pcall(function()
		local root = getAliveRoot(player)
		assert(root, "Player needs a live character")
		a.Position = (root :: BasePart).Position + Vector3.new(0, 0, 3)
		local target = HatchService.GetFinishTarget(player, a)
		assert(target and target.Machine == a.Name, "Nearby target rejected")
		a.Position += Vector3.new(1000, 0, 0)
		assert(HatchService.GetFinishTarget(player, a) == nil, "Distant interaction accepted")
		assert(HatchService.FinishHatch(player, target))
		assert(b:GetAttribute("ReadyAt") == deadline + 600, "Longer hatch was changed")
		assert(not HatchService.FinishHatch(player, { Machine = a.Name, ReadyAt = deadline }), "Stale target accepted")
		assert(not HatchService.FinishHatch(player, { Machine = "Missing", ReadyAt = deadline }))
		a:SetAttribute("State", "Ready")
		assert(not HatchService.FinishHatch(player, { Machine = a.Name, ReadyAt = a:GetAttribute("ReadyAt") }))
		a:SetAttribute("State", "Running")
		a:SetAttribute("ReadyAt", now() - 1)
		assert(not HatchService.FinishHatch(player, { Machine = a.Name, ReadyAt = a:GetAttribute("ReadyAt") }))
		assert(not HatchService.FinishHatch(fake, { Machine = b.Name, ReadyAt = deadline + 600 }))
		HatchService.GrantStarterGhost(fake)
		local inventory = HatchService.Export(fake).GhostInventory
		local count = 0
		for _, ghost in inventory do
			count += 1
			assert(ghost.rarity == "Legendary" and ghost.type == "Jet Lag" and ghost.mutation == "Soaked" and ghost.destination == "NEW YORK", "Starter ghost is not the fixed one")
		end
		assert(count == 1, "Starter ghost missing from storage")
		for _, product in AllConfig.Monetization.Products do
			if product.Id == "Revives3" then assert(product.Grant.Revive == 3) end
			if product.Id == "Revives5" then assert(product.Grant.Revive == 5) end
			if product.Id == "Revives10" then assert(product.Grant.Revive == 10) end
		end
		return "PASS: selected hatch, longer hatch untouched, stale/missing/ready/expired/foreign targets rejected, fixed starter in storage, revive quantities"
	end)
	a:Destroy()
	b:Destroy()
	storedGhosts[fake] = nil
	assert(ok, tostring(result))
	return result
end

-- Starter reward: always the same Jet Lag (Config.Monetization.StarterGhost), nothing rolled, so the
-- Robux purchase has no random outcome. It goes to storage first, so it is saved even if every active slot
-- is full; nothing yields before that (receipts). Then, in the hangar, it moves onto a free pad if
-- there is one, and the release cut scene plays (ending on SENT TO STORAGE when there is no room).
-- During a run there is no scene, only the ghost waiting in storage.
function HatchService.GrantStarterGhost(player: Player, receiptId: string?)
	local data = GhostService.Starter()
	storedGhosts[player] = storedGhosts[player] or {}
	local key = if receiptId then `Robux_{receiptId}` else HttpService:GenerateGUID(false)
	if storedGhosts[player][key] then return end
	storedGhosts[player][key] = data
	local cell = getCell(player)
	-- Presentation is deferred so an error in a display/callback cannot interrupt payment delivery.
	task.defer(function()
		if not player.Parent then return end
		if cell then HatchService.RefreshRate(cell) end
		print(`[HatchService] {player.Name} got the starter {data.type} ({data.era}, {data.mutation}, → {data.destination})`)
		if not cell or player:GetAttribute("RunId") ~= nil then
			for _, callback in releasedCallbacks do callback(player, data, nil, nil, "StarterPack") end
			return
		end
		local placed: BasePart? = nil
		changeGhosts(player, function()
			local stored = storedGhosts[player]
			local pad = freePad(cell)
			if not pad or not stored or stored[key] ~= data then return end
			HatchService.PlaceGhost(cell, pad, data, player)
			stored[key] = nil
			placed = pad
			HatchService.RefreshRate(cell)
		end)
		local machines = cell:FindFirstChild("HatchSlots")
		local machine = if placed then nil elseif machines then machines:FindFirstChild("Slot_1") :: BasePart? else nil
		for _, callback in releasedCallbacks do callback(player, data, placed, machine, "StarterPack") end
	end)
end

-- Studio only (/allghosts): one ghost of every type into storage, to look at their models. They are
-- saved like any other; nothing is added to the Registry.
function HatchService.DebugGrantAll(player: Player): number
	storedGhosts[player] = storedGhosts[player] or {}
	local count = 0
	for _, rarity in AllConfig.Suitcases.Rarities do
		for _, entry in AllConfig.Ghosts.Types[rarity.Name] or {} do
			storedGhosts[player][HttpService:GenerateGUID(false)] = GhostService.FillSpecimen({ type = entry.Name, rarity = rarity.Name,
				era = "Modern", mutation = "None", destination = AllConfig.Ghosts.Destinations[1], gate = 1 })
			count += 1
		end
	end
	local cell = getCell(player)
	if cell then HatchService.RefreshRate(cell) end
	return count
end

-- What a cell has open, for its locked slots to show; waiting suitcases take newly opened spots.
local function refreshCapacity(player: Player)
	local cell = getCell(player)
	if not cell then
		return
	end
	local pads, machines, spots = capacity(cell)
	cell:SetAttribute("OpenPads", pads)
	cell:SetAttribute("OpenMachines", machines)
	cell:SetAttribute("OpenSpots", spots)
	CellLayout.Refresh(cell)
	if not ghostBusy[player] then
		storedGhosts[player] = storedGhosts[player] or {}
		for _, pad in (cell:FindFirstChild("GhostSlots") :: Instance):GetChildren() do
			local index = tonumber(string.match(pad.Name, "^Slot_(%d+)$"))
			local ghost = pad:FindFirstChild("Ghost")
			if index and index > pads and ghost then
				storedGhosts[player][HttpService:GenerateGUID(false)] = GhostService.ReadData(ghost)
				ghost:Destroy()
			end
		end
	end
	settleRack(player)
	HatchService.RefreshRate(cell)
end

function HatchService.Init()
	PerkEvents.OnChanged(refreshCapacity)
	local folder = ServerStorage:WaitForChild("Suitcases") :: Folder
	for _, rarity in SuitcaseConfig.Rarities do
		templates[rarity.Name] = folder:WaitForChild(rarity.Name) :: Model
	end
	inventoryRemote = Instance.new("RemoteEvent")
	inventoryRemote.Name = "GhostInventory"
	inventoryRemote.Parent = ReplicatedStorage:WaitForChild("Remotes")
	inventoryRemote.OnServerEvent:Connect(onInventory)
	local remote = (ReplicatedStorage:WaitForChild("Remotes") :: Folder):WaitForChild("RackChoice") :: RemoteEvent
	remote.OnServerEvent:Connect(onRackChoice)
	rackRemote = remote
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
				changeGhosts(player, function()
					onRelease(player, cell, part)
				end)
			end)
			local finish = Instance.new("ProximityPrompt")
			finish.Name = "FinishHatchPrompt"
			finish.ActionText = "Finish Hatch"
			finish.HoldDuration = 0.35
			finish.MaxActivationDistance = 9
			finish.RequiresLineOfSight = false
			finish.Enabled = false
			finish.Parent = part
			finish.Triggered:Connect(function(player: Player)
				if finishRequested and HatchService.GetFinishTarget(player, part) then finishRequested(player, part) end
			end)
			setMachine(part, "Empty", nil, nil)
		end
		local collector = cell:FindFirstChild("Collector")
		if collector then collector:Destroy() end
		cell:SetAttribute("Unclaimed", 0)
		cell:SetAttribute("MilesRate", 0)
		for _, pad in (cell:FindFirstChild("GhostSlots") :: Instance):GetChildren() do
			if pad:IsA("BasePart") then
				pad.Transparency = 1
				pad.CanCollide = false
				pad.CanTouch = false
				pad.CanQuery = false
				local lock = pad:FindFirstChild("LockTag")
				if lock then lock:Destroy() end
			end
		end
	end
	-- Keep fractions and old uncollected savings, but pay directly every PayoutInterval.
	task.spawn(function()
		local elapsed = 0
		while true do
			local seconds = task.wait(AllConfig.Ghosts.ProductionInterval)
			elapsed += seconds
			local pay = elapsed >= AllConfig.Ghosts.PayoutInterval
			if pay then elapsed = 0 end
			for index = 1, AllConfig.Runs.MaxRuns do
				local cell = HangarService.GetCell(index) :: Model
				local owner = getOwner(cell)
				if owner and owner:GetAttribute("DataLoaded") == true then
					local rate = ((cell:GetAttribute("MilesRate") :: number?) or 0) * Perks.Get(owner, "MilesMult")
					cell:SetAttribute("IncomePerSecond", rate)
					local earned = ((cell:GetAttribute("Unclaimed") :: number?) or 0) + rate * seconds
					local whole = if pay then math.floor(earned) else 0
					if whole > 0 then
						owner:SetAttribute("Miles", ((owner:GetAttribute("Miles") :: number?) or 0) + whole)
						cell:SetAttribute("LastIncomePayout", workspace:GetServerTimeNow())
					end
					cell:SetAttribute("Unclaimed", earned - whole)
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
