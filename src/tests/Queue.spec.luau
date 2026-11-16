--!strict
-- Studio regression harness: execute with the real QueueService source and Config table.
-- Only engine boundary objects are mocked; camera validation, gaze and delayed attacks are real.
return function(source: string, config: any, revamp: any?): any
	local checks, cases = 0, 0
	local failures = {}
	local globals = getfenv()
	local function check(value: boolean, message: string)
		checks += 1
		assert(value, message)
	end
	local function signal()
		local listeners = {}
		return {
			Connect = function(_, callback) table.insert(listeners, callback) end,
			Fire = function(_, ...) for _, callback in listeners do callback(...) end end,
		}
	end
	local function fixture(seed: number?): any
		local now, blocked, transitioning = 100, false, false
		local counts = { attacks = 0, deaths = 0 }
		local delayed, owned = {}, {}
		local function instance(class: string): any
			local item = Instance.new(class)
			table.insert(owned, item)
			return item
		end
		local character = instance("Model")
		local root = instance("Part")
		root.Name, root.Position, root.Parent = "HumanoidRootPart", Vector3.new(0, 3, 20), character
		local humanoid = instance("Humanoid")
		humanoid.Parent = character
		local attrs = {}
		local player = {
			Character = character, Parent = true, Name = "QueueRegression",
			GetAttribute = function(_, key) return attrs[key] end,
			SetAttribute = function(_, key, value) attrs[key] = value end,
		}
		local run = { seed = seed or 123, startGate = 1, data = {}, players = { player } }
		local currentRun: any = run
		local runs = {
			GetRun = function(_) return currentRun end,
			GetRuns = function() return if currentRun then { currentRun } else {} end,
			IsInTransition = function(_) return transitioning end,
			OnRunCreated = function(callback) callback(run) end,
			OnPlayerLeftRun = function(_) end,
		}
		local function child(self, name) return assert(self[name], name) end
		local function remote()
			return { OnServerEvent = signal(), FireClient = function(...) counts.attacks += 1 end }
		end
		local remotes = { WaitForChild = child, QueueLook = remote(), CameraLook = remote(), QueueTaken = remote() }
		local shared = {
			WaitForChild = child, Config = "Config", TerminalProgression = "Progression",
			RunRevamp = "Revamp", GodMode = "GodMode", Perks = "Perks",
		}
		local generated = signal()
		local modules = {
			Config = config,
			Progression = { IsArrival = function(...) return false end },
			Revamp = revamp or { Bag = function(_) return {} end },
			GodMode = { IsActive = function(_) return attrs.DebugGodMode == true end },
			Perks = { Get = function(_, _) return attrs.GazeMult or 1 end },
			Rooms = { OnRoomGenerated = function(callback) generated:Connect(callback) end, OnDoorOpened = function(_) end },
			Runs = runs,
			Exit = { Faint = function(...) counts.deaths += 1 end },
		}
		local services = { WaitForChild = child, RoomService = "Rooms", RunService = "Runs", ExitService = "Exit" }
		local storage = instance("Folder")
		local entities = instance("Folder")
		entities.Name, entities.Parent = "Entities", storage
		local prefab = instance("Model")
		prefab.Name, prefab.Parent = "QueueFigure", entities
		local primary = instance("Part")
		primary.Parent, prefab.PrimaryPart = prefab, primary
		local wall = instance("Part")
		wall.Transparency = 0
		local engineServices = {
			Players = { GetPlayers = function() return { player } end, PlayerRemoving = signal() },
			ReplicatedStorage = { WaitForChild = child, Shared = shared, Remotes = remotes },
			ServerStorage = storage,
		}
		local environment = setmetatable({
			game = { GetService = function(_, name) return assert(engineServices[name], name) end },
			script = { Parent = services },
			require = function(token) return assert(modules[token], token) end,
			os = { clock = function() return now end },
			workspace = {
				GetServerTimeNow = function() return now end,
				Raycast = function(...) return if blocked then { Instance = wall } else nil end,
			},
			task = {
				delay = function(seconds, callback) table.insert(delayed, { at = now + seconds, callback = callback }) end,
				defer = function(callback) callback() end,
			},
			print = function(...) end,
		}, { __index = globals })
		local compiled = assert(loadstring((source:gsub("return QueueService%s*$", "QueueService._Step = step\nreturn QueueService"))))
		setfenv(compiled, environment)
		local service = compiled()
		service.Init()
		local queue = {
			room = instance("Model"), phase = "Shown", vanishAt = math.huge,
			figure = instance("Model"), position = Vector3.zero, gaze = {}, gazeAt = {}, state = run.data.Queue,
		}
		run.data.Queue.queues[10] = queue
		local toward, away = Vector3.new(0, 0, -1), Vector3.new(0, 0, 1)
		local f: any = { counts = counts, player = player, queue = queue, attrs = attrs, run = run }
		function f.generate(index: number, attributes: any?, noPoints: boolean?): any
			local room = instance("Model")
			for key, value in attributes or {} do room:SetAttribute(key, value) end
			if not noPoints then
				local spawns = instance("Folder")
				spawns.Name, spawns.Parent = "Spawns", room
				local point = instance("Attachment")
				point.Name, point.Parent = "Queue_1", spawns
			end
			generated:Fire(room, index, run)
			return room
		end
		function f.report(direction: Vector3?, sentAt: number?)
			remotes.QueueLook.OnServerEvent:Fire(player, root.Position + Vector3.new(0, 1.5, 0), direction or toward, sentAt or now)
			-- For comparison, old source receives its old shared camera channel as well.
			remotes.CameraLook.OnServerEvent:Fire(player, root.Position + Vector3.new(0, 1.5, 0), direction or toward, sentAt or now)
		end
		function f.advance(seconds: number, facing: Vector3?, report: boolean?)
			for _ = 1, math.floor(seconds / 0.05 + 0.5) do
				now += 0.05
				if report ~= false then f.report(facing) end
				service._Step(0.05)
				local i = 1
				while i <= #delayed do
					if delayed[i].at <= now + 0.00001 then
						local event = table.remove(delayed, i)
						event.callback()
					else i += 1 end
				end
			end
		end
		function f.away() now += 0.001; f.report(away) end
		function f.now() return now end
		function f.step(seconds: number) now += seconds; service._Step(seconds) end
		function f.stallThenReport(seconds: number) now += seconds; f.report(); service._Step(seconds) end
		function f.wall(value: boolean) blocked = value end
		function f.transition() transitioning = true end
		function f.leave() currentRun = { data = {}, players = { player } } end
		function f.respawn() player.Character = instance("Model") end
		function f.secondEye()
			run.data.Queue.queues[12] = {
				room = instance("Model"), phase = "Shown", vanishAt = math.huge,
				figure = instance("Model"), position = Vector3.new(40, 0, 20), gaze = {}, gazeAt = {}, state = run.data.Queue,
			}
		end
		function f.cleanup() for _, item in owned do item:Destroy() end end
		f.report()
		return f
	end
	local function case(name: string, body: (any) -> (), seed: number?)
		cases += 1
		local f = fixture(seed)
		local ok, failure = pcall(body, f)
		f.cleanup()
		if not ok then table.insert(failures, name .. ": " .. tostring(failure)) end
	end
	case("look away resets exposure", function(f)
		f.advance(1)
		check((f.queue.gaze[f.player] or 0) > 0.8, "Stare did not accumulate")
		f.away()
		check((f.queue.gaze[f.player] or 0) == 0 and f.attrs.QueueGaze == 0, "Gaze survived looking away")
		f.advance(1)
		check(f.counts.attacks == 0, "Separate glances accumulated into an attack")
	end)
	case("turn just below threshold", function(f)
		f.advance(1.45)
		f.away()
		f.advance(0.8, Vector3.new(0, 0, 1))
		check(f.counts.attacks == 0 and f.counts.deaths == 0, "Turned player was attacked")
	end)
	case("dodge during lunge", function(f)
		f.advance(1.6)
		check(f.counts.attacks == 1, "Lunge did not start")
		f.away()
		f.advance(0.7, Vector3.new(0, 0, 1))
		check(f.counts.deaths == 0, "Delayed attack killed after turning away")
	end)
	case("continued stare remains lethal", function(f)
		f.advance(2.2)
		check(f.counts.attacks == 1 and f.counts.deaths == 1, "Unbroken stare was not lethal exactly once")
	end)
	case("server stall adds no gaze", function(f)
		f.stallThenReport(1.8)
		check(f.counts.attacks == 0, "One camera sample was charged for a server stall")
	end)
	case("long report gap resets exposure", function(f)
		f.advance(1)
		f.step(0.6)
		f.report()
		check((f.queue.gaze[f.player] or 0) == 0 and f.counts.attacks == 0, "Missing input counted as continuous gaze")
	end)
	case("missing lunge input prevents death", function(f)
		f.advance(1.6)
		f.advance(0.8, nil, false)
		check(f.counts.deaths == 0, "Stale lunge report was lethal")
	end)
	case("old and reordered reports cannot restore gaze", function(f)
		f.advance(1)
		local old = f.now()
		f.advance(0.05, Vector3.new(0, 0, 1))
		f.report(nil, old)
		check((f.queue.gaze[f.player] or 0) == 0, "Reordered stare replaced the newer turn")
		f.report(nil, f.now() - 1)
		check((f.queue.gaze[f.player] or 0) == 0, "Expired packet restored gaze")
	end)
	case("invalid camera input cannot restore gaze", function(f)
		f.advance(1)
		f.away()
		f.report(nil, f.now() + 5)
		f.report(Vector3.zero)
		f.report(Vector3.new(math.huge, 0, 0))
		f.report(nil, 0 / 0)
		check((f.queue.gaze[f.player] or 0) == 0, "Invalid camera input restored gaze")
	end)
	case("occlusion resets exposure", function(f)
		f.advance(1)
		f.wall(true)
		f.advance(0.1)
		check((f.queue.gaze[f.player] or 0) == 0 and f.attrs.QueueGaze == 0, "Wall did not break gaze")
	end)
	for _, action in { "leave", "respawn", "transition" } do
		case("no delayed death after " .. action, function(f)
			f.advance(1.6)
			f[action]()
			f.advance(0.8)
			check(f.counts.deaths == 0, "Old attack affected changed player state")
		end)
	end
	case("multiple eyes retain highest warning", function(f)
		f.secondEye()
		f.advance(1)
		check((f.attrs.QueueGaze or 0) > 0.5, "Other eye cleared the active warning")
	end)
	case("mask still slows gaze", function(f)
		f.attrs.GazeMult = 0.5
		f.advance(2)
		check(f.counts.attacks == 0, "Mask did not slow gaze")
		f.advance(1.2)
		check(f.counts.attacks == 1, "Mask prevented every attack")
	end)
	for _, attr in { "Downed", "Spectating", "ExitBlackout" } do
		case(attr .. " clears gaze", function(f)
			f.advance(1)
			f.attrs[attr] = true
			f.advance(0.1)
			check((f.queue.gaze[f.player] or 0) == 0, "Inactive player retained gaze")
		end)
	end
	if revamp then
		for seed = 1, 32 do
			case(`fixed quotas and gas exclusions, seed {seed}`, function(f)
				local totals = { 0, 0, 0 }
				local last = -math.huge
				for index = 1, 80 do
					local gas = index % 6 == seed % 6
					local room = f.generate(index, { PurgeVents = gas, BlindSpot = index % 13 == 0 })
					if room:GetAttribute("Queue") then
						check(index >= 10, "Eye appeared before room 10")
						check(index ~= last + 1, "Consecutive eyes")
						check(index < 26 or not gas, "Eye shared a gas room in 26-80")
						local band = if index <= 25 then 1 elseif index <= 50 then 2 else 3
						totals[band] += 1
						last = index
					end
				end
				check(totals[1] == 1 and totals[2] == 2 and totals[3] == 3, "Wrong fixed encounter counts")
			end, seed)
		end
		case("excluded rooms preserve the entire quota", function(f)
			for index = 26, 38 do
				local attributes = if index % 3 == 0 then { PurgeVents = true }
					elseif index % 3 == 1 then { BlindSpot = true } else {}
				local room = f.generate(index, attributes, index % 3 == 2)
				check(not room:GetAttribute("Queue"), "Eye used an excluded room")
			end
			local total = 0
			for index = 39, 50 do
				if f.generate(index):GetAttribute("Queue") then total += 1 end
			end
			check(total == 2, "Excluded rooms consumed the quota")
		end)
		case("81+ keeps 15 percent and permits gas", function(f)
			local total, last = 0, -math.huge
			for index = 81, 280 do
				if f.generate(index, { PurgeVents = true }):GetAttribute("Queue") then
					total += 1
					check(index ~= last + 1, "Consecutive eyes in endless")
					last = index
				end
			end
			check(total == 30, "Expected 30 eyes in 200 eligible gas rooms")
		end)
	end
	return { Cases = cases, Checks = checks, Failures = failures }
end
