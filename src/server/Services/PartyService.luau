--!strict
-- Parties (M9): who boards a run together. A party is made in the hangar by invitation, never at a
-- terminal, so strangers never join a run uninvited. Its leader's ENTER takes every member who is in
-- the hangar (TerminalService); without a party, ENTER is a solo run, at once.
--
-- Remotes/Party, client -> server:
--   "Invite", target       the leader (or someone with no party) invites a player in the hangar
--   "Respond", inviter, ok accept or decline a pending invite
--   "Leave"                leave your party
--   "Kick", target         the leader removes a member
-- server -> client:
--   "Invited", inviter, expiresAt  /  "InviteGone", inviter  /  "Notice", text
-- Members carry PartyLeader (the leader's UserId) and PartyMembers ("id,id,...", in join order).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = (require(ReplicatedStorage.Shared.Config) :: any).Coop
local RunService = require(script.Parent.RunService) :: any

local PartyService = {}

type Party = { members: { Player } }
local parties: { [Player]: Party } = {}
-- invites[target][inviter] = server time it expires
local invites: { [Player]: { [Player]: number } } = {}
local lastInvite: { [Player]: number } = {}
local remote: RemoteEvent

local function notice(player: Player, text: string)
	if player.Parent then
		remote:FireClient(player, "Notice", text)
	end
end

local function publish(party: Party)
	local ids = {}
	for _, member in party.members do
		table.insert(ids, tostring(member.UserId))
	end
	local leader = party.members[1]
	for _, member in party.members do
		if member.Parent then
			member:SetAttribute("PartyLeader", if #party.members > 1 then leader.UserId else nil)
			member:SetAttribute("PartyMembers", if #party.members > 1 then table.concat(ids, ",") else nil)
		end
	end
end

local function clearAttributes(player: Player)
	if player.Parent then
		player:SetAttribute("PartyLeader", nil)
		player:SetAttribute("PartyMembers", nil)
	end
end

local function leave(player: Player)
	local party = parties[player]
	if not party then
		return
	end
	parties[player] = nil
	local index = table.find(party.members, player)
	if index then
		table.remove(party.members, index)
	end
	clearAttributes(player)
	-- The next member in line leads; a party of one is no party.
	if #party.members == 1 then
		local last = party.members[1]
		parties[last] = nil
		clearAttributes(last)
		notice(last, "YOUR PARTY BROKE UP")
	elseif #party.members > 1 then
		publish(party)
		for _, member in party.members do
			notice(member, `{string.upper(player.DisplayName)} LEFT THE PARTY`)
		end
	end
end

local function inHangar(player: Player): boolean
	return player.Parent ~= nil and player:GetAttribute("DataLoaded") == true and player:GetAttribute("RunId") == nil
end

-- Everyone who boards with this player: the party (leader first), or just the player.
function PartyService.GetMembers(player: Player): { Player }
	local party = parties[player]
	return if party then table.clone(party.members) else { player }
end

function PartyService.GetLeader(player: Player): Player
	local party = parties[player]
	return if party then party.members[1] else player
end

local function invite(inviter: Player, target: any)
	if typeof(target) ~= "Instance" or not target:IsA("Player") or target == inviter or target.Parent ~= Players then
		return
	end
	local now = workspace:GetServerTimeNow()
	if now - (lastInvite[inviter] or 0) < Config.InviteCooldown then
		return
	end
	lastInvite[inviter] = now
	if not inHangar(inviter) or not inHangar(target) then
		notice(inviter, "INVITE FROM THE HANGAR, TO SOMEONE IN THE HANGAR")
		return
	end
	if RunService.IsTutorialNext(inviter) then
		notice(inviter, "FINISH THE TUTORIAL FIRST")
		return
	end
	if PartyService.GetLeader(inviter) ~= inviter then
		notice(inviter, "ONLY THE PARTY LEADER CAN INVITE")
		return
	end
	local members = PartyService.GetMembers(inviter)
	if table.find(members, target) then
		return
	end
	if #members >= Config.MaxGroup then
		notice(inviter, "YOUR PARTY IS FULL")
		return
	end
	if RunService.IsTutorialNext(target) then
		notice(inviter, `{string.upper(target.DisplayName)} HAS NOT FINISHED THE TUTORIAL`)
		return
	end
	invites[target] = invites[target] or {}
	local expires = now + Config.InviteSeconds
	invites[target][inviter] = expires
	remote:FireClient(target, "Invited", inviter, expires)
	notice(inviter, `INVITE SENT TO {string.upper(target.DisplayName)}`)
end

local function respond(target: Player, inviter: any, accept: any)
	if typeof(inviter) ~= "Instance" or not inviter:IsA("Player") then
		return
	end
	local pending = invites[target]
	local expires = pending and pending[inviter]
	if not pending or not expires then
		return
	end
	pending[inviter] = nil
	if accept ~= true then
		notice(inviter, `{string.upper(target.DisplayName)} DECLINED`)
		return
	end
	if workspace:GetServerTimeNow() > expires or inviter.Parent ~= Players then
		notice(target, "THAT INVITE EXPIRED")
		return
	end
	if not inHangar(target) then
		return
	end
	-- Joins the inviter's party as it is now (whoever leads it), if there is still room.
	local party = parties[inviter]
	if party and table.find(party.members, target) then
		return
	end
	if party and #party.members >= Config.MaxGroup then
		notice(target, "THAT PARTY IS FULL")
		return
	end
	leave(target)
	if not party then
		party = { members = { inviter } }
		parties[inviter] = party
	end
	local joined = party :: Party
	table.insert(joined.members, target)
	parties[target] = joined
	publish(joined)
	for _, member in joined.members do
		notice(member, if member == target then `YOU JOINED {string.upper(joined.members[1].DisplayName)}'S PARTY` else `{string.upper(target.DisplayName)} JOINED THE PARTY`)
	end
end

local function kick(leader: Player, target: any)
	local party = parties[leader]
	if not party or party.members[1] ~= leader or typeof(target) ~= "Instance" or target == leader then
		return
	end
	if not table.find(party.members, target :: Player) then
		return
	end
	leave(target :: Player)
	notice(target :: Player, "YOU WERE REMOVED FROM THE PARTY")
end

function PartyService.Init()
	remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Party") :: RemoteEvent
	remote.OnServerEvent:Connect(function(player: Player, action: any, a: any, b: any)
		if action == "Invite" then
			invite(player, a)
		elseif action == "Respond" then
			respond(player, a, b)
		elseif action == "Leave" then
			leave(player)
		elseif action == "Kick" then
			kick(player, a)
		end
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		leave(player)
		invites[player] = nil
		lastInvite[player] = nil
		for target, pending in invites do
			if pending[player] then
				pending[player] = nil
				if target.Parent then
					remote:FireClient(target, "InviteGone", player)
				end
			end
		end
	end)
end

function PartyService.Start() end

return PartyService
