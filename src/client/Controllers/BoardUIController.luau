--!strict
-- Renders the board on every TextLabel tagged BoardText: the HUD and the boards in the rooms.
-- The values come only from the attributes the server writes on ReplicatedStorage.RunState.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local TAG = "BoardText"
local ANNOUNCEMENT_TEXT = "PLEASE REMAIN SEATED."
local FLICKER_STEP = 0.08
local FLICKER_DIM_CHANCE = 0.35
local FLICKER_DIM_TRANSPARENCY = 0.75

local BoardUIController = {}

local runState: Instance

local function isAnnouncing(): boolean
	local phase = runState:GetAttribute("AnnouncementPhase")
	return phase == "Warning" or phase == "Wave"
end

local function getText(): string
	if isAnnouncing() then
		return ANNOUNCEMENT_TEXT
	end
	local nowServing = runState:GetAttribute("NowServing")
	local yourNumber = runState:GetAttribute("YourNumber")
	if nowServing == nil or yourNumber == nil then
		return "NOW SERVING -- · YOUR NUMBER --"
	end
	return `NOW SERVING {nowServing} · YOUR NUMBER {yourNumber}`
end

local function refreshAll()
	local text = getText()
	for _, instance in CollectionService:GetTagged(TAG) do
		if instance:IsA("TextLabel") then
			instance.Text = text
		end
	end
end

local function setTransparency(getValue: () -> number)
	for _, instance in CollectionService:GetTagged(TAG) do
		if instance:IsA("TextLabel") then
			instance.TextTransparency = getValue()
		end
	end
end

local function runScreenFlicker()
	local rng = Random.new()
	local wasAnnouncing = false
	while true do
		task.wait(FLICKER_STEP)
		local announcing = isAnnouncing()
		if announcing then
			setTransparency(function()
				return if rng:NextNumber() < FLICKER_DIM_CHANCE then FLICKER_DIM_TRANSPARENCY else 0
			end)
		elseif wasAnnouncing then
			setTransparency(function()
				return 0
			end)
		end
		wasAnnouncing = announcing
	end
end

function BoardUIController.Start()
	runState = ReplicatedStorage:WaitForChild("RunState")
	runState:GetAttributeChangedSignal("NowServing"):Connect(refreshAll)
	runState:GetAttributeChangedSignal("YourNumber"):Connect(refreshAll)
	runState:GetAttributeChangedSignal("AnnouncementPhase"):Connect(refreshAll)
	task.spawn(runScreenFlicker)
	CollectionService:GetInstanceAddedSignal(TAG):Connect(function(instance: Instance)
		if instance:IsA("TextLabel") then
			instance.Text = getText()
		end
	end)
	refreshAll()
end

return BoardUIController
