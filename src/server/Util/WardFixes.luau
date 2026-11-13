--!strict
-- Fixes to the authored Inspection Ward models (src/models/restricted/*.rbxm), applied to the
-- templates in ServerStorage/Rooms before RoomService reads them. Every step is idempotent, so it is
-- harmless on a model that was already fixed and re-exported.
--   1. DeadLetterOffice: the pigeonhole cabinet stood across the exit. It is split into two halves
--      against the back wall, one on each side of the door.
--   2. Signs: every SurfaceGui had a 600x200 canvas whatever the face, so the text was stretched. The
--      canvas now follows the face's proportions.
--   3. Clearance rooms are simple: two or three controls in any order, no timer, no reset; their
--      status board sits above the GATE number.
--   4. Pizza points.  5. Every lamp joins power cuts.  6. Fewer seats (The Announcement must bite).
local ServerStorage = game:GetService("ServerStorage")
local CollectionService = game:GetService("CollectionService")

local WardFixes = {}

local GREEN = Color3.fromRGB(121, 244, 179)
local WARD_DISTRICT = "3"

local function faceSize(part: BasePart, face: Enum.NormalId): (number, number)
	local s = part.Size
	if face == Enum.NormalId.Front or face == Enum.NormalId.Back then
		return s.X, s.Y
	elseif face == Enum.NormalId.Left or face == Enum.NormalId.Right then
		return s.Z, s.Y
	end
	return s.X, s.Z
end

-- Text is always TextScaled on these models: a canvas in the face's proportions keeps it undistorted.
function WardFixes.FitSigns(root: Instance)
	for _, gui in root:GetDescendants() do
		if not gui:IsA("SurfaceGui") or gui.SizingMode ~= Enum.SurfaceGuiSizingMode.FixedSize then
			continue
		end
		local part = gui.Adornee or gui.Parent
		if not part or not part:IsA("BasePart") then
			continue
		end
		local w, h = faceSize(part, gui.Face)
		local ratio = (w / h) / (gui.CanvasSize.X / gui.CanvasSize.Y)
		if ratio > 1.12 or ratio < 0.89 then
			-- About 250 pixels on the short side, at most 2400 on the long one.
			local k = math.clamp(250 / math.min(w, h), 20, 600)
			if math.max(w, h) * k > 2400 then
				k = 2400 / math.max(w, h)
			end
			gui.CanvasSize = Vector2.new(math.round(w * k), math.round(h * k))
		end
	end
end

local function splitPigeonholes(room: Model)
	local wall = room:FindFirstChild("PigeonholeWall", true)
	local cabinet = wall and wall:FindFirstChild("LetterCabinet") :: BasePart?
	if not wall or not cabinet or cabinet.Size.X < 20 then
		return
	end
	local exit = room:FindFirstChild("Exit") :: BasePart?
	if not exit then
		return
	end
	-- Worked in the exit's frame: +X along the back wall, -Z towards it.
	local base = CFrame.new(cabinet.Position) * exit.CFrame.Rotation
	local SHIFT, DZ = 6.6, -2.4
	local CENTRE, WIDTH, PANEL = 12.1, 10.2, 9.2
	-- The pigeonholes: the middle column goes, the others slide out to their side and back.
	local rivets: { BasePart } = {}
	for _, p in wall:GetChildren() do
		if not p:IsA("BasePart") then
			continue
		end
		local x = base:PointToObjectSpace(p.Position).X
		if p.Name == "LetterSlot" or p.Name == "UndeliveredBundle" then
			if math.abs(x) < 0.01 then
				p:Destroy()
			else
				p.CFrame = base * CFrame.new(if x > 0 then SHIFT else -SHIFT, 0, DZ) * base:ToObjectSpace(p.CFrame)
			end
		elseif p.Name == "PanelRivet" then
			table.insert(rivets, p)
		end
	end
	local function split(part: BasePart, width: number)
		local offset = base:ToObjectSpace(part.CFrame)
		local left = part:Clone()
		part.Size = Vector3.new(width, part.Size.Y, part.Size.Z)
		left.Size = part.Size
		part.CFrame = base * CFrame.new(CENTRE, 0, DZ) * offset
		left.CFrame = base * CFrame.new(-CENTRE, 0, DZ) * offset
		left.Parent = wall
	end
	split(cabinet, WIDTH)
	local header = wall:FindFirstChild("CabinetHeader") :: BasePart?
	if header then
		split(header, WIDTH)
	end
	local panel = wall:FindFirstChild("InstrumentPanel") :: BasePart?
	if panel then
		split(panel, PANEL)
	end
	-- The panel's corner rivets: one set on each half's panel.
	for _, rivet in rivets do
		local l = base:ToObjectSpace(rivet.CFrame)
		local side = if l.Position.X > 0 then 1 else -1
		local move = side * (PANEL / 2 - 0.42) - l.Position.X
		rivet.CFrame = base * CFrame.new(CENTRE + move, 0, DZ) * l
		local left = rivet:Clone()
		left.CFrame = base * CFrame.new(-CENTRE + move, 0, DZ) * l
		left.Parent = wall
	end
end

-- 3. Clearance rooms stay, but simple (feedback 2026-11-12): two or three controls in any order,
--    no timer and no reset. The sequence and the timed contacts become plain controls.
local SIMPLIFIED = {
	AuthorizationArchive = "Triple",
	TimedTransfer = "Contacts",
}
local RELABEL = {
	["ARCHIVE RELEASE\nAUTHORIZE: A > C > B"] = "ARCHIVE RELEASE\nAUTHORIZE A, B AND C",
	["CAPACITOR TRANSFER\nACTIVATE BOTH CONTACTS WITHIN 12s"] = "CAPACITOR TRANSFER\nCLOSE BOTH CONTACTS",
}

-- A part's box in the exit's frame (+Z is into the room).
local function boxIn(frame: CFrame, part: BasePart): (Vector3, Vector3)
	local low, high = Vector3.one * math.huge, -Vector3.one * math.huge
	local h = part.Size / 2
	for _, sx in { -1, 1 } do
		for _, sy in { -1, 1 } do
			for _, sz in { -1, 1 } do
				local p = frame:PointToObjectSpace(part.CFrame * Vector3.new(sx * h.X, sy * h.Y, sz * h.Z))
				low, high = low:Min(p), high:Max(p)
			end
		end
	end
	return low, high
end

-- Lifted above the door opening, a board can end up inside the wall over it (the wall there stands
-- further into the room than the door frame): its text is hidden behind the wall's face. It is
-- brought out until its back rests on the face of whatever is behind it.
local function pullOutOfWall(room: Model, exit: BasePart, board: BasePart, boards: { [BasePart]: boolean })
	local frame = exit.CFrame
	for _ = 1, 4 do
		local low, high = boxIn(frame, board)
		local push = 0
		for _, p in room:GetDescendants() do
			if not p:IsA("BasePart") or boards[p] or p.Transparency >= 1 then
				continue
			end
			local pl, ph = boxIn(frame, p)
			local overlaps = pl.X < high.X - 0.05 and ph.X > low.X + 0.05
				and pl.Y < high.Y - 0.05 and ph.Y > low.Y + 0.05
				and pl.Z < high.Z and ph.Z > low.Z
			-- Only what the board is mounted on (it starts further back than the board does); a part
			-- that starts in front of the board's back is something hanging in front of it.
			if overlaps and pl.Z < low.Z then
				push = math.max(push, ph.Z + 0.03 - low.Z)
			end
		end
		if push <= 0 then
			return
		end
		board.CFrame = frame * CFrame.new(0, 0, push) * frame:ToObjectSpace(board.CFrame)
	end
end

local function simplifyMechanism(room: Model)
	local kind = SIMPLIFIED[room.Name]
	if kind then
		room:SetAttribute("EscapeGimmick", kind)
		room:SetAttribute("EscapeOrder", nil)
		room:SetAttribute("EscapeWindow", nil)
	end
	for _, d in room:GetDescendants() do
		if d:IsA("TextLabel") then
			local key = string.gsub(d.Text, " / ", "\n")
			local text = RELABEL[d.Text] or RELABEL[key]
			if text then
				d.Text = text
			elseif string.find(d.Text, "A + B BEFORE DISCHARGE", 1, true) then
				d.Text = "STORED CHARGE\nCLOSE A + B TO DISCHARGE"
			end
		end
	end
	-- In a power cut these rooms go dark like any other (the flashlight finds the controls).
	room:SetAttribute("OwnLights", nil)
	-- Over the exit, RunRoomArt hangs the GATE number 1.1 above the door panel (1.5 tall). The status
	-- board and the info panel above the door were behind it: they are stacked above it, status first.
	local door = room:FindFirstChild("Door")
	local panel = door and door:FindFirstChild("Panel") :: BasePart?
	local exit = room:FindFirstChild("Exit") :: BasePart?
	if not panel or not exit then
		return
	end
	local floor = 0.4 + panel.Position.Y + panel.Size.Y / 2 + 1.1 + 0.75
	local above: { BasePart } = {}
	for _, d in room:GetDescendants() do
		if d:IsA("BasePart") and (d.Name == "PuzzleStatus" or d.Name == "InstrumentPanel")
			and d:FindFirstChildWhichIsA("SurfaceGui", true) then
			local l = exit.CFrame:PointToObjectSpace(d.Position)
			if math.abs(l.X) < 6 and math.abs(l.Z) < 3 and d.Position.Y + d.Size.Y / 2 > floor - 2 then
				table.insert(above, d)
			end
		end
	end
	table.sort(above, function(a, b)
		return (a.Name == "PuzzleStatus") and b.Name ~= "PuzzleStatus"
	end)
	local boards: { [BasePart]: boolean } = {}
	for _, d in above do
		boards[d] = true
	end
	for _, d in above do
		local bottom = d.Position.Y - d.Size.Y / 2
		if bottom < floor then
			d.CFrame += Vector3.new(0, floor - bottom, 0)
		end
		floor = d.Position.Y + d.Size.Y / 2 + 0.3
		pullOutOfWall(room, exit, d, boards)
	end
end

-- 5. Power cuts: only the ceiling panels (tag CeilingLight) went out; the work lamps stayed on and
--    lit the room, so a blackout was hard to notice. Every lamp is a panel now: AtmosphereController
--    puts it out with the rest. Only Neon surfaces keep glowing.
local function joinPowerCut(room: Model)
	if room.Name == "InspectionSweep" then
		return -- the audit's beacons are its signal lights
	end
	for _, light in room:GetDescendants() do
		if light:IsA("Light") then
			local holder = light.Parent
			if holder and holder:IsA("BasePart") and not CollectionService:HasTag(holder, "CeilingLight")
				and not holder:FindFirstAncestor("AeroDressing") and not holder:FindFirstChild("Light") then
				light.Name = "Light"
				CollectionService:AddTag(holder, "CeilingLight")
			end
		end
	end
end

-- 6. Seats: every room had a bench, so The Announcement could never catch anyone. Seats stay only
--    where sitting makes sense (waiting, offices, the theatre, the break room) and in a few big
--    halls; the number is how many groups (a bench, or chairs side by side) stay. The furthest
--    groups from the entrance are kept, so a player has to run for them.
local SEAT_GROUPS: { [string]: number } = {
	InspectionIntake = 1,
	DeadLetterOffice = 2,
	ObservationTheatre = 1,
	StaffBreakLoop = 1,
	XRayGallery = 1,
	ConfiscatedArchive = 1,
	RecordsStairwell = 1,
	DecontaminationBay = 1,
	SpecimenSplit = 1,
	VentilationAtrium = 1,
}

local function trimSeats(room: Model)
	local folder = room:FindFirstChild("Seats")
	local entrance = room:FindFirstChild("Entrance") :: BasePart?
	if not folder or not entrance or room:GetAttribute("SeatsTrimmed") then
		return
	end
	room:SetAttribute("SeatsTrimmed", true)
	local seats: { Seat } = {}
	for _, d in folder:GetDescendants() do
		if d:IsA("Seat") then
			table.insert(seats, d)
		end
	end
	-- Groups: seats within 3.5 studs of each other.
	local groups: { { Seat } } = {}
	for _, seat in seats do
		local home = nil
		for _, group in groups do
			for _, other in group do
				if (other.Position - seat.Position).Magnitude < 3.5 then
					home = group
				end
			end
		end
		if home then table.insert(home, seat) else table.insert(groups, { seat }) end
	end
	table.sort(groups, function(a, b)
		return (a[1].Position - entrance.Position).Magnitude > (b[1].Position - entrance.Position).Magnitude
	end)
	local keep = SEAT_GROUPS[room.Name] or 0
	local geometry = room:FindFirstChild("Geometry")
	-- The theatre's empty subject chair under the spotlight is the room's centrepiece: it stays.
	local dais = room:FindFirstChild("SubjectDais", true)
	for i, group in groups do
		if i <= keep then
			continue
		end
		if dais and dais:IsA("BasePart") and (group[1].Position - dais.Position).Magnitude < 5 then
			continue
		end
		-- The seats' own furniture: benches and the small chair pieces (backs, legs) right by them.
		local low, high = Vector3.one * math.huge, -Vector3.one * math.huge
		for _, seat in group do
			low = low:Min(seat.Position - Vector3.new(1.5, 3, 1.5))
			high = high:Max(seat.Position + Vector3.new(1.5, 3, 1.5))
		end
		if geometry then
			for _, p in geometry:GetChildren() do
				if p:IsA("BasePart") then
					local pos = p.Position
					local inside = pos.X >= low.X and pos.X <= high.X and pos.Y >= low.Y and pos.Y <= high.Y
						and pos.Z >= low.Z and pos.Z <= high.Z
					local furniture = string.match(p.Name, "^Bench") ~= nil
						or (p.Name == "Part" and math.max(p.Size.X, p.Size.Y, p.Size.Z) <= 2.6)
					if inside and furniture then
						p:Destroy()
					end
				end
			end
		end
		for _, seat in group do
			seat:Destroy()
		end
	end
end

-- 4. Pizza: the ward models had no pizza points, so the district had no slices at all. Two floor
--    spots per room (relative to the entrance, y on the floor), found in Studio by a clearance scan:
--    a 5.4-stud square clear of furniture, near a wall, 7+ studs from doors and other spawn points.
local PIZZA: { [string]: { Vector3 } } = {
	InspectionIntake = { Vector3.new(14.9, -6, -73.1), Vector3.new(-15.1, -6, -35.1) },
	SterilePassage = { Vector3.new(8.9, -6, -43.1), Vector3.new(-9.1, -6, -9.1) },
	ObservationBend = { Vector3.new(-33.1, -6, -27.1), Vector3.new(2.9, -6, -35.1) },
	ClearanceBend = { Vector3.new(10.4, -6, -33.1), Vector3.new(10.4, -6, -5.1) },
	DecontaminationBay = { Vector3.new(-17.1, -6, -23.1), Vector3.new(-15.1, -6, -5.1) },
	ConfiscatedArchive = { Vector3.new(22.9, -6, -75.1), Vector3.new(22.9, -6, -5.1) },
	XRayGallery = { Vector3.new(26.9, -6, -85.1), Vector3.new(-25.1, -6, -5.1) },
	ObservationTheatre = { Vector3.new(28.9, -6, -5.1), Vector3.new(-27.1, -6, -5.1) },
	RecordsStairwell = { Vector3.new(22.5, -6, -5.1), Vector3.new(20.5, -6, -81.1) },
	VentilationAtrium = { Vector3.new(28.5, -6, -5.1), Vector3.new(26.5, -6, -99.1) },
	DualIsolation = { Vector3.new(-24.5, -6, -39.1), Vector3.new(21.5, -6, -51.1) },
	AuthorizationArchive = { Vector3.new(22.5, -6, -5.1), Vector3.new(-21.5, -6, -5.1) },
	TimedTransfer = { Vector3.new(24.5, -6, -5.1), Vector3.new(-23.5, -6, -5.1) },
	PressureReservoir = { Vector3.new(25.5, -6, -5.1), Vector3.new(-24.5, -6, -13.1) },
	StaffBreakLoop = { Vector3.new(-19.5, -6, -39.1), Vector3.new(10.5, -6, -29.1) },
	CableAccess = { Vector3.new(-10.8, -6, -11.1), Vector3.new(9.2, -6, -5.1) },
	SpecimenSplit = { Vector3.new(25.2, -6, -5.1), Vector3.new(23.2, -6, -25.1) },
	ShutterCrossing = { Vector3.new(-17.5, -6, -65.1), Vector3.new(16.5, -6, -41.1) },
	DeadLetterOffice = { Vector3.new(21.4, -6, -21.1), Vector3.new(21.4, -6, -39.1) },
}

local function addPizzaPoints(room: Model)
	local spots = PIZZA[room.Name]
	local spawns = room:FindFirstChild("Spawns")
	if not spots or not spawns then
		return
	end
	for i, spot in spots do
		local name = `Prop_Pizza_{i}`
		if not spawns:FindFirstChild(name) then
			local point = Instance.new("Attachment")
			point.Name = name
			point.CFrame = CFrame.new(spot)
			point.Parent = spawns
		end
	end
end

-- 7. Door spots. The authored ExitDoor and WingDoor points faced out of the room: the door stood on
--    the far side of the wall and could not be seen from inside (players never found the exits or
--    the wings). They are turned round and set on the wall's inner face. Each room also gets more
--    wing-door spots (WingDoor2, WingDoor3...), WingService picks one: the door is not always in the
--    same place. Spots are in the entrance's frame (floor at y = -6; yaw turns the door's face, 90 =
--    facing -X, i.e. on the +X wall); found with a clearance scan (wall behind, 9.4 x 10.6 x 6 free in
--    front, level floor, 13 studs from the other doors).
local EXTRA_WING_SPOTS: { [string]: { { number } } } = {
	AuthorizationArchive = { { 25.5, -6, -25.1, 90 }, { -25.5, -6, -16.1, -90 }, { 11.5, -6, -77, 180 } },
	ConfiscatedArchive = { { -27, -6, -14.1, -90 }, { 12.9, -6, -81, 180 } },
	DeadLetterOffice = { { -26.5, -6, -18.1, -90 }, { 26.5, -6, -36.1, 90 } },
	DecontaminationBay = { { 21, -6, -19.1, 90 }, { -21, -6, -7.1, -90 } },
	DualIsolation = { { -0.5, -6, -22.1, 90 }, { -28.5, -6, -7.1, -90 }, { 20.5, -6, -83, 180 } },
	ObservationBend = { { -23.1, -6, -18, 0 }, { -2.1, -6, -39, 180 } },
	ObservationTheatre = { { -33, -6, -7.1, -90 }, { 33, -6, -7.1, 90 }, { 12.9, -6, -95, 180 } },
	PressureReservoir = { { 28.5, -6, -32.1, 90 }, { -28.5, -6, -11.1, -90 }, { 11.5, -6, -87, 180 } },
	-- At the back, under the stairs to the exit.
	RecordsStairwell = { { -0.5, -6, -85, 180 }, { 25.5, -6, -30.1, 90 }, { -25.5, -6, -8.5, -90 } },
	ShutterCrossing = { { -21.5, -6, -20.1, -90 }, { 12.5, -6, -87, 180 } },
	SpecimenSplit = { { -7.1, -6, -32.1, 90 }, { -28.5, -6, -14.1, -90 }, { 14.2, -6, -75, 180 } },
	StaffBreakLoop = { { -23.5, -6, -36.1, -90 }, { 23.5, -6, -12.1, 90 } },
	TimedTransfer = { { -0.5, -6, -35.1, 90 }, { 12.5, -6, -81, 180 } },
	-- The back wall under the stairs, and the upper landing.
	VentilationAtrium = { { 2.5, -6, -103, 180 }, { -31.5, -6, -9.1, -90 }, { 31.5, 12, -90.1, 90 } },
	XRayGallery = { { 31, -6, -27.1, 90 }, { 7.8, -6, -48.1, 90 } },
}
-- Exits whose authored spot has a ramp rising right in front of it: moved to the back wall.
local EXIT_SPOTS: { [string]: { number } } = {
	ObservationTheatre = { -14.1, -6, -95, 180 },
	XRayGallery = { 11.8, -6, -91, 180 },
	-- The bends' side walls stop at the opening into the turn (z -18 to -30); the authored spots hung
	-- over its edge, half the door on nothing. Moved onto the long stretch of wall by the entrance.
	ObservationBend = { -15, -6, -7.5, -90 },
}
-- The same for wing doors (the authored WingDoor spot).
local WING_SPOTS: { [string]: { number } } = {
	ClearanceBend = { 15, -6, -9.5, 90 },
}
-- Exits with furniture in front that goes to make room (the whole model, with what hangs on it).
local CLEAR_FOR_EXIT: { [string]: boolean } = {
	ClearanceBend = true,
}

local function boxIn(frame: CFrame, part: BasePart): (Vector3, Vector3)
	local low, high = Vector3.one * math.huge, -Vector3.one * math.huge
	local h = part.Size / 2
	for _, sx in { -1, 1 } do
		for _, sy in { -1, 1 } do
			for _, sz in { -1, 1 } do
				local p = frame:PointToObjectSpace(part.CFrame * Vector3.new(sx * h.X, sy * h.Y, sz * h.Z))
				low, high = low:Min(p), high:Max(p)
			end
		end
	end
	return low, high
end

local function fixDoorSpots(room: Model)
	local spawns = room:FindFirstChild("Spawns")
	local entrance = room.PrimaryPart
	if not spawns or not entrance or room:GetAttribute("DoorSpotsFixed") then
		return
	end
	room:SetAttribute("DoorSpotsFixed", true)
	local E = entrance.CFrame
	local geometry: { BasePart } = {}
	for _, p in room:GetDescendants() do
		if p:IsA("BasePart") and p.CanCollide and p.Transparency < 1 then
			table.insert(geometry, p)
		end
	end
	for _, name in { "ExitDoor", "WingDoor" } do
		local a = spawns:FindFirstChild(name)
		if not a or not a:IsA("Attachment") then
			continue
		end
		local moved = if name == "ExitDoor" then EXIT_SPOTS[room.Name] else WING_SPOTS[room.Name]
		if moved then
			a.CFrame = CFrame.new(moved[1], moved[2], moved[3]) * CFrame.Angles(0, math.rad(moved[4]), 0)
			continue
		end
		-- Turned to face into the room (the door model's face is its -Z), then brought forward to the
		-- face of the wall it stood in.
		local F = E * a.CFrame * CFrame.Angles(0, math.pi, 0)
		-- The wall: what covers the door's footprint and reaches back past the point.
		local face: number? = nil
		for _, p in geometry do
			local low, high = boxIn(F, p)
			if low.X < 3.5 and high.X > -3.5 and low.Y < 9 and high.Y > 1 and high.Z > 0.3 and math.abs(low.Z) < 2 then
				face = math.min(face or math.huge, low.Z)
			end
		end
		F *= CFrame.new(0, 0, face or 0)
		-- Landings can stop short of the wall: forward until the point stands on a floor (SpawnCheck).
		local function onFloor(frame: CFrame): boolean
			for _, p in geometry do
				local low, high = boxIn(frame, p)
				if low.X < 0 and high.X > 0 and low.Z < 0 and high.Z > 0 and math.abs(high.Y) < 0.3 then
					return true
				end
			end
			return false
		end
		for step = 0, 4 do
			local moved = F * CFrame.new(0, 0, -0.25 * step)
			if onFloor(moved) then
				F = moved
				break
			end
		end
		a.CFrame = E:ToObjectSpace(F)
	end
	for i, spot in EXTRA_WING_SPOTS[room.Name] or {} do
		local a = Instance.new("Attachment")
		a.Name = `WingDoor{i + 1}`
		a.CFrame = CFrame.new(spot[1], spot[2], spot[3]) * CFrame.Angles(0, math.rad(spot[4]), 0)
		a.Parent = spawns
	end
	-- What stands where the door and the player in front of it go (the doorway, 5 studs deep). Flat
	-- decor on the wall does not count: ClearDoorway takes it down where a door is placed.
	local function inFront(a: Attachment): { BasePart }
		local F = E * a.CFrame
		local found = {}
		for _, p in room:GetDescendants() do
			if p:IsA("BasePart") and p.Transparency < 0.95 and p ~= entrance then
				local low, high = boxIn(F, p)
				if low.X < 4.2 and high.X > -4.2 and low.Y < 10.5 and high.Y > 0.5 and low.Z < -0.35 and high.Z > -5
					and (p.CanCollide or low.Z < -2) then
					table.insert(found, p)
				end
			end
		end
		return found
	end
	local exit = spawns:FindFirstChild("ExitDoor")
	if exit and exit:IsA("Attachment") and CLEAR_FOR_EXIT[room.Name] then
		for _, p in inFront(exit) do
			-- A piece of furniture goes whole; a loose part (in Geometry or Decor) alone.
			local holder: Instance = p
			while holder.Parent and holder.Parent ~= room and holder.Parent:IsA("Model") do
				holder = holder.Parent
			end
			-- Never the room's own models (its Door) or its markers.
			if holder.Parent and not (holder.Parent == room and holder:IsA("Model")) and holder.Name ~= "Exit" then
				holder:Destroy()
			end
		end
	end
	-- A wing spot with anything in front of it is dropped: the room keeps its clear ones.
	for _, a in spawns:GetChildren() do
		if a:IsA("Attachment") and string.match(a.Name, "^WingDoor%d*$") and #inFront(a) > 0 then
			a:Destroy()
		end
	end
end

-- Where a door is placed in a generated ward room (WingService, ExitService): the flat decor on the
-- wall behind it (conduits, notices, mail tubes) would poke through the door, so it goes.
function WardFixes.ClearDoorway(room: Model, at: CFrame)
	if tostring(room:GetAttribute("Districts")) ~= WARD_DISTRICT then
		return
	end
	for _, p in room:GetDescendants() do
		if p:IsA("BasePart") and not p.CanCollide and p.Transparency < 1 and p.Parent
			and not p:FindFirstAncestor("Props") and not p:FindFirstAncestor("Door")
			and not p:FindFirstAncestor("WingDoor") and not p:FindFirstAncestor("ExitDoor")
			and not p:FindFirstChildWhichIsA("ProximityPrompt", true) then
			local low, high = boxIn(at, p)
			if low.X < 4.6 and high.X > -4.6 and low.Y < 11 and high.Y > 0.3 and low.Z >= -2.2 and high.Z > -2.2 and low.Z < -0.05 then
				p:Destroy()
			end
		end
	end
end

function WardFixes.Apply()
	local rooms = ServerStorage:FindFirstChild("Rooms")
	if not rooms then
		return
	end
	for _, room in rooms:GetChildren() do
		if not room:IsA("Model") or tostring(room:GetAttribute("Districts")) ~= WARD_DISTRICT then
			continue
		end
		if room.Name == "DeadLetterOffice" then
			splitPigeonholes(room)
		end
		if room:GetAttribute("EscapeGimmick") ~= nil then
			simplifyMechanism(room)
		end
		joinPowerCut(room)
		trimSeats(room)
		addPizzaPoints(room)
		fixDoorSpots(room)
		-- Last: the split above resizes panels.
		WardFixes.FitSigns(room)
	end
end

return WardFixes
