--!strict
-- Studio harness running the real ItemService with a controllable clock and simulated players.
-- The rescue slice: when a player's own Malaise reaches Malaise.HighValue (the red bar), a personal
-- slice appears just inside the room after the one that player is in; once per Rescue.Cooldown.
return function(source: string, config: any): any
	local globals = getfenv()
	local cases, checks = 0, 0
	local failures = {}
	local threshold = config.Malaise.HighValue
	local function check(value: boolean, message: string)
		checks += 1
		assert(value, message)
	end
	local function signal()
		local callbacks = {}
		return {
			Connect = function(_, fn) table.insert(callbacks, fn) end,
			Fire = function(_, ...) for _, fn in callbacks do fn(...) end end,
		}
	end
	local function fixture(count: number?): any
		local now = 100
		local owned, players, membership, rooms, roomOf = {}, {}, {}, {}, {}
		local created, left
		local function instance(class: string): any
			local value = Instance.new(class)
			table.insert(owned, value)
			return value
		end
		for i = 1, count or 1 do
			local character = instance("Model")
			local root = instance("Part")
			root.Name, root.Position, root.Parent = "HumanoidRootPart", Vector3.new(0, 3, -4), character
			local humanoid = instance("Humanoid")
			humanoid.Parent = character
			local attrs = { Malaise = 0 }
			local changed = {}
			local player = {
				UserId = i, Parent = true, Character = character, attrs = attrs, root = root,
				GetAttribute = function(_, name) return attrs[name] end,
				SetAttribute = function(_, name, value)
					attrs[name] = value
					if changed[name] then changed[name]:Fire() end
				end,
				GetAttributeChangedSignal = function(_, name)
					changed[name] = changed[name] or signal()
					return changed[name]
				end,
			}
			table.insert(players, player)
			roomOf[player] = 1
		end
		for index = 1, 6 do
			local room = instance("Model")
			room.Name = "Room_" .. index
			local entrance = instance("Part")
			entrance.Name, entrance.Size, entrance.CFrame = "Entrance", Vector3.new(12, 8, 1), CFrame.new(0, 4, -index * 40)
			entrance.Parent, room.PrimaryPart = room, entrance
			rooms[index] = room
		end
		local run: any = { seed = 123, players = players, data = {}, tutorial = false }
		for _, player in players do membership[player] = run end
		local function child(self, name) return assert(self[name], name) end
		local remotes = { WaitForChild = child, EatPizza = { OnServerEvent = signal() } }
		local shared = { WaitForChild = child, Config = "Config", PizzaSchedule = "Schedule" }
		local services = {
			WaitForChild = child, RoomService = "Rooms", PowerService = "Power", RunService = "Runs",
			FlashlightService = "Flashlight", MalaiseService = "Malaise",
			Parent = { WaitForChild = child, Util = { WaitForChild = child, Feedback = "Feedback" } },
		}
		local modules = {
			Config = config, Schedule = {}, Power = {}, Flashlight = {},
			Feedback = { Send = function(...) end },
			Malaise = { Relieve = function(player, amount)
				local value = player.attrs.Malaise or 0
				if value <= 0 then return false end
				player.attrs.Malaise = math.max(0, value - amount)
				return true
			end },
			Rooms = {
				GetRoom = function(_, index) return rooms[index] end,
				GetPlayerRoomIndex = function(_, player) return roomOf[player] end,
				OnRoomGenerated = function(_) end,
			},
			Runs = {
				GetRun = function(player) return membership[player] end,
				IsInTransition = function(player) return player.transition == true end,
				OnRunCreated = function(fn) created = fn end,
				OnPlayerLeftRun = function(fn) left = fn end,
			},
		}
		local storage = instance("Folder")
		local items = instance("Folder")
		items.Name, items.Parent = "Items", storage
		for _, name in { "Battery", "PizzaSlice" } do
			local model, part, prompt = instance("Model"), instance("Part"), instance("ProximityPrompt")
			model.Name, model.Parent = name, items
			part.Name, part.Anchored, part.CanCollide = "Root", true, false
			part.Parent, model.PrimaryPart, prompt.Parent = model, part, part
		end
		local props, pizzaProps = instance("Folder"), instance("Folder")
		props.Name, props.Parent, pizzaProps.Name, pizzaProps.Parent = "Props", storage, "Pizza", props
		local openBox, base = instance("Model"), instance("Part")
		openBox.Name, openBox.Parent, base.Name, base.Parent = "OpenEmpty", pizzaProps, "PizzaBox", openBox
		local engine = {
			CollectionService = game:GetService("CollectionService"),
			RunService = { IsStudio = function() return true end },
			Players = { GetPlayers = function() return players end, PlayerAdded = signal(), PlayerRemoving = signal() },
			ReplicatedStorage = { WaitForChild = child, Shared = shared, Remotes = remotes },
			ServerStorage = storage,
		}
		local compiled = assert(loadstring(source))
		setfenv(compiled, setmetatable({
			game = { GetService = function(_, name) return assert(engine[name], name) end },
			script = { Parent = services }, require = function(key) return assert(modules[key], key) end,
			os = { clock = function() return now end },
		}, { __index = globals }))
		local service = compiled()
		service.Init()
		created(run)
		local f: any = { players = players, rooms = rooms, run = run, service = service }
		-- A Malaise change, as MalaiseService's tick writes it.
		function f.malaise(player: any, value: number) player:SetAttribute("Malaise", value) end
		function f.inRoom(player: any, index: number)
			roomOf[player] = index
			player.root.Position = rooms[index].PrimaryPart.Position + Vector3.new(0, -1, -4)
		end
		function f.advance(seconds: number) now += seconds end
		function f.slices(index: number?): { Model }
			local found = {}
			for _, value in rooms[index or 2]:GetChildren() do
				if value:GetAttribute("RescuePizza") then table.insert(found, value) end
			end
			return found
		end
		function f.nextRun()
			for _, player in players do left(run, player) end
			run = { seed = 456, players = players, data = {} }
			created(run)
			for _, player in players do membership[player] = run end
			f.run = run
		end
		function f.otherRun(player: any) membership[player] = {} end
		function f.eatCarried(player: any) remotes.EatPizza.OnServerEvent:Fire(player) end
		function f.cleanup() for _, value in owned do value:Destroy() end end
		return f
	end
	local function case(name: string, body: (any) -> (), players: number?)
		cases += 1
		local f = fixture(players)
		local ok, failure = pcall(body, f)
		f.cleanup()
		if not ok then table.insert(failures, name .. ": " .. tostring(failure)) end
	end
	case("red bar threshold, no door needed", function(f)
		f.malaise(f.players[1], threshold - 0.01)
		check(#f.slices() == 0, "Below the red bar must not trigger rescue")
		f.malaise(f.players[1], threshold)
		check(#f.slices(1) == 0 and #f.slices(2) == 1, "Rescue did not appear in the next room")
	end)
	case("personal slice at doorway floor", function(f)
		f.rooms[2].PrimaryPart.CFrame = CFrame.new(20, 4, 30) * CFrame.Angles(0, math.pi / 2, 0)
		f.malaise(f.players[1], 95)
		local slice = assert(f.slices()[1])
		local position = f.rooms[2].PrimaryPart.CFrame:PointToObjectSpace(slice:GetPivot().Position)
		check((position - Vector3.new(0, -4, -config.Pizza.Rescue.DoorOffset)).Magnitude < 0.001, "Wrong doorway placement")
		check(slice:GetAttribute("PickupOwner") == 1 and game.CollectionService:HasTag(slice, "PersonalPickup"), "Slice is not private")
	end)
	case("follows the player's own room", function(f)
		f.inRoom(f.players[1], 3)
		f.malaise(f.players[1], 80)
		check(#f.slices(2) == 0 and #f.slices(4) == 1, "Rescue not after the player's own room")
	end)
	case("ten minute cooldown boundary", function(f)
		f.malaise(f.players[1], 80)
		f.advance(config.Pizza.Rescue.Cooldown - 0.01)
		f.malaise(f.players[1], 81)
		check(#f.slices() == 1, "Cooldown expired early")
		f.advance(0.01)
		f.malaise(f.players[1], 82)
		check(#f.slices() == 2, "Cooldown did not expire on time")
	end)
	case("cooldown survives a new run", function(f)
		f.malaise(f.players[1], 80)
		f.nextRun()
		f.malaise(f.players[1], 85)
		check(#f.slices() == 1, "Starting a run reset the cooldown")
	end)
	case("four critical teammates, each their own slice", function(f)
		for _, player in f.players do f.malaise(player, 90) end
		local slices, owners = f.slices(), {}
		for _, slice in slices do owners[slice:GetAttribute("PickupOwner")] = true end
		check(#slices == 4 and owners[1] and owners[2] and owners[3] and owners[4], "Missing personal multiplayer slices")
		check((slices[1]:GetPivot().Position - slices[2]:GetPivot().Position).Magnitude > 0.1, "Slices overlap")
	end, 4)
	case("teammates spread through the rooms", function(f)
		f.inRoom(f.players[2], 4)
		f.malaise(f.players[1], 80)
		f.malaise(f.players[2], 80)
		check(#f.slices(2) == 1 and f.slices(2)[1]:GetAttribute("PickupOwner") == 1, "Leader's slice misplaced")
		check(#f.slices(5) == 1 and f.slices(5)[1]:GetAttribute("PickupOwner") == 2, "Teammate's slice misplaced")
	end, 2)
	case("independent cooldowns", function(f)
		f.malaise(f.players[1], 80)
		f.malaise(f.players[2], 80)
		check(#f.slices() == 2, "Cooldown was shared between players")
	end, 2)
	case("teammates cannot take or eat reserved slice", function(f)
		f.players[2].attrs.Malaise = 20
		f.malaise(f.players[1], 95)
		local slice = assert(f.slices()[1])
		f.inRoom(f.players[1], 2)
		f.inRoom(f.players[2], 2)
		f.service.DebugEatSlice(f.players[2], slice)
		f.service.DebugTakeSlice(f.players[2], slice)
		check(slice.Parent ~= nil and f.players[2].attrs.Malaise == 20 and f.players[2].attrs.PizzaCount == 0, "Teammate stole rescue")
		f.service.DebugEatSlice(f.players[1], slice)
		check(slice.Parent == nil and f.players[1].attrs.Malaise == 95 - config.Pizza.Relief, "Owner could not eat rescue")
		f.service.DebugTakeSlice(f.players[1], slice)
		check(f.players[1].attrs.PizzaCount == 0, "Slice was consumed twice")
	end, 2)
	case("owner can save and eat later", function(f)
		f.malaise(f.players[1], 95)
		f.inRoom(f.players[1], 2)
		f.service.DebugTakeSlice(f.players[1], f.slices()[1])
		check(f.players[1].attrs.PizzaCount == 1, "Take did not award pizza")
		f.eatCarried(f.players[1])
		check(f.players[1].attrs.PizzaCount == 0 and f.players[1].attrs.Malaise == 95 - config.Pizza.Relief, "Carried rescue could not be eaten")
	end)
	case("tutorial pizza must be taken then eaten", function(f)
		local player = f.players[1]
		f.malaise(player, 95)
		f.inRoom(player, 2)
		local slice = f.slices()[1]
		slice:SetAttribute("TutorialPizza", true)
		local taken, eaten = 0, 0
		f.service.OnPizzaTaken(function(who, item)
			check(who == player and item:GetAttribute("TutorialPizza") == true, "Tutorial take callback lost the pickup")
			taken += 1
		end)
		f.service.OnPizzaEaten(function(who) check(who == player, "Wrong eater"); eaten += 1 end)
		f.service.DebugEatSlice(player, slice)
		check(slice.Parent ~= nil and player.attrs.Malaise == 95, "Tutorial pizza was eaten off the floor")
		f.service.DebugTakeSlice(player, slice)
		check(player.attrs.PizzaCount == 1 and taken == 1 and eaten == 0, "Taking tutorial pizza did not notify the lesson")
		f.eatCarried(player)
		check(player.attrs.PizzaCount == 0 and player.attrs.Malaise == 95 - config.Pizza.Relief and eaten == 1, "Eating tutorial pizza did not finish the lesson")
	end)
	case("full inventory preserves slice for eating", function(f)
		f.malaise(f.players[1], 95)
		f.inRoom(f.players[1], 2)
		local slice = f.slices()[1]
		f.players[1].attrs.PizzaCount = config.Pizza.MaxCarried
		f.service.DebugTakeSlice(f.players[1], slice)
		check(slice.Parent ~= nil, "Full inventory destroyed the rescue")
		f.service.DebugEatSlice(f.players[1], slice)
		check(f.players[1].attrs.Malaise == 95 - config.Pizza.Relief, "Full inventory blocked eating")
	end)
	case("distance and run membership are checked", function(f)
		f.malaise(f.players[1], 95)
		local slice = f.slices()[1]
		f.players[1].root.Position = Vector3.new(500, 3, -4)
		f.service.DebugEatSlice(f.players[1], slice)
		check(slice.Parent ~= nil and f.players[1].attrs.Malaise == 95, "Distant rescue was consumed")
		f.inRoom(f.players[1], 2)
		f.otherRun(f.players[1])
		f.service.DebugEatSlice(f.players[1], slice)
		check(slice.Parent ~= nil and f.players[1].attrs.Malaise == 95, "Rescue transferred into another run")
	end)
	case("missing destination does not consume cooldown", function(f)
		local entrance = f.rooms[2].PrimaryPart
		f.rooms[2].PrimaryPart = nil
		f.malaise(f.players[1], 80)
		f.rooms[2].PrimaryPart = entrance
		f.malaise(f.players[1], 81)
		check(#f.slices() == 1, "Failed placement consumed cooldown")
	end)
	case("normal pizza random streams stay unchanged", function(f)
		f.malaise(f.players[1], 80)
		check(f.run.data.Items.pizzaRng:NextNumber() == Random.new(133):NextNumber(), "Rescue changed normal slice RNG")
		check(f.run.data.Items.scheduleRng:NextNumber() == Random.new(142):NextNumber(), "Rescue changed normal supply schedule")
	end)
	for _, attribute in { "Downed", "CoopDowned", "Spectating", "ExitBlackout", "InWing" } do
		case("inactive player: " .. attribute, function(f)
			f.players[1].attrs[attribute] = if attribute == "InWing" then 4 else true
			f.malaise(f.players[1], 90)
			check(#f.slices() == 0, "Inactive player received rescue")
		end)
	end
	for _, flag in { "tutorial", "ended" } do
		case("excluded run: " .. flag, function(f)
			f.run[flag] = true
			f.malaise(f.players[1], 90)
			check(#f.slices() == 0, "Excluded run received rescue")
		end)
	end
	return { Cases = cases, Checks = checks, Failures = failures }
end
