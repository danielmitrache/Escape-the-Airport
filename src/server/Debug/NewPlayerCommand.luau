--!strict
-- /newplayer: makes your own profile exactly a first-time player's (the template), so the next join
-- goes through everything a new player sees: the loading screen, straight into the tutorial's run,
-- the assisted first runs, the first Announcement's help, the group offer. Your current profile is
-- kept in a backup first, and "/newplayer restore" puts it back. Either way you are kicked: rejoin
-- (in Studio, stop and press Play again) to start from it.
-- Only for Studio testers and the experience's owner (GodMode.CanUse). Game passes are Roblox's,
-- not the profile's, so an owned pass stays owned.

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TextChatService = game:GetService("TextChatService")

local GodMode = require(game:GetService("ReplicatedStorage").Shared.GodMode)
local Config = (require(game:GetService("ReplicatedStorage").Shared.Config) :: any).Data
local Server = script.Parent.Parent
local DataService = require(Server.Services.DataService) :: any
local Feedback = require(Server.Util.Feedback)

local Command = {}

local busy: { [Player]: boolean } = {}

local function backupStore(): DataStore
	local name = if RunService:IsStudio() then Config.StudioStoreName else Config.StoreName
	return DataStoreService:GetDataStore(name .. "_NewPlayerBackup")
end

local function becomeNew(player: Player)
	local profile = DataService.GetProfile(player)
	if not profile then return end
	-- The backup holds the game as it is right now, not as of the last autosave.
	DataService.Snapshot(player)
	-- Never overwrite a real backup with a fresh profile made by an earlier /newplayer.
	local ok, failure = pcall(function()
		backupStore():UpdateAsync(`Player_{player.UserId}`, function(old: any)
			if old and profile.Data.NewPlayerTest == true then return nil end
			return profile.Data
		end)
	end)
	if not ok then
		Feedback.Send(player, "Toast", { text = `/newplayer: could not save a backup ({failure}), nothing changed` })
		return
	end
	local fresh = DataService.NewProfileData()
	-- Marks the test profile, so a second /newplayer keeps the original backup.
	fresh.NewPlayerTest = true
	DataService.ReplaceAndKick(player, fresh, "You are a new player now. Rejoin to start from the very beginning. (/newplayer restore brings your profile back.)")
end

local function restore(player: Player)
	local ok, backup = pcall(function()
		return backupStore():GetAsync(`Player_{player.UserId}`)
	end)
	if not ok or type(backup) ~= "table" then
		Feedback.Send(player, "Toast", { text = "/newplayer restore: no backup found" })
		return
	end
	DataService.ReplaceAndKick(player, backup, "Your profile is back. Rejoin to continue.")
end

function Command.Init()
	local command = Instance.new("TextChatCommand")
	command.Name, command.PrimaryAlias = "NewPlayerCommand", "/newplayer"
	command.Triggered:Connect(function(source: TextSource, text: string)
		local player = Players:GetPlayerByUserId(source.UserId)
		if not player or not GodMode.CanUse(player) or busy[player] then return end
		busy[player] = true
		if string.find(string.lower(text), "restore", 1, true) then restore(player) else becomeNew(player) end
		busy[player] = nil
	end)
	command.Parent = TextChatService
	Players.PlayerRemoving:Connect(function(player: Player) busy[player] = nil end)
end

function Command.Start() end

return Command
