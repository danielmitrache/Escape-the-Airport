--!strict
-- Group separation is measured in physical rooms. Only the rear receives pressure; doors stay free.
local Players = game:GetService("Players")
local Config = (require(game:GetService("ReplicatedStorage").Shared.Config) :: any).Coop
local Runs = require(script.Parent.RunService) :: any
local Rooms = require(script.Parent.RoomService) :: any
local Together = {}
local separatedAt: { [Player]: number } = {}
local attributes = { "CoopGap", "CoopRear", "CoopFront", "CoopRearNames", "CoopPressure", "CoopGraceUntil" }

local function clear(player: Player)
	separatedAt[player] = nil
	for _, attribute in attributes do player:SetAttribute(attribute, nil) end
end

local function standing(player: Player, run: any): boolean
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	return player.Parent ~= nil and Runs.GetRun(player) == run and not Runs.IsInTransition(player)
		and player:GetAttribute("Downed") ~= true and player:GetAttribute("Spectating") ~= true
		and humanoid ~= nil and humanoid.Health > 0 and root ~= nil and root:IsA("BasePart")
end

local function stepRun(run: any, now: number)
	local gates: { [Player]: number } = {}
	local rear, front, count = math.huge, -math.huge, 0
	if not run.ended and not run.tutorial and (run.data.CoopGroupSize or 1) > 1 then
		for _, player in run.players do
			if not standing(player, run) then continue end
			local gate = Rooms.GetPlayerRoomIndex(run, player)
			if gate then
				gates[player], count = gate, count + 1
				rear, front = math.min(rear, gate), math.max(front, gate)
			end
		end
	end
	local gap = front - rear
	local names = {}
	if count >= 2 and gap > Config.MaxRoomGap then
		for player, gate in gates do if gate == rear then table.insert(names, player.DisplayName) end end
		table.sort(names)
	end
	for _, player in run.players do
		local gate = gates[player]
		if #names == 0 or not gate then clear(player); continue end
		local behind = gate == rear
		player:SetAttribute("CoopGap", gap)
		player:SetAttribute("CoopRear", behind)
		player:SetAttribute("CoopFront", gate == front)
		player:SetAttribute("CoopRearNames", if gate == front then table.concat(names, ", ") else nil)
		if behind then
			local since = separatedAt[player] or now
			separatedAt[player] = since
			local elapsed = now - since - Config.TogetherGraceSeconds
			local rate = if elapsed < 0 then 0 else math.min(Config.TogetherMaxRise,
				Config.TogetherRisePerSecond * 2 ^ math.min(20, elapsed / Config.TogetherDoubleSeconds))
			player:SetAttribute("CoopGraceUntil", since + Config.TogetherGraceSeconds)
			player:SetAttribute("CoopPressure", rate)
		else
			separatedAt[player] = nil
			player:SetAttribute("CoopGraceUntil", nil)
			player:SetAttribute("CoopPressure", nil)
		end
	end
end

function Together.Init()
	local function watch(player: Player)
		for _, name in { "Downed", "Spectating", "ExitBlackout", "ReviveShieldUntil" } do
			player:GetAttributeChangedSignal(name):Connect(function()
				if name == "ReviveShieldUntil" or player:GetAttribute(name) == true then clear(player) end
			end)
		end
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do watch(player) end
	Players.PlayerRemoving:Connect(clear)
	Runs.OnPlayerEnteredRun(function(_run: any, player: Player) clear(player) end)
	Runs.OnPlayerLeftRun(function(run: any, player: Player)
		clear(player)
		stepRun(run, workspace:GetServerTimeNow())
	end)
end

function Together.Start()
	task.spawn(function()
		while true do
			task.wait(Config.TogetherTick)
			for _, run in Runs.GetRuns() do stepRun(run, workspace:GetServerTimeNow()) end
		end
	end)
end

function Together.DebugStep(run: any)
	assert(game:GetService("RunService"):IsStudio(), "Studio only")
	stepRun(run, workspace:GetServerTimeNow())
end

return Together
