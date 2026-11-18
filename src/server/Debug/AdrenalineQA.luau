--!strict
local RS = game:GetService("ReplicatedStorage")
local Services = script.Parent.Parent.Services
local Runs = require(Services.RunService)
local Adrenaline = require(Services.AdrenalineService)
local Rules = require(RS.Shared.AdrenalineRules)
local Config = require(RS.Shared.Config)
local Movement = require(script.Parent.Parent.Util.Movement)
local Shop = require(Services.ShopService)
local QA = {}

function QA.Integration(): any
	assert(game:GetService("RunService"):IsStudio(), "Studio only")
	local player = assert(game.Players:GetPlayers()[1], "A Studio player is required")
	assert(player:GetAttribute("DataLoaded") == true and not Runs.GetRun(player), "Loaded player outside a run required")
	local attributes = player:GetAttributes()
	local arrival = player.Character and player.Character:GetPivot()
	local report = {}
	local function ready()
		player:SetAttribute("AdrenalineReadyAt", 0)
		player:SetAttribute("AdrenalineUntil", 0)
		Movement.Refresh(player)
	end
	local ok, result = pcall(function()
		local product
		for _, p in Config.Shop.Products do if p.Id == "Adrenaline" then product = p end end
		assert(product and product.UnlockGate == 25 and #product.Prices == 5)
		for level = 1, 5 do
			local duration = Rules.Timing(level)
			assert(duration == 10 + (level - 1) * 3, `Wrong duration at level {level}`)
		end
		player:SetAttribute("TutorialStep", "Done")
		player:SetAttribute("Upgrade_Adrenaline", 1)
		assert(not Adrenaline.Use(player), "Adrenaline worked outside a run")
		assert(Runs.Enter(player, 1), "Could not enter test run")
		task.wait(1.6)
		local humanoid = assert(player.Character and player.Character:FindFirstChildOfClass("Humanoid"))
		ready()
		player:SetAttribute("Upgrade_Adrenaline", 0)
		assert(not Adrenaline.Use(player), "Unowned equipment activated")
		player:SetAttribute("Upgrade_Adrenaline", 1)
		local baseline = humanoid.WalkSpeed
		assert(Adrenaline.Use(player))
		assert(math.abs(humanoid.WalkSpeed - baseline * Config.Adrenaline.SpeedMultiplier) < 0.001, "Wrong speed multiplier")
		local deadline = player:GetAttribute("AdrenalineUntil") :: number
		local recharge = player:GetAttribute("AdrenalineReadyAt") :: number
		assert(math.abs(recharge - deadline - 90) < 0.001, "Cooldown must start after the burst")
		for _ = 1, 20 do assert(not Adrenaline.Use(player), "Activation spam bypassed cooldown") end
		task.wait(math.max(0, deadline - workspace:GetServerTimeNow()) + Config.Adrenaline.Tick + 0.2)
		assert(player:GetAttribute("AdrenalineUntil") == 0, "Expired burst did not clear")
		assert(math.abs(humanoid.WalkSpeed - baseline) < 0.001, "Speed did not restore")
		assert(not Adrenaline.Use(player), "Recharge was bypassed after expiry")
		for _, attribute in {"Downed", "Hidden", "ExitBlackout"} do
			ready()
			player:SetAttribute(attribute, true)
			assert(not Adrenaline.Use(player), `Activated while {attribute}`)
			player:SetAttribute(attribute, nil)
		end
		for level = 1, 5 do
			ready()
			player:SetAttribute("Upgrade_Adrenaline", level)
			player:SetAttribute("GasSlow", 0.6)
			Movement.Refresh(player)
			local gasBaseline = humanoid.WalkSpeed
			assert(Adrenaline.Use(player))
			local duration, cooldown = Rules.Timing(level)
			local untilTime = player:GetAttribute("AdrenalineUntil") :: number
			assert(math.abs(untilTime - workspace:GetServerTimeNow() - duration) < 0.1)
			assert(math.abs((player:GetAttribute("AdrenalineReadyAt") :: number) - untilTime - cooldown) < 0.001)
			assert(math.abs(humanoid.WalkSpeed - gasBaseline * Config.Adrenaline.SpeedMultiplier) < 0.001, "Gas penalty was replaced")
			table.insert(report, {Level = level, Duration = duration, Cooldown = cooldown})
		end
		assert(Shop.Export(player).Upgrades.Adrenaline == 5, "Upgrade missing from saved shop data")
		return {Levels = report, Speed = "1.5x", SpamAndStateGuards = "PASS", Expiry = "PASS", GasStacking = "PASS", SaveExport = "PASS"}
	end)
	if Runs.GetRun(player) then
		while Runs.IsInTransition(player) do task.wait(0.1) end
		Runs.End(player, "Left", "adrenaline QA cleanup")
	end
	assert(not Runs.GetRun(player), "Adrenaline QA could not leave run")
	local miles = player:GetAttribute("Miles")
	for name in player:GetAttributes() do if attributes[name] == nil then player:SetAttribute(name, nil) end end
	for name, value in attributes do player:SetAttribute(name, value) end
	player:SetAttribute("Miles", miles)
	if arrival and player.Character then player.Character:PivotTo(arrival) end
	Movement.Refresh(player)
	assert(ok, tostring(result))
	return result
end

return QA
