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
	},
	Hangar = {
		-- Server-side limit for the terminal gate, above the prompt's own range to tolerate latency.
		GateMaxDistance = 14,
		-- Arrival next to the player's cell: above its Arrival point.
		ArrivalHeight = 3,
	},
	Board = {
		-- The departure boards show how deep the run is: the gate of the newest room reached.
		Format = "GATE %d",
	},
	ExitDoor = {
		-- Chance that a room with HasExitDoor actually gets its door. Taking it is the extraction:
		-- back to the hangar with everything carried.
		Chance = 0.35,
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
		SwayFrom = 50,
		SwayDegrees = 1.2,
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
		-- Deferred (M8): neither QueueService nor QueueController is loaded while this is false.
		Enabled = false,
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
		-- Taken: it rushes at the screen for this long, then back to the oldest room, NOW SERVING drops by Penalty.
		LungeSeconds = 0.5,
		Penalty = 2,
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
		MinRoomIndex = 8,
		FirstDelayMin = 30,
		FirstDelayMax = 60,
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
	},
}

return Config
