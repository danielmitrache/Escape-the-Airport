--!strict
-- Server -> client feedback events (Remotes/Feedback): what just happened, for clients to show and
-- play. Nothing here changes game state; clients decide nothing from it.
--   Pickup     { item: "Battery" | "Pizza" | "Keycard" | "MasterKey", position }
--   Suitcase   { rarity, position }                       (to the player who took it)
--   Announce   { text, rarity }                           (to everyone)
--   HatchStart { rarity, from, machine }                  (to everyone)
--   Ghost      { data, isNew, count, pad?, owner }        (to everyone; pad nil when let go)
--   Purchase   { id, name, level, max }  / PurchaseFailed { id, reason }
--   Collect    { amount, collector }                      (to everyone)
--   Record     { gate, previous }                         (to the player)
--   RunEnd     { kind: "Extracted" | "Fainted", gate }    (to the player, as the run ends)
--   Sold       { what, rarity, amount, position }        (to the seller)
--   TerminalGuide { gate }                               (to a player at a locked terminal: arrows to this one)

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Feedback = {}

local remote: RemoteEvent? = nil

local function getRemote(): RemoteEvent
	if not remote then
		remote = (ReplicatedStorage:WaitForChild("Remotes") :: Folder):WaitForChild("Feedback") :: RemoteEvent
	end
	return remote :: RemoteEvent
end

function Feedback.Send(player: Player, kind: string, payload: { [string]: any })
	if player.Parent then
		getRemote():FireClient(player, kind, payload)
	end
end

function Feedback.Broadcast(kind: string, payload: { [string]: any })
	getRemote():FireAllClients(kind, payload)
end

return Feedback
