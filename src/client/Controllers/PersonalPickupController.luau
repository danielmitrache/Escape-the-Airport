--!strict
-- Pickups each player can take once (tag PersonalPickup; batteries and suitcases): the
-- server marks Taken_<UserId> on the model, and for that player alone it disappears here (parts,
-- lights, effects and its prompts). The others still see it and can take it.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local PersonalPickup = require(game:GetService("ReplicatedStorage").Shared.PersonalPickup)

local PersonalPickupController = {}

local function hide(model: Instance)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.LocalTransparencyModifier = 1
			d.CanQuery = false
		elseif d:IsA("ProximityPrompt") or d:IsA("Light") or d:IsA("ParticleEmitter") or d:IsA("Beam")
			or d:IsA("Trail") or d:IsA("Highlight") or d:IsA("BillboardGui") or d:IsA("SurfaceGui") then
			(d :: any).Enabled = false
		elseif d:IsA("Sound") then
			d:Stop()
		end
	end
end

function PersonalPickupController.Start()
	local userId = Players.LocalPlayer.UserId
	local key = `Taken_{userId}`
	local function watch(model: Instance)
		local function refresh()
			if PersonalPickup.IsHidden(model, userId) then hide(model) end
		end
		local connections = {
			model:GetAttributeChangedSignal(key):Connect(refresh),
			model:GetAttributeChangedSignal("PickupOwner"):Connect(refresh),
			-- Rarity effects and Carousel labels can be added after the pickup replicates.
			model.DescendantAdded:Connect(function() task.defer(refresh) end),
		}
		model.Destroying:Connect(function()
			for _, connection in connections do connection:Disconnect() end
		end)
		refresh()
	end
	CollectionService:GetInstanceAddedSignal("PersonalPickup"):Connect(watch)
	for _, model in CollectionService:GetTagged("PersonalPickup") do
		watch(model)
	end
end

return PersonalPickupController
