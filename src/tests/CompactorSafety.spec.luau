--!strict
-- The factory wraps the actual compactor source with service adapters and a controllable clock.
-- Use real room geometry; fixtures remain outside Workspace and never affect an active run.
return function(factory: any, template: Model): any
	local results = {}
	local realTask = task
	for _, kind in {"contact", "timeout", "complete"} do
		local fixture = Instance.new("Folder")
		fixture.Name, fixture.Parent = "CompactorSafetyFixture", game:GetService("ServerStorage")
		local room = template:Clone()
		room.Parent = fixture
		local entrance = assert(room.PrimaryPart)
		local origin = entrance.CFrame * CFrame.new(0, -entrance.Size.Y / 2, 0)
		local machines = room:FindFirstChild("Challenge") :: Folder
		local ram = machines:FindFirstChild("Ram") :: BasePart
		local startFace = origin:PointToObjectSpace(ram.Position).Z + ram.Size.Z / 2
		local function participant(z: number): any
			local character = Instance.new("Model")
			local root = Instance.new("Part")
			root.Name, root.Size, root.Anchored = "HumanoidRootPart", Vector3.new(2, 2, 1), true
			root.CFrame, root.Parent = origin * CFrame.new(0, 3.2, z), character
			character.PrimaryPart, character.Parent = root, fixture
			Instance.new("Humanoid").Parent = character
			local attributes = {HasMasterKey = true, HasKeycard = true}
			return {Character = character, GetAttribute = function(_, name) return attributes[name] end}
		end
		local player, outside = participant(-3), participant(10)
		local outsideBefore = outside.Character:GetPivot()
		local run = {players = {player, outside}, ended = false, seed = 74192}
		local counts = {faints = 0, ends = 0, rewards = 0, teleports = 0, notices = 0}
		local time, steps, safety, activated = 0, 0, false, false
		local job: (() -> ())? = nil
		local turners: any
		local originals: {[BasePart]: CFrame} = {}
		for _, part in machines:GetDescendants() do
			if part:IsA("BasePart") then originals[part] = part.CFrame end
		end
		local rng = Random.new((run.seed + 20 * 131) % 2147483647)
		local realValves: {BasePart} = {}
		for zone = 1, 3 do realValves[zone] = machines:FindFirstChild(`Valve{zone}_{rng:NextInteger(1, 3)}`) :: BasePart end
		local function turn(box: BasePart)
			player.Character:PivotTo(box.CFrame * CFrame.new(0, 0, -2))
			turners[box](player)
		end
		local function advance(seconds: number?)
			time += seconds or 0.05
			steps += 1
			assert(steps < 5000, `Compactor {kind} never finished`)
			local phase = room:GetAttribute("CompactorPhase")
			if phase == "SafetyStop" then safety = true end
			if phase == "Running" and not activated and kind ~= "timeout" then
				activated = true
				if kind == "contact" then
					turn(realValves[1])
					local face = origin:PointToObjectSpace(ram.Position).Z + ram.Size.Z / 2
					player.Character:PivotTo(origin * CFrame.new(0, 3.2, face + 0.8))
				else
					for _, box in realValves do turn(box) end
				end
			elseif phase == "Starting" and safety then
				assert(room:GetAttribute("ChallengeCleared") ~= true and counts.rewards == 0, "Reset awarded completion")
				for part, cf in originals do assert((part.Position - cf.Position).Magnitude < 0.01, "Reset left machinery displaced") end
				for zone = 1, 3 do for k = 1, 3 do
					local box = assert(machines:FindFirstChild(`Valve{zone}_{k}`))
					assert((box:FindFirstChildOfClass("ProximityPrompt") :: ProximityPrompt).Enabled, "Reset left a valve disabled")
				end end
				run.ended = true -- Stop the fixture after verifying that another attempt can start.
			end
			if steps % 200 == 0 then realTask.wait() end
			return seconds or 0.05
		end
		local setup
		setup, turners = factory(
			{GetCurrentDoor = function() return 20 end},
			{GetRun = function() return run end, IsInTransition = function() return false end, End = function() counts.ends += 1 end},
			{PlaceReward = function() counts.rewards += 1 end},
			{Send = function(target) assert(target == player, "Notified a player outside the room"); counts.notices += 1 end},
			{To = function(character, cf) assert(character == player.Character, "Moved a player outside the room"); counts.teleports += 1; character:PivotTo(cf) end},
			{Faint = function() counts.faints += 1 end},
			{defer = function(callback) job = callback end, wait = advance},
			{clock = function() return time end}
		)
		local ok, failure = pcall(function()
			setup(room, 20, run)
			assert(job)()
			assert(counts.faints == 0 and counts.ends == 0, "Compactor still ends the run")
			assert(player:GetAttribute("HasMasterKey") and player:GetAttribute("HasKeycard"), "Compactor removed held keys")
			assert(outside.Character:GetPivot() == outsideBefore, "Compactor moved another room's participant")
			if kind == "complete" then
				assert(room:GetAttribute("ChallengeCleared") == true and room:GetAttribute("CompactorPhase") == "Cleared")
				assert(counts.rewards == 1 and counts.teleports == 0 and not safety, "Valve completion triggered a safety reset")
			else
				assert(safety and counts.teleports == 1 and counts.notices == 1, "Failure did not reset safely")
				local position = origin:PointToObjectSpace(player.Character:GetPivot().Position)
				assert(position.Z >= -6 and position.Z <= -2 and math.abs(position.X) < 6, "Reset missed the entrance")
			end
		end)
		fixture:Destroy()
		assert(ok, `{kind}: {tostring(failure)}`)
		table.insert(results, {scenario = kind, result = "PASS", steps = steps})
	end
	return results
end
