--!strict
-- Run the production request and access checks against real progression rules.
return function(source: string, progression: any): any
	local first = assert(source:find("local function refusal(", 1, true))
	local last = assert(source:find("local function clearBoarding", first, true))
	local access = source:sub(first, last - 1)
	first = assert(source:find("function TerminalService.PlayBest(", 1, true))
	last = assert(source:find("function TerminalService.Init()", first, true))
	local request = source:sub(first, last - 1)
	local factory = assert(loadstring([[return function(Progression)
local clock, calls, chosen, transitioning = 100, 0, nil, false
local attrs = { DataLoaded=true, TutorialStep="Done", BestGate=0 }
local player = { GetAttribute=function(_,name) return attrs[name] end }
local TerminalService, memberGroup, lastPlay, gatesByStart = {}, {}, {}, {}
for _,start in {1,11,26,51,81} do gatesByStart[start]={StartGate=start} end
local os = { clock=function() return clock end }
local RunService = { IsInTransition=function() return transitioning end }
local function alive() return attrs.Dead~=true end
local function refuse() end
local function startBoarding(_,gate,departure) calls+=1; chosen=departure.StartGate; assert(gate.StartGate==chosen) end
]] .. access .. request .. [[
return {
attrs=attrs, player=player, request=function() return TerminalService.PlayBest(player) end,
advance=function() clock+=2 end, calls=function() return calls end, chosen=function() return chosen end,
boarding=function(value) memberGroup[player]=value end, transition=function(value) transitioning=value end,
gates=gatesByStart,
}
end]]))()
	local checks = 0
	local function check(ok: boolean, message: string) checks += 1; assert(ok, message) end
	for _, boundary in { {0,1}, {19,1}, {20,11}, {34,11}, {35,26}, {59,26}, {60,51}, {89,51}, {90,81} } do
		local f = factory(progression)
		f.attrs.BestGate = boundary[1]
		check(f.request() and f.chosen()==boundary[2], "Wrong best departure at "..boundary[1])
		check(not f.request() and f.calls()==1, "Repeated click created another boarding group")
	end
	for _, invalid in { {"DataLoaded",false}, {"TutorialStep","Hatch"}, {"TutorialStep","NextRun"},
		{"TutorialStep","Terminal"}, {"RunId",1}, {"ExitBlackout",true}, {"BoardingTerminal",1}, {"Dead",true} } do
		local f = factory(progression)
		f.attrs[invalid[1]]=invalid[2]
		check(not f.request() and f.calls()==0, "Invalid request admitted: "..invalid[1])
	end
	local f = factory(progression)
	f.transition(true)
	check(not f.request(), "Run transition admitted another request")
	f = factory(progression); f.boarding({})
	check(not f.request(), "Player already boarding admitted again")
	f = factory(progression); f.gates[1]=nil
	check(not f.request(), "Missing terminal admitted a request")
	f = factory(progression)
	check(f.request(), "First boarding request rejected")
	f.advance()
	check(f.request() and f.calls()==2, "Request stayed throttled after cooldown")
	return { Checks=checks, Status="PASS" }
end
