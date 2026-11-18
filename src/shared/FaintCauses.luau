--!strict
-- What made a player faint, for the explanation card after every faint (FaintCardController): the faint
-- reasons the server writes (ExitService.Faint) grouped into causes, each with its name, colour,
-- why it got you and how to beat it (ReviveService).

local FaintCauses = {}

export type Cause = { Name: string, Color: Color3, Why: string, Counter: string }

FaintCauses.Causes = {
	Malaise = {
		Name = "MALAISE",
		Color = Color3.fromRGB(190, 120, 255),
		Why = "Malaise builds up the whole run, and faster in the dark. When it reaches 100, you faint.",
		Counter = "Search the rooms for pizza and eat it to bring Malaise down. Stay in the light when you can, and upgrade Malaise Resistance at the Upgrade Desk.",
	},
	Gas = {
		Name = "PURGE GAS",
		Color = Color3.fromRGB(205, 215, 110),
		Why = "Opening the door set off the decontamination vents. The gas slows you down and makes Malaise climb fast.",
		Counter = "Do not stop in a gassed room: get through to the next door quickly. Eat pizza before you go in, and upgrade the Respirator Mask at the Upgrade Desk. In the Sealed Lab, turn the valves in the order the light blinks to clear the gas.",
	},
	Separated = {
		Name = "LEFT BEHIND",
		Color = Color3.fromRGB(255, 170, 70),
		Why = "Falling too far behind your group drains you fast, until you faint.",
		Counter = "Stay close to your teammates. When STAY TOGETHER shows up, catch up with the group right away.",
	},
	Cleaner = {
		Name = "THE CLEANER",
		Color = Color3.fromRGB(255, 90, 90),
		Why = "The Cleaner patrols the dark wings and is drawn to light. It saw you out in the open, or followed your flashlight.",
		Counter = "When you hear its clanging, get into a locker and switch your flashlight off. Stay hidden until the heavy door slams shut.",
	},
	Announcement = {
		Name = "THE ANNOUNCEMENT",
		Color = Color3.fromRGB(255, 215, 90),
		Why = "When the PA chimes, a wave of darkness sweeps through the terminal. Anyone still standing when it hits faints.",
		Counter = "As soon as you hear the chime, find a seat and sit down until the darkness has passed. Please remain seated.",
	},
	Eye = {
		Name = "THE EYE",
		Color = Color3.fromRGB(255, 70, 70),
		Why = "The Eye takes whoever keeps looking at it. Staring builds up until it lunges at you.",
		Counter = "Do not look at it. Keep your camera off it, look away the moment you feel it building, and walk past. It leaves once it has been seen.",
	},
	Mimic = {
		Name = "THE UNCLAIMED HOLD",
		Color = Color3.fromRGB(120, 230, 160),
		Why = "Only one suitcase in the hold is real. The others are mimics, and the hold purges its air after a while.",
		Counter = "Compare the bags with the sample by the door: a different colour on the shell or trim gives a mimic away. Take the match and get out before the air purge.",
	},
	Audit = {
		Name = "THE AUDIT",
		Color = Color3.fromRGB(90, 245, 218),
		Why = "The Audit scans for movement. Moving during a red scan, or running out of time, fails it.",
		Counter = "Move only while the lights are green. When SCAN INCOMING appears, stop and stand completely still until the red scan ends. Reach all three terminals before time runs out.",
	},
	BlindSpot = {
		-- Players know it as the Entity (BlindSpotService in the code).
		Name = "THE ENTITY",
		Color = Color3.fromRGB(255, 180, 60),
		Why = "The Entity waits where you need to go. Being near it drains you fast, and up close you have about a second.",
		Counter = "Hold your flashlight on it until it breaks apart, then move on before it comes back. The Heartbeat Sensor shows where it is waiting.",
	},
} :: { [string]: Cause }

-- The cause behind a faint reason (as ExitService.Faint receives it), or nil for one with no card.
function FaintCauses.FromReason(reason: string?): string?
	local text = string.lower(reason or "")
	if string.find(text, "cleaner", 1, true) then return "Cleaner" end
	if string.find(text, "announcement", 1, true) then return "Announcement" end
	if string.find(text, "the eye", 1, true) then return "Eye" end
	if string.find(text, "mimic", 1, true) or string.find(text, "unclaimed hold", 1, true) then return "Mimic" end
	if string.find(text, "inspection", 1, true) or string.find(text, "audit", 1, true) then return "Audit" end
	if string.find(text, "the entity", 1, true) or string.find(text, "blind spot", 1, true) then return "BlindSpot" end
	if string.find(text, "together with the group", 1, true) then return "Separated" end
	if string.find(text, "purge gas", 1, true) then return "Gas" end
	if string.find(text, "malaise", 1, true) then return "Malaise" end
	return nil
end

return FaintCauses
