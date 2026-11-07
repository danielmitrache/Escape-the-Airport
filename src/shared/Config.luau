--!strict
local Config = {
	Rooms = {
		InitialCount = 5,
		-- Opening door N ensures rooms exist up to N + Lookahead.
		Lookahead = 5,
		-- Opening door N deletes rooms with index < N - KeepBehind.
		KeepBehind = 3,
		MaxPlacementAttempts = 8,
		-- A model cannot reappear within this many previous rooms (relaxed if nothing else fits).
		RepeatWindow = 3,
		-- Chance that a Spawns/Prop_* point gets a prop.
		PropChance = 0.6,
		-- Share of rooms (not restrooms) with worn rugs on the floor, and how many at most.
		RugChance = 0.4,
		RugMaxPerRoom = 2,
		RugVariant = "PH_Carpet",
		TarmacTileSize = 512,
		-- Top of the tarmac, relative to the run's origin; sits under room floors.
		TarmacTopY = -1,
		-- nil picks a random seed per run; the seed is printed to Output.
		Seed = nil :: number?,
		-- Entrance of room 1, at floor level, relative to the run's origin.
		StartCFrame = CFrame.new(0, 0.1, -20),
		-- Rooms touch on a shared plane, so the overlap box is shrunk by this on each side.
		OverlapMargin = 0.5,
		-- Server-side limit, above the prompt's own range to tolerate latency.
		DoorMaxDistance = 14,
		-- Played at the door panel when a room's door opens: an automatic sliding door.
		DoorOpenSoundId = "rbxassetid://4496280365",
		DoorOpenVolume = 1,
		DoorOpenRollOffMax = 80,
		-- Seconds between checks of where players are (closing doors, deleting rooms).
		SyncInterval = 1,
	},
	Runs = {
		-- One slot per holding cell. A run lives in its own layer of the world: slot k at Y = k * SpacingY,
		-- because the generated path drifts in X and Z without limit and could reach another run sideways.
		MaxRuns = 6,
		SpacingY = 2000,
		-- Black screen when entering or leaving a run.
		FadeSeconds = 0.3,
		BlackSeconds = 1,
		-- Arrival in room 1: into the room from its Entrance, and above its floor.
		ArrivalDepth = 6,
		ArrivalHeight = 3,
		-- Every run pays this many Miles per gate reached: all of it through EXIT, this share after
		-- fainting, so no run is wasted.
		MilesPerGate = 15,
		FaintMilesShare = 0.5,
		-- Every this many gates, a run says how deep it has got.
		MilestoneEvery = 5,
	},
	Hangar = {
		-- Server-side limit for the terminal gate, above the prompt's own range to tolerate latency.
		GateMaxDistance = 14,
		-- Arrival next to the player's cell: above its Arrival point.
		ArrivalHeight = 3,
		-- The second line of a cell's sign, refreshed this often.
		HomeFormat = "HOLDING CELL %02d",
		InTerminalFormat = "IN TERMINAL — GATE %d",
		StatusInterval = 0.5,
		-- Applied locally while the player is in the hangar; the airport's values are Lighting's own.
		-- Warm and soft: amber fill instead of white, less contrast, a little haze to blur hard edges.
		Lighting = {
			Ambient = Color3.fromRGB(150, 128, 104),
			OutdoorAmbient = Color3.fromRGB(150, 132, 112),
			Brightness = 2.2,
			AtmosphereDensity = 0.12,
			AtmosphereHaze = 0.8,
			Saturation = 0.12,
			Contrast = -0.04,
			TintColor = Color3.fromRGB(255, 236, 212),
		},
		-- The storm only reaches the hangar through the roof.
		RainVolume = 0.08,
		ThunderVolume = 0.35,
	},
	Movement = {
		WalkSpeed = 16,
	},
	Suitcases = {
		-- From least to most rare. Models are ServerStorage/Suitcases/<Name>; Color tints the glow and the HUD.
		Rarities = {
			{ Name = "Common", Color = Color3.fromRGB(200, 200, 200), Glow = 0 },
			{ Name = "Uncommon", Color = Color3.fromRGB(110, 210, 110), Glow = 4 },
			{ Name = "Rare", Color = Color3.fromRGB(90, 160, 255), Glow = 6 },
			{ Name = "Epic", Color = Color3.fromRGB(190, 110, 255), Glow = 8 },
			{ Name = "Legendary", Color = Color3.fromRGB(255, 180, 60), Glow = 10 },
			{ Name = "Mythic", Color = Color3.fromRGB(255, 220, 90), Glow = 12 },
			{ Name = "Secret", Color = Color3.fromRGB(255, 110, 90), Glow = 12 },
		},
		-- Chances by depth (the room's gate), in the order of Rarities; each row holds from its MinGate.
		-- A wing draws from the row after its room's.
		Depth = {
			{ MinGate = 1, Weights = { 70, 25, 5, 0, 0, 0, 0 } },
			{ MinGate = 11, Weights = { 45, 33, 17, 5, 0, 0, 0 } },
			{ MinGate = 26, Weights = { 25, 32, 27, 13, 3, 0, 0 } },
			{ MinGate = 51, Weights = { 12, 25, 32, 21, 8, 1.9, 0.1 } },
			{ MinGate = 81, Weights = { 5, 18, 32, 27, 13, 4.5, 0.5 } },
		},
		-- One suitcase in every RoomsPerSuitcase rooms from MinRoomIndex on, in a random room of each
		-- stretch. Every dark wing has one besides.
		RoomsPerSuitcase = 3,
		-- The Lucky Charm upgrade makes every rarity from this one (3 = Rare) up likelier.
		LuckFrom = 3,
		MinRoomIndex = 2,
		MaxCarried = 3,
		-- Each carried suitcase takes this much off the walk speed.
		SlowPerSuitcase = 1.5,
		TakeSeconds = 1,
		-- Server-side limit, above the prompt's own range to tolerate latency.
		MaxDistance = 12,
		GlowBrightness = 1.2,
	},
	Data = {
		-- Studio tests write to their own store, so they never touch real players' data.
		StoreName = "PlayerData_v1",
		StudioStoreName = "PlayerData_Studio",
		-- While away, ghosts keep making Miles for at most this long.
		OfflineProductionHours = 2,
	},
	Shop = {
		-- Prices are per level, in order, and climb steeply: the late levels are long-term goals.
		-- (Ghosts make 1 to 300 Miles a second each, up to 8 of them.) Effect gets the level's share
		-- (a percentage when PerLevel is below 1); "per level" is added when there is more than one.
		Products = {
			{
				Id = "Battery",
				Name = "BIGGER BATTERY",
				Effect = "The flashlight lasts %d%% longer",
				PerLevel = 0.2,
				Prices = { 200, 900, 3500, 14000, 50000 },
			},
			{
				Id = "Malaise",
				Name = "MALAISE RESISTANCE",
				Effect = "Malaise rises %d%% slower",
				PerLevel = 0.08,
				Prices = { 200, 900, 3500, 14000, 50000 },
			},
			{
				Id = "Speed",
				Name = "WALKING SPEED",
				Effect = "+%d walking speed",
				PerLevel = 1,
				Prices = { 300, 1300, 5000, 20000, 70000 },
			},
			{
				Id = "StartPizza",
				Name = "PACKED LUNCH",
				Effect = "Start each run with %d more pizza slice",
				PerLevel = 1,
				Prices = { 1500, 7000, 30000 },
			},
			{
				Id = "StartMasterKey",
				Name = "SPARE MASTER KEY",
				Effect = "Start each run with a master key",
				PerLevel = 1,
				Prices = { 60000 },
			},
			{
				Id = "HatchSpeed",
				Name = "FASTER HATCHING",
				Effect = "Suitcases hatch %d%% faster",
				PerLevel = 0.08,
				Prices = { 2500, 10000, 40000, 150000, 500000 },
			},
			{
				Id = "Luck",
				Name = "LUCKY CHARM",
				Effect = "Rare and rarer suitcases are %d%% likelier",
				PerLevel = 0.2,
				Prices = { 5000, 20000, 80000, 300000, 1000000 },
			},
		},
		-- Server-side limit: buying only at the desk.
		MaxDistance = 20,
		BuyCooldown = 0.3,
		-- Studio only: "/miles 1000" in chat gives Miles.
		DebugCommand = "/miles",
	},
	-- The first-time tutorial: one fixed run, then the hatch, guided by arrows on the floor.
	Tutorial = {
		-- The run's rooms, in order: nothing; lights out (flashlight); STAFF ONLY with the keycard
		-- and a rare suitcase; a short corridor with EXIT. Its last door never opens.
		Rooms = { "Corridor_A", "WaitingRoom_A", "Security_A", "Corridor_B" },
		Seed = 20261107,
		DarkRoom = 2,
		LockedRoom = 3,
		SuitcaseRoom = 3,
		SuitcaseRarity = "Rare",
		ExitRoom = 4,
		-- The tutorial's hatch, whatever the rarity.
		HatchSeconds = 10,
		CheckInterval = 0.25,
		-- Arrows (client): spacing along the path, how many at most, and their colour.
		ArrowSpacing = 3.5,
		-- How far ahead of the player the trail starts: further in a run, where the camera is at the
		-- eyes (first person) and the nearest arrows would sit under it.
		ArrowStart = 3.5,
		ArrowStartInRun = 6,
		MaxArrows = 30,
		ArrowColor = Color3.fromRGB(70, 225, 255),
		PathInterval = 0.6,
		-- Studio only: "/tutorial" in chat starts it again.
		DebugCommand = "/tutorial",
	},
	-- Selling, in the owner's cell: a suitcase off the rack, or a ghost off its pad, for Miles.
	Sell = {
		-- Suitcases, by rarity.
		SuitcasePrices = {
			Common = 50,
			Uncommon = 150,
			Rare = 500,
			Epic = 1500,
			Legendary = 5000,
			Mythic = 15000,
			Secret = 40000,
		},
		-- A ghost sells for this many seconds of what it makes (its Miles per second).
		GhostSecondsOfProduction = 300,
		-- Held, so nothing is sold by accident; on R, beside the Hatch prompt (E).
		HoldSeconds = 1.2,
		KeyCode = Enum.KeyCode.R,
		-- A ghost's prompt only shows up close, so by the luggage rack only the suitcases' prompts do.
		GhostPromptDistance = 4,
	},
	Hatch = {
		-- Seconds in a hatching machine, by rarity (GDD). The timer runs on server time.
		Seconds = {
			Common = 120,
			Uncommon = 300,
			Rare = 900,
			Epic = 2700,
			Legendary = 7200,
			Mythic = 21600,
			Secret = 43200,
		},
		-- Studio only, to test quickly: every timer is divided by this.
		StudioTimeScale = 60,
		-- Server-side limit for the rack and the machines, above the prompts' own range.
		MaxDistance = 14,
		CheckInterval = 0.5,
		-- Status ring colours on the machines.
		IdleColor = Color3.fromRGB(255, 170, 60),
		RunningColor = Color3.fromRGB(90, 170, 255),
		ReadyColor = Color3.fromRGB(110, 230, 120),
	},
	Ghosts = {
		-- By rarity: the passengers who never left. Color is the body; Scale shrinks the small ones;
		-- Note is the Registry's line about them.
		Types = {
			Common = {
				{ Name = "The Napper", Color = Color3.fromRGB(140, 120, 230), Note = "Fell asleep at the gate. Never heard the boarding call." },
				{ Name = "Backpacker", Color = Color3.fromRGB(200, 160, 70), Note = "Forty countries on the bag. This airport is the last one." },
				{ Name = "Lost Kid", Color = Color3.fromRGB(90, 170, 240), Scale = 0.72, Note = "Was told to wait right here. Still is." },
			},
			Uncommon = {
				{ Name = "Businessman", Color = Color3.fromRGB(120, 130, 150), Note = "Missed the meeting. Missed every meeting since." },
				{ Name = "The Surfer", Color = Color3.fromRGB(255, 160, 90), Note = "Waiting for a flight to a wave that is long gone." },
			},
			Rare = {
				{ Name = "Influencer", Color = Color3.fromRGB(255, 130, 200), Note = "Posting from the lounge. Nobody has seen the posts." },
				{ Name = "Flight Attendant", Color = Color3.fromRGB(110, 140, 220), Note = "Still checking that the seatbelts are fastened." },
			},
			Epic = {
				{ Name = "Pilot", Color = Color3.fromRGB(200, 215, 240), Note = "Cleared for take-off. The tower never answered." },
				{ Name = "The DJ", Color = Color3.fromRGB(170, 110, 255), Note = "Plays the same boarding chime on loop. Forever." },
			},
			Legendary = {
				{ Name = "The Cleaner", Color = Color3.fromRGB(110, 200, 190), Scale = 1.15, Note = "Kept the terminal spotless. Kept it, and kept it." },
			},
			Mythic = { { Name = "Final Call", Color = Color3.fromRGB(255, 200, 90), Note = "The last announcement, given a body." } },
			Secret = { { Name = "Still Waiting", Color = Color3.fromRGB(120, 220, 130), Note = "Ordered a pizza to Gate 0. It is on its way." } },
		},
		-- Each era tints the body towards its colour by this much. Years: when a ghost of that era
		-- started waiting, rolled per ghost and shown in the Registry.
		Eras = {
			{ Name = "1960s", Tint = Color3.fromRGB(230, 200, 150), Years = { 1960, 1969 } },
			{ Name = "1980s", Tint = Color3.fromRGB(255, 120, 200), Years = { 1980, 1989 } },
			{ Name = "Y2K", Tint = Color3.fromRGB(140, 220, 255), Years = { 1998, 2004 } },
			{ Name = "Modern", Tint = Color3.fromRGB(235, 235, 235), Years = { 2015, 2025 } },
		},
		EraTint = 0.2,
		-- Every ghost is one of a kind: an ID (000000-999999, not guaranteed unique), a height in cm
		-- (times its type's Scale) and a weight from a body mass index range, rolled at hatching.
		HeightCm = { 152, 198 },
		BodyMassIndex = { 18, 31 },
		-- The Registry keeps this many of the latest ghosts of each type.
		RegistrySpecimens = 25,
		-- Weights; deeper suitcases make the rare ones likelier: each non-normal weight is multiplied
		-- by 1 + gate / DepthFactor.
		Mutations = {
			{ Name = "None", Weight = 85 },
			{ Name = "Soaked", Weight = 9, Color = Color3.fromRGB(90, 150, 220) },
			{ Name = "Delayed", Weight = 5, Color = Color3.fromRGB(255, 200, 60) },
			{ Name = "Cancelled", Weight = 0.9, Color = Color3.fromRGB(200, 200, 200) },
			{ Name = "Red-Eye", Weight = 0.1, Color = Color3.fromRGB(255, 50, 50) },
		},
		DepthFactor = 50,
		-- Miles a ghost makes per second, by rarity (GDD), times its mutation's and destination's bonus.
		MilesPerSecond = {
			Common = 1,
			Uncommon = 3,
			Rare = 8,
			Epic = 20,
			Legendary = 50,
			Mythic = 120,
			Secret = 300,
		},
		MutationMultiplier = { None = 1, Soaked = 1.5, Delayed = 3, Cancelled = 6, ["Red-Eye"] = 15 },
		RareDestinationMultiplier = 2,
		-- Miles pile up on the cell's collector until its owner steps on it.
		ProductionInterval = 1,
		Destinations = { "NEW YORK", "DUBAI", "LONDON", "PARIS", "ROME", "BERLIN", "MADRID", "VIENNA", "ISTANBUL", "TOKYO" },
		RareDestinations = { "ATLANTIS", "YESTERDAY", "GATE 0", "HOME", "NOWHERE", "THE MOON" },
		RareDestinationChance = 0.03,
		Material = Enum.Material.SmoothPlastic,
		Transparency = 0.35,
		-- Their clothes and props read a little more solid than they do.
		CostumeTransparency = 0.15,
	},
	Board = {
		-- The departure boards show how deep the run is: the gate of the newest room reached.
		Format = "GATE %d",
	},
	ExitDoor = {
		-- Chance that a room with HasExitDoor actually gets its door. Those rooms are about half of all
		-- rooms, so this puts an EXIT in about a third of them. Taking it is the extraction: back to the
		-- hangar with everything carried.
		Chance = 0.66,
		-- No way out before this room.
		MinRoomIndex = 4,
		-- Server-side limit, above the prompt's own range to tolerate latency.
		MaxDistance = 14,
	},
	Power = {
		-- Each room from MinRoomIndex draws a ball from a bag; a red one means its lights go out
		-- when the door into it opens. The bag refills when empty. 1 red to 2 black is 33%.
		BagRedBalls = 1,
		BagBlackPerRed = 2,
		MinRoomIndex = 6,
	},
	Malaise = {
		Max = 100,
		Tick = 0.5,
		-- About 8 minutes from 0 to Max in the light, under 3 in the dark.
		RisePerSecond = 0.2,
		-- On top of the rise, in a dark room or a wave, unless the flashlight is on.
		DarkRisePerSecond = 0.4,

		-- Client effects, each fading in from its own value up to Max.
		EffectSmoothing = 4,
		HighValue = 75,
		VignetteFrom = 25,
		MuffleFrom = 40,
		MuffleHighGain = -40,
		MuffleMidGain = -14,
		-- In first person (the whole run) the sway is felt more: it starts later, builds slowly (squared)
		-- and is weaker on touch screens, where it sickens sooner.
		SwayFrom = 65,
		SwayDegrees = 1,
		SwayTouchFactor = 0.6,
		SwaySpeed = 0.9,
	},
	Pizza = {
		-- Per pizza prop in a room, rolled once per player: more players, more slices.
		Chance = 0.35,
		Relief = 30,
		-- A slice can be eaten on the spot or taken for later, up to this many.
		MaxCarried = 3,
		EatCooldown = 0.5,
		-- Spawns/Item_* points sit this far above the floor.
		PointHeight = 1.2,
		MaxPlayers = 4,
		-- Several slices on one spot lie this far apart.
		Spread = 0.9,
	},
	Seat = {
		-- Sitting is a key press, not a touch: the nearest free seat within this many studs.
		MaxDistance = 6,
		Cooldown = 0.3,
	},
	MasterKey = {
		-- Opens any STAFF ONLY door once. Each room from MinRoomIndex draws a ball; 1 to 9 is 10%.
		MinRoomIndex = 3,
		BagRedBalls = 1,
		BagBlackBalls = 9,
		-- Every wing hides one, and finding it there takes long enough to need a locker.
		WingSearchSeconds = 3,
	},
	Wing = {
		-- Rooms with a Spawns/WingDoor point draw a ball from this room on; a red one gets a wing.
		-- Those rooms are about 44% of all rooms, so 2 red to 7 black is about 10% of all rooms.
		MinRoomIndex = 5,
		BagRedBalls = 2,
		BagBlackBalls = 7,
		-- Wings stand far from the route, in a row, relative to their run's origin: below the run's
		-- layer, well above the run under it.
		OriginX = 6000,
		OriginY = -800,
		OriginZ = 6000,
		Spacing = 200,
		-- Server-side limit, above the prompts' own range to tolerate latency.
		MaxDistance = 14,
		FadeSeconds = 0.3,
		BlackSeconds = 0.8,
		ArrivalHeight = 3.2,
		ReturnDistance = 5,
		CheckInterval = 0.5,
		DripSoundId = "rbxassetid://9112852458",
		DripVolume = 0.6,
		DripRollOffMax = 120,
	},
	Cleaner = {
		Tick = 0.1,
		-- A visit: the warning sounds this many seconds after the first player enters (or after the
		-- last visit ended), the Cleaner comes WarningSeconds later, roams, then leaves once it is
		-- after nobody. Each phase has its own sound, so players know when to hide and when it is safe.
		ArrivalDelayMin = 8,
		ArrivalDelayMax = 15,
		WarningSeconds = 3.5,
		RoamSecondsMin = 20,
		RoamSecondsMax = 30,
		ReturnDelayMin = 20,
		ReturnDelayMax = 35,
		DespawnAfterEmpty = 6,
		-- Heard by the players in the wing only, wherever they are in it.
		WarningSoundId = "rbxassetid://9116603727",
		WarningVolume = 2,
		RoamSoundId = "rbxassetid://9119409849",
		RoamVolume = 0.5,
		RoamFadeSeconds = 1.5,
		GoneSoundId = "rbxassetid://9114433195",
		GoneVolume = 0.8,
		PatrolSpeed = 7,
		-- A player runs at 16, so it can be outrun for a while but not ignored.
		ChaseSpeed = 14,
		SightRange = 20,
		-- Once chasing, it keeps you in sight up to here.
		LoseRange = 30,
		-- It is drawn to a lit flashlight from this far.
		FlashlightRange = 60,
		CatchRange = 4.5,
		PauseAfterCatch = 3,
		LockerMaxDistance = 12,
		LockerStrayDistance = 8,
		LockerExitDistance = 4,
		LockerExitHeight = -1.3,
		-- Sight is checked against the wing's geometry from this height above its floor.
		EyeHeight = 4,
		-- Close enough to a path point to count as on it.
		PathReach = 1,
	},
	Queue = {
		-- Neither QueueService nor QueueController is loaded while this is false.
		Enabled = true,
		-- Every room type has Spawns/Queue_* points. Each room from MinRoomIndex draws a ball from a bag;
		-- 1 red to 9 black is 10%. From LateRoomIndex on, a fresh bag of 1 red to 4 black: 20%.
		MinRoomIndex = 20,
		BagRedBalls = 1,
		BagBlackBalls = 9,
		LateRoomIndex = 40,
		LateBagRedBalls = 1,
		LateBagBlackBalls = 4,
		Tick = 0.1,
		-- The figure appears when the door into its room opens and stays this long.
		ShowSeconds = 5,
		-- Seconds of looking at it, added up per player, before it takes that player.
		GazeLimit = 1.5,
		-- Taken: it rushes at the screen for this long, then the run ends as if the player fainted.
		LungeSeconds = 0.5,
		-- Looking means the figure lies within this many degrees of the camera's direction,
		-- with nothing solid in between, from no further than WatchRange.
		ViewAngle = 35,
		WatchRange = 90,
		-- In a dark room without a lit flashlight, it can only be seen from this close.
		DarkWatchRange = 8,
		-- Clients report their camera this often; older reports count as not looking.
		LookSendInterval = 0.1,
		LookStaleSeconds = 0.5,
		-- A reported camera further than this from the player's head is treated as at the head.
		MaxCameraDistance = 40,
		-- The root of the figure stands this far above the floor.
		RootHeight = 3.2,
		-- Heard by players near the room when it appears; while looking at it; when it takes someone.
		AppearSoundId = "rbxassetid://9042321568",
		AppearVolume = 1,
		AppearHearRange = 120,
		GazeSoundId = "rbxassetid://9112775612",
		GazeVolume = 3,
		TakenSoundId = "rbxassetid://1837950656",
		TakenVolume = 1.5,
		-- The screen tints this much at the limit.
		GazeTint = 0.75,
	},
	Keycard = {
		-- Each room from MinRoomIndex draws a ball; a red one locks its main door. 3 to 7 is 30%.
		-- The bag refills when empty.
		MinRoomIndex = 3,
		BagRedBalls = 3,
		BagBlackBalls = 7,
		-- A room can be both locked and dark only from this room on.
		MinDarkLockedRoom = 10,
		SearchSeconds = 1.5,
		-- How close the keycard's and master key's prompts show (the server allows MaxDistance).
		PromptDistance = 8,
		-- Server-side limit, above the prompt's own range to tolerate latency.
		MaxDistance = 14,
		-- A dropped card rests this far above the floor found by a ray of this length.
		DropRayLength = 12,
		DropHeight = 0.05,
	},
	Flashlight = {
		MaxBattery = 100,
		-- A full battery lasts 20 seconds of use.
		DrainPerSecond = 100 / 20,
		DrainTick = 0.25,
		LowBattery = 15,
		ToggleCooldown = 0.2,
		Range = 48,
		Angle = 55,
		Brightness = 3,
		Color = Color3.fromRGB(255, 244, 214),
		-- Below LowBattery the light dips between these shares of Brightness.
		LowFlickerMin = 0.35,
		LowFlickerStep = 0.09,
	},
	BatteryPickup = {
		Amount = 35,
		-- Per room, at most one battery. With a third of the rooms going dark, these average 18%.
		Chance = 0.135,
		-- In the room right before one that will go dark.
		ChanceBeforeDark = 0.27,
		-- Server-side limit, above the prompt's own range to tolerate latency.
		MaxDistance = 14,
	},
	Announcement = {
		-- The first one comes this many seconds after this door becomes the current one.
		MinRoomIndex = 5,
		FirstDelayMin = 20,
		FirstDelayMax = 35,
		-- Seconds from the end of one announcement to the start of the next.
		IntervalMin = 60,
		IntervalMax = 120,
		WarningSeconds = 12,
		WaveSeconds = 6,
		WaveFadeSeconds = 1,
		-- A last moment to sit down when the wave hits; then standing at any check means fainting.
		SeatGrace = 0.5,
		CheckInterval = 0.25,

		ChimeSoundId = "rbxassetid://86648873771909",
		ChimeVolume = 0.8,
		-- Placeholder for the voice: a distorted radio, until there is a real recording.
		VoiceSoundId = "rbxassetid://9113733793",
		VoiceVolume = 0.5,
		VoiceDelay = 2,
		-- Builds up into the wave, starting this many seconds before it.
		BuildUpSoundId = "rbxassetid://9043345004",
		BuildUpVolume = 0.8,
		BuildUpLead = 8,
		WaveSoundId = "rbxassetid://9125404568",
		WaveVolume = 1,
		-- Loops for as long as the wave lasts.
		DangerSoundId = "rbxassetid://9112775612",
		DangerVolume = 1,
		DangerFadeSeconds = 0.8,
		-- The lights coming back: the danger has passed.
		AllClearSoundId = "rbxassetid://9117888574",
		AllClearVolume = 0.8,
	},
	Atmosphere = {
		-- Share of ceiling panels that flicker or stay dark; the rest burn steadily.
		FlickerChance = 0.15,
		DeadChance = 0.05,
		FlickerTick = 0.03,
		-- Seconds between flicker bursts, and between the on/off steps inside one.
		FlickerRestMin = 2,
		FlickerRestMax = 9,
		FlickerStepMin = 0.04,
		FlickerStepMax = 0.14,
		FlickerBurstMin = 2,
		FlickerBurstMax = 6,
		-- The lamp over a wing's door flickers more often than the ceiling.
		WingLampRestMin = 0.4,
		WingLampRestMax = 2.5,

		RainSoundId = "rbxassetid://9112853972",
		RainBackgroundVolume = 0.25,
		RainWindowVolume = 0.7,
		RainWindowRollOffMin = 8,
		RainWindowRollOffMax = 45,
		RainParticleRate = 220,

		BuzzSoundId = "rbxassetid://9112823813",
		BuzzVolume = 0.06,

		ThunderSoundIds = { "rbxassetid://72113341430811", "rbxassetid://138412364654043" },
		ThunderVolume = 0.8,
		-- One strike falls somewhere inside each period of server time, so all clients get the same storm.
		ThunderPeriod = 50,
		-- Seconds between the flash and the sound.
		ThunderDelayMin = 0.6,
		ThunderDelayMax = 2.5,

		PowerCutSoundId = "rbxassetid://9119727134",
		PowerCutVolume = 1,
		-- The panels stutter this many times before going out for good, within this many seconds.
		PowerCutStutters = 4,
		PowerCutSecondsMin = 1,
		PowerCutSecondsMax = 2,
		-- Both shrink with progress: in full at the first room, down to an instant cut at the second.
		PowerCutFullRoom = 6,
		PowerCutInstantRoom = 28,
		-- Inside a dark room: ambient light fades to black, and only this faint glow stays around the player.
		DarkCheckInterval = 0.2,
		DarkFadeSeconds = 0.4,
		-- Panels this close to the dark room stop casting light while the player is inside it.
		DarkLeakDistance = 34,
		DarkGlowRange = 8,
		DarkGlowBrightness = 1,
		DarkGlowColor = Color3.fromRGB(150, 165, 175),
		-- Per panel, per flicker tick, while an announcement's warning runs.
		WarningFlickerMin = 0.002,
		WarningFlickerMax = 0.04,
		WarningRecoverChance = 0.25,
		-- Arriving in a run: the first room's lights come on this long after the black screen lifts,
		-- spread over PowerUpSpread seconds, with a breaker clunk and a power-up hum.
		PowerUpDelay = 0.35,
		PowerUpSpread = 0.4,
		PowerUpSoundIds = { "rbxassetid://9126028623", "rbxassetid://9117888197" },
		PowerUpVolume = 0.7,
	},
	-- Visual and sound feedback (client only, from Remotes/Feedback). Rarer is louder and bigger.
	Feedback = {
		-- By rarity: Sound (+ Sting on top), particles in a burst, light flash range, banner size
		-- (0 = small toast), screen shake and white flash, and whether the whole server hears of it.
		Tiers = {
			Common = { Sound = "rbxassetid://4612374209", Volume = 0.5, Burst = 12, Flash = 0, Banner = 0, Shake = 0, ScreenFlash = 0, Server = false },
			Uncommon = { Sound = "rbxassetid://4612374209", Volume = 0.6, Pitch = 1.15, Burst = 20, Flash = 8, Banner = 0, Shake = 0, ScreenFlash = 0, Server = false },
			Rare = { Sound = "rbxassetid://9116394545", Volume = 0.7, Burst = 35, Flash = 12, Banner = 1, Shake = 0, ScreenFlash = 0, Server = false },
			Epic = { Sound = "rbxassetid://9116395089", Volume = 0.8, Burst = 60, Flash = 16, Banner = 1.2, Shake = 0.15, ScreenFlash = 0.25, Server = false },
			Legendary = { Sound = "rbxassetid://9116395424", Sting = "rbxassetid://1848016523", Volume = 0.9, Burst = 100, Flash = 22, Banner = 1.4, Shake = 0.3, ScreenFlash = 0.4, Server = true },
			Mythic = { Sound = "rbxassetid://9125635650", Sting = "rbxassetid://1848016523", Volume = 1, Burst = 150, Flash = 28, Banner = 1.6, Shake = 0.45, ScreenFlash = 0.55, Server = true },
			Secret = { Sound = "rbxassetid://9125635650", Sting = "rbxassetid://1848016523", Volume = 1, Pitch = 0.85, Burst = 200, Flash = 32, Banner = 1.8, Shake = 0.6, ScreenFlash = 0.7, Server = true },
		},
		-- Suitcases lying in a run: sparkles from this rarity on, a beam of light from Beam on, and a
		-- sting the first time one of these is in view (and in sight) within SpotDistance.
		SparkleFrom = "Rare",
		BeamFrom = "Epic",
		SpotFrom = "Epic",
		SpotDistance = 45,
		SpotSoundId = "rbxassetid://9116395085",
		PickupSoundId = "rbxassetid://2575934454",
		CoinSoundId = "rbxassetid://1169806635",
		PurchaseSoundId = "rbxassetid://4612374036",
		ErrorSoundId = "rbxassetid://91501650514390",
		RecordSoundId = "rbxassetid://1848016523",
		HatchSoundId = "rbxassetid://9125635650",
		ReadySoundId = "rbxassetid://9116394876",
		NewGhostSoundId = "rbxassetid://9045122780",
		-- Moments (SoundCueController): the flashlight's switch (heard by players nearby, from the
		-- head), arriving in a run, stepping into a dark wing, and the two ways a run ends.
		FlashlightSoundId = "rbxassetid://9070807695",
		FlashlightVolume = 1,
		RunStartSoundIds = { "rbxassetid://1840084286", "rbxassetid://134785366676981" },
		RunStartVolume = 0.6,
		WingSoundId = "rbxassetid://125909120236588",
		WingVolume = 0.7,
		ExtractedSoundId = "rbxassetid://77836720354344",
		ExtractedVolume = 0.8,
		FaintedSoundIds = { "rbxassetid://9119872797", "rbxassetid://115055593775910" },
		FaintedVolume = 0.8,
		-- Hangar music: a playlist in turn, faded out in the terminal.
		LobbyMusicIds = { "rbxassetid://119910164021534", "rbxassetid://93478562208995" },
		LobbyMusicVolume = 0.25,
		LobbyMusicFade = 1.5,
		-- The Miles per second sign above every occupied cell.
		RateSignHeight = 19,
		RateSignDistance = 400,
	},
}

return Config
