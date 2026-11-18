--!strict
-- THE PURGE: the Inspection Ward's own hazard. No creature: the ward itself. Some rooms have
-- decontamination vents in the ceiling; opening the door into one sets them off. A burst of gas, the
-- lights die, and the room fills with a thick fog: inside it you walk slower, you need the flashlight
-- to see anything, and Malaise climbs very fast. The way through is to keep moving.
-- The server decides which rooms purge (a bag per run, like power cuts), when, and what it does to
-- players (the room's PurgeRise for MalaiseService, the Player's GasSlow for Movement). Clients only
-- see the replicated emitters and sounds, plus PurgeController's blur.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = (require(Shared:WaitForChild("Config") :: ModuleScript) :: any).Purge
local RespiratorConfig = (function()
	for _, product in (require(Shared:WaitForChild("Config") :: ModuleScript) :: any).Shop.Products do
		if product.Id == "Respirator" then return product end
	end
	error("Config.Shop: missing Respirator")
end)()
local Progression = require(Shared.TerminalProgression)
local Revamp = require(Shared.RunRevamp)
local Services = script.Parent
local RoomService = require(Services:WaitForChild("RoomService") :: ModuleScript) :: any
local RunService = require(Services:WaitForChild("RunService") :: ModuleScript) :: any
local Movement = require(Services.Parent:WaitForChild("Util"):WaitForChild("Movement") :: ModuleScript) :: any
local GasKit = require(Services.Parent:WaitForChild("Util"):WaitForChild("GasKit") :: ModuleScript) :: any

local PurgeService = {}

local function eligible(run: any, index: number, room: Model): boolean
	local odds = Config.Odds[Revamp.DistrictIndex(index)]
	return odds ~= nil and not run.tutorial and not Progression.IsArrival(run, index)
		and Revamp.ChallengeAt(index) == nil and Revamp.FeatureAt(index) == nil
		and room:GetAttribute("EscapeGimmick") == nil and room:GetAttribute("RunChallenge") == nil
end

-- Vents along the room, from just past the entrance to just before the exit, off the centre line,
-- and the fog in the room's lower volume.
local function fitVents(room: Model)
	local entrance = room.PrimaryPart :: BasePart?
	local exit = room:FindFirstChild("Exit") :: BasePart?
	if not entrance or not exit or room:FindFirstChild("PurgeVents") then
		return
	end
	local folder = Instance.new("Folder")
	folder.Name = "PurgeVents"
	local floorY = entrance.Position.Y - entrance.Size.Y / 2
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { room }
	local cf, size = room:GetBoundingBox()
	local across = entrance.CFrame.RightVector
	local first: BasePart? = nil
	for i, t in Config.VentSpots do
		local side = if i % 2 == 0 then 1 else -1
		local ground = entrance.Position:Lerp(exit.Position, t) + across * side * math.min(6, size.X / 6)
		local from = Vector3.new(ground.X, floorY + 3, ground.Z)
		local hit = workspace:Raycast(from, Vector3.new(0, 45, 0), params)
		if hit then
			local grille = GasKit.Vent(folder, CFrame.new(hit.Position - Vector3.new(0, 0.16, 0)) * entrance.CFrame.Rotation)
			first = first or grille
		end
	end
	if not first then
		return
	end
	local height = math.min(14, size.Y)
	GasKit.Fog(folder, CFrame.new(cf.X, floorY + height / 2, cf.Z) * cf.Rotation,
		Vector3.new(math.max(6, size.X - 2), height, math.max(6, size.Z - 2)))
	GasKit.Burst(first)
	folder.Parent = room
end

local function startPurge(room: Model)
	if room:GetAttribute("Purging") == true then
		return
	end
	local folder = room:FindFirstChild("PurgeVents")
	if not folder then
		return
	end
	room:SetAttribute("Purging", true)
	room:SetAttribute("PurgeRise", Config.RisePerSecond)
	-- The burst blows the lights: like a power cut, the room is dark for good.
	room:SetAttribute("Dark", true)
	GasKit.Start(folder)
end

local function onDoorOpened(index: number, _player: Player, run)
	local room = RoomService.GetRoom(run, index + 1)
	if room and room:GetAttribute("PurgeVents") == true then
		startPurge(room)
		print(`[PurgeService] run {run.id}: purge in room {index + 1}`)
	end
end

local function onRoomGenerated(room: Model, index: number, run)
	if not eligible(run, index, room) then
		return
	end
	local state = run.data.Purge
	local purge = Revamp.Draw(state.bag, Config.Odds[Revamp.DistrictIndex(index)])
	-- Draw once per eligible room so each full bag keeps its original gas quota.
	-- Each bag has one gas ticket: if it would repeat, consume a clear-room ticket
	-- instead and return the gas ticket to the bag for a later room.
	if state.lastPurgeIndex == index - 1 then
		if purge then
			state.bag.Red += 1
			state.bag.Black -= 1
		end
		return
	end
	if not purge then
		return
	end
	state.lastPurgeIndex = index
	room:SetAttribute("PurgeVents", true)
	-- The room is parented right after the generation callbacks: the vents need it in the world to
	-- find the ceiling.
	task.defer(function()
		if room.Parent then
			fitVents(room)
		end
	end)
end

-- Who stands in gas: the slow is the Player's GasSlow (Movement), Malaise reads the room's PurgeRise.
local function step()
	for _, player in Players:GetPlayers() do
		local run = RunService.GetRun(player)
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local inGas = false
		local wingIndex = player:GetAttribute("InWing") :: number?
		if run and root and wingIndex == nil then
			local room = RoomService.GetRoomAt(run, root.Position)
			inGas = room ~= nil and room:GetAttribute("Purging") == true
		elseif run and root then
			-- A wing can purge too (the Sealed Lab, LabService): same attributes on the wing.
			local wing = run.wings:FindFirstChild(`Wing_{wingIndex}`)
			inGas = wing ~= nil and wing:GetAttribute("Purging") == true and (wing:GetAttribute("PurgeRise") :: number? or 0) > 0
		end
		-- Each mask level removes another 8% of the gas movement penalty.
		local level = (player:GetAttribute("Upgrade_Respirator") :: number?) or 0
		local relief = math.clamp(level, 0, #RespiratorConfig.Prices) * RespiratorConfig.SlowReliefPerLevel
		local mult = 1 - (1 - Config.SpeedMult) * (1 - relief)
		local slow = if inGas and mult < 1 then mult else nil
		-- Standing in gas at all (GasSlow is nil at the Respirator's last level): a faint here is
		-- the gas's (MalaiseService), for the one-time faint card.
		local gassed = if inGas then true else nil
		if player:GetAttribute("InGas") ~= gassed then player:SetAttribute("InGas", gassed) end
		if player:GetAttribute("GasSlow") ~= slow then
			player:SetAttribute("GasSlow", slow)
			Movement.Refresh(player)
		end
	end
end

function PurgeService.Init()
	RunService.OnRunCreated(function(run)
		run.data.Purge = { bag = Revamp.Bag(run.seed + 21), lastPurgeIndex = -math.huge }
	end)
	RoomService.OnRoomGenerated(onRoomGenerated)
	RoomService.OnDoorOpened(onDoorOpened)
end

function PurgeService.Start()
	task.spawn(function()
		while true do
			task.wait(Config.Tick)
			step()
		end
	end)
end

-- Studio: set off a room's purge without its door (QA).
function PurgeService.DebugStart(room: Model)
	assert(game:GetService("RunService"):IsStudio(), "Studio only")
	startPurge(room)
end

return PurgeService
