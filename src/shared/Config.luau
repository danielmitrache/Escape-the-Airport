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
		-- Top of the tarmac; sits under room floors and the baseplate.
		TarmacTopY = -1,
		-- nil picks a random seed per run; the seed is printed to Output.
		Seed = nil :: number?,
		-- Entrance of room 1. Floor top ends up just above the baseplate (y = 0.1).
		StartCFrame = CFrame.new(0, 5.1, -20),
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
		-- Arrival point relative to the Entrance of the oldest room.
		ArrivalDepth = 6,
		ArrivalHeight = -2,
		ArrivalSpread = 2,
	},
}

return Config
