--!strict
-- Run only in Studio with two real clients beside an untouched, ordinary suitcase and free slots.
-- No teleports: client-owned characters must be moved by the clients before invoking RunTester.
local Players = game:GetService("Players")
local Services = script.Parent.Parent.Services
local Runs = require(Services.RunService)
local Suitcases = require(Services.SuitcaseService)
local Perks = require(game:GetService("ReplicatedStorage").Shared.Perks)
local QA = {}

-- A single Studio client can inspect the real co-op pose/HUD/expiry. It cannot validate a camera
-- following another client or teammate interaction; use two real clients for those checks.
function QA.PreviewFaint(player: Player): boolean
	assert(game:GetService("RunService"):IsStudio(), "Studio only")
	local run = assert(Runs.GetRun(player), "Enter a run and finish the arrival first")
	assert(#run.players == 1 and not Runs.IsInTransition(player), "Single-client preview only")
	run.data.CoopGroupSize = 2
	require(Services.ExitService).Faint(player, "Studio co-op pose preview")
	assert(player:GetAttribute("Spectating") == true, "Spectate did not start immediately")
	assert(player:GetAttribute("CoopReviveOpen") == true, "Rescue minute missing")
	local humanoid = assert(player.Character):FindFirstChildOfClass("Humanoid")
	assert(humanoid and not humanoid.Sit and humanoid.PlatformStand, "Body is sitting instead of lying down")
	return true
end

function QA.Revive(helper: Player, target: Player): string
	assert(game:GetService("RunService"):IsStudio(), "Studio only")
	local Revives = require(Services.ReviveService)
	assert(target:GetAttribute("CoopDowned") == true, "Faint the target in a group run first (no Guardian Angel or stored token)")
	assert(target:GetAttribute("DownedDuration") == 60)
	assert(target:GetAttribute("Spectating") == true, "Spectate must begin before rescue")
	local bags = target:GetAttribute("CarriedSuitcases")
	local malaise = target:GetAttribute("Malaise")
	assert(Revives.DebugHelp(helper, target), "Place a standing teammate within range, with no wall between them")
	task.wait(1)
	assert(target:GetAttribute("Malaise") == malaise, "Malaise rose while downed")
	Revives.DebugHelp(helper, target, true)
	task.wait(4.3)
	assert(target:GetAttribute("Downed") == true, "Cancelled hold still revived the target")
	assert(Revives.DebugHelp(helper, target), "Hold could not restart after cancellation")
	task.wait(5.3)
	assert(target:GetAttribute("Downed") ~= true, "A full uninterrupted hold did not revive")
	assert(target:GetAttribute("TeammateReviveUsed") == true, "Per-run revive allowance was not consumed")
	assert(target:GetAttribute("CarriedSuitcases") == bags, "Revive changed carried suitcases")
	assert(((target:GetAttribute("ReviveShieldUntil") :: number?) or 0) > workspace:GetServerTimeNow(), "Missing revive shield")
	assert(((target:GetAttribute("Malaise") :: number?) or 100) < 35, "Malaise did not reset to 30")
	assert(not Revives.DebugHelp(helper, target), "A standing target accepted another revive")
	return "PASS: 60 s downed, frozen Malaise, cancellation, restarted 5 s hold, inventory, shield and allowance"
end

function QA.Pickup(model: Model): string
	assert(game:GetService("RunService"):IsStudio(), "Studio only")
	local players = Players:GetPlayers()
	assert(#players >= 2, "Start at least two Studio clients")
	local first, second = players[1], players[2]
	local run = assert(Runs.GetRun(first), "Enter a group run first")
	assert(Runs.GetRun(second) == run, "Both clients must share the run")
	assert(model:GetAttribute("PickupOwner") == nil, "Use a shared suitcase")
	assert(model.PrimaryPart and model:IsDescendantOf(run.folder), "Use a suitcase in this run")
	local counts: { [Player]: number } = {}
	for _, player in { first, second } do
		assert(not model:GetAttribute(`Taken_{player.UserId}`), "Use an untouched suitcase")
		local character = assert(player.Character)
		local root = character:FindFirstChild("HumanoidRootPart") :: BasePart
		assert(root and (root.Position - (model.PrimaryPart :: BasePart).Position).Magnitude <= 8, "Move both clients beside the suitcase")
		counts[player] = (player:GetAttribute("SuitcaseCount") :: number?) or 0
		assert(counts[player] < Perks.MaxSuitcases(player), "Each client needs a free slot")
	end
	Suitcases.DebugTake(first, model)
	assert(model.Parent and model:GetAttribute(`Taken_{first.UserId}`) == true, "First pickup must keep the shared model")
	assert(not model:GetAttribute(`Taken_{second.UserId}`), "First pickup must not consume the second player's copy")
	for _, player in { first, second } do
		Suitcases.DebugTake(player, model)
		Suitcases.DebugTake(player, model)
		assert(player:GetAttribute("SuitcaseCount") == counts[player] + 1, "Duplicate pickup changed inventory")
		assert(model:GetAttribute(`Taken_{player.UserId}`) == true)
	end
	return "PASS: both clients took the same suitcase exactly once; the shared model remains"
end

return QA
