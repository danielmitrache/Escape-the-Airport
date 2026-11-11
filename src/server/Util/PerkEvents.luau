--!strict
-- "This player's perks just changed" (a pass, a boost starting or running out, a pass toggled).
-- MonetizationService and PassToggleService fire it; whatever holds state that depends on perks
-- (walk speed, cell capacity, how many suitcases fit on the back) listens. Kept apart so the
-- services do not need each other.

local PerkEvents = {}

local callbacks: { (player: Player) -> () } = {}

function PerkEvents.OnChanged(callback: (player: Player) -> ())
	table.insert(callbacks, callback)
end

function PerkEvents.Fire(player: Player)
	for _, callback in callbacks do
		task.spawn(callback, player)
	end
end

return PerkEvents
