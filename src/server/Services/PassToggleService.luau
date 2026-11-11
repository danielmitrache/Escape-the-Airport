--!strict
-- Passes marked Toggle (Config.Monetization.Passes) can be turned off and back on by the player who
-- owns them, from the ITEM SHOP: the client fires Remotes/PassToggle with the pass Id, only in the
-- hangar. Off passes are saved in the profile (PassesOff) and published as PassOff_<Id>, which Perks
-- reads.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config") :: ModuleScript) :: any
local Services = script.Parent
local DataService = require(Services:WaitForChild("DataService") :: ModuleScript) :: any
local PerkEvents = require(Services.Parent:WaitForChild("Util"):WaitForChild("PerkEvents") :: ModuleScript) :: any

local PassToggleService = {}

-- Server-side limit between two requests.
local COOLDOWN = 0.25

local togglePasses: { [string]: boolean } = {}
local lastRequest: { [Player]: number } = {}

local function publish(player: Player, data: any)
	for id in togglePasses do
		local off = data.PassesOff[id] == true
		if (player:GetAttribute(`PassOff_{id}`) == true) ~= off then
			player:SetAttribute(`PassOff_{id}`, if off then true else nil)
			PerkEvents.Fire(player)
		end
	end
end

local function onRequest(player: Player, id: unknown)
	local time = os.clock()
	if time - (lastRequest[player] or 0) < COOLDOWN then
		return
	end
	lastRequest[player] = time
	local profile = DataService.GetProfile(player)
	if not profile or typeof(id) ~= "string" or player:GetAttribute("RunId") ~= nil then
		return
	end
	if togglePasses[id] and player:GetAttribute(`Pass_{id}`) == true then
		local data = profile.Data
		data.PassesOff[id] = if data.PassesOff[id] then nil else true
		publish(player, data)
	end
end

function PassToggleService.Init()
	for _, pass in Config.Monetization.Passes do
		if pass.Toggle then
			togglePasses[pass.Id] = true
		end
	end
	local remote = (ReplicatedStorage:WaitForChild("Remotes") :: Folder):WaitForChild("PassToggle") :: RemoteEvent
	remote.OnServerEvent:Connect(onRequest)
	DataService.OnLoaded(function(player: Player, profile: any)
		publish(player, profile.Data)
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		lastRequest[player] = nil
	end)
end

function PassToggleService.Start() end

return PassToggleService
