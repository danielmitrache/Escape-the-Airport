--!strict
-- Renders the departure boards on every TextLabel tagged BoardText: the boards in the rooms show
-- their own run's gate; the HUD shows only The Announcement's warning (the gate number is not on screen). The values
-- come only from the attributes the server writes on each run's State.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = (require(Shared:WaitForChild("Config") :: ModuleScript) :: any).Board
local RunUtil = require(Shared:WaitForChild("RunUtil") :: ModuleScript) :: any

local TAG = "BoardText"
local ANNOUNCEMENT_TEXT = "PLEASE REMAIN SEATED."
local FLICKER_STEP = 0.08
local FLICKER_DIM_CHANCE = 0.35
local FLICKER_DIM_TRANSPARENCY = 0.75

local BoardUIController = {}

local player: Player
local myState: Instance? = nil

local function isAnnouncing(state: Instance?): boolean
	local phase = state and state:GetAttribute("AnnouncementPhase")
	return phase == "Warning" or phase == "Wave"
end

local function getText(state: Instance?): string
	if isAnnouncing(state) then
		return ANNOUNCEMENT_TEXT
	end
	local gate = state and state:GetAttribute("Gate") :: number?
	return if gate then string.format(Config.Format, gate) else (string.gsub(Config.Format, "%%d", "--"))
end

-- A board in a room belongs to that room's run; the HUD belongs to the local player.
local function getStateFor(label: TextLabel): Instance?
	if label:IsDescendantOf(player) then
		return myState
	end
	local run = RunUtil.GetRunOf(label)
	return run and run:FindFirstChild("State")
end

local function refreshLabel(label: TextLabel)
	local isHud = label:IsDescendantOf(player)
	label.Text = getText(getStateFor(label))
	if isHud then
		-- The HUD no longer shows the gate number; it only speaks up for The Announcement.
		label.Visible = myState ~= nil and isAnnouncing(myState)
	end
end

local function refreshAll()
	for _, instance in CollectionService:GetTagged(TAG) do
		if instance:IsA("TextLabel") then
			refreshLabel(instance)
		end
	end
end

local function runScreenFlicker()
	local rng = Random.new()
	while true do
		task.wait(FLICKER_STEP)
		for _, instance in CollectionService:GetTagged(TAG) do
			if instance:IsA("TextLabel") then
				local dim = isAnnouncing(getStateFor(instance)) and rng:NextNumber() < FLICKER_DIM_CHANCE
				instance.TextTransparency = if dim then FLICKER_DIM_TRANSPARENCY else 0
			end
		end
	end
end

local function watchState(state: Instance)
	state:GetAttributeChangedSignal("Gate"):Connect(refreshAll)
	state:GetAttributeChangedSignal("AnnouncementPhase"):Connect(refreshAll)
	refreshAll()
end

function BoardUIController.Start()
	player = Players.LocalPlayer
	RunUtil.WatchRunChild("State", watchState)
	RunUtil.WatchMyRun(function(run: Instance?)
		myState = run and run:FindFirstChild("State")
		refreshAll()
	end)
	task.spawn(runScreenFlicker)
	CollectionService:GetInstanceAddedSignal(TAG):Connect(function(instance: Instance)
		if instance:IsA("TextLabel") then
			-- A board arrives with its room; its run's folder is already there.
			task.defer(refreshLabel, instance)
		end
	end)
	refreshAll()
end

return BoardUIController
