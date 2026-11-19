--!strict
-- A new player's first real runs (Util/NewPlayerAssist, Config.NewPlayerAssist). Counts each
-- player's real runs (RealRuns, saved by DataService; run.data.RealRunNumber says which one a run
-- is for each of its players) and keeps, for the client, AssistRoom (the room the player is in, in
-- any run, the tutorial's too: what gets marked) and, in real runs only, ExitIn: how many rooms from
-- there to the nearest usable EXIT ahead (0: this room). When none of the rooms built so far has
-- one, ExitIn is how many rooms ahead were looked at and ExitInAtLeast is true ("5+ ROOMS"). All
-- are cleared outside runs. The marks are for assisted runs and the tutorial only (the client checks).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = (require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config") :: ModuleScript) :: any).NewPlayerAssist
local Services = script.Parent
local RunService = require(Services:WaitForChild("RunService") :: ModuleScript) :: any
local RoomService = require(Services:WaitForChild("RoomService") :: ModuleScript) :: any

local NewPlayerAssistService = {}

local function clear(player: Player)
	if player:GetAttribute("AssistRoom") ~= nil then player:SetAttribute("AssistRoom", nil) end
	if player:GetAttribute("ExitIn") ~= nil then player:SetAttribute("ExitIn", nil) end
	if player:GetAttribute("ExitInAtLeast") ~= nil then player:SetAttribute("ExitInAtLeast", nil) end
end

-- An EXIT door in the room that can be used now (a challenge room's waits until it is cleared).
local function hasUsableExit(room: Model): boolean
	local door = room:FindFirstChild("ExitDoor")
	local panel = door and door:IsA("Model") and door.PrimaryPart
	local prompt = panel and panel:FindFirstChildOfClass("ProximityPrompt")
	return prompt ~= nil and prompt.Enabled
end

local function update(player: Player)
	local run = RunService.GetRun(player)
	if not run then
		clear(player)
		return
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local room = root and RoomService.GetRoomAt(run, root.Position) :: Model?
	local index = room and room:GetAttribute("RoomIndex") :: number?
	if not index then
		-- Between rooms (a doorway, a wing): keep the last answer.
		return
	end
	player:SetAttribute("AssistRoom", index)
	if run.tutorial then
		return
	end
	local exitIn: number? = nil
	local looked = 0
	for ahead = 0, Config.LookAhead do
		local candidate = RoomService.GetRoom(run, index + ahead) :: Model?
		if not candidate then
			break
		end
		looked = ahead + 1
		if hasUsableExit(candidate) then
			exitIn = ahead
			break
		end
	end
	player:SetAttribute("ExitIn", exitIn or looked)
	player:SetAttribute("ExitInAtLeast", exitIn == nil)
end

-- Studio only: "/assist" makes your next 3 real runs assisted again (RealRuns back to 0);
-- "/assist off" ends it (RealRuns = Config.Runs). Takes effect from the next run.
local function setupDebugCommand()
	if not game:GetService("RunService"):IsStudio() then
		return
	end
	local command = Instance.new("TextChatCommand")
	command.Name = "AssistCommand"
	command.PrimaryAlias = "/assist"
	command.Triggered:Connect(function(source: TextSource, text: string)
		local player = Players:GetPlayerByUserId(source.UserId)
		if not player or player:GetAttribute("DataLoaded") ~= true then return end
		local off = string.find(string.lower(text), "off", 1, true) ~= nil
		player:SetAttribute("RealRuns", if off then Config.Runs else 0)
		print(`[NewPlayerAssist] {player.Name}: RealRuns = {player:GetAttribute("RealRuns")} (next run {if off then "normal" else "assisted"})`)
	end)
	command.Parent = game:GetService("TextChatService")
end

function NewPlayerAssistService.Init()
	setupDebugCommand()
	-- Every run after the tutorial counts, solo or in a party, whatever terminal it starts from.
	-- The run's assistance was decided before this (its first rooms are built before anyone arrives).
	RunService.OnPlayerEnteredRun(function(run, player: Player)
		if run.tutorial or player:GetAttribute("DataLoaded") ~= true then
			return
		end
		local number = ((player:GetAttribute("RealRuns") :: number?) or 0) + 1
		player:SetAttribute("RealRuns", number)
		run.data.RealRunNumber = run.data.RealRunNumber or {}
		run.data.RealRunNumber[player] = number
	end)
	RunService.OnPlayerLeftRun(function(_, player: Player)
		if player.Parent then
			clear(player)
		end
	end)
end

function NewPlayerAssistService.Start()
	task.spawn(function()
		while true do
			task.wait(Config.UpdateInterval)
			for _, player in Players:GetPlayers() do
				if player:GetAttribute("RunId") ~= nil or player:GetAttribute("ExitIn") ~= nil then
					update(player)
				end
			end
		end
	end)
end

return NewPlayerAssistService
