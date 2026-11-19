--!strict
-- The community group's reward (Config.Group): one free suitcase of RewardRarity, once per player,
-- for being a member. The shop's last card prompts the join on the client (GroupService) and then
-- asks here (Remotes/ClaimGroupReward, with how the prompt closed, for analytics); membership is
-- checked here, never taken from the client. Already a member from before? The same button claims.
-- GroupRewardClaimed is on the Player and saved by DataService.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = (require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config") :: ModuleScript) :: any).Group
local Services = script.Parent
local HatchService = require(Services:WaitForChild("HatchService") :: ModuleScript) :: any
local DataService = require(Services:WaitForChild("DataService") :: ModuleScript) :: any
local Feedback = require(Services.Parent:WaitForChild("Util"):WaitForChild("Feedback") :: ModuleScript) :: any
local Funnels = require(Services.Parent.Util.AnalyticsFunnels)

local GroupRewardService = {}

-- How the join prompt closed, as the client reports it (Enum.GroupMembershipStatus names).
local PROMPT_RESULTS = { None = true, Joined = true, JoinRequestPending = true, AlreadyMember = true }

local lastClaim: { [Player]: number } = {}
local busy: { [Player]: boolean } = {}

local function claim(player: Player, result: unknown)
	if Config.Id == 0 or player:GetAttribute("DataLoaded") ~= true then return end
	local now = os.clock()
	if busy[player] or now - (lastClaim[player] or -math.huge) < Config.ClaimCooldown then return end
	lastClaim[player] = now
	if typeof(result) == "string" and PROMPT_RESULTS[result] then
		Funnels.Event(player, "GroupPrompt", 1, { CustomField01 = result,
			CustomField02 = if player:GetAttribute("GroupRewardClaimed") == true then "claimed before" else "unclaimed" })
	end
	if player:GetAttribute("GroupRewardClaimed") == true then return end
	busy[player] = true
	local ok, member = pcall(player.IsInGroupAsync, player, Config.Id)
	busy[player] = nil
	if not player.Parent then return end
	if not ok then
		Feedback.Send(player, "PurchaseFailed", { reason = "COULD NOT CHECK THE GROUP, TRY AGAIN" })
		return
	end
	if not member then
		Feedback.Send(player, "PurchaseFailed", { reason = if result == "JoinRequestPending" then "WAITING FOR THE GROUP TO ACCEPT YOU" else "JOIN THE GROUP FIRST" })
		return
	end
	local profile = DataService.GetProfile(player)
	if not profile then return end
	-- Claimed first, then given: a second request cannot slip in between.
	player:SetAttribute("GroupRewardClaimed", true)
	profile.Data.GroupRewardClaimed = true
	local gate = math.max(1, (player:GetAttribute("BestGate") :: number?) or 1)
	HatchService.Deliver(player, { { rarity = Config.RewardRarity, gate = gate } })
	profile:Save()
	Feedback.Send(player, "Toast", { text = `THANKS FOR JOINING! FREE {string.upper(Config.RewardRarity)} SUITCASE ADDED TO YOUR RACK` })
	Funnels.Event(player, "GroupReward", 1, { CustomField01 = Config.RewardRarity })
	print(`[GroupRewardService] {player.Name}: group reward ({Config.RewardRarity} suitcase)`)
end

function GroupRewardService.Init()
	local remote = (ReplicatedStorage:WaitForChild("Remotes") :: Folder):WaitForChild("ClaimGroupReward", 10) :: RemoteEvent?
	if remote then
		remote.OnServerEvent:Connect(claim)
	else
		warn("[GroupRewardService] Remotes/ClaimGroupReward is missing (restart rojo serve): the group reward cannot be claimed")
	end
	Players.PlayerRemoving:Connect(function(player: Player)
		lastClaim[player] = nil
		busy[player] = nil
	end)
end

function GroupRewardService.Start() end

return GroupRewardService
