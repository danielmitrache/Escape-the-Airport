--!strict
local Services = script.Parent
local Runs = require(Services.RunService)
local Rooms = require(Services.RoomService)
local Funnels = require(Services.Parent.Util.AnalyticsFunnels)
local FunnelService = {}
local connections: { [Player]: RBXScriptConnection } = {}

function FunnelService.Init()
	Runs.OnPlayerEnteredRun(function(run, player: Player)
		if run.tutorial then return end
		-- The first run after the tutorial (the player's first real one), once per player ever.
		if player:GetAttribute("DataLoaded") == true and player:GetAttribute("FirstRealRun") ~= true then
			player:SetAttribute("FirstRealRun", true)
			Funnels.FirstRealRun(player, (player:GetAttribute("TutorialOutcome") :: string?) or "", run.data.CoopGroupSize or #run.players)
		end
		Funnels.RunStep(player, run, 1)
		if connections[player] then connections[player]:Disconnect() end
		connections[player] = player:GetAttributeChangedSignal("SuitcaseCount"):Connect(function()
			if Runs.GetRun(player) == run and (player:GetAttribute("SuitcaseCount") or 0) > 0 then
				Funnels.RunStep(player, run, 3)
			end
		end)
	end)
	Rooms.OnDoorOpened(function(_, player: Player, run)
		Funnels.RunStep(player, run, 2)
	end)
	Runs.OnPlayerLeftRun(function(run, player: Player, kind: string)
		if connections[player] then connections[player]:Disconnect(); connections[player] = nil end
		if kind == "Extracted" and (player:GetAttribute("LastRunSuitcases") or 0) > 0 then
			Funnels.RunStep(player, run, 4)
		end
	end)
end

function FunnelService.Start() end
return FunnelService
