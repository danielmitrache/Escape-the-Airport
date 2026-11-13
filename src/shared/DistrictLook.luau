--!strict
-- How each district looks and feels, client side: light, haze, grading, the colour of its storm and
-- what drifts in the air. Index = district tier (RunRevamp.DistrictIndex). Tier 1 matches the
-- airport's Lighting in default.project.json. See vault: revamp-run-uri.md ("The Holding").

export type Motes = {
	Texture: string,
	Rate: number,
	Color: ColorSequence,
	Size: NumberSequence,
	Lifetime: NumberRange,
	Speed: NumberRange,
	-- Positive Y rises: lost paper drifts upward in the deep districts.
	Acceleration: Vector3,
	LightEmission: number,
	Transparency: NumberSequence,
	Squash: NumberSequence?,
	RotSpeed: NumberRange?,
}

export type Look = {
	Ambient: Color3,
	OutdoorAmbient: Color3,
	Brightness: number,
	Density: number,
	Haze: number,
	Offset: number,
	AtmosphereColor: Color3,
	Decay: Color3,
	Glare: number,
	Saturation: number,
	Contrast: number,
	Tint: Color3,
	BloomIntensity: number,
	-- Storm: colours a strike picks from, seconds between strikes, and how hard it lights the room.
	Lightning: { Colors: { Color3 }, Period: number, Strength: number },
	Motes: { Motes },
	-- How loud the rain and thunder of the storm outside are here (1 = as in the terminal).
	Rain: number?,
	-- Background sound: loops that fade in with the district, and one-shots placed around the
	-- player at random moments (distant clanks, drips).
	Ambience: Ambience?,
}

export type Ambience = {
	Loops: { { Id: string, Volume: number, Speed: number?, Muffled: boolean? } },
	OneShots: { Ids: { string }, Volume: number, Every: { number } }?,
}

local SQUARE = "rbxasset://textures/particles/SquareParticle.png"
local SPARK = "rbxasset://textures/particles/sparkles_main.dds"
local SMOKE = "rbxasset://textures/particles/smoke_main.dds"

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local function fade(a: number, b: number): NumberSequence
	return NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.2, a),
		NumberSequenceKeypoint.new(0.8, b),
		NumberSequenceKeypoint.new(1, 1),
	})
end

local dust: Motes = {
	Texture = SPARK,
	Rate = 14,
	Color = ColorSequence.new(rgb(214, 204, 190)),
	Size = NumberSequence.new(0.12),
	Lifetime = NumberRange.new(7, 11),
	Speed = NumberRange.new(0.2, 0.6),
	Acceleration = Vector3.new(0, -0.05, 0),
	LightEmission = 0,
	Transparency = fade(0.45, 0.6),
}

local steam: Motes = {
	Texture = SMOKE,
	Rate = 3,
	Color = ColorSequence.new(rgb(206, 196, 182)),
	Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 4), NumberSequenceKeypoint.new(1, 9) }),
	Lifetime = NumberRange.new(8, 12),
	Speed = NumberRange.new(0.3, 0.8),
	Acceleration = Vector3.new(0, 0.12, 0),
	LightEmission = 0,
	Transparency = fade(0.88, 0.92),
	RotSpeed = NumberRange.new(-8, 8),
}

-- Lost paper: boarding passes and luggage tags, drifting up and tumbling.
local function paper(rate: number, color: Color3): Motes
	return {
		Texture = SQUARE,
		Rate = rate,
		Color = ColorSequence.new(color),
		Size = NumberSequence.new(0.13),
		Lifetime = NumberRange.new(8, 12),
		Speed = NumberRange.new(0.2, 0.7),
		Acceleration = Vector3.new(0, 0.35, 0),
		LightEmission = 0,
		Transparency = fade(0.15, 0.35),
		Squash = NumberSequence.new(-0.45),
		RotSpeed = NumberRange.new(-90, 90),
	}
end

local function sparks(rate: number, color: Color3): Motes
	return {
		Texture = SPARK,
		Rate = rate,
		Color = ColorSequence.new(color),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.05), NumberSequenceKeypoint.new(0.5, 0.18), NumberSequenceKeypoint.new(1, 0.05) }),
		Lifetime = NumberRange.new(4, 7),
		Speed = NumberRange.new(0.3, 1),
		Acceleration = Vector3.new(0, 0.5, 0),
		LightEmission = 1,
		Transparency = fade(0.1, 0.3),
	}
end

local function haze(rate: number, color: Color3, opacity: number): Motes
	return {
		Texture = SMOKE,
		Rate = rate,
		Color = ColorSequence.new(color),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 8), NumberSequenceKeypoint.new(1, 16) }),
		Lifetime = NumberRange.new(10, 14),
		Speed = NumberRange.new(0.2, 0.6),
		Acceleration = Vector3.zero,
		LightEmission = 0,
		Transparency = fade(opacity, opacity + 0.04),
		RotSpeed = NumberRange.new(-5, 5),
	}
end

local DistrictLook: { Look } = {
	-- 1 MAIN TERMINAL: clean, a rainy night.
	{
		Ambient = rgb(20, 22, 26),
		OutdoorAmbient = rgb(30, 33, 40),
		Brightness = 1,
		Density = 0.35,
		Haze = 2,
		Offset = 0.25,
		AtmosphereColor = rgb(107, 120, 133),
		Decay = rgb(64, 74, 84),
		Glare = 0,
		Saturation = -0.35,
		Contrast = 0.1,
		Tint = rgb(237, 255, 245),
		BloomIntensity = 0.6,
		Lightning = { Colors = { rgb(225, 235, 255) }, Period = 50, Strength = 0.15 },
		Motes = {},
	},
	-- 2 BAGGAGE HALLS: under the terminal; sodium light, dust, a warm and close air.
	{
		Ambient = rgb(26, 21, 16),
		OutdoorAmbient = rgb(30, 24, 18),
		Brightness = 0.8,
		Density = 0.4,
		Haze = 2.2,
		Offset = 0.2,
		AtmosphereColor = rgb(112, 92, 70),
		Decay = rgb(64, 48, 34),
		Glare = 0,
		Saturation = -0.2,
		Contrast = 0.14,
		Tint = rgb(255, 240, 220),
		BloomIntensity = 0.7,
		-- Underground: no storm, no windows. Strength 0 keeps DistrictController quiet.
		Lightning = { Colors = { rgb(255, 200, 150) }, Period = 9999, Strength = 0 },
		Motes = { dust },
		Rain = 0.12,
		Ambience = {
			Loops = {
				{ Id = "rbxassetid://9112890497", Volume = 0.32 },
				{ Id = "rbxassetid://9112838943", Volume = 0.14, Speed = 0.7 },
			},
			OneShots = {
				Ids = { "rbxassetid://9116541944", "rbxassetid://9116617140", "rbxassetid://9114226496", "rbxassetid://9114226523" },
				Volume = 0.55,
				Every = { 6, 16 },
			},
		},
	},
	-- 3 RESTRICTED TERMINAL: the inspection ward, cold porcelain and mint enamel, leaning into
	-- frutiger aero (a wellness brochure gone wrong): cleaner aqua light, more colour and a soft
	-- glossy bloom. Lobby music through the walls and the PA chime now and then. The haze stays
	-- light: the mist is on the floor (WardDressing), never a room-filling fog.
	{
		Ambient = rgb(26, 38, 42),
		OutdoorAmbient = rgb(30, 42, 46),
		Brightness = 1.05,
		Density = 0.3,
		Haze = 1.3,
		Offset = 0.2,
		AtmosphereColor = rgb(150, 200, 205),
		Decay = rgb(70, 110, 120),
		Glare = 0,
		Saturation = 0.04,
		Contrast = 0.1,
		Tint = rgb(220, 248, 255),
		BloomIntensity = 0.85,
		Lightning = { Colors = { rgb(185, 255, 225) }, Period = 9999, Strength = 0 },
		Motes = {},
		Rain = 0.05,
		Ambience = {
			Loops = {
				{ Id = "rbxassetid://9112823813", Volume = 0.04, Speed = 0.75 },
				-- Lobby music through the walls: "you are d r e a m i n g" (DistrokidOfficial),
				-- muffled. (Was APM "Life in an Elevator": rock, taken out.)
				{ Id = "rbxassetid://125558481619731", Volume = 0.1, Speed = 0.94, Muffled = true },
			},
			OneShots = {
				-- Pipes gurgling in the walls (no chime: that is The Announcement's warning).
				Ids = { "rbxassetid://9125410093" },
				Volume = 0.35,
				Every = { 25, 55 },
			},
		},
	},
	-- 4 CLOSED CIRCUIT: the airport as a 1994 night security tape. Dim: islands of failing neon,
	-- warm CRT glow, corners left in shadow; washed-out, slightly green, no fog.
	{
		Ambient = rgb(22, 25, 21),
		OutdoorAmbient = rgb(16, 18, 15),
		Brightness = 0.4,
		Density = 0,
		Haze = 0,
		Offset = 0,
		AtmosphereColor = rgb(150, 156, 132),
		Decay = rgb(80, 86, 70),
		Glare = 0,
		Saturation = -0.32,
		Contrast = 0.14,
		Tint = rgb(232, 244, 226),
		BloomIntensity = 0.6,
		Lightning = { Colors = { rgb(207, 229, 190) }, Period = 9999, Strength = 0 },
		Motes = {},
		Rain = 0,
	},
	-- 5 FORBIDDEN TERMINAL: the airport taken over by what was lost. Near-opaque magenta haze,
	-- acid-green and magenta strikes every few seconds, paper snowing upward.
	{
		Ambient = rgb(36, 24, 36),
		OutdoorAmbient = rgb(44, 28, 42),
		Brightness = 1,
		Density = 0.55,
		Haze = 3.5,
		Offset = 0,
		AtmosphereColor = rgb(96, 72, 92),
		Decay = rgb(56, 40, 56),
		Glare = 0,
		Saturation = -0.12,
		Contrast = 0.18,
		Tint = rgb(244, 234, 240),
		BloomIntensity = 1,
		Lightning = { Colors = { rgb(255, 60, 190), rgb(150, 255, 70), rgb(255, 120, 230) }, Period = 7, Strength = 0.55 },
		Motes = { paper(16, rgb(204, 198, 188)), sparks(14, rgb(255, 90, 200)) },
	},
}

return DistrictLook
