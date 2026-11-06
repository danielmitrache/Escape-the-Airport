--!strict
-- The hangar: the safe base on the same server. It is cloned from ServerStorage/Hangar at the
-- origin. Every player gets a holding cell with their name on it for as long as they are on the
-- server; back from a run, they arrive next to it. The terminal gate starts a run.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = (require(Shared:WaitForChild("Config") :: ModuleScript) :: any).Hangar
local RunsConfig = (require(Shared:WaitForChild("Config") :: ModuleScript) :: any).Runs
local Services = script.Parent
local RunService = require(Services:WaitForChild("RunService") :: ModuleScript) :: any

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

local function getSignLabel(cell: Model): TextLabel?
	local sign = cell:FindFirstChild("NameSign")
	local label = sign and sign:FindFirstChildWhichIsA("TextLabel", true)
	return label :: TextLabel?
end

local function setCellOwner(index: number, player: Player?)
	owners[index] = player
	local cell = cells[index]
	cell:SetAttribute("OwnerUserId", if player then player.UserId else nil)
	cell:SetAttribute("OwnerName", if player then player.DisplayName else nil)
	local label = getSignLabel(cell)
	if label then
		label.Text = if player then string.upper(player.DisplayName) else "VACANT"
	end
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
	hangar.Parent = workspace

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

function HangarService.Start() end

return HangarService
