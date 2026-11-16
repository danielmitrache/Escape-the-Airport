--!strict
-- Cosmetic camera orientation only. Forward validated views exclusively to authorized spectators.
-- CameraLook also feeds The Queue; its original two arguments and gameplay handling are unchanged.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = (require(ReplicatedStorage.Shared.Config) :: any).Coop
local Runs = require(script.Parent.RunService) :: any
local View = {}
local remote: UnreliableRemoteEvent
local reportedAt: { [Player]: number } = {}

local function vector(value: unknown): boolean
	return typeof(value) == "Vector3" and (value :: Vector3).Magnitude < math.huge
end

local function report(player: Player, origin: unknown, direction: unknown, up: unknown, fov: unknown): number
	-- Queue-only reports have no up/FOV and are intentionally ignored by this cosmetic relay.
	if not vector(origin) or not vector(direction) or not vector(up) or typeof(fov) ~= "number"
		or not (fov >= 40 and fov <= 120) then return 0 end
	local forward, vertical = direction :: Vector3, up :: Vector3
	if not (forward.Magnitude > 0.5 and forward.Magnitude < 1.5 and vertical.Magnitude > 0.5 and vertical.Magnitude < 1.5)
		or math.abs(forward.Unit:Dot(vertical.Unit)) > 0.98 then return 0 end
	local run = Runs.GetRun(player)
	if not run or run.ended or (run.data.CoopGroupSize or 1) < 2 or player:GetAttribute("Downed") == true
		or player:GetAttribute("Spectating") == true or Runs.IsInTransition(player) then return 0 end
	local character = player.Character
	local head = character and character:FindFirstChild("Head")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not head or not head:IsA("BasePart") or not humanoid or humanoid.Health <= 0
		or ((origin :: Vector3) - head.Position).Magnitude > Config.SpectateMaxCameraDistance then return 0 end
	local now = workspace:GetServerTimeNow()
	if now - (reportedAt[player] or -math.huge) < Config.SpectateViewInterval * 0.5 then return 0 end
	reportedAt[player] = now
	local rotation = CFrame.lookAt(Vector3.zero, forward.Unit, vertical.Unit).Rotation
	local sent = 0
	for _, watcher in run.players do
		if watcher ~= player and watcher.Parent and Runs.GetRun(watcher) == run
			and watcher:GetAttribute("Spectating") == true and watcher:GetAttribute("SpectateTarget") == player.UserId
			and not Runs.IsInTransition(watcher) then
			remote:FireClient(watcher, player.UserId, rotation, fov, now)
			sent += 1
		end
	end
	return sent
end

function View.Init()
	remote = ReplicatedStorage.Remotes:WaitForChild("CameraLook") :: UnreliableRemoteEvent
	remote.OnServerEvent:Connect(report)
	Runs.OnPlayerLeftRun(function(_run: any, player: Player) reportedAt[player] = nil end)
	Players.PlayerRemoving:Connect(function(player: Player) reportedAt[player] = nil end)
end

function View.DebugReport(player: Player, origin: unknown, direction: unknown, up: unknown, fov: unknown): number
	assert(game:GetService("RunService"):IsStudio(), "Studio only")
	return report(player, origin, direction, up, fov)
end

function View.Start() end
return View
