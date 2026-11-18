--!strict
-- Exercise district payments, both run-ending paths, real flashlight drain and shop previews.
return function(config: any, sources: { [string]: string }): any
	local checks = 0
	local function check(value: boolean, message: string)
		checks += 1
		assert(value, message)
	end
	local function signal()
		local listeners = {}
		return {
			Connect = function(_, fn) table.insert(listeners, fn) end,
			Fire = function(_, ...) for _, fn in listeners do fn(...) end end,
		}
	end
	local function child(self, name) return self[name] or name end
	local attrs, packets = {}, {}
	local humanoid = { Health = 100, Died = signal() }
	local player: any = {
		Name = "RunBalance", Parent = true, CharacterAdded = signal(),
		Character = { WaitForChild = function() return humanoid end },
		GetAttribute = function(_, name) return attrs[name] end,
		SetAttribute = function(_, name, value) attrs[name] = value end,
	}
	local players = { GetPlayers = function() return { player } end, PlayerAdded = signal(), PlayerRemoving = signal() }
	local shared = { WaitForChild = child, Config = "Config", TerminalProgression = "TerminalProgression" }
	local util = { WaitForChild = child }
	local services = { WaitForChild = child, Parent = { WaitForChild = child, Util = util } }
	local engine = { Players = players, ReplicatedStorage = { WaitForChild = child, Shared = shared } }
	local modules: any = {
		Config = config,
		RoomService = { GetReachedGate = function() return attrs.ReachedGate end, GetRoom = function() return nil end },
		Teleport = {}, PerkEvents = {},
		Perks = { Get = function() return attrs.MilesMult or 1 end },
		Feedback = { Send = function(_, kind, payload) table.insert(packets, { kind = kind, payload = payload }) end },
	}
	local environment = setmetatable({
		game = { GetService = function(_, name) return assert(engine[name], name) end },
		script = { Parent = services },
		require = function(name) return assert(modules[name], name) end,
		workspace = { FindFirstChildWhichIsA = function() return nil end },
		Instance = { new = function() return { Destroy = function() end } end },
		task = { spawn = function(fn, ...) fn(...) end, wait = function() return 0 end },
		print = function() end,
	}, { __index = getfenv() })
	local function loadSource(source: string)
		local compiled = assert(loadstring(source))
		setfenv(compiled, environment)
		return compiled()
	end
	services.Config = "Config"
	local progression = loadSource(sources.Progression)
	modules.TerminalProgression = progression
	for _, sample in {
		{ 1, 10, 10000 }, { 1, 11, 20000 }, { 1, 20, 110000 }, { 1, 25, 160000 },
		{ 1, 26, 260000 }, { 1, 50, 2660000 }, { 1, 51, 3660000 }, { 1, 80, 32660000 },
		{ 1, 81, 42660000 }, { 11, 17, 60000 }, { 11, 26, 240000 },
		{ 26, 35, 900000 }, { 51, 60, 9000000 }, { 81, 90, 90000000 },
		{ 81, 81, 0 }, { 81, 80, 0 }, { 81, 120, 390000000 },
	} do
		check(progression.RewardCash(sample[1], sample[2]) == sample[3], `Wrong reward for {sample[1]} -> {sample[2]}`)
	end
	check(progression.RewardGates(81, 90) == 9, "Advanced gate count changed")
	local runs = loadSource((sources.Runs:gsub("return RunService%s*$", [[
RunService.SeedTestRun = function(player, run) playerRuns[player] = run end
return RunService
]])))
	runs.Init()
	local function seed(start: number, reached: number)
		attrs = { Miles = 123, ReachedGate = reached }
		table.clear(packets)
		local run = { id = 1, slot = 1, startGate = start, players = { player }, folder = { Destroy = function() end } }
		runs.SeedTestRun(player, run)
	end
	for _, sample in { { "Extracted", 110000 }, { "Fainted", 55000 }, { "Left", 0 } } do
		seed(1, 20)
		runs.End(player, sample[1], "balance regression")
		check(attrs.Miles == 123 + sample[2] and attrs.LastRunMiles == sample[2], "Wrong run balance")
		check(packets[1].payload.miles == sample[2], "Feedback disagrees with payment")
		check(runs.GetRun(player) == nil, "Paid run remained active")
		runs.End(player, sample[1], "duplicate end")
		check(attrs.Miles == 123 + sample[2], "Run paid twice")
	end
	seed(11, 17)
	attrs.MilesMult = 2
	runs.End(player, "Fainted", "double cash regression")
	check(attrs.LastRunMiles == 60000, "Cash multiplier was lost")
	seed(11, 17)
	humanoid.Died:Fire()
	check(attrs.Miles == 30123 and attrs.LastRunMiles == 30000, "Character death did not pay fail cash")
	check(packets[1].payload.miles == 30000 and attrs.LastRunResult == "Fainted", "Death feedback omitted payout")
	humanoid.Died:Fire()
	check(attrs.Miles == 30123, "Character death paid twice")
	local battery
	for _, product in config.Shop.Products do if product.Id == "Battery" then battery = product end end
	assert(battery, "Missing battery upgrade")
	check(#battery.Prices == 10, "Battery must retain ten upgrades")
	modules.ShopService = { GetBonus = function() return (attrs.Upgrade_Battery or 0) * battery.PerLevel end }
	modules.RunService = runs
	local flashlight = loadSource((sources.Flashlight:gsub("return FlashlightService%s*$", [[
FlashlightService.Drain = drain
return FlashlightService
]])))
	local preview = loadSource(sources.Preview)
	for level = 0, 10 do
		local seconds = 40 + 5 * level
		attrs.Upgrade_Battery, attrs.FlashlightBattery, attrs.FlashlightOn = level, 100, true
		flashlight.Drain(seconds - 0.25)
		check(attrs.FlashlightBattery > 0 and attrs.FlashlightOn, `Battery emptied early at level {level}`)
		flashlight.Drain(0.25 + 0.000001)
		check(attrs.FlashlightBattery == 0 and attrs.FlashlightOn == false, `Wrong duration at level {level}`)
		local expected = if level == 10 then "Battery: 90s" else `Battery: {seconds} >>> {seconds + 5}s`
		check(preview.Text(battery, level) == expected, `Shop preview disagrees at level {level}`)
	end
	return { Checks = checks, Result = "PASS" }
end
