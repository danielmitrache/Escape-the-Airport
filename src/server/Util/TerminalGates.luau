--!strict
local Config=(require(game.ReplicatedStorage.Shared.Config) :: any).Terminals
local Gallery=require(script.Parent.TerminalGallery)
local BoardingGates=require(script.Parent.TerminalBoardingGates)
local Gates={}

function Gates.Build(hangar: Model): {Model}
	for _,child in hangar:GetChildren() do
		if child.Name=="TerminalGate" or child:GetAttribute("TerminalStartGate")~=nil then child:Destroy() end
	end
	local positions=Gallery.Build(hangar)
	local result={}
	for tier,departure in Config.Departures do
		local gate=BoardingGates.Build(departure,tier,positions[tier])
		gate.Parent=hangar
		table.insert(result,gate)
	end
	return result
end

return Gates
