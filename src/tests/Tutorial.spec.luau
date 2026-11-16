--!strict
-- The real tutorial state machine with engine/service boundaries mocked.
return function(source: string, config: any): any
	local checks = 0
	local function check(value: boolean, message: string)
		checks += 1
		assert(value, message)
	end
	local owned = {}
	local function instance(class, name, parent)
		local item = Instance.new(class)
		if name then item.Name = name end
		if parent then item.Parent = parent end
		table.insert(owned, item)
		return item
	end
	local function signal()
		local callbacks = {}
		return { Connect = function(_, fn) table.insert(callbacks, fn) end,
			Fire = function(_, ...) for _, fn in callbacks do fn(...) end end }
	end
	local function fixture()
		local clock, currentRun, occupied, door = 100, nil, 1, 1
		local attrs = { TutorialStep = "Terminal", DataLoaded = true, Miles = 160, PizzaCount = 0 }
		local player: any = { Name = "TutorialRegression", UserId = 123, Parent = true }
		function player:GetAttribute(key) return attrs[key] end
		function player:SetAttribute(key, value) attrs[key] = value end
		local character = instance("Model")
		local root = instance("Part", "HumanoidRootPart", character)
		root.Position = Vector3.new(0, 3, 0)
		player.Character = character
		local cell = instance("Model")
		local rack = instance("Folder", "LuggageRack", cell)
		local slots = instance("Folder", "HatchSlots", cell)
		local world = instance("Folder")
		local hangar = instance("Model", "Hangar", world)
		local function model(name, parent)
			local item = instance("Model", name, parent)
			item.PrimaryPart = instance("Part", "Root", item)
			return item
		end
		local gate = model("Departure_1", hangar); gate:SetAttribute("TerminalStartGate", 1)
		local laterGate = model("Departure_11", hangar); laterGate:SetAttribute("TerminalStartGate", 11)
		model("Shop", hangar)
		local rooms = {}
		for index = 1, 4 do
			local room = model(`Room_{index}`, world)
			model("Door", room)
			rooms[index] = room
		end
		local taken, eaten, continued, skipped = signal(), signal(), signal(), signal()
		local left, released, provider
		local profile = { Data = { TutorialRewards = {} }, Saved = {} }
		function profile:Save() self.Saved = { Cash = attrs.Miles, Step = attrs.TutorialStep } end
		local spawnCount, spiked, analytics, skipEvents = 0, 0, {}, {}
		local modules = {
			Config = config,
			RunService = { GetRun = function() return currentRun end,
				SetTutorialProvider = function(fn) provider = fn end, OnPlayerLeftRun = function(fn) left = fn end },
			RoomService = { GetRoom = function(_, index) return rooms[index] end, GetCurrentDoor = function() return door end,
				GetRoomAt = function() return rooms[occupied] end, OnRoomGenerated = function() end, OnDoorOpened = function() end },
			HangarService = { GetCell = function() return cell end },
			HatchService = { OnGhostReleased = function(fn) released = fn end },
			KeycardService = { GetCardPart = function() return nil end }, SuitcaseService = {}, ExitService = {},
			DataService = { GetProfile = function() return profile end },
			MalaiseService = { Set = function(_, value) attrs.Malaise = value; spiked += 1 end },
			ItemService = { OnPizzaTaken = function(fn) taken:Connect(fn) end, OnPizzaEaten = function(fn) eaten:Connect(fn) end,
				PlaceTutorialPizza = function(room)
					spawnCount += 1
					local pizza = model("PizzaSlice", room); pizza:SetAttribute("TutorialPizza", true); return pizza
				end },
			Funnels = { Onboarding = function(_, step) table.insert(analytics, step) end,
				Skipped = function(_, step) table.insert(skipEvents, step) end },
		}
		local function child(self, key) return assert(self[key], key) end
		local services: any = { WaitForChild = child, Parent = { Util = { AnalyticsFunnels = "Funnels" } } }
		for key in modules do services[key] = key end
		local shared = { WaitForChild = child, Config = "Config" }
		local engine = { Players = { PlayerRemoving = signal() }, RunService = { IsStudio = function() return false end },
			TextChatService = {}, ReplicatedStorage = { WaitForChild = child, Shared = shared, Remotes = { WaitForChild = child,
				TutorialContinue = { OnServerEvent = continued }, TutorialSkip = { OnServerEvent = skipped } } } }
		local factory = assert(loadstring(source:gsub("return TutorialService%s*$",
			"TutorialService._Tick = function(player) repair(player); refresh(player) end\nreturn TutorialService")))
		setfenv(factory, setmetatable({ game = { GetService = function(_, name) return assert(engine[name], name) end },
			script = { Parent = services }, require = function(key) return assert(modules[key], key) end,
			workspace = world, os = { clock = function() return clock end }, task = { spawn = function() end }, print = function() end,
		}, { __index = getfenv() }))
		local service = factory(); service.Init()
		attrs.CellIndex = 1
		local f: any = { attrs = attrs, player = player, service = service, profile = profile, cell = cell, analytics = analytics, skipEvents = skipEvents }
		function f.tick() service._Tick(player) end
		function f.enter()
			check(provider(player), "First terminal was not a tutorial")
			currentRun = { id = 1, tutorial = true, data = {} }; f.tick()
		end
		function f.door(index) door = index; f.tick() end
		function f.occupy(index) occupied = index; f.tick() end
		function f.taken()
			local slice = currentRun.data.Tutorial.Pizza
			attrs.PizzaCount = 1; slice:Destroy(); taken:Fire(player, slice)
		end
		function f.eat() attrs.PizzaCount = 0; attrs.Malaise = 45; eaten:Fire(player) end
		function f.extract()
			local run = currentRun; currentRun = nil; attrs.LastRunSuitcases = 1
			model("Suitcase", rack); left(run, player, "Extracted")
		end
		function f.machine()
			for _, item in rack:GetChildren() do item:Destroy() end
			local machine = instance("Part", "Machine", slots); machine:SetAttribute("State", "Running"); f.tick()
		end
		function f.release() cell:SetAttribute("MilesRate", 3); released(player) end
		function f.continue(step, waitSeconds) clock += waitSeconds or 0; continued:Fire(player, step) end
		function f.skip() skipped:Fire(player) end
		function f.fail() currentRun = nil; f.tick() end
		function f.counts() return spawnCount, spiked end
		return f
	end
	local ok, failure = pcall(function()
		check(config.Tutorial.UpgradeOrder[1] == "Battery" and config.Tutorial.UpgradeOrder[2] == "Malaise", "Wrong first upgrades")
		check(config.Shop.Products[1].Prices[1] + config.Shop.Products[2].Prices[1] == config.Tutorial.ExtractionCash, "Tutorial reward cannot fund the two upgrades")
		local f = fixture()
		f.enter(); check(f.attrs.TutorialStep == "Door1", "Entry did not advance")
		f.door(2); check(f.attrs.TutorialStep == "Flashlight", "First door did not teach flashlight")
		f.attrs.FlashlightOn = true; f.tick()
		check(f.attrs.TutorialStep == "PizzaPickup" and f.attrs.Malaise == nil, "Malaise spiked before entering the room")
		f.occupy(2)
		check(f.attrs.Malaise == 75 and f.attrs.TutorialTarget ~= nil, "Pizza lesson failed to spike Malaise or target the slice")
		f.tick(); f.tick()
		local spawned, spiked = f.counts()
		check(spawned == 1 and spiked == 1, "Tutorial duplicated pizza or repeated the spike")
		f.taken(); check(f.attrs.TutorialStep == "PizzaEat", "Taking pizza did not teach eating")
		f.attrs.Malaise = 30; f.tick()
		check(f.attrs.TutorialStep == "PizzaEat", "Relief without eating skipped the pizza lesson")
		f.attrs.Malaise = 0; f.tick()
		check(f.attrs.Malaise > 0 and f.attrs.TutorialStep == "PizzaEat", "Reset Malaise made carried pizza unusable")
		f.eat(); check(f.attrs.TutorialStep == "Door2", "Eating did not unlock progression")
		f.door(3); check(f.attrs.TutorialStep == "Keycard", "Staff room step missing")
		f.attrs.HasKeycard = true; f.tick(); check(f.attrs.TutorialStep == "Suitcase", "Keycard step missing")
		f.attrs.SuitcaseCount = 1; f.tick(); check(f.attrs.TutorialStep == "Door3", "Suitcase step missing")
		f.door(4); check(f.attrs.TutorialStep == "Exit", "Exit step missing")
		f.extract()
		check(f.attrs.TutorialStep == "UpgradeBattery" and f.attrs.Miles == 6000, "Extraction did not fund first upgrades")
		check(f.profile.Saved.Cash == 6000 and f.profile.Saved.Step == "UpgradeBattery", "Cash and tutorial milestone were not saved together")
		f.continue("Collection", 10)
		check(f.attrs.TutorialStep == "UpgradeBattery", "Client skipped action steps")
		f.attrs.Upgrade_Battery, f.attrs.Miles = 1, 3000; f.tick()
		check(f.attrs.TutorialStep == "UpgradeMalaise", "Battery purchase did not advance")
		f.attrs.Upgrade_Malaise, f.attrs.Miles = 1, 0; f.tick()
		check(f.attrs.TutorialStep == "Hatch", "Malaise purchase did not lead to hatch")
		f.machine(); check(f.attrs.TutorialStep == "Release", "Hatching did not lead to release")
		f.release(); check(f.attrs.TutorialStep == "FirstDoor", "Ghost release ended tutorial too early")
		f.continue("FirstDoor")
		check(f.attrs.TutorialStep == "FirstDoor", "Information advanced without reading time")
		for _, pair in { {"FirstDoor", "Income"}, {"Income", "UpgradeShop"}, {"UpgradeShop", "OtherDoors"}, {"OtherDoors", "Collection"}, {"Collection", "Done"} } do
			f.continue(pair[1], 3); check(f.attrs.TutorialStep == pair[2], "Missing hangar explanation: " .. pair[2])
		end
		check(f.attrs.TutorialTarget == nil and f.attrs.Miles == 0, "Completion left arrows or replayed cash")
		local skipped = fixture(); skipped.skip()
		check(skipped.attrs.TutorialStep == "Done" and skipped.attrs.Miles == 160, "Skip granted the tutorial reward")
		check(#skipped.skipEvents == 1 and #skipped.analytics == 0, "Skip falsely completed onboarding analytics")
		local failed = fixture(); failed.enter(); failed.fail()
		check(failed.attrs.TutorialStep == "Terminal", "Disconnected run could not restart")
		local replayed = fixture(); replayed.profile.Data.TutorialRewards.ExtractionCash = true
		replayed.enter(); replayed.extract()
		check(replayed.attrs.Miles == 160, "Replaying the tutorial farmed the extraction reward")
		local rich = fixture(); rich.attrs.Miles = 10000; rich.enter(); rich.extract()
		check(rich.attrs.Miles == 10000, "Tutorial reduced an existing cash balance")
		local legacy = fixture(); legacy.enter(); legacy.extract()
		legacy.profile.Data.TutorialRewards = {}; legacy.attrs.TutorialStep = "Hatch"; legacy.attrs.Miles = 160
		legacy.tick()
		check(legacy.attrs.TutorialStep == "UpgradeBattery" and legacy.attrs.Miles == 6000, "Old post-extraction save missed the new upgrade lesson")
	end)
	for _, item in owned do item:Destroy() end
	assert(ok, tostring(failure))
	return { Checks = checks, Failures = {} }
end
