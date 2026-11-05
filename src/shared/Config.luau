--!strict
local Config = {
	Rooms = {
		-- TEMPORARY, for choosing a size: scales the models in ServerStorage at server start.
		-- Once chosen, the factor gets baked into the models and this goes away.
		Scale = 1.2,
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
		-- Top of the tarmac; sits under room floors and the baseplate.
		TarmacTopY = -1,
		-- nil picks a random seed per run; the seed is printed to Output.
		Seed = nil :: number?,
		-- Entrance of room 1, at floor level: the floor top ends up just above the baseplate.
		StartCFrame = CFrame.new(0, 0.1, -20),
		-- Rooms touch on a shared plane, so the overlap box is shrunk by this on each side.
		OverlapMargin = 0.5,
		-- Server-side limit, above the prompt's own range to tolerate latency.
		DoorMaxDistance = 14,
		-- Seconds between checks of where players are (closing doors, deleting rooms).
		SyncInterval = 1,
	},
	Board = {
		YourNumberMin = 40,
		YourNumberMax = 50,
		-- NOW SERVING starts this far below YOUR NUMBER.
		StartOffset = 35,
		MinNowServing = 1,
	},
	ExitDoor = {
		-- Chance that a room with HasExitDoor actually gets its door.
		Chance = 0.35,
		-- Earlier rooms would send the player back almost nowhere.
		MinRoomIndex = 4,
		PenaltyMin = 1,
		PenaltyMax = 3,
		-- Server-side limit, above the prompt's own range to tolerate latency.
		MaxDistance = 14,
		FadeSeconds = 0.3,
		BlackSeconds = 1.5,
		-- Arrival point in the oldest room: into the room from its Entrance, and above its floor.
		ArrivalDepth = 6,
		ArrivalHeight = 3,
		ArrivalSpread = 2,
	},
	Power = {
		-- Each room from MinRoomIndex draws a ball from a bag; a red one means its lights go out
		-- a moment after the door into it opens. The bag refills when empty. 1 red to 4 black is 20%.
		BagRedBalls = 1,
		BagBlackPerRed = 4,
		MinRoomIndex = 6,
		DelayMin = 1.5,
		DelayMax = 6,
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
		-- Per Item_* point in a room.
		Chance = 0.15,
		-- In the room right before one that will go dark.
		ChanceBeforeDark = 0.3,
		-- Server-side limit, above the prompt's own range to tolerate latency.
		MaxDistance = 14,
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
		-- The panels stutter this many times before going out for good.
		PowerCutStutters = 4,
		PowerCutStepMin = 0.05,
		PowerCutStepMax = 0.2,
		-- Inside a dark room: ambient light fades to black, and only this faint glow stays around the player.
		DarkCheckInterval = 0.2,
		DarkFadeSeconds = 0.4,
		-- Panels this close to the dark room stop casting light while the player is inside it.
		DarkLeakDistance = 34,
		DarkGlowRange = 8,
		DarkGlowBrightness = 1,
		DarkGlowColor = Color3.fromRGB(150, 165, 175),
	},
}

return Config
