--!strict
-- Renders the board on every TextLabel tagged BoardText: the HUD and the boards in the rooms.
-- The values come only from the attributes the server writes on ReplicatedStorage.RunState.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local TAG = "BoardText"

local BoardUIController = {}

local runState: Instance

local function getText(): string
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

function BoardUIController.Start()
	runState = ReplicatedStorage:WaitForChild("RunState")
	runState:GetAttributeChangedSignal("NowServing"):Connect(refreshAll)
	runState:GetAttributeChangedSignal("YourNumber"):Connect(refreshAll)
	CollectionService:GetInstanceAddedSignal(TAG):Connect(function(instance: Instance)
		if instance:IsA("TextLabel") then
			instance.Text = getText()
		end
	end)
	refreshAll()
end

return BoardUIController
