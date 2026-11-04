--!strict
local Config = {
	Rooms = {
		InitialCount = 5,
		-- Opening door N ensures rooms exist up to N + Lookahead.
		Lookahead = 5,
		-- Opening door N deletes rooms with index < N - KeepBehind.
		KeepBehind = 3,
		MaxPlacementAttempts = 8,
		-- nil picks a random seed per run; the seed is printed to Output.
		Seed = nil :: number?,
		-- Entrance of room 1. Floor top ends up just above the baseplate (y = 0.1).
		StartCFrame = CFrame.new(0, 4.6, -20),
		-- Rooms touch on a shared plane, so the overlap box is shrunk by this on each side.
		OverlapMargin = 0.5,
		-- Server-side limit, above the prompt's own range to tolerate latency.
		DoorMaxDistance = 14,
	},
}

return Config
