--!strict
-- Presentation only; the server repeats these checks before awarding a pickup.
local PersonalPickup = {}

function PersonalPickup.IsHidden(model: Instance, userId: number): boolean
	local owner = model:GetAttribute("PickupOwner")
	return model:GetAttribute(`Taken_{userId}`) == true or (owner ~= nil and owner ~= userId)
end

return PersonalPickup
