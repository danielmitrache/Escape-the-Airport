--!strict
-- Studio only: "/allghosts" in chat puts one ghost of every type into the inventory (storage) of the
-- player who typed it, to look at the models. Saved like any other ghost; the Registry is untouched.
-- "/starter" grants the STARTER PACK's ghost again, as a purchase would.

local Players = game:GetService("Players")
local RunServiceRoblox = game:GetService("RunService")
local TextChatService = game:GetService("TextChatService")

local Server = script.Parent.Parent
local HatchService = require(Server:WaitForChild("Services"):WaitForChild("HatchService") :: ModuleScript) :: any
local Feedback = require(Server:WaitForChild("Util"):WaitForChild("Feedback") :: ModuleScript) :: any

local GhostGrantCommand = {}

function GhostGrantCommand.Init()
	if not RunServiceRoblox:IsStudio() then
		return
	end
	local command = Instance.new("TextChatCommand")
	command.Name = "GhostGrantCommand"
	command.PrimaryAlias = "/allghosts"
	command.Triggered:Connect(function(source: TextSource)
		local player = Players:GetPlayerByUserId(source.UserId)
		if not player or player:GetAttribute("DataLoaded") ~= true then
			return
		end
		local count = HatchService.DebugGrantAll(player)
		Feedback.Send(player, "Toast", { text = `/allghosts: {count} ghosts added to the inventory` })
		print(`[GhostGrantCommand] {player.Name}: +{count} ghosts in storage`)
	end)
	command.Parent = TextChatService
	-- "/starter": the STARTER PACK's ghost again (the pack itself is one per player), cut scene included.
	local starter = Instance.new("TextChatCommand")
	starter.Name = "StarterGhostCommand"
	starter.PrimaryAlias = "/starter"
	starter.Triggered:Connect(function(source: TextSource)
		local player = Players:GetPlayerByUserId(source.UserId)
		if player and player:GetAttribute("DataLoaded") == true then
			HatchService.GrantStarterGhost(player)
		end
	end)
	starter.Parent = TextChatService
end

return GhostGrantCommand
