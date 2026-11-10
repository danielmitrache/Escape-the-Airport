--!strict
-- The hangar: the safe base on the same server. It is cloned from ServerStorage/Hangar at the
-- origin. Every player gets a holding cell with their name on it for as long as they are on the
-- server; back from a run, they arrive next to it. The cell's sign shows who it belongs to and, while
-- they are out, how deep they are. The terminal gate starts a run.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = (require(Shared:WaitForChild("Config") :: ModuleScript) :: any).Hangar
local RunsConfig = (require(Shared:WaitForChild("Config") :: ModuleScript) :: any).Runs
local Services = script.Parent
local RunService = require(Services:WaitForChild("RunService") :: ModuleScript) :: any
local CellLayout = require(Services.Parent.Util.CellLayout)
local FaceSeparator = require(Services.Parent.Util.FaceSeparator)
local CellConfig = (require(Shared.Config) :: any).Cell

local HangarService = {}

local hangar: Model
local cells: { Model } = {}
local owners: { [number]: Player } = {}

local function getAliveRoot(player: Player): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not humanoid or humanoid.Health <= 0 or not root then
		return nil
	end
	return root
end

local function getSignLabel(cell: Model, name: string): TextLabel?
	local sign = cell:FindFirstChild("NameSign")
	local label = sign and sign:FindFirstChild(name, true)
	return label :: TextLabel?
end

local function setCellOwner(index: number, player: Player?)
	owners[index] = player
	local cell = cells[index]
	cell:SetAttribute("OwnerUserId", if player then player.UserId else nil)
	cell:SetAttribute("OwnerName", if player then player.DisplayName else nil)
	cell:SetAttribute("OpenPads", CellConfig.Pads)
	cell:SetAttribute("OpenMachines", CellConfig.Machines)
	cell:SetAttribute("OpenSpots", CellConfig.RackSpots)
	CellLayout.Refresh(cell)
	local label = getSignLabel(cell, "Name")
	if label then
		label.Text = if player then string.upper(player.DisplayName) else "VACANT"
	end
end

-- The second line of a cell's sign: the cell's number at home, the gate reached while out.
local function refreshStatus(index: number)
	local label = getSignLabel(cells[index], "Status")
	if not label then
		return
	end
	local player = owners[index]
	local run = player and RunService.GetRun(player)
	label.Text = if run
		then string.format(Config.InTerminalFormat, RunService.GetGate(run))
		else string.format(Config.HomeFormat, index)
end

local function getArrival(player: Player): CFrame?
	local index = player:GetAttribute("CellIndex") :: number?
	local cell = index and cells[index]
	local point = cell and cell:FindFirstChild("Arrival", true) :: Attachment?
	return if point then point.WorldCFrame * CFrame.new(0, Config.ArrivalHeight, 0) else nil
end

local function onPlayerAdded(player: Player)
	for index = 1, #cells do
		if not owners[index] then
			setCellOwner(index, player)
			player:SetAttribute("CellIndex", index)
			print(`[HangarService] {player.Name} got cell {index}`)
			return
		end
	end
	player:Kick("This hangar is full. Please join another server.")
end

local function onGateTriggered(player: Player, panel: BasePart)
	local root = getAliveRoot(player)
	if not root or (root.Position - panel.Position).Magnitude > Config.GateMaxDistance then
		return
	end
	RunService.Enter(player)
end

function HangarService.GetCell(index: number): Model?
	return cells[index]
end

function HangarService.Init()
	local template = ServerStorage:WaitForChild("Hangar") :: Model
	hangar = template:Clone()
	-- Floor marks, trims and walls built flush with each other flicker (z-fighting), seen from
	-- above most of all: each smaller face is lifted just past the other's.
	-- Layers keep their order, so a mark pushed up close to a surface it never touched (a floor
	-- joint under a cell's raised floor) is caught by the next pass, which lifts that surface instead.
	local moved = 0
	for _ = 1, 3 do
		-- Closer than 0.045 counts as flush; flush faces end 0.05 apart, so a pass never undoes another.
		local pass = FaceSeparator.Separate(hangar, "Face", 0.045, 0.05)
		moved += pass
		if pass == 0 then
			break
		end
	end
	print(`[HangarService] {moved} flush faces separated`)
	hangar.Parent = workspace
	-- The place's Baseplate lies just under the hangar's floor and its checkers showed through it
	-- from afar; nothing stands on it, so it goes well below.
	local baseplate = workspace:FindFirstChild("Baseplate")
	if baseplate and baseplate:IsA("BasePart") then
		baseplate.Position = Vector3.new(baseplate.Position.X, -4 - baseplate.Size.Y / 2, baseplate.Position.Z)
	end

	local cellsFolder = hangar:FindFirstChild("Cells") :: Folder
	assert(cellsFolder, "Hangar: missing Cells")
	for index = 1, RunsConfig.MaxRuns do
		local cell = cellsFolder:FindFirstChild(`Cell_{index}`) :: Model?
		assert(cell, `Hangar: missing Cells/Cell_{index}`)
		assert(cell:FindFirstChild("Arrival", true), `Hangar: Cell_{index} has no Arrival point`)
		cells[index] = cell
		setCellOwner(index, nil)
	end

	local gate = hangar:FindFirstChild("TerminalGate") :: Model
	assert(gate and gate.PrimaryPart, "Hangar: TerminalGate must be a Model with a PrimaryPart")
	local panel = gate.PrimaryPart :: BasePart
	local prompt = panel:FindFirstChildOfClass("ProximityPrompt")
	assert(prompt, "Hangar: TerminalGate has no ProximityPrompt")
	prompt.Triggered:Connect(function(player: Player)
		onGateTriggered(player, panel)
	end)

	RunService.SetArrivalProvider(getArrival)
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end
	Players.PlayerRemoving:Connect(function(player: Player)
		local index = player:GetAttribute("CellIndex") :: number?
		if index and owners[index] == player then
			setCellOwner(index, nil)
		end
	end)
end

function HangarService.Start()
	task.spawn(function()
		while true do
			for index in cells do
				refreshStatus(index)
			end
			task.wait(Config.StatusInterval)
		end
	end)
end

return HangarService
