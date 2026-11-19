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
		-- Doors open by themselves for a player who comes this close to the current one (studs from
		-- its panel), checked this often; the same checks as pressing its prompt (STAFF ONLY, the
		-- tutorial's order, a challenge to clear). The prompt is kept but not drawn.
		DoorAutoOpenDistance = 8,
		DoorAutoOpenInterval = 0.15,
		-- Played at the door panel when a room's door opens: an automatic sliding door.
		DoorOpenSoundId = "rbxassetid://4496280365",
		DoorOpenVolume = 1,
		DoorOpenRollOffMax = 80,
		-- Seconds between checks of where players are (closing doors, deleting rooms).
		SyncInterval = 1,
	},
	-- Group runs (M9). A party is made in the hangar by invitation (PartyService); its leader's ENTER
	-- at a terminal takes every member who is in the hangar. Without a party, ENTER is a solo run.
	Coop = {
		DownedSeconds = 60,
		ReviveHoldSeconds = 5,
		ReviveDistance = 8,
		TogetherTick = 1,
		MaxRoomGap = 5,
		TogetherGraceSeconds = 8,
		TogetherRisePerSecond = 2,
		TogetherDoubleSeconds = 4,
		TogetherMaxRise = 100,
		TogetherEdgeStrength = 0.6,
		-- Camera reports only while another participant is watching this player.
		SpectateViewInterval = 0.1,
		SpectateViewStale = 0.6,
		SpectateViewSmoothing = 18,
		SpectateMaxCameraDistance = 8,
		MaxGroup = 4,
		InviteSeconds = 20,
		-- Between two invites from the same player.
		InviteCooldown = 1,
		-- The INVITE TO RUN prompt on other players in the hangar.
		InvitePromptDistance = 8,
		-- Arrival in room 1, side by side: this far apart across the room, the second pair behind.
		ArrivalSpacing = 3,
	},
	Runs = {
		-- One slot per holding cell. A run lives in its own layer of the world: slot k at Y = k * SpacingY,
		-- because the generated path drifts in X and Z without limit and could reach another run sideways.
		MaxRuns = 10,
		SpacingY = 2000,
		-- Black screen when entering or leaving a run.
		FadeSeconds = 0.3,
		BlackSeconds = 1,
		-- Arrival in room 1: into the room from its Entrance, and above its floor.
		ArrivalDepth = 6,
		ArrivalHeight = 3,
		-- Every run pays this many Miles per gate reached: all of it through EXIT, this share after
		-- fainting, so no run is wasted.
		-- Base cash per gate, scaled by each terminal's RunRewardMultiplier.
		MilesPerGate = 1000,
		FaintMilesShare = 0.5,
		-- Every this many gates, a run says how deep it has got.
		MilestoneEvery = 5,
	},
	Terminals = {
		-- Persistent access is earned by reaching a terminal's UnlockGate in any run (BestGate), extracted or not.
		ArrivalSafeRooms = 2,
		MinDoorsBeforeExit = 6,
		Departures = {
			{ StartGate = 1, UnlockGate = 0, Name = "MAIN TERMINAL", Rarity = "Rare", RunRewardMultiplier = 1, Color = Color3.fromRGB(105, 175, 230) },
			{ StartGate = 11, UnlockGate = 20, Name = "BAGGAGE HALLS", Rarity = "Epic", RunRewardMultiplier = 10, Color = Color3.fromRGB(255, 170, 70) },
			{ StartGate = 26, UnlockGate = 35, Name = "RESTRICTED TERMINAL", Rarity = "Legendary", RunRewardMultiplier = 100, Color = Color3.fromRGB(90, 245, 218) },
			{ StartGate = 51, UnlockGate = 60, Name = "NIGHT TERMINAL", Rarity = "Mythic", RunRewardMultiplier = 1000, Color = Color3.fromRGB(255, 205, 85) },
			{ StartGate = 81, UnlockGate = 90, Name = "FORBIDDEN TERMINAL", Rarity = "Secret", RunRewardMultiplier = 10000, Color = Color3.fromRGB(118, 255, 210) },
		},
		-- Client: floor arrows to the deepest unlocked terminal after trying a locked one.
		Guide = { Seconds = 20, ArriveDistance = 8, Spacing = 3.5, Start = 3.5, MaxArrows = 40, PathInterval = 0.8 },
		-- DEPARTURES EXPRESS kiosks (DeparturePads), a few steps from every cell: one in front of the back
		-- row, one in each back corner (also serving cells 3 and 6), and one in front of each other side
		-- cell (1, 2, 4, 5). Their prompt lands you this far in front of your deepest unlocked terminal;
		-- once per Cooldown seconds.
		Pads = {
			Spots = {
				Vector3.new(0, 0, 70), Vector3.new(-54, 0, 55), Vector3.new(54, 0, 55),
				Vector3.new(-56, 0, 0), Vector3.new(56, 0, 0), Vector3.new(-56, 0, -40), Vector3.new(56, 0, -40),
			},
			-- Where the doors open on arrival (Boarding.OpenDistance), one step short of boarding.
			Landing = 9,
			Cooldown = 2,
		},
		-- Walk-up boarding (TerminalService): the glass doors open while someone who may use the
		-- terminal is within OpenDistance in front of them (OpenHalfWidth to the sides) and close
		-- CloseDelay seconds after. Coming within BoardDistance (BoardHalfWidth to the sides), or getting
		-- into the passage behind (from PassageFrom to PassageTo studs back, PassageHalfWidth to the
		-- sides), puts the whole party in the passage at Spots (the gate's own frame, +Z towards the
		-- hangar), and the run starts after Countdown seconds. LEAVE puts the player LeaveDistance in
		-- front of the doors (past BoardDistance, so they are not taken straight back in).
		Boarding = {
			Countdown = 5,
			OpenDistance = 12,
			OpenHalfWidth = 16,
			BoardDistance = 6,
			BoardHalfWidth = 9,
			CloseDelay = 1.2,
			PassageFrom = 1.5,
			PassageTo = 20.5,
			PassageHalfWidth = 14,
			LeaveDistance = 9,
			Spots = { Vector3.new(-4, 0, -10), Vector3.new(4, 0, -10), Vector3.new(-8, 0, -13), Vector3.new(8, 0, -13), Vector3.new(-4, 0, -16), Vector3.new(4, 0, -16) },
			CheckInterval = 0.15,
			RefusalCooldown = 4,
		},
	},
	-- Hangar nudges (LobbyNudgesController): only in the lobby, never over a menu or a cut scene, one at a
	-- time and at least MinGap seconds apart. Seconds throughout.
	LobbyNudges = {
		MinGap = 60,
		-- "Play with friends": soon after the tutorial ends (or is skipped), then now and then; not in a party.
		Friends = { AfterTutorial = 5, FirstDelay = 180, Interval = 480, Duration = 12 },
		-- "You can afford ...": each upgrade level once per session, at least Cooldown apart.
		Upgrade = { FirstDelay = 20, Cooldown = 180, Duration = 10 },
		-- A shop offer: rare.
		Offer = { FirstDelay = 900, IntervalMin = 1500, IntervalMax = 1800, Duration = 12,
			Products = { "MilesS", "MilesM", "MilesL", "SecondWind", "Revives3", "DoubleMilesHour", "StarterPack" } },
		-- Server: how often GO may teleport a player to the Upgrade Desk.
		TeleportCooldown = 3,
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
		OfflineReminder = { FirstDelay = 30, Interval = 120, Duration = 5, FadeOut = 0.4 },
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
	-- Daily reward (RetentionService, DailyRewardController): one claim every AvailableEvery seconds; more
	-- than BreakAfter seconds since the last claim and the streak starts again at day 1. Days repeat
	-- every 7; every MythicEvery-th claim in a row (day 7 of the 4th week) gives a Mythic suitcase
	-- instead of the Legendary. Cash is minutes of the player's own income (as the cash packs), with a
	-- floor so a new player still gets something. Suitcases go to the rack (RACK FULL if it is full).
	Daily = {
		AvailableEvery = 20 * 3600,
		BreakAfter = 48 * 3600,
		MythicEvery = 28,
		-- A short happy chime on a claim ("Reward Chime", Creator Store, measured in Studio).
		SoundId = "rbxassetid://117904822279498", SoundVolume = 0.8,
		Days = {
			{ Kind = "Cash", Minutes = 10, Min = 5000 },
			{ Kind = "Revive", Count = 1 },
			{ Kind = "Suitcase", Rarity = "Epic" },
			{ Kind = "Cash", Minutes = 30, Min = 20000 },
			{ Kind = "Revive", Count = 1 },
			{ Kind = "Cash", Minutes = 60, Min = 40000 },
			{ Kind = "Suitcase", Rarity = "Legendary" },
		},
	},
	-- The favorite prompt (RetentionService, FavoritePromptController): once per player, after their
	-- first extraction with a suitcase outside the tutorial, or else once they have played this long.
	Favorite = { AfterPlaySeconds = 20 * 60 },
	-- The card after every faint for good (FaintCardController, ReviveService): what got you,
	-- why and how to beat it (shared/FaintCauses), over a slow cinematic shot of where it happened.
	-- The run waits for CONTINUE, at most MaxSeconds; CONTINUE works after
	-- MinSeconds, so a tap meant for GIVE UP does not dismiss it unread.
	FaintCard = {
		MaxSeconds = 40, MinSeconds = 1.5,
		-- Creator Store audio, loaded and measured in Studio (2026-11-18). Music: "Ethereal Pad2"
		-- (DistroKid, 146 s), looped and faded in. Measured alternatives: APM "Mercury Lake 2"
		-- 9039651194 (61 s), APM "Tender Lament - Sting 1" 9038681001 (18 s, no loop).
		MusicId = "rbxassetid://98560610633776", MusicVolume = 0.55, MusicFadeIn = 2,
		-- A low hit as the card opens: APM "BOOM-Sub Boom 01" (4.3 s).
		HitId = "rbxassetid://1837830050", HitVolume = 0.7,
	},
	-- Hangar auras (AuraController, client only): the deeper a player has been (BestGate), the more their
	-- character glows in the lobby. Tiers follow the terminal unlocks and take their colours. Cheap by
	-- design: few particles, no lights, only within CullDistance of the camera and never in a run.
	Aura = {
		CullDistance = 90,
		Refresh = 0.5,
		-- Per tier (1-4): rising sparkles per second (AuraController lists what each tier adds).
		MoteRate = { 2.5, 3.5, 4.5, 6 },
		-- Besides your own, only this many of the nearest players' auras are shown in full; the rest
		-- show only their sparkles (and crown).
		FullAuras = 4,
		-- Phones, and graphics quality at or below this level: particle rates times LowRateScale and
		-- no orb trails.
		LowQualityLevel = 3,
		LowRateScale = 0.5,
	},
	Movement = {
		-- In the hangar: brisk, so getting around the lobby is quick (was 16; 2026-11-19).
		WalkSpeed = 22,
		-- In a run: slower, so the terminal is walked, not sprinted through. Shop SpeedBonus,
		-- perks and suitcases apply on top of it, as in the hangar.
		RunWalkSpeed = 16,
		-- Jumps in a run reach this share of the hangar's height.
		RunJumpHeightFactor = 0.5,
	},
	-- First-person feel in a run (CameraFeelController): head bob, lean into strafes, a dip on
	-- landing. Kept small on purpose; angles in degrees, offsets in studs.
	CameraFeel = {
		-- One step every this many studs walked.
		StrideStuds = 5.5,
		BobHeight = 0.035,
		BobPitch = 0.18,
		BobRoll = 0.2,
		StrafeRoll = 0.6,
		IdleBreathPitch = 0.07,
		-- 0 = every step the same; 1 = steps vary a lot in size and rhythm, and the head drifts a little.
		Irregularity = 0.4,
		-- Landing dip: per stud/s of fall speed, capped.
		LandDipPerSpeed = 0.004,
		LandDipMax = 0.15,
		-- Phones and tablets get less of it.
		TouchFactor = 0.5,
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
			{ MinGate = 120, Weights = { 2, 10, 28, 32, 19, 7.5, 1.5 } },
			{ MinGate = 160, Weights = { 0, 5, 20, 35, 25, 11, 4 } },
		},
		-- A lucky break on top of the depth table, at any gate, rarest first: a small Chance, which
		-- from SoftAfter suitcases brought home without one of that rarity (or better) climbs to certain at
		-- HardAt, so a drought has an end. A player's first NewPlayerSuitcases halve those two where
		-- NewPlayerHalf is set. Mythic and Secret have no such promise. Luck upgrades do not apply here.
		-- FirstEpic: once a player has brought home AfterSuitcases suitcases and never an Epic (or
		-- better), the first suitcase of each run is an Epic, so it comes in the second run or so.
		LuckyBreak = {
			NewPlayerSuitcases = 12,
			FirstEpic = { AfterSuitcases = 1 },
			Tiers = {
				{ Rarity = "Secret", Chance = 0.0001 },
				{ Rarity = "Mythic", Chance = 0.0005 },
				{ Rarity = "Legendary", Chance = 0.003, SoftAfter = 40, HardAt = 90 },
				{ Rarity = "Epic", Chance = 0.015, SoftAfter = 12, HardAt = 30, NewPlayerHalf = true },
			},
		},
		-- One suitcase every RoomsPerSuitcase rooms from MinRoomIndex on (rooms 2, 4, 6...); a room
		-- with no place for it passes it on to the next. Every dark wing has one besides.
		RoomsPerSuitcase = 2,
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
	-- The four global boards in the hangar (LeaderboardService): how often values are written and
	-- read back, how many are read (a player outside that sees no rank) and how many are shown.
	Leaderboards = {
		GateStore = "BestGate_v1",
		EarnersStore = "MilesPerSecond_v1",
		RarestStore = "RarestGhost_v1",
		CollectorsStore = "GhostTypesFound_v1",
		StudioSuffix = "_Studio",
		Refresh = 60,
		Size = 100,
		Shown = 10,
	},
	Data = {
		-- Studio tests write to their own store, so they never touch real players' data.
		StoreName = "PlayerData_v2",
		StudioStoreName = "PlayerData_Studio_v2",
		-- While away, ghosts keep making Miles for at most this long.
		OfflineProductionHours = 2,
		OfflineClaimMinimumSeconds = 5 * 60,
	},
	-- Robux: game passes (forever), developer products (each purchase) and timed boosts. Ids are set
	-- once the products exist in the Creator Hub (0 = not created yet: no prompt, Studio's /grant and
	-- /buy still work). Price is shown in the shop; the real one is the Creator Hub's. Effects are
	-- read through shared/Perks:
	--   MilesMult, SpeedMult, HatchMult, MalaiseMult, GazeMult, SlowMult, FlashlightRange  (multiplied)
	--   Luck, Revives, CarryBonus, PadBonus, MachineBonus, RackBonus, StartPizza  (added)
	--   NightVision, CleanerRepel, KeycardXray, PizzaXray  (on or off)
	Monetization = {
		-- All cash packs scale from this reference, using their configured Robux prices, times each
		-- pack's Bonus.
		CashPackReference = { Price = 19, Hours = 2 },
		-- Toggle: the player can turn it off and on in the inventory. Short: the line on its shop card.
		-- ProductId on a pass also keeps pending receipts from the former product valid after migration.
		Passes = {
			{ Id = "DoubleMiles", Name = "2× CASH", GamePassId = 2075529981, Price = 399, Short = "Twice the cash, forever", Description = "Ghosts make twice the cash, and every run pays double.", Effects = { MilesMult = 2 } },
			{ Id = "FastHatch", Name = "FAST HATCH", GamePassId = 2074576042, Price = 249, Short = "Hatch twice as fast", Description = "Suitcases hatch twice as fast.", Effects = { HatchMult = 0.5 } },
			{ Id = "BiggerRack", Hidden = true, Name = "BIGGER SUITCASE STORAGE", GamePassId = 2075362013, Price = 149, Short = "10 rack spots instead of 6", Description = "4 more spots on your luggage rack: 10 instead of 6.", Effects = { RackBonus = 4 } },
			{ Id = "BigBackpack", Name = "BIG BACKPACK", GamePassId = 2076148031, Price = 199, Toggle = true, Short = "Carry 5 suitcases", Description = "Carry 5 suitcases instead of 3, and they slow you down half as much.", Effects = { CarryBonus = 2, SlowMult = 0.5 } },
			{ Id = "NightVision", Name = "NIGHT VISION GOGGLES", GamePassId = 2075751987, Price = 399, Toggle = true, Short = "See in the dark", Description = "See in the dark, always. No battery, and the Cleaner does not notice.", Effects = { NightVision = true } },
			{ Id = "QueueMask", Name = "THE EYE MASK", GamePassId = 2075884067, Price = 149, Toggle = true, Short = "The Eye takes twice as long", Description = "Looking at The Eye builds up half as fast.", Effects = { GazeMult = 0.5 } },
			{ Id = "GuardianAngel", Name = "GUARDIAN ANGEL", GamePassId = 2074246017, Price = 399, Toggle = true, Short = "One free revive per run", Description = "Once per run, when you faint, you get back up where you fell, suitcases and all.", Effects = { Revives = 1 } },
			{ Id = "KeycardXray", Name = "KEYCARD XRAY VISION", GamePassId = 2088290673, ProductId = 3729563453, Price = 399, Toggle = true, Short = "See where the keycard hides", Description = "In a STAFF ONLY room, the hidden keycard shows through walls.", Effects = { KeycardXray = true } },
			{ Id = "PizzaXray", Name = "PIZZA XRAY", GamePassId = 2089733662, Price = 99, Toggle = true, Short = "Spot pizza through walls", Description = "Outlines pizza through walls in your current room.", Effects = { PizzaXray = true } },
		},
		-- Grants: Miles, timed Boosts, selected-hatcher finish, Revive tokens, and the fixed StarterGhost.
		-- Once products remain marked owned. ContextOnly products never appear in the SHOP catalog.
		Products = {
			{ Id = "StarterPack", Name = "STARTER PACK", ProductId = 3729561248, Price = 99, Once = true, Short = "Legendary Jet Lag (Soaked) + $1,000,000 + 3 revives", Description = "A Legendary Jet Lag ghost, Soaked and bound for NEW YORK, $1,000,000 and 3 saved revives. One per player.", Grant = { Miles = 1000000, Revive = 3, StarterGhost = true } },
			-- Bonus: a bigger pack pays this much more cash per Robux (a real bulk discount; the shop's
			-- Good / Great / Best Value badges come from it).
			{ Id = "MilesS", Name = "SMALL CASH PACK", ProductId = 3729561361, Price = 9, Bonus = 1, Short = "Scales with your income", Grant = { ProductionCash = true } },
			{ Id = "MilesM", Name = "MEDIUM CASH PACK", ProductId = 3729561426, Price = 19, Bonus = 1.1, Short = "Scales with your income", Grant = { ProductionCash = true } },
			{ Id = "MilesL", Name = "LARGE CASH PACK", ProductId = 3729561572, Price = 49, Bonus = 1.25, Short = "Scales with your income", Grant = { ProductionCash = true } },
			{ Id = "MilesXL", Name = "EXTRA LARGE CASH PACK", ProductId = 3729561706, Price = 299, Bonus = 1.5, Short = "Scales with your income", Grant = { ProductionCash = true } },
			{ Id = "SkipHatch", Name = "FINISH HATCH", ProductId = 3729561781, Price = 29, ContextOnly = true, Short = "Finish this suitcase now", Description = "Finish the suitcase at the hatcher you selected.", Grant = { Skip = "Selected" } },
			{ Id = "DoubleOfflineMiles", Name = "X2 OFFLINE CASH", ProductId = 3730266486, Price = 49, ContextOnly = true, Grant = { DoubleOffline = true } },
			{ Id = "SecondWind", Name = "1 REVIVE", ProductId = 3730003409, LegacyProductIds = { 3729561878 }, Price = 35, Short = "A revive for your next faint", Description = "Get back up where you fainted, suitcases and all.", Grant = { Revive = 1 } },
			{ Id = "Revives3", Name = "3 REVIVES", ProductId = 3730003504, Price = 89, Short = "3 saved revives", Description = "Keep 3 revives for future runs.", Grant = { Revive = 3 } },
			{ Id = "Revives5", Name = "5 REVIVES", ProductId = 3730003567, Price = 135, Short = "5 saved revives", Description = "Keep 5 revives for future runs.", Grant = { Revive = 5 } },
			{ Id = "Revives10", Name = "10 REVIVES", ProductId = 3730003633, Price = 249, Short = "10 saved revives", Description = "Keep 10 revives for future runs.", Grant = { Revive = 10 } },
			{ Id = "DoubleMilesHour", Name = "2× CASH (1 HOUR)", ProductId = 3729561932, Price = 19, Short = "Twice the cash for an hour", Grant = { Boosts = { "DoubleMilesHour" } } },
		},
		-- The STARTER PACK's ghost is the same for everyone, nothing in it is rolled: a Robux purchase
		-- with a random outcome would need odds on screen and PolicyService (paid random items).
		StarterGhost = { Type = "Jet Lag", Rarity = "Legendary", Era = "Modern", Year = 2025, Mutation = "Soaked",
			Destination = "NEW YORK", Id = "000099", HeightCm = 175, Weight = 70 },
		-- Timed: the clock is server time and keeps running while the player is away.
		Boosts = {
			DoubleMilesHour = { Name = "2× CASH", Seconds = 3600, Effects = { MilesMult = 2 } },
		},
		-- Revives: back up with this much Malaise, safe from fainting for this long. Without a free
		-- one, a fainting player is down for DownedSeconds with SECOND WIND on offer.
		ReviveMalaise = 30,
		ReviveShieldSeconds = 5,
		DownedSeconds = 8,
		-- Receipts kept in the profile so a purchase is never granted twice.
		ReceiptHistory = 100,
		-- Studio only: "/grant <PassId>", "/ungrant <PassId>" and "/buy <ProductId>" in chat.
		GrantCommand = "/grant",
		UngrantCommand = "/ungrant",
		BuyCommand = "/buy",
	},
	-- Starting capacity. Ghost spaces and incubators expand at the Miles Desk.
	-- The luggage rack can still expand through its storage pass.
	Cell = {
		Pads = 8,
		Machines = 3,
		RackSpots = 6,
		Upgrades = {
			{ Id = "GhostSpace", Name = "+2 GHOST SPACES", PerLevel = 2, Prices = { 5000000, 8000000000 }, Section = "Space" },
			{ Id = "Incubators", Name = "+1 INCUBATOR", PerLevel = 1, Prices = { 30000000, 30000000000 }, Section = "Space" },
			{ Id = "RackSpace", Name = "+2 RACK SPACE", PerLevel = 2, Prices = { 750000, 2000000000 }, Section = "Space" },
		},
	},
	Shop = {
		-- Prices are per level, calibrated with tools/econ_sim.py (2026-11-14 report in tools/economy).
		-- Entry equipment costs about five minutes of production when its gate becomes reachable;
		-- the final levels are long-term goals, spread across the core upgrades, mask and sensor.
		Products = {
			{
				Id = "Battery",
				Name = "BIGGER BATTERY",
				Effect = "The flashlight lasts %d%% longer",
				-- 12.5% of the 40-second base: +5 seconds per level, 90 seconds at level 10.
				PerLevel = 0.125,
				Prices = { 3000, 20000, 130000, 820000, 5400000, 35000000, 230000000, 1500000000, 10000000000, 90000000000 },
			},
			{
				Id = "Malaise",
				Name = "BRAVERY",
				Effect = "Fear goes up %d%% slower",
				-- 50% slower at level 10.
				PerLevel = 0.05,
				Prices = { 3000, 20000, 130000, 820000, 5400000, 35000000, 230000000, 1500000000, 10000000000, 90000000000 },
			},
			{
				-- The Announcement's counter: pushes it back DelaySlip.Seconds, then recharges
				-- (DelaySlip.BaseCooldown minus PerLevel per level; DelaySlipService).
				Id = "Delay",
				UnlockGate = 10,
				Name = "JAMMER",
				Effect = "Recharges %d seconds sooner",
				PerLevel = 40,
				Hint = "Jams the PA: The Announcement comes 30s later · recharges in 4 min at Lv 1",
				Prices = { 15000, 200000, 5000000, 125000000, 3125000000 },
			},
			{
				-- Prices set by Daniel (2026-11-16), x10-x20 per level; gate 25 is reached around minute 60
				-- at ~0.4M Miles/min (tools/economy), so level 1 is ~12 minutes of production there.
				Id = "Adrenaline",
				UnlockGate = 25,
				Name = "ADRENALINE",
				Effect = "Speed boost lasts %s seconds longer",
				PerLevel = 2.5,
				Hint = "1.5x movement speed for a short burst. Longer duration and faster recharge each level.",
				Prices = { 5000000, 100000000, 1000000000, 10000000000, 100000000000 },
			},
			{
				-- One extra slice in hand at the start of each run per level (ShopService).
				Id = "PackedLunch",
				UnlockGate = 25,
				Name = "PACKED LUNCH",
				Effect = "+%d pizza slices at the start of a run",
				PerLevel = 1,
				Hint = "Start every run with a slice of pizza in your pocket",
				Prices = { 10000000, 1000000000, 100000000000 },
			},
			{
				-- THE PURGE's counter (Inspection Ward), available at gate 25.
				-- Each level removes 8% of the gas slow, up to 80%.
				Id = "Respirator",
				UnlockGate = 25,
				Name = "RESPIRATOR MASK",
				Effect = "Gas makes you scared %d%% slower",
				PerLevel = 0.08,
				Hint = "Filters gas and reduces its movement penalty",
				SlowReliefPerLevel = 0.08,
				Prices = { 2000000, 8000000, 35000000, 150000000, 650000000, 2800000000, 12000000000, 50000000000, 150000000000, 350000000000 },
			},
			{
				-- THE BLIND SPOT's counter (CLOSED CIRCUIT, from gate 51). Five levels; what each one
				-- changes is BlindSpot.SensorLevels (range = SensorBaseRange + PerLevel per level).
				Id = "Sensor",
				UnlockGate = 50,
				Name = "HEARTBEAT SENSOR",
				Effect = "Senses the Entity %d studs further",
				PerLevel = 10,
				Hint = "Hold it with R · more precise every level · Lv 5: warns when it comes",
				Prices = { 25000000, 300000000, 3000000000, 30000000000, 300000000000 },
			},
		},
		-- Server-side ranges for the Miles desk and the owner's base kiosk.
		MaxDistance = 20,
		BaseMaxDistance = 12,
		BuyCooldown = 0.3,
		-- A first upgrade bought this soon after the nudge's GO counts as brought by the nudge.
		NudgedWithinSeconds = 120,
		-- Studio only: "/miles 1000" in chat gives Miles.
		DebugCommand = "/miles",
	},
	-- The first-time tutorial: one fixed run (started at once on joining), then the hatch, guided by
	-- arrows on the floor.
	Tutorial = {
		-- The run's rooms, in order: nothing; lights out (flashlight); STAFF ONLY with the keycard
		-- and a rare suitcase; a short corridor with EXIT. Its last door never opens.
		Rooms = { "Corridor_A", "WaitingRoom_A", "Security_A", "Corridor_B" },
		Seed = 20261107,
		DarkRoom = 2,
		PizzaRoom = 2,
		PizzaMalaise = 75,
		LockedRoom = 3,
		SuitcaseRoom = 3,
		SuitcaseRarity = "Uncommon",
		ExitRoom = 4,
		-- The tutorial's hatch, whatever the rarity.
		HatchSeconds = 5,
		ExtractionCash = 6000,
		-- "Ready for your next run?": its CONTINUE works after this long, and puts the player this far
		-- in front of the first terminal (studs), facing it.
		InfoReadSeconds = 2,
		NextRunDistance = 8,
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
	Analytics = {
		Enabled = true,
		RunFunnelName = "TerminalRunV1",
	},
	-- Selling: a suitcase off the rack (in the owner's cell, or in the RACK FULL window), a ghost
	-- only at the GHOST BUYER counter in the hangar.
	Sell = {
		-- A ghost sells for this many seconds of what it makes; a suitcase for this many seconds of
		-- what its rarity makes on average (its types' Rate by Weight): about a third of the ghost.
		GhostSecondsOfProduction = 3600,
		SuitcaseSecondsOfProduction = 1200,
		-- Held, so nothing is sold by accident; on R, beside the Hatch prompt (E).
		HoldSeconds = 1.2,
		KeyCode = Enum.KeyCode.R,
		-- The GHOST BUYER counter (ServerStorage/Hangar/GhostBuyer, PrimaryPart Counter): server-side
		-- limit, above the prompt's own range, and the gap between two sales.
		BuyerMaxDistance = 20,
		BuyerCooldown = 0.3,
		-- A ghost's SELL button asks once more ("SURE?") for this long before it goes back.
		ConfirmSeconds = 3,
	},
	Hatch = {
		-- Seconds in a hatching machine, by rarity (GDD). The timer runs on server time.
		Seconds = {
			Common = 60,
			Uncommon = 180,
			Rare = 420,
			Epic = 900,
			Legendary = 2700,
			Mythic = 7200,
			Secret = 14400,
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
		-- Visual size in the owner's space. Specimen identity and production do not change.
		RarityScale = { Common = 0.95, Uncommon = 1.08, Rare = 1.24, Epic = 1.44, Legendary = 1.78, Mythic = 2.08, Secret = 2.42 },
		-- Presentation only. The legacy type Scale below still defines specimen height/weight on new rolls.
		-- The Last Bus: a whole bus at Secret size (2.42) filled the cell (footprint 20 of a 32-wide
		-- cell); at 0.7 it is still the biggest ghost, about The Carousel's size.
		VisualTypeScale = { ["Lost Kid"] = 0.74, ["The Last Bus"] = 0.7 },
		VisualAccents = { Legendary = Color3.fromRGB(90, 245, 218), Mythic = Color3.fromRGB(255, 210, 83), Secret = Color3.fromRGB(118, 255, 210) },
		-- By rarity: the passengers who never left. Color is the body; Scale shrinks the small ones;
		-- Note is the Registry's line about them (LF-001 onwards, in this order). Rate: Miles a second
		-- before mutation and destination. Weight: how often it is the one a suitcase of that rarity holds.
		Types = {
			Common = {
				{ Name = "The Napper", Rate = 1, Weight = 30, Color = Color3.fromRGB(140, 120, 230), Note = "Fell asleep at the gate. Never heard the boarding call." },
				{ Name = "Backpacker", Rate = 3, Weight = 20, Color = Color3.fromRGB(200, 160, 70), Note = "Forty countries on the bag. This airport is the last one." },
				{ Name = "Lost Kid", Rate = 8, Weight = 10, Color = Color3.fromRGB(90, 170, 240), Scale = 0.72, Note = "Was told to wait right here. Still is." },
				{ Name = "The Shopper", Rate = 2, Weight = 25, Color = Color3.fromRGB(240, 150, 190), Note = "Bought everything in Duty Free. Still can't afford the flight home." },
				{ Name = "The Gamer", Rate = 5, Weight = 15, Color = Color3.fromRGB(130, 140, 230), Note = "Battery at 1%. Charger in checked luggage." },
			},
			Uncommon = {
				{ Name = "Businessman", Rate = 12, Weight = 30, Color = Color3.fromRGB(120, 130, 150), Note = "Missed the meeting. Missed every meeting since." },
				{ Name = "The Surfer", Rate = 18, Weight = 25, Color = Color3.fromRGB(255, 160, 90), Note = "Waiting for a flight to a wave that is long gone." },
				{ Name = "Plane Spotter", Rate = 40, Weight = 15, Color = Color3.fromRGB(120, 170, 120), Note = "Logged every plane that ever landed here. Waiting for one more." },
				{ Name = "Baggage Handler", Rate = 60, Weight = 10, Color = Color3.fromRGB(240, 150, 70), Note = "Loaded ten thousand bags. Never found his own." },
				{ Name = "Duty Free Clerk", Rate = 25, Weight = 20, Color = Color3.fromRGB(235, 200, 150), Note = "Would you like to try our new fragrance? You would. You will." },
			},
			Rare = {
				{ Name = "Influencer", Rate = 100, Weight = 30, Color = Color3.fromRGB(255, 130, 200), Note = "Posting from the lounge. Nobody has seen the posts." },
				{ Name = "Flight Attendant", Rate = 500, Weight = 10, Color = Color3.fromRGB(110, 140, 220), Note = "Still checking that the seatbelts are fastened." },
				{ Name = "Security Guard", Rate = 330, Weight = 15, Color = Color3.fromRGB(100, 120, 170), Note = "Please remove your belt, your shoes, your soul." },
				{ Name = "Sky Chef", Rate = 150, Weight = 25, Color = Color3.fromRGB(250, 235, 210), Note = "Cooked the in-flight meal for a flight that never left." },
				{ Name = "The Honeymooners", Rate = 220, Weight = 20, Color = Color3.fromRGB(255, 205, 225), Note = "Two tickets, one window seat. Still arguing about it." },
			},
			Epic = {
				{ Name = "Pilot", Rate = 5000, Weight = 15, Color = Color3.fromRGB(200, 215, 240), Note = "Cleared for take-off. The tower never answered." },
				{ Name = "The DJ", Rate = 1000, Weight = 35, Color = Color3.fromRGB(170, 110, 255), Note = "Plays the same boarding chime on loop. Forever." },
				{ Name = "Air Traffic Controller", Rate = 3000, Weight = 22, Color = Color3.fromRGB(130, 210, 160), Note = "Still guiding planes no one else can see." },
				{ Name = "Customs Officer", Rate = 1800, Weight = 28, Color = Color3.fromRGB(120, 155, 205), Note = "Anything to declare? Your soul is over the limit." },
			},
			Legendary = {
				{ Name = "The Cleaner", Rate = 50000, Weight = 15, Color = Color3.fromRGB(110, 200, 190), Scale = 1.15, Note = "Kept the terminal spotless. Kept it, and kept it." },
				{ Name = "Lost Property", Rate = 10000, Weight = 35, Color = Color3.fromRGB(205, 180, 140), Note = "Everything nobody came back for. It came back for them." },
				{ Name = "Jet Lag", Rate = 30000, Weight = 22, Color = Color3.fromRGB(160, 150, 235), Note = "Lives in every time zone at once. Sleeps in none." },
				{ Name = "The Night Shift", Rate = 18000, Weight = 28, Color = Color3.fromRGB(205, 175, 120), Note = "Clocked in in 1979. Never clocked out." },
			},
			Mythic = {
				{ Name = "Final Call", Rate = 500000, Weight = 20, Color = Color3.fromRGB(255, 200, 90), Note = "The last announcement, given a body." },
				{ Name = "Flight 404", Rate = 280000, Weight = 35, Color = Color3.fromRGB(160, 210, 240), Note = "Departed 1962. Not found." },
				{ Name = "The Tower", Rate = 150000, Weight = 45, Color = Color3.fromRGB(170, 180, 200), Note = "Sees every runway. Lands nothing." },
			},
			Secret = {
				{ Name = "Still Waiting", Rate = 5000000, Weight = 20, Color = Color3.fromRGB(120, 220, 130), Note = "Ordered a pizza to Gate 0. It is on its way." },
				{ Name = "The Carousel", Rate = 2800000, Weight = 35, Color = Color3.fromRGB(230, 190, 130), Note = "Has been turning since opening day. It will not stop for you." },
				{ Name = "The Last Bus", Rate = 1500000, Weight = 45, Color = Color3.fromRGB(150, 210, 170), Note = "Drove passengers to the plane for forty years. The plane left. The bus didn't." },
			},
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
		DepthFactor = 25,
		-- Miles a ghost makes per second: its type's Rate (Types), times its mutation's and the rare
		-- destination's bonus (Economy.GhostRate). Shown per second everywhere.
		MutationMultiplier = { None = 1, Soaked = 2, Delayed = 5, Cancelled = 15, ["Red-Eye"] = 50 },
		RareDestinationMultiplier = 3,
		-- Accrue precisely; pay whole Miles directly to the account every second.
		ProductionInterval = 1,
		PayoutInterval = 1,
		Destinations = { "NEW YORK", "DUBAI", "LONDON", "PARIS", "ROME", "BERLIN", "MADRID", "VIENNA", "ISTANBUL", "TOKYO" },
		RareDestinations = { "ATLANTIS", "YESTERDAY", "GATE 0", "HOME", "NOWHERE", "THE MOON" },
		RareDestinationChance = 0.03,
		-- Every release without a rare destination makes the next one DestinationGrowth likelier
		-- (0.12 = 12% of its base chance); every release without a given mutation does the same for
		-- that mutation. Up to MaxMultiplier times as likely; it starts over once it comes.
		Pity = { DestinationGrowth = 0.12, MutationGrowth = 0.1, MaxMultiplier = 5 },
		Material = Enum.Material.SmoothPlastic,
		Transparency = 0.35,
		-- Their clothes and props read a little more solid than they do.
		CostumeTransparency = 0.15,
	},
	Board = {
		-- The departure boards show how deep the run is: the gate of the newest room reached.
		Format = "GATE %d",
	},
	-- A new player's first real runs (after the tutorial), decided per run on the server
	-- (Util/NewPlayerAssist): a run is assisted when any of its players has started fewer than Runs
	-- real runs. In an assisted run from gate 1, EXIT doors can be placed from ExitFromRoom and every
	-- room up to DenseThroughGate that can hold one gets one (room selection prefers those rooms).
	-- On screen (NewPlayerAssistController), in assisted runs and the tutorial's: suitcases in the
	-- current room outlined through walls with a marker. ("NEXT EXIT" in every real run, and the
	-- EXIT doors' look everywhere, are drawn by the same controller: ExitDoor.Look.)
	NewPlayerAssist = {
		Enabled = true,
		Runs = 3,
		ExitFromRoom = 2,
		DenseThroughGate = 10,
		-- Server: how often the room the player is in and the rooms to the nearest EXIT are worked out.
		UpdateInterval = 0.3,
		-- How far ahead "EXIT IN" looks (rooms are generated a few ahead anyway).
		LookAhead = 12,
		SuitcaseColor = Color3.fromRGB(255, 215, 90),
	},
	-- The community group (GroupRewardService, the shop's last card): joining it, from the shop's
	-- prompt or anywhere else, earns one free suitcase of RewardRarity, once per player. Id = 0 turns
	-- the offer off (the card is hidden). A claim is checked on the server (Player:IsInGroupAsync).
	Group = {
		Id = 741927942,
		RewardRarity = "Epic",
		ClaimCooldown = 3,
	},
	ExitDoor = {
		-- How every EXIT door looks, in every run (client, NewPlayerAssistController): the sign keeps
		-- a steady, brighter green and its "EXIT" is lit (SignTextBrightness), so it always reads; a
		-- thin neon line runs along the front of the door's frame and the sign's top and bottom edges;
		-- a green light spills into the room. Lines and light breathe slowly (transparency and
		-- brightness from the first value to the second, once per PulseSeconds); walking into the room
		-- makes them flare up Flashes times, one per FlashSeconds (light up to FlashBrightness).
		Look = {
			SignColor = Color3.fromRGB(28, 170, 85),
			SignTextBrightness = 2,
			LineColor = Color3.fromRGB(90, 255, 150),
			LineThickness = 0.12,
			LineTransparency = { 0.45, 0.15 },
			LightColor = Color3.fromRGB(90, 255, 140),
			LightRange = 20,
			LightBrightness = { 0.9, 1.8 },
			PulseSeconds = 2.6,
			Flashes = 3,
			FlashSeconds = 0.5,
			FlashBrightness = 4,
		},
		-- About this share of rooms gets an EXIT, whatever share of a district's models can hold one:
		-- each room adds Share of credit, and the next room with an exit point gets the door once the
		-- credit passes 1 ± Jitter (ExitService). MaxCredit keeps a run of exit-less models from
		-- bunching the doors up afterwards. Taking it is the extraction: back to the hangar with
		-- everything carried.
		Share = 1 / 3,
		Jitter = 0.35,
		-- Credit kept through a run of exit-less models, so the average stays about one in three.
		MaxCredit = 2.5,
		-- Never longer than this many rooms without one: the next room that can hold it gets it.
		MaxGap = 4,
		-- No way out before this room.
		MinRoomIndex = 4,
		-- Hold E, or the touch prompt, continuously before extracting.
		HoldSeconds = 2,
		-- Server-side limit, above the prompt's own range to tolerate latency.
		MaxDistance = 14,
	},
	Power = {
		-- Eligible rooms draw blackout odds from RunRevamp for their district.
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
	Adrenaline = {
		SpeedMultiplier = 1.5,
		-- Recharge starts when the burst ends.
		Durations = { 10, 12.5, 15, 17.5, 20 },
		Cooldowns = { 90, 80, 70, 60, 50 },
		-- The view widens with the speed; the shot itself jolts it in first.
		WidenDegrees = 10,
		JoltDegrees = 7,
		EdgeOpacity = 0.4,
		-- How hard the edges throb with the pulse (beats per second).
		ThrobRate = 2.6,
		ThrobAmount = 0.35,
		-- World sounds go dull under the rush (dB, on WorldSounds); the body is what you hear.
		MuffleHighGain = -22,
		MuffleMidGain = -9,
		-- The last seconds: the heart slows, the world comes back.
		ComedownSeconds = 1.5,
		-- Creator Store audio, measured and loaded in Studio. Private to the user's rush.
		UseClickSoundId = "rbxassetid://9119717523", -- mechanical toggle, ProSoundEffects
		UseClickVolume = 0.7,
		UseHissSoundId = "rbxassetid://9113046623", -- aerosol burst, the shot, 1.14s
		UseHissVolume = 0.6,
		UseHissPlaybackSpeed = 1.35,
		UseBoomSoundId = "rbxassetid://9125484367", -- deep reverberant boom, the kick, 4.44s
		UseBoomVolume = 0.9,
		PulseSoundId = "rbxassetid://132163421525060", -- fast heartbeat loop, Daily Sounds, 2.47s
		PulseVolume = 1,
		PulsePlaybackSpeed = 1.05,
		BreathSoundId = "rbxassetid://123035842146872", -- heavy breathing loop, 5.72s
		BreathVolume = 0.45,
		Tick = 0.1,
	},
	Endless = {
		WingChance = 0.10,
		BlindSpotLightChance = 0.10,
		BlindSpotDarkChance = 0.25,
		PizzaBlockSize = 30,
	},
	Pizza = {
		-- Supply stops per block of rooms (PizzaSchedule.Block): one slice per player at each stop.
		-- Blocks start on the terminal gates (1, 11, 26, 51, 81). 41-50 has 10 rooms, so 2 stops.
		Blocks = {
			{ First = 1, Last = 10, Stops = 3 },
			{ First = 11, Last = 25, Stops = 3 },
			{ First = 26, Last = 40, Stops = 3 },
			{ First = 41, Last = 50, Stops = 2 },
			{ First = 51, Last = 65, Stops = 3 },
			{ First = 66, Last = 80, Stops = 3 },
		},
		-- From gate 81 on: this many stops in every block of this many rooms.
		EndlessFirst = 81,
		EndlessBlock = 20,
		EndlessStops = 3,
		Relief = 30,
		-- A slice can be eaten on the spot or taken for later, up to this many.
		MaxCarried = 3,
		EatCooldown = 0.5,
		-- An extra, personal slice just inside the room after the player's own, as soon as their
		-- Malaise reaches Malaise.HighValue (where the bar turns red); once per Cooldown seconds.
		Rescue = { Cooldown = 600, DoorOffset = 4 },
		-- Spawns/Item_* points sit this far above the floor.
		PointHeight = 1.2,
		MaxPlayers = 4,
		-- Several slices on one spot lie this far apart.
		Spread = 0.9,
	},
	Seat = {
		-- Every sliding window of three run rooms has at least this many usable seats.
		MinimumPerThreeRooms = 4,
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
		-- On top of the bag: +10 points of chance for every such room without a wing since the
		-- last one (or the run's start), so a long dry spell soon ends.
		PityPerMiss = 0.1,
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
	Ward = {
		ButtonHold = 0.4,
		MaxDistance = 11,
		-- Clearance rooms: at least this many ordinary rooms between two, and at most this many per
		-- district (about one every 5 rooms in the ward's 25).
		MinGap = 4,
		MaxPerDistrict = 4,
	},
	-- THE PURGE (PurgeService): decontamination vents that fill a ward room with gas when its door opens.
	Purge = {
		-- Red and black balls: 1/6 in stages 3-4, 1/8 in endless.
		Odds = { [3] = { 1, 5 }, [4] = { 1, 5 }, [5] = { 1, 7 } },
		-- Malaise per second in the gas, before the district's multiplier and resistance (the room is
		-- also dark, which adds the usual dark rise without a flashlight).
		RisePerSecond = 2.1,
		-- Walk speed in the gas (32% slow).
		SpeedMult = 0.68,
		-- Along the room (0 = entrance, 1 = exit): where the ceiling vents go.
		VentSpots = { 0.3, 0.55, 0.8 },
		JetSeconds = 4,
		JetIdleRate = 3,
		FogTransparency = 0.3,
		FogVolumePerParticle = 1100,
		FogMaxRate = 60,
		-- The fog is a grid of cells about this wide, so the flashlight can thin out the ones it hits.
		FogCellSize = 10,
		-- Client: inside the flashlight beam the fog fades towards this transparency (FogTransparency
		-- elsewhere), at this speed (share per second). The beam is widened a little for soft edges.
		BeamClearTransparency = 0.9,
		BeamFadeSpeed = 3,
		BeamExtraAngle = 8,
		Tick = 0.25,
		-- ProSoundEffects: "Hiss Clunk Air Releases Mechanical 2", then a constant dull hiss.
		BurstSoundId = "rbxassetid://9114808682",
		BurstVolume = 1,
		LoopSoundId = "rbxassetid://9125353894",
		LoopVolume = 0.55,
		-- Client: how much the view blurs in the gas.
		BlurSize = 5,
	},
	-- THE SEALED LAB (Rooms/SealedLab, LabService): the ward's wing. The door seals behind you and the
	-- purge starts; a blue beacon blinks three letters in Morse, the reference chart by the door
	-- decodes them, and turning the lettered valves in that order clears the gas, opens the case
	-- (a suitcase two rows rarer) and unseals the door.
	Lab = {
		-- Malaise per second from the gas at the start; each right valve takes a third off.
		RisePerSecond = 2.1,
		-- A wrong valve: the sequence starts again, the gas comes back in full, and a gulp of it.
		WrongPenalty = 8.4,
		ValveHold = 1,
		ValveDistance = 9,
		-- After an arrival, the door seals this many seconds later (a group comes in together).
		SealDelay = 4,
		RowsDeeper = 2,
		-- Morse timing (seconds): one unit is a dot; a dash is three; letters three apart. The START
		-- button plays the code once (it can be pressed again any time).
		Unit = 0.4,
		ReplayCooldown = 1,
		-- The three valves are A, B and C; the code is the three in a shuffled order.
		Letters = { "A", "B", "C" },
		-- Ward wings (district 3), planned per run (WingService): this many Sealed Labs (min, max) and
		-- exactly this many Cleaner wings, nothing else. Shuffled, one due in each equal stretch of
		-- the district from WardFirstGate rooms in to WardLastMargin rooms before its end.
		WardLabs = { 1, 2 },
		WardCleaners = 1,
		WardFirstGate = 2,
		WardLastMargin = 3,
	},
	Inspection = {
		TimeLimit = 90,
		MoveSeconds = 7,
		WarningSeconds = 2,
		ScanSeconds = 3,
		MovementTolerance = 1.5,
		MaxViolations = 3,
		Tick = 0.1,
		ClearanceHold = 0.6,
		WarningSoundId = "rbxassetid://9125540218",
		WarningVolume = 0.65,
		ScanSoundId = "rbxassetid://9112775612",
		ScanVolume = 0.4,
		ViolationSoundId = "rbxassetid://91501650514390",
	},
	MimicHold = {
		-- Starts on first entry; leaving and coming back never replenishes the air.
		Seconds = 60,
		WarningSeconds = 25,
		CriticalSeconds = 10,
		Tick = 0.1,
		-- APM: Suspense Pulse. Local to the hold, separate from the Cleaner's drone.
		MusicSoundId = "rbxassetid://1839655007",
		MusicVolume = 0.4,
		TickSoundId = "rbxassetid://131277917354604",
		TickVolume = 0.3,
		AlarmSoundId = "rbxassetid://100741812168783",
		AlarmVolume = 0.55,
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
		-- A player walks at 16 in a run (Movement.RunWalkSpeed), so it can be outrun for a while but not
		-- ignored. Kept at the same share of the player's speed as before (10.5 of 14).
		ChaseSpeed = 12,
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
		-- Fixed encounter quotas through room 80; ineligible rooms never consume them.
		MinRoomIndex = 10,
		RoomQuotas = {
			{ LastRoom = 25, Count = 1 },
			{ LastRoom = 50, Count = 2 },
			{ LastRoom = 80, Count = 3 },
		},
		Tick = 0.1,
		-- The figure appears when the door into its room opens. It stays until its eyes and a player's
		-- eyes can see a substantial part of it, then this long.
		ShowSeconds = 5,
		-- The centre of its eye (the figure is one large eye), above the root (RootHeight).
		EyeHeight = 1.5,
		-- Seconds of continuous looking per player; looking away resets the exposure.
		GazeLimit = 1.5,
		-- Taken: it rushes at the screen for this long, then the run ends as if the player fainted.
		LungeSeconds = 0.5,
		-- Looking means the figure lies within this many degrees of the camera's direction,
		-- with nothing solid in between, from no further than WatchRange.
		ViewAngle = 35,
		WatchRange = 90,
		-- At least three of the eight figure samples must be visible together.
		MinVisiblePoints = 3,
		-- Dark rooms make no difference: it glows. See-through parts (glass, invisible blockers)
		-- do not hide it either (QueueService).
		-- Reliable, timestamped camera reports; missing or late input cannot build gaze.
		LookSendInterval = 0.05,
		LookStaleSeconds = 0.2,
		-- A reported camera further than this from the player's head is treated as at the head.
		MaxCameraDistance = 40,
		-- The root of the figure stands this far above the floor.
		RootHeight = 3.2,
		-- Heard by players near the room when it appears; while looking at it; when it takes someone.
		-- Its own sound, and the only warning: a deep thump and a sonar ping (APM, Heavy Sonar).
		-- The one-shots are 6-7 s recordings: each plays for its *Seconds, then fades out (0.5 s), and
		-- all of them fade the moment it is gone (QueueController).
		AppearSoundId = "rbxassetid://9040279850",
		AppearVolume = 0.25,
		AppearSeconds = 1.5,
		AppearHearRange = 120,
		-- Walking into its room: a choir's two chords (APM, Drama Sting 7), slowed, cut short.
		EnterSoundId = "rbxassetid://1846902441",
		EnterVolume = 0.18,
		EnterSeconds = 2.5,
		EnterPitch = 0.8,
		-- While looking at it: rises with the gaze, from silence to this.
		GazeSoundId = "rbxassetid://9112775612",
		GazeVolume = 0.5,
		TakenSoundId = "rbxassetid://1837950656",
		TakenVolume = 0.4,
		TakenSeconds = 1.2,
		-- The screen tints this much at the limit.
		GazeTint = 0.75,
	},
	-- DELAY SLIP: The Announcement comes Seconds later; recharge = BaseCooldown - Shop PerLevel x level
	-- (Lv 1: 240 s ... Lv 5: 80 s), never under MinCooldown.
	DelaySlip = {
		Seconds = 30,
		BaseCooldown = 280,
		MinCooldown = 60,
	},
	-- THE BLIND SPOT (CLOSED CIRCUIT, gates 51-80): a black shape in the dark whose eyes are all you
	-- see. The flashlight banishes it; coming close raises Malaise; touching it is fainting.
	BlindSpot = {
		Tick = 0.1,
		-- Red and black balls: about one room in three of the sector.
		Odds = { 1, 2 },
		-- Never at these gates (arrival, set pieces).
		SkipGates = { [51] = true, [60] = true, [80] = true },
		-- Where it may stand: a grid over the room, this many studs apart, kept this far from the
		-- entrance when it first appears.
		GridStep = 6,
		-- Grid points this close (with a clear line between) are neighbours it can step between.
		NeighbourRange = 9,
		SpawnMinFromEntrance = 24,
		WanderSpeed = 4,
		StalkSpeed = 5.5,
		-- Each step picks the neighbour that gets closer to its goal plus up to this much noise
		-- (studs), so it never comes in a straight line; and now and then it stops for a moment.
		StepNoise = 10,
		PauseChance = 0.18,
		PauseSeconds = { 0.6, 1.6 },
		-- Mostly it waits where players have to pass: the way to the exit, a keycard, a hidden
		-- point. It stays there this long unless someone comes close, then moves on.
		LurkChance = 0.65,
		LurkSeconds = { 12, 25 },
		-- It comes for a player it can see from this far (its eyes to theirs, nothing in between),
		-- once it has watched them this long; out of sight, that watching fades at the same pace.
		-- While lurking it only comes for someone within LurkStrikeRange.
		StalkRange = 50,
		LurkStrikeRange = 18,
		NoticeSeconds = 2.5,
		EyeHeight = 8.2,
		-- Held in the flashlight's beam this long (seconds), it comes apart; it is back after a while,
		-- at least this far from every player.
		BanishSeconds = 0.4,
		RespawnSeconds = { 10, 15 },
		-- It (re)appears at least this far from every player, and out of their sight when it can.
		RespawnMinDistance = 35,
		-- Malaise per second, rising from nothing at NearRange to PressPerSecond at ContactRange.
		-- Within ContactRange it surges by SurgePerSecond on top, past every resistance: about a
		-- second to get away before Malaise is full (and the player faints).
		NearRange = 16,
		ContactRange = 6,
		PressPerSecond = 9,
		SurgePerSecond = 110,
		-- HEARTBEAT SENSOR: a top-down view around the holder. Range = SensorBaseRange + Shop
		-- "Sensor" PerLevel per level; each level improves position accuracy (studs).
		-- All levels refresh every 0.5 seconds. The top level also warns when it is coming for you.
		SensorBaseRange = 10,
		SensorInterval = 0.5,
		SensorLevels = {
			{ Jitter = 6 },
			{ Jitter = 4 },
			{ Jitter = 2.5 },
			{ Jitter = 1 },
			{ Jitter = 0 },
		},
		SensorWarnLevel = 5,
		SensorToggleCooldown = 0.25,
		-- Sounds (verified in Studio). Entering its room; coming apart; the low rumble near it; the beep.
		RoomSoundId = "rbxassetid://9116420139",
		RoomVolume = 0.55,
		BanishSoundId = "rbxassetid://101950628492250",
		BanishVolume = 0.8,
		NearSoundId = "rbxassetid://9119386571",
		NearVolume = 0.7,
		BeepSoundId = "rbxassetid://124455167265111",
		BeepVolume = 0.35,
	},
	Keycard = {
		-- Each eligible room draws a lock from its district's bag in RunRevamp.
		MinRoomIndex = 3,
		-- At a STAFF ONLY door nobody in the party can open yet, FIND THE KEYCARD FIRST at most this often.
		LockedNoticeSeconds = 4,
		-- Up to this gate a keycard is not hidden: it lies on the floor on the way to the locked door
		-- (tried at these shares of the way from the entrance and these studs to either side of it,
		-- first clear spot wins), and is picked up at once (KeycardService).
		EasyThroughGate = 10,
		EasyAlong = { 0.55, 0.45, 0.65, 0.35, 0.75, 0.25 },
		EasyLateral = { 3, -3, 5, -5, 1.5, -1.5, 0 },
		-- Every keycard, wherever it lies: a very small glow and a few sparkles drifting up.
		GlowColor = Color3.fromRGB(120, 220, 255),
		GlowRange = 3.5,
		GlowBrightness = 0.6,
		SparkleRate = 3,
		-- A room can be both locked and dark only from this room on.
		MinDarkLockedRoom = 15,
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
		-- A full battery lasts 40 seconds before shop upgrades.
		DrainPerSecond = 100 / 40,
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
		-- Later announcements use the interval for the current district in RunRevamp.
		WarningSeconds = 12,
		WaveSeconds = 6,
		WaveFadeSeconds = 1,
		-- Once every player in the run is safe (seated, or in a protected room), the warning ends
		-- this soon and the wave lasts only this long, so nobody sits through the full timers.
		SeatedWarningSeconds = 3,
		SeatedWaveSeconds = 3,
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
		-- Then a ring of light spreading on the floor, and turning rays with a tint on the screen as
		-- the player comes within TintDistance (the Secret one blurs the view a little as well).
		PulseFrom = "Legendary",
		RaysFrom = "Mythic",
		TintDistance = 40,
		TintAmount = 0.3,
		SecretBlur = 1.5,
		-- The sound a suitcase lying in a run makes, heard from Distance studs and growing with every
		-- step closer; rarer is further, louder and in more layers.
		Proximity = {
			Rare = { Distance = 90, Layers = { { SoundId = "rbxassetid://9114655165", Volume = 0.5, Pitch = 0.85 } } },
			Epic = { Distance = 90, Layers = { { SoundId = "rbxassetid://9125898973", Volume = 1, Pitch = 1.15 } } },
			Legendary = { Distance = 90, Layers = {
				{ SoundId = "rbxassetid://121538758381608", Volume = 1 },
				{ SoundId = "rbxassetid://9125898975", Volume = 0.6, Pitch = 1.1 },
			} },
			Mythic = { Distance = 90, Layers = {
				{ SoundId = "rbxassetid://121538758381608", Volume = 1.2, Pitch = 1.2 },
				{ SoundId = "rbxassetid://9125898975", Volume = 0.9, Pitch = 0.8 },
			} },
			Secret = { Distance = 90, Layers = {
				{ SoundId = "rbxassetid://9125899162", Volume = 1.2, Pitch = 0.6 },
				{ SoundId = "rbxassetid://121538758381608", Volume = 0.7, Pitch = 0.5 },
			} },
		},
		-- Taking a suitcase off the floor: the only suitcase sound in a run (finding one is silent).
		-- From BigFrom on, a bigger "bling"; pitch rises PitchPerRank per rarity rank, +/- PitchJitter/2.
		SuitcasePickup = {
			SoundId = "rbxassetid://4612374209",
			Volume = 0.55,
			BigSoundId = "rbxassetid://4612374036",
			BigVolume = 0.7,
			BigFrom = "Rare",
			PitchPerRank = 0.025,
			PitchJitter = 0.08,
		},
		-- Sounds that had none: every button, sitting, hiding in a locker,
		-- a key used on a door, the flashlight's battery running low and out, eating, the heart
		-- beating as Malaise gets high, and the fanfare of a Robux purchase.
		ClickSoundId = "rbxassetid://9125746460",
		ClickVolume = 0.4,
		ClickPitch = 1.4,
		SitSoundId = "rbxassetid://9113384209",
		SitVolume = 0.6,
		LockerSoundId = "rbxassetid://9119633507",
		LockerVolume = 0.7,
		UnlockSoundId = "rbxassetid://9125540218",
		UnlockVolume = 0.8,
		BatteryLowSoundId = "rbxassetid://9125540218",
		BatteryLowVolume = 0.5,
		EatSoundId = "rbxassetid://137096768206416",
		HeartbeatSoundId = "rbxassetid://6202853067",
		HeartbeatFrom = 70,
		HeartbeatVolume = 1,
		FanfareSoundId = "rbxassetid://9041792228",
		-- The release cut scene (ReleaseCinematic): camera cuts, impacts as each fact lands, the
		-- build-up before a rare destination, and the scare of the Red-Eye.
		Cinematic = {
			Whoosh = "rbxassetid://9114159659",
			WhooshFly = "rbxassetid://9114157694",
			Spirit = "rbxassetid://9119466852",
			Thump = "rbxassetid://1837830314",
			Boom = "rbxassetid://9125484526",
			DrumRoll = "rbxassetid://1840444182",
			Riser = "rbxassetid://1837834284",
			Scare = "rbxassetid://9043343295",
			Thunder = "rbxassetid://72113341430811",
			-- Delayed: a clock ticking (1 s, looped, sped up with the spinning hands), then an old
			-- alarm clock going off when the word settles.
			ClockTick = "rbxassetid://131277917354604",
			ClockAlarm = "rbxassetid://100741812168783",
			-- Short and with no ending of their own (the old 8 s success sting sounded like the
			-- scene was over): one hit under the mutation's slam, a twinkle on a rare city.
			MutationHit = "rbxassetid://9047207931",
			RareCity = "rbxassetid://135385970610304",
		},
		SpotSoundId = "rbxassetid://9116395085",
		PickupSoundId = "rbxassetid://2575934454",
		CoinSoundId = "rbxassetid://1169806635",
		PurchaseSoundId = "rbxassetid://4612374036",
		ErrorSoundId = "rbxassetid://91501650514390",
		RecordSoundId = "rbxassetid://1848016523",
		-- AmbientSorcery: a short positive UI confirmation, separate from the record fanfare.
		ReviveSoundId = "rbxassetid://77117485112690",
		ReviveVolume = 0.35,
		HatchSoundId = "rbxassetid://9125635650",
		ReadySoundId = "rbxassetid://9116394876",
		NewGhostSoundId = "rbxassetid://9045122780",
		-- Moments (SoundCueController): the flashlight's switch (heard by players nearby, from the
		-- head), arriving in a run, stepping into a dark wing, and the two ways a run ends.
		FlashlightSoundId = "rbxassetid://9070807695",
		FlashlightVolume = 1,
		RunStartSoundIds = { "rbxassetid://1840084286", "rbxassetid://134785366676981" },
		RunStartVolume = 0.6,
		-- An eerie gong (APM "Horror Cue 4 (A)"): the Cleaner's wing is a danger, not a reward.
		WingSoundId = "rbxassetid://1846714517",
		WingVolume = 0.7,
		ExtractedSoundId = "rbxassetid://77836720354344",
		ExtractedVolume = 0.8,
		-- Fainting is a loss, not a jingle: a reversed swell into a long echo (APM, Horror Tools) when the
		-- run is over, a deep resonant hit (Pro Sound Effects) as you go down, and a slow heartbeat while
		-- you lie there.
		FaintedSoundIds = { "rbxassetid://9043345004" },
		FaintedVolume = 0.7,
		DownedSoundId = "rbxassetid://9113435861",
		DownedVolume = 0.9,
		DownedHeartbeatId = "rbxassetid://176554627",
		DownedHeartbeatVolume = 0.8,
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
