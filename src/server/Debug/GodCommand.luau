--!strict
local Players = game:GetService("Players")
local TextChatService = game:GetService("TextChatService")
local GodMode = require(game.ReplicatedStorage.Shared.GodMode)
local Server = script.Parent.Parent
local Movement = require(Server.Util.Movement)
local Feedback = require(Server.Util.Feedback)
local Keys = require(Server.Services.KeycardService)
local Command = {}

local function applyCharacter(player: Player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not character or not humanoid then return end
	local shield = character:FindFirstChild("DebugGodShield")
	if GodMode.IsActive(player) then
		if not shield then
			local forceField = Instance.new("ForceField")
			forceField.Name, forceField.Visible, forceField.Parent = "DebugGodShield", false, character
		end
		humanoid.Health = humanoid.MaxHealth
	elseif shield then
		shield:Destroy()
	end
	Movement.Refresh(player)
end

function Command.SetEnabled(player: Player, enabled: boolean): boolean
	if not GodMode.CanUse(player) then return false end
	player:SetAttribute("DebugGodMode", if enabled then true else nil)
	Keys.RefreshMasterKey(player)
	if enabled then
		player:SetAttribute("Malaise", 0)
		player:SetAttribute("QueueGaze", 0)
		if player:GetAttribute("Downed") then
			player:SetAttribute("Downed", nil)
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			if root and root:IsA("BasePart") then root.Anchored = false end
			Feedback.Send(player, "Revived", {how = "GodMode", shield = 0})
		end
	end
	applyCharacter(player)
	Feedback.Send(player, "Toast", {text = if enabled then "GOD MODE ON / INVINCIBLE / 2x SPEED / INFINITE MASTER KEY" else "GOD MODE OFF"})
	return true
end

function Command.Init()
	local command = Instance.new("TextChatCommand")
	command.Name, command.PrimaryAlias = "GodCommand", "/god"
	command.Triggered:Connect(function(source: TextSource)
		local player = Players:GetPlayerByUserId(source.UserId)
		if player then Command.SetEnabled(player, not GodMode.IsActive(player)) end
	end)
	command.Parent = TextChatService
	local function watch(player: Player)
		player.CharacterAdded:Connect(function(character)
			if character:WaitForChild("Humanoid", 10) then applyCharacter(player) end
		end)
		if player.Character then applyCharacter(player) end
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do watch(player) end
end

function Command.Start() end

return Command
