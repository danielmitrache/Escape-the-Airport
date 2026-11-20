--!strict
local Zone = require(game.ReplicatedStorage.Shared.CounterZone)
local Arc = require(game.ReplicatedStorage.Shared.DottedArc)
local Zones = {}

function Zones.Build(hangar: Model)
	for _, name in { "Shop", "GhostBuyer" } do
		local desk = hangar:FindFirstChild(name) :: Model?
		local counter = desk and desk.PrimaryPart
		if not desk or not counter or desk:FindFirstChild("WalkInZone") then continue end
		local color = if name == "Shop" then Color3.fromRGB(255, 209, 95) else Color3.fromRGB(120, 240, 180)
		Arc.Build(desk, "WalkInZone", Zone.Frame(counter), Zone.Radius, Zone.Radius, color, hangar)
	end
end

return Zones
