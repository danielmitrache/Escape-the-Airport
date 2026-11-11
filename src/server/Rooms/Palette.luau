--!strict
-- Colours for the hand-built rooms. District 2, "Below": the baggage system under the terminal.
-- Raw concrete and painted steel, sodium-orange light, yellow-black hazard paint, red emergency
-- lamps; the only cold light left is the terminal's, at the top of the stairs.
local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

return {
	Floor = rgb(112, 108, 102),
	Step = rgb(120, 116, 110),
	Wall = rgb(104, 102, 98),
	Ceiling = rgb(60, 60, 62),
	Dark = rgb(22, 22, 24),
	Steel = rgb(74, 78, 82),
	Rail = rgb(196, 152, 38),
	Hazard = rgb(222, 172, 36),
	Glass = rgb(150, 170, 180),
	PipeA = rgb(66, 104, 84),
	PipeB = rgb(150, 64, 44),
	Belt = rgb(28, 28, 30),
	Crate = rgb(140, 104, 70),
	Locker = rgb(78, 96, 116),
	Seat = rgb(60, 66, 74),
	SignDark = rgb(20, 22, 26),
	SignText = rgb(236, 226, 200),
	Fluorescent = rgb(214, 232, 240),
	Sodium = rgb(255, 168, 82),
	Emergency = rgb(255, 58, 42),
	Beacon = rgb(255, 140, 30),
	TugBody = rgb(214, 160, 34),
	CartRoof = rgb(52, 64, 84),
	WallPaint = rgb(150, 156, 150),
	Vending = rgb(150, 38, 40),
	Screen = rgb(46, 92, 86),
}
