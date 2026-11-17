--!strict
-- Keep authored signs in front of appliance detail and clock hands on their spindle.
local Fixes = {}

local function deskForSeat(room: Model, seat: Seat): BasePart?
	local template = room:GetAttribute("Template") or room.Name
	if template ~= "DeadLetterOffice" and template ~= "StaffBreakLoop" then return nil end
	local geometry = room:FindFirstChild("Geometry")
	if not geometry then return nil end
	local closest: BasePart? = nil
	local distance = 6
	for _, p in geometry:GetChildren() do
		if p:IsA("BasePart") and p.Name == "Cabinet" and p.Size.X >= 5 and p.Size.Y < 4 and p.Size.Z <= 4 then
			local offset = p.Position - seat.Position
			local horizontal = Vector3.new(offset.X, 0, offset.Z).Magnitude
			if math.abs(offset.Y) < 1 and horizontal < distance then closest, distance = p, horizontal end
		end
	end
	return closest
end

function Fixes.IsDeskChair(room: Model, seat: Seat): boolean
	return deskForSeat(room, seat) ~= nil
end

function Fixes.AlignDeskChairs(room: Model): number
	local seats, geometry = room:FindFirstChild("Seats"), room:FindFirstChild("Geometry")
	if not seats or not geometry then return 0 end
	local changed = 0
	for _, seat in seats:GetDescendants() do
		if not seat:IsA("Seat") then continue end
		local desk = deskForSeat(room, seat)
		if not desk then continue end
		local direction = Vector3.new(desk.Position.X - seat.Position.X, 0, desk.Position.Z - seat.Position.Z).Unit
		if seat.CFrame.LookVector:Dot(direction) > 0.9999 then continue end
		local original = seat.CFrame
		local target = CFrame.lookAt(seat.Position, seat.Position + direction)
		local turn = target * original:Inverse()
		-- Authored chairs keep their backs and legs in Geometry, outside the Seats folder.
		for _, p in geometry:GetChildren() do
			if not p:IsA("BasePart") or p.Name ~= "Part" then continue end
			local size = p.Size
			local back = math.abs(size.X - 2.2) < 0.2 and math.abs(size.Y - 2.4) < 0.2 and size.Z < 0.5
			local leg = size.X < 0.4 and math.abs(size.Y - 1.1) < 0.1 and size.Z < 0.4
			local offset = original:PointToObjectSpace(p.Position)
			if (back or leg) and math.abs(offset.X) < 1.3 and math.abs(offset.Y) < 2 and math.abs(offset.Z) < 1.4 then
				p.CFrame = turn * p.CFrame
			end
		end
		seat.CFrame = target
		changed += 1
	end
	return changed
end

local function fixClock(face: BasePart)
	local gui = face:FindFirstChildWhichIsA("SurfaceGui")
	if not gui or face:GetAttribute("ClockHandsFixed") then return end
	local hands: {Frame} = {}
	for _, child in gui:GetChildren() do
		if child:IsA("Frame") and child.AnchorPoint.Y > 0.9 and child.Size.Y.Scale >= 0.2 and child.Size.Y.Scale <= 0.5 then
			table.insert(hands, child)
		end
	end
	if #hands ~= 2 then return end
	-- A square canvas keeps the tick marks and hand angles undistorted on this round dial.
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.new(600, 600)
	table.sort(hands, function(a, b) return a.Size.Y.Scale < b.Size.Y.Scale end)
	for i, hand in hands do
		local length, angle = hand.Size.Y.Scale, math.rad(hand.Rotation)
		-- GuiObject.Rotation pivots about the rectangle's centre, regardless of AnchorPoint.
		-- Put that centre half a hand-length from the spindle, so the inner end stays at 0.5,0.5.
		hand.Name = if i == 1 then "HourHand" else "MinuteHand"
		hand.AnchorPoint = Vector2.new(0.5, 0.5)
		hand.Position = UDim2.fromScale(0.5 + math.sin(angle) * length / 2, 0.5 - math.cos(angle) * length / 2)
		hand.ZIndex = i + 1
	end
	local hub = Instance.new("Frame")
	hub.Name, hub.AnchorPoint = "ClockHub", Vector2.new(0.5, 0.5)
	hub.Position, hub.Size = UDim2.fromScale(0.5, 0.5), UDim2.fromScale(0.07, 0.07)
	hub.BackgroundColor3, hub.BorderSizePixel, hub.ZIndex = Color3.fromRGB(30, 32, 35), 0, 4
	local corner = Instance.new("UICorner")
	corner.CornerRadius, corner.Parent = UDim.new(1, 0), hub
	hub.Parent = gui
	face:SetAttribute("ClockHandsFixed", true)
end

local function fixVending(room: Model, body: BasePart)
	if body:FindFirstChild("ServiceNotice") then return end
	for _, gui in body:GetChildren() do
		if not gui:IsA("SurfaceGui") then continue end
		local label = gui:FindFirstChildWhichIsA("TextLabel", true)
		if not label or label.Text ~= "OUT OF ORDER" then continue end
		local normal = body.CFrame:VectorToWorldSpace(Vector3.FromNormalId(gui.Face))
		-- The detailed glass panel covers the old text on the body. Mount a small notice on it.
		local window: BasePart? = nil
		local distance = math.huge
		for _, p in room:GetDescendants() do
			if p:IsA("BasePart") and p.Name == "VendWindow" then
				local d = (p.Position - body.Position).Magnitude
				if d < distance and d < body.Size.Magnitude / 2 then window, distance = p, d end
			end
		end
		if not window then continue end
		local depth = (math.abs(normal:Dot(window.CFrame.RightVector)) * window.Size.X
			+ math.abs(normal:Dot(window.CFrame.UpVector)) * window.Size.Y
			+ math.abs(normal:Dot(window.CFrame.ZVector)) * window.Size.Z) / 2
		local position = window.Position + normal * (depth + 0.08) - body.CFrame.UpVector * 0.35
		local notice = Instance.new("Part")
		notice.Name, notice.Anchored = "ServiceNotice", true
		notice.Size = Vector3.new(1.85, 0.65, 0.035)
		notice.CFrame = CFrame.lookAt(position, position + normal, body.CFrame.UpVector)
		notice.Color, notice.Material = Color3.fromRGB(236, 223, 184), Enum.Material.SmoothPlastic
		notice.CanCollide, notice.CanTouch, notice.CanQuery, notice.CastShadow = false, false, false, false
		local textGui = Instance.new("SurfaceGui")
		textGui.Face, textGui.CanvasSize = Enum.NormalId.Front, Vector2.new(555, 195)
		textGui.SizingMode, textGui.LightInfluence = Enum.SurfaceGuiSizingMode.FixedSize, 0.4
		textGui.MaxDistance, textGui.Parent = 80, notice
		local text = label:Clone()
		text.Name, text.AnchorPoint, text.Rotation = "NoticeText", Vector2.zero, 0
		text.Position, text.Size = UDim2.fromScale(0.04, 0.1), UDim2.fromScale(0.92, 0.8)
		text.BackgroundTransparency, text.TextScaled, text.TextWrapped = 1, true, false
		text.TextColor3, text.TextStrokeTransparency = Color3.fromRGB(34, 31, 27), 1
		text.Parent = textGui
		notice.Parent = body
		gui.Enabled = false
	end
end

-- Authored chairs that were only decor (a seat pad and a back, no Seat): the pad becomes a Seat
-- facing away from its back. Food-court chairs stood with their backs to the table; they are turned
-- round to face it first. Toppled chairs stay as they are.
local CHAIR_MODELS: {[string]: boolean} = {
	DiningTable = true, PABooth = true, WatchChair = true, FoldingChair = true,
	CabinSeat = true, Pew = true, ChairFacingWall = true,
}
local PAD_NAMES: {[string]: boolean} = {Seat = true, Cushion = true, Chair = true, ChairSeat = true}
local BACK_NAMES: {[string]: boolean} = {Back = true, ChairBack = true}

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function extentAlong(p: BasePart, axis: Vector3): number
	local cf, s = p.CFrame, p.Size
	return math.abs(axis:Dot(cf.RightVector)) * s.X + math.abs(axis:Dot(cf.UpVector)) * s.Y
		+ math.abs(axis:Dot(cf.LookVector)) * s.Z
end

local function nearest(list: {BasePart}, to: Vector3, within: number): BasePart?
	local best: BasePart? = nil
	for _, p in list do
		local d = (p.Position - to).Magnitude
		if d < within then best, within = p, d end
	end
	return best
end

local function makeSeat(pad: BasePart, facing: Vector3)
	local frame = CFrame.lookAt(pad.Position, pad.Position + facing)
	local seat = Instance.new("Seat")
	seat.Name, seat.Anchored = pad.Name, true
	seat.Size = Vector3.new(extentAlong(pad, frame.RightVector), extentAlong(pad, frame.UpVector), extentAlong(pad, frame.LookVector))
	seat.CFrame = frame
	seat.Color, seat.Material, seat.Transparency, seat.Reflectance = pad.Color, pad.Material, pad.Transparency, pad.Reflectance
	seat.CastShadow, seat.CanCollide, seat.CanQuery, seat.CanTouch = pad.CastShadow, pad.CanCollide, true, false
	seat.TopSurface, seat.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	for _, child in pad:GetChildren() do child.Parent = seat end
	seat.Parent = pad.Parent
	pad:Destroy()
end

-- Turns a food-court chair (pad, back, leg) about the pad's vertical axis to face the table.
local function faceTable(pad: BasePart, back: BasePart, legs: {BasePart}, centre: Vector3): Vector3
	local facing = flat(centre - pad.Position).Unit
	local current = flat(pad.Position - back.Position)
	if current.Magnitude < 0.05 then return facing end
	local from = math.atan2(-current.Unit.X, -current.Unit.Z)
	local to = math.atan2(-facing.X, -facing.Z)
	local turn = CFrame.new(pad.Position) * CFrame.Angles(0, to - from, 0) * CFrame.new(-pad.Position)
	back.CFrame = turn * back.CFrame
	for _, leg in legs do
		if flat(leg.Position - pad.Position).Magnitude < 1.5 then leg.CFrame = turn * leg.CFrame end
	end
	return facing
end

function Fixes.UsableChairs(room: Model): number
	if room:GetAttribute("UsableChairs") then return 0 end
	local seats: {Seat} = {}
	for _, s in room:GetDescendants() do if s:IsA("Seat") then table.insert(seats, s) end end
	local made = 0
	for _, model in room:GetDescendants() do
		if not (model:IsA("Model") and CHAIR_MODELS[model.Name]) then continue end
		local pads: {BasePart}, backs: {BasePart}, legs: {BasePart} = {}, {}, {}
		local top: BasePart? = nil
		for _, p in model:GetChildren() do
			if not p:IsA("BasePart") or p:IsA("Seat") then continue end
			if PAD_NAMES[p.Name] then table.insert(pads, p)
			elseif BACK_NAMES[p.Name] then table.insert(backs, p)
			elseif p.Name == "ChairLeg" then table.insert(legs, p)
			elseif p.Name == "Top" then top = p end
		end
		for _, pad in pads do
			local covered = false
			for _, s in seats do if (s.Position - pad.Position).Magnitude < 1.6 then covered = true; break end end
			local back = nearest(backs, pad.Position, 3)
			-- Toppled: tilted pad, or the back lying below the pad.
			if covered or not back or pad.CFrame.UpVector.Y < 0.98 or back.Position.Y < pad.Position.Y then continue end
			local facing = if model.Name == "DiningTable" and top
				then faceTable(pad, back, legs, top.Position)
				else flat(pad.Position - back.Position).Unit
			makeSeat(pad, facing)
			made += 1
		end
	end
	room:SetAttribute("UsableChairs", true)
	return made
end

-- Linked plastic benches: one Seat per backrest. PagingDesk had eight Seats out of step with its six
-- moulded places, two of them almost on top of each other.
function Fixes.AlignLinkedSeats(room: Model): number
	if room:GetAttribute("LinkedSeatsAligned") then return 0 end
	local seats: {Seat} = {}
	for _, s in room:GetDescendants() do if s:IsA("Seat") then table.insert(seats, s) end end
	local made = 0
	for _, bench in room:GetDescendants() do
		if not (bench:IsA("Model") and bench.Name == "LinkedPlasticSeats") then continue end
		local backs: {BasePart} = {}
		for _, p in bench:GetChildren() do
			if p:IsA("BasePart") and p.Name == "Backrest" then table.insert(backs, p) end
		end
		local mine: {Seat} = {}
		for _, s in seats do
			if not s.Parent then continue end
			for _, b in backs do
				local d = s.Position - b.Position
				if math.abs(d.Y) < 2 and flat(d).Magnitude < 2.2 then table.insert(mine, s); break end
			end
		end
		if #mine == 0 or #backs == 0 then continue end
		-- Already one Seat in front of each backrest: nothing to do.
		local aligned = #mine == #backs
		for _, b in backs do
			local found = false
			for _, s in mine do
				local d = flat(s.Position - b.Position)
				if d.Magnitude < 1.3 and math.abs(d.Unit:Dot(s.CFrame.LookVector) - 1) < 0.05 then found = true end
			end
			aligned = aligned and found
		end
		if aligned then continue end
		local model, forward = mine[1], flat(mine[1].CFrame.LookVector).Unit
		local depth = flat(mine[1].Position - backs[1].Position):Dot(forward)
		for _, b in backs do
			local seat = model:Clone()
			for _, child in seat:GetChildren() do if child:IsA("Weld") or child:IsA("WeldConstraint") then child:Destroy() end end
			local position = Vector3.new(b.Position.X, model.Position.Y, b.Position.Z) + forward * math.max(depth, 0.9)
			seat.CFrame = CFrame.lookAt(position, position + forward)
			seat.Parent = model.Parent
			made += 1
		end
		for _, s in mine do s:Destroy() end
	end
	room:SetAttribute("LinkedSeatsAligned", true)
	return made
end

-- Payphone booths stood out in the room, clear of the wall and 1.8 studs above the floor (one right
-- in front of a side-door spot). Each one is set back against the wall behind it and down on the
-- floor; a wing-door spot that the booth now covers is dropped (others remain).
local function rayBox(origin: Vector3, direction: Vector3, part: BasePart): number?
	local o = part.CFrame:PointToObjectSpace(origin)
	local d = part.CFrame:VectorToObjectSpace(direction)
	local h = part.Size / 2
	local tMin, tMax = -math.huge, math.huge
	for _, axis in {"X", "Y", "Z"} do
		local oa, da, ha = (o :: any)[axis] :: number, (d :: any)[axis] :: number, (h :: any)[axis] :: number
		if math.abs(da) < 1e-6 then
			if oa < -ha or oa > ha then return nil end
		else
			local t1, t2 = (-ha - oa) / da, (ha - oa) / da
			tMin, tMax = math.max(tMin, math.min(t1, t2)), math.min(tMax, math.max(t1, t2))
		end
	end
	if tMax < math.max(tMin, 0) then return nil end
	return math.max(tMin, 0)
end

local function cast(solids: {BasePart}, origin: Vector3, direction: Vector3, range: number): number?
	local best: number? = nil
	for _, p in solids do
		local t = rayBox(origin, direction, p)
		if t and t <= range and (not best or t < best) then best = t end
	end
	return best
end

function Fixes.SeatPayphones(room: Model): number
	if room:GetAttribute("PayphonesSeated") then return 0 end
	local booths: {Model} = {}
	for _, m in room:GetDescendants() do
		if m:IsA("Model") and m.Name == "Payphone" then table.insert(booths, m) end
	end
	if #booths == 0 then return 0 end
	local solids: {BasePart} = {}
	for _, p in room:GetDescendants() do
		if p:IsA("BasePart") and p.CanCollide and p.Transparency < 0.5 and not p:FindFirstAncestor("Payphone")
			and not p:FindFirstAncestor("Door") and not p:IsA("Seat") then table.insert(solids, p) end
	end
	-- Doors a booth must keep clear of: the room's own door and the side-exit spots.
	local doors: {{at: Vector3, half: number}} = {}
	local door = room:FindFirstChild("Door")
	if door and door:IsA("Model") then
		local _, doorSize = door:GetBoundingBox()
		table.insert(doors, {at = door:GetPivot().Position, half = math.max(doorSize.X, doorSize.Z) / 2})
	end
	local points = room:FindFirstChild("Spawns")
	if points then
		for _, a in points:GetChildren() do
			-- Side exits use the 9.4-stud ward/terminal door.
			if a:IsA("Attachment") and a.Name:match("^ExitDoor") then table.insert(doors, {at = a.WorldPosition, half = 4.7}) end
		end
	end
	local moved = 0
	for _, booth in booths do
		local frame, size = booth:GetBoundingBox()
		local back = -flat(frame.LookVector).Unit
		local along = back:Cross(Vector3.yAxis).Unit
		for _, entry in doors do
			local d = flat(entry.at - frame.Position)
			local side = d:Dot(along)
			local clear = entry.half + size.X / 2 + 1
			if math.abs(d:Dot(back)) < 10 and math.abs(side) < clear then
				local shift = -along * (if side >= 0 then clear - side else -clear - side)
				booth:PivotTo(booth:GetPivot() + shift)
				frame = frame + shift
			end
		end
		local wall = cast(solids, frame.Position, back, 20)
		local floor = cast(solids, frame.Position, Vector3.new(0, -1, 0), 20)
		if not wall or not floor then continue end
		local offset = back * math.max(wall - size.Z / 2 - 0.02, 0) - Vector3.new(0, math.max(floor - size.Y / 2, 0), 0)
		booth:PivotTo(booth:GetPivot() + offset)
		moved += 1
		local spawns = room:FindFirstChild("Spawns")
		if not spawns then continue end
		local centre = frame.Position + offset
		local wings: {Instance} = {}
		for _, a in spawns:GetChildren() do
			if a:IsA("Attachment") and a.Name:match("^WingDoor") then table.insert(wings, a) end
		end
		local remaining = #wings
		for _, a in table.clone(wings) do
			if remaining > 1 and a:IsA("Attachment") and flat(a.WorldPosition - centre).Magnitude < 7.5 then
				a:Destroy()
				remaining -= 1
			end
		end
	end
	room:SetAttribute("PayphonesSeated", true)
	return moved
end

-- ParkingLevel's tarp-covered cars: the DrapedSedan mesh was a local, unsaved mesh, so it exported
-- as an empty MeshPart (a plain white box over the car). It goes; the chassis and roof under it get
-- sloped windscreens so the tarp still reads as a car.
function Fixes.CoveredVehicles(room: Model): number
	local fixed = 0
	local cars: {Model} = {}
	for _, car in room:GetDescendants() do
		if not (car:IsA("Model") and car.Name == "TarpCoveredVehicle") then continue end
		local drape = car:FindFirstChild("DrapedSedan")
		if drape and drape:IsA("MeshPart") and drape.MeshId == "" then table.insert(cars, car) end
	end
	table.sort(cars, function(a, b)
		local pa, pb = a:GetPivot().Position, b:GetPivot().Position
		if pa.X ~= pb.X then return pa.X < pb.X end
		return pa.Z < pb.Z
	end)
	-- Faded paint, one per car.
	local PAINT = {
		Color3.fromRGB(86, 104, 122), Color3.fromRGB(122, 52, 48), Color3.fromRGB(171, 162, 140),
		Color3.fromRGB(70, 82, 70), Color3.fromRGB(150, 150, 146), Color3.fromRGB(44, 48, 56),
	}
	for i, car in cars do
		-- The old stand-ins give the bay: their frame, footprint and the floor under the tyres.
		local box, size = car:GetBoundingBox()
		local floorY = box.Position.Y - size.Y / 2
		for _, p in car:GetChildren() do
			if p:IsA("BasePart") and p.Name == "Tire" then floorY = math.min(floorY, p.Position.Y - p.Size.Y / 2) end
		end
		local base = CFrame.new(box.Position.X, floorY, box.Position.Z) * box.Rotation
		-- Length along the bay's long side.
		if size.X > size.Z then base *= CFrame.Angles(0, math.pi / 2, 0) end
		for _, p in car:GetChildren() do p:Destroy() end
		car.Name = "ParkedSedan"
		local paint = PAINT[(i - 1) % #PAINT + 1]
		local function add(class: string, name: string, s: Vector3, at: CFrame, color: Color3, material: Enum.Material?): BasePart
			local p = Instance.new(class) :: BasePart
			p.Name, p.Anchored, p.CanTouch = name, true, false
			p.Size, p.CFrame, p.Color = s, base * at, color
			p.Material = material or Enum.Material.SmoothPlastic
			p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
			p.Parent = car
			return p
		end
		local glass, rubber, trim = Color3.fromRGB(28, 34, 40), Color3.fromRGB(26, 26, 28), Color3.fromRGB(58, 60, 62)
		-- Body (front is -Z), bonnet and boot slightly lower than the waist.
		add("Part", "Body", Vector3.new(7.6, 1.9, 16.2), CFrame.new(0, 1.95, 0), paint).Reflectance = 0.05
		add("Part", "Bonnet", Vector3.new(7.4, 0.25, 4.6), CFrame.new(0, 3.0, -5.6), paint)
		add("Part", "Boot", Vector3.new(7.4, 0.25, 3.0), CFrame.new(0, 3.0, 6.4), paint)
		-- Cabin: roof, sloped windscreen and rear window, dark side glass with pillars.
		add("Part", "Roof", Vector3.new(6.8, 0.3, 5.0), CFrame.new(0, 4.75, 0.6), paint)
		add("Part", "Cabin", Vector3.new(6.6, 1.75, 5.0), CFrame.new(0, 3.8, 0.6), glass, Enum.Material.Glass).Reflectance = 0.2
		add("WedgePart", "Windscreen", Vector3.new(6.6, 1.9, 2.6), CFrame.new(0, 3.85, -3.2), glass, Enum.Material.Glass).Reflectance = 0.2
		add("WedgePart", "RearWindow", Vector3.new(6.6, 1.9, 2.0), CFrame.new(0, 3.85, 4.1) * CFrame.Angles(0, math.pi, 0), glass, Enum.Material.Glass).Reflectance = 0.2
		for _, x in {-3.35, 3.35} do
			add("Part", "Pillar", Vector3.new(0.2, 1.75, 0.35), CFrame.new(x, 3.8, 0.6), paint)
			add("Part", "Mirror", Vector3.new(0.5, 0.35, 0.5), CFrame.new(x * 1.12, 3.2, -2.6), paint)
			add("Part", "DoorLine", Vector3.new(0.05, 1.4, 0.06), CFrame.new(x * 1.135, 2.1, 0.6), trim)
			for _, z in {-5.4, 5.2} do
				-- Tyre and hub; the arch is a dark band above it.
				add("Part", "Tire", Vector3.new(1.05, 2.5, 2.5), CFrame.new(x * 1.07, 1.25, z) * CFrame.Angles(0, 0, 0), rubber, Enum.Material.Rubber).Shape = Enum.PartType.Cylinder
				add("Part", "Hub", Vector3.new(1.1, 1.3, 1.3), CFrame.new(x * 1.07, 1.25, z), trim, Enum.Material.Metal).Shape = Enum.PartType.Cylinder
				add("Part", "Arch", Vector3.new(0.1, 0.5, 3.0), CFrame.new(x * 1.14, 2.55, z), rubber)
			end
		end
		-- Bumpers, lamps and plates.
		for _, z in {-8.25, 8.25} do
			add("Part", "Bumper", Vector3.new(7.8, 0.6, 0.5), CFrame.new(0, 1.3, z), trim)
			add("Part", "Plate", Vector3.new(1.8, 0.45, 0.05), CFrame.new(0, 1.95, if z < 0 then -8.13 else 8.13), Color3.fromRGB(214, 210, 196))
		end
		for _, x in {-2.7, 2.7} do
			add("Part", "Headlamp", Vector3.new(1.5, 0.5, 0.1), CFrame.new(x, 2.45, -8.13), Color3.fromRGB(205, 205, 190), Enum.Material.Glass)
			add("Part", "TailLamp", Vector3.new(1.5, 0.45, 0.1), CFrame.new(x, 2.45, 8.13), Color3.fromRGB(110, 24, 22), Enum.Material.Glass)
		end
		fixed += 1
	end
	return fixed
end

-- CLOSED CIRCUIT keycards: fifteen rooms had one hidden spot, the drawer block just inside the
-- entrance on the left. Each room now gets up to four more, found on its own furniture: on top of
-- counters, desks, cabinets and machines, and on the floor beside them. The drawer stays a card spot
-- only in KEEP_DRAWER.
local KEEP_DRAWER: {[string]: boolean} = {SecurityOffice = true, LostFoundCounter = true}
local CARD_SPOTS = 4

local function aabb(p: BasePart): (Vector3, Vector3)
	local cf, h = p.CFrame, p.Size / 2
	local e = Vector3.new(
		math.abs(cf.XVector.X) * h.X + math.abs(cf.YVector.X) * h.Y + math.abs(cf.ZVector.X) * h.Z,
		math.abs(cf.XVector.Y) * h.X + math.abs(cf.YVector.Y) * h.Y + math.abs(cf.ZVector.Y) * h.Z,
		math.abs(cf.XVector.Z) * h.X + math.abs(cf.YVector.Z) * h.Y + math.abs(cf.ZVector.Z) * h.Z)
	return cf.Position - e, cf.Position + e
end

type Box = {low: Vector3, high: Vector3, part: BasePart}
type Candidate = {at: Vector3, turn: CFrame, score: number, top: boolean}

local function boxClear(boxes: {Box}, low: Vector3, high: Vector3, except: BasePart?): boolean
	for _, b in boxes do
		if b.part ~= except and b.low.X < high.X and b.high.X > low.X and b.low.Y < high.Y and b.high.Y > low.Y
			and b.low.Z < high.Z and b.high.Z > low.Z then return false end
	end
	return true
end

function Fixes.CardSpots(room: Model): number
	if room:GetAttribute("ClosedCircuit") ~= true or room:GetAttribute("CardSpotsAdded") then return 0 end
	local spawns = room:FindFirstChild("Spawns")
	local entrance = room:FindFirstChild("Entrance")
	if not spawns or not entrance or not entrance:IsA("BasePart") then return 0 end
	local frame = entrance.CFrame
	local boxes: {Box} = {}
	local solids: {BasePart} = {}
	for _, p in room:GetDescendants() do
		if not p:IsA("BasePart") or p.Transparency >= 0.9 or p == entrance or p.Name == "Exit" then continue end
		if p:FindFirstAncestor("Door") or p:FindFirstAncestor("Props") then continue end
		local low, high = aabb(p)
		table.insert(boxes, {low = low, high = high, part = p})
		if p.CanCollide then table.insert(solids, p) end
	end
	-- Keep away from doors (their swing and the kits on them), the entrance and other item points.
	local avoid: {{at: Vector3, radius: number}} = {{at = entrance.Position, radius = 14}}
	local exit, door = room:FindFirstChild("Exit"), room:FindFirstChild("Door")
	if exit and exit:IsA("BasePart") then table.insert(avoid, {at = exit.Position, radius = 9}) end
	if door and door:IsA("Model") then table.insert(avoid, {at = door:GetPivot().Position, radius = 9}) end
	for _, a in spawns:GetChildren() do
		if a:IsA("Attachment") then
			table.insert(avoid, {at = a.WorldPosition, radius = if a.Name:find("Door") then 9 else 4})
		end
	end
	local function allowed(position: Vector3): boolean
		-- Nothing in the first stretch past the entrance: that is where the old drawer was.
		if frame:PointToObjectSpace(position).Z > -22 then return false end
		for _, a in avoid do
			if flat(a.at - position).Magnitude < a.radius and math.abs(a.at.Y - position.Y) < 8 then return false end
		end
		return true
	end

	local tops: {Vector3}, floors: {Vector3} = {}, {}
	-- Walking surfaces: wide horizontal slabs (floors, landings, mezzanines), not furniture.
	local slabs: {BasePart} = {}
	for _, p in solids do
		if p.CFrame.UpVector.Y > 0.99 and p.Size.Y <= 4 and math.max(p.Size.X, p.Size.Z) >= 16 then table.insert(slabs, p) end
	end
	table.sort(solids, function(a, b)
		local pa, pb = a.Position, b.Position
		if pa.X ~= pb.X then return pa.X < pb.X end
		if pa.Z ~= pb.Z then return pa.Z < pb.Z end
		return pa.Y < pb.Y
	end)
	for _, p in solids do
		if p:IsA("Seat") or p.CFrame.UpVector.Y < 0.99 or table.find(slabs, p) then continue end
		local sx, sz = p.Size.X, p.Size.Z
		if math.min(sx, sz) < 1.2 or math.max(sx, sz) > 16 then continue end
		local bottom = p.Position.Y - p.Size.Y / 2
		local top = p.Position.Y + p.Size.Y / 2
		local below = cast(slabs, Vector3.new(p.Position.X, top - 0.05, p.Position.Z), Vector3.new(0, -1, 0), 12)
		if not below then continue end
		local floorY = top - 0.05 - below
		local height = top - floorY
		-- Furniture on the floor or on other furniture (a counter top on its cabinet); not lamps,
		-- beams or wall-hung parts.
		if height < 1 or bottom - floorY > 4 then continue end
		-- The floor beside each face, where a player can stand and a card can lie.
		local standing = false
		for _, side in {Vector3.xAxis, -Vector3.xAxis, Vector3.zAxis, -Vector3.zAxis} do
			local reach = math.abs(side.X) * sx / 2 + math.abs(side.Z) * sz / 2 + 1
			local at = p.CFrame:PointToWorldSpace(side * reach)
			local spot = Vector3.new(at.X, floorY, at.Z)
			local ground = cast(solids, spot + Vector3.new(0, 0.5, 0), Vector3.new(0, -1, 0), 1)
			if not ground then continue end
			if boxClear(boxes, spot + Vector3.new(-0.8, 0.1, -0.8), spot + Vector3.new(0.8, 5, 0.8), nil) then
				standing = true
				if allowed(spot) then table.insert(floors, spot + Vector3.new(0, 0.08, 0)) end
			end
		end
		if standing and height <= 4.6 then
			local spot = Vector3.new(p.Position.X, top, p.Position.Z)
			if allowed(spot) and boxClear(boxes, spot + Vector3.new(-0.7, 0.02, -0.7), spot + Vector3.new(0.7, 1.4, 0.7), p) then
				table.insert(tops, spot + Vector3.new(0, 0.08, 0))
			end
		end
	end

	-- Farthest-point picking, alternating furniture tops and floor spots, at least 10 studs apart.
	local chosen: {Vector3} = {}
	local spacing = 10
	local function pick(list: {Vector3}): boolean
		local best, bestScore = nil, spacing
		for _, c in list do
			local score = math.huge
			for _, o in chosen do score = math.min(score, (c - o).Magnitude) end
			if #chosen == 0 then score = (c - entrance.Position).Magnitude end
			if score > bestScore then best, bestScore = c, score end
		end
		if best then table.insert(chosen, best) end
		return best ~= nil
	end
	-- Small rooms: a closer second pass, so the drawer is never the only spot.
	for _, gap in {10, 6} do
		spacing = gap
		local useTop = true
		for _ = 1, CARD_SPOTS * 2 do
			if #chosen >= CARD_SPOTS then break end
			if not pick(if useTop then tops else floors) then pick(if useTop then floors else tops) end
			useTop = not useTop
		end
		if #chosen >= 3 then break end
	end
	-- Rooms with hardly any furniture (corridors): the floor along the foot of the walls.
	if #chosen < 3 then
		local walls: {BasePart} = {}
		for _, p in solids do
			if p.Size.Y > 6 and math.min(p.Size.X, p.Size.Z) < 3 and math.max(p.Size.X, p.Size.Z) > 8 then table.insert(walls, p) end
		end
		local skirting: {Vector3} = {}
		for _, slab in slabs do
			local h = slab.Size / 2
			for x = -h.X + 2, h.X - 2, 4 do
				for z = -h.Z + 2, h.Z - 2, 4 do
					local spot = slab.CFrame:PointToWorldSpace(Vector3.new(x, h.Y, z))
					if not allowed(spot) then continue end
					local nearWall = false
					for _, d in {Vector3.xAxis, -Vector3.xAxis, Vector3.zAxis, -Vector3.zAxis} do
						if cast(walls, spot + Vector3.new(0, 1, 0), d, 2) then nearWall = true; break end
					end
					if nearWall and boxClear(boxes, spot + Vector3.new(-0.8, 0.1, -0.8), spot + Vector3.new(0.8, 5, 0.8), nil) then
						table.insert(skirting, spot + Vector3.new(0, 0.08, 0))
					end
				end
			end
		end
		spacing = 8
		while #chosen < 3 and pick(skirting) do end
	end
	for i, position in chosen do
		local point = Instance.new("Attachment")
		point.Name = `Item_Card{i}`
		point.CFrame = frame:ToObjectSpace(CFrame.new(position))
		point:SetAttribute("Hidden", true)
		point:SetAttribute("CardDrop", 0)
		point:SetAttribute("AllowsBattery", false)
		point.Parent = spawns
	end
	local drawer = spawns:FindFirstChild("Item_Drawer")
	if drawer and #chosen >= 1 and not KEEP_DRAWER[room.Name] then drawer:Destroy() end
	room:SetAttribute("CardSpotsAdded", #chosen)
	return #chosen
end

-- Pizza supply in a room that drew no pizza-box prop: ItemService sets an open pizza box down on one
-- of these spots and puts the slices in it. The spots are in view, on furniture or on the floor along
-- the way from the entrance to the exit, and never at a door (the rescue slice keeps the doorway).
local PIZZA_SPOTS = 4
-- Half the footprint of Props/Pizza/OpenEmpty (3.1 x 3.5 with its lid up), turned any way.
local PIZZA_BOX_HALF = 2.0
local PIZZA_BOX_HEIGHT = 3.4

function Fixes.PizzaSpots(room: Model): number
	if room:GetAttribute("PizzaSpotsAdded") then return 0 end
	local spawns = room:FindFirstChild("Spawns")
	local entrance = room.PrimaryPart or room:FindFirstChild("Entrance")
	if not spawns or not entrance or not entrance:IsA("BasePart") then return 0 end
	local frame = entrance.CFrame
	local boxes: {Box} = {}
	local solids: {BasePart} = {}
	for _, p in room:GetDescendants() do
		if not p:IsA("BasePart") or p.Transparency >= 0.9 or p == entrance or p.Name == "Exit" then continue end
		if p:FindFirstAncestor("Door") or p:FindFirstAncestor("Props") then continue end
		local low, high = aabb(p)
		table.insert(boxes, {low = low, high = high, part = p})
		if p.CanCollide then table.insert(solids, p) end
	end
	local exitPart, door = room:FindFirstChild("Exit"), room:FindFirstChild("Door")
	local exitAt = if exitPart and exitPart:IsA("BasePart") then exitPart.Position
		elseif door and door:IsA("Model") then door:GetPivot().Position else nil
	-- How far from the entrance and the doors; a small room gets a second, closer pass.
	local near, gap, slabSize = 12, 9, 16
	local avoid: {{at: Vector3, kind: string}} = {{at = entrance.Position, kind = "entrance"}}
	if exitAt then table.insert(avoid, {at = exitAt, kind = "door"}) end
	for _, a in spawns:GetChildren() do
		if a:IsA("Attachment") then
			table.insert(avoid, {at = a.WorldPosition, kind = if a.Name:find("Door") then "door" else "point"})
		end
	end
	local function allowed(position: Vector3): boolean
		if frame:PointToObjectSpace(position).Z > -near then return false end
		for _, a in avoid do
			local radius = if a.kind == "entrance" then near elseif a.kind == "door" then gap else 3
			if flat(a.at - position).Magnitude < radius and math.abs(a.at.Y - position.Y) < 8 then return false end
		end
		return true
	end
	-- Distance from the walk between the two doors (flat).
	local function offPath(position: Vector3): number
		if not exitAt then return 0 end
		local a, b, p = flat(entrance.Position), flat(exitAt), flat(position)
		local ab = b - a
		local t = if ab.Magnitude > 0 then math.clamp((p - a):Dot(ab) / ab:Dot(ab), 0, 1) else 0
		return (p - (a + ab * t)).Magnitude
	end
	local function clearFor(spot: Vector3, except: BasePart?): boolean
		local h = PIZZA_BOX_HALF
		return boxClear(boxes, spot + Vector3.new(-h, 0.03, -h), spot + Vector3.new(h, PIZZA_BOX_HEIGHT, h), except)
			-- Under a roof: never on top of the room's own ceiling.
			and cast(solids, spot + Vector3.new(0, PIZZA_BOX_HEIGHT, 0), Vector3.new(0, 1, 0), 60) ~= nil
	end
	table.sort(solids, function(a, b)
		local pa, pb = a.Position, b.Position
		if pa.X ~= pb.X then return pa.X < pb.X end
		if pa.Z ~= pb.Z then return pa.Z < pb.Z end
		return pa.Y < pb.Y
	end)
	local function gather(): {Candidate}
		local slabs: {BasePart} = {}
		for _, p in solids do
			if p.CFrame.UpVector.Y > 0.99 and p.Size.Y <= 4 and math.max(p.Size.X, p.Size.Z) >= slabSize then table.insert(slabs, p) end
		end
		local tops: {Candidate}, floors: {Candidate} = {}, {}
		-- On furniture big enough for the box: counters, tables, cabinets, crates.
		for _, p in solids do
			if p:IsA("Seat") or p.CFrame.UpVector.Y < 0.99 or table.find(slabs, p) then continue end
			if math.min(p.Size.X, p.Size.Z) < 2 * PIZZA_BOX_HALF - 0.4 or math.max(p.Size.X, p.Size.Z) > 16 then continue end
			local top = p.Position.Y + p.Size.Y / 2
			local below = cast(slabs, Vector3.new(p.Position.X, top - 0.05, p.Position.Z), Vector3.new(0, -1, 0), 12)
			if not below then continue end
			local height = below + 0.05
			if height < 1.5 or height > 4.2 then continue end
			local spot = Vector3.new(p.Position.X, top, p.Position.Z)
			if allowed(spot) and clearFor(spot, p) then
				table.insert(tops, {at = spot, turn = p.CFrame.Rotation, score = offPath(spot), top = true})
			end
		end
		-- On the floor, a few steps off the walk between the doors.
		for _, slab in slabs do
			local h = slab.Size / 2
			for x = -h.X + 3, h.X - 3, 4 do
				for z = -h.Z + 3, h.Z - 3, 4 do
					local spot = slab.CFrame:PointToWorldSpace(Vector3.new(x, h.Y, z))
					if allowed(spot) and clearFor(spot, nil) then
						table.insert(floors, {at = spot, turn = CFrame.identity, score = math.abs(offPath(spot) - 5), top = false})
					end
				end
			end
		end
		table.sort(tops, function(a, b) return a.score < b.score end)
		table.sort(floors, function(a, b) return a.score < b.score end)
		-- Best first, alternating floor and furniture, at least 8 studs apart.
		local chosen: {Candidate} = {}
		local function pick(list: {Candidate}): boolean
			for _, c in list do
				local free = true
				for _, o in chosen do if (c.at - o.at).Magnitude < 8 then free = false; break end end
				if free then table.insert(chosen, c); return true end
			end
			return false
		end
		local useFloor = true
		for _ = 1, PIZZA_SPOTS * 2 do
			if #chosen >= PIZZA_SPOTS then break end
			if not pick(if useFloor then floors else tops) then pick(if useFloor then tops else floors) end
			useFloor = not useFloor
		end
		return chosen
	end
	local chosen = gather()
	if #chosen == 0 then
		-- Narrow rooms (stair passages, short corridors): closer to the doors, narrower floors.
		near, gap, slabSize = 7, 6, 8
		chosen = gather()
	end
	for i, c in chosen do
		local point = Instance.new("Attachment")
		point.Name = `PizzaSpot_{i}`
		point.CFrame = frame:ToObjectSpace(CFrame.new(c.at) * c.turn)
		point:SetAttribute("PizzaSpot", true)
		point:SetAttribute("OnFurniture", c.top)
		point.Parent = spawns
	end
	room:SetAttribute("PizzaSpotsAdded", #chosen)
	return #chosen
end

-- No alcohol anywhere: Roblox's maturity rules keep a game that shows or mentions it to verified
-- adults (18+). DutyFree's shelf sign read "SPIRITS · TAX FREE"; its plain bottles suit cosmetics.
local ALCOHOL = { SPIRITS = "COSMETICS", LIQUOR = "COSMETICS", WINE = "SWEETS", BEER = "SNACKS", WHISKY = "COSMETICS" }
function Fixes.NoAlcohol(room: Model): number
	local changed = 0
	for _, node in room:GetDescendants() do
		if node:IsA("TextLabel") or node:IsA("TextButton") then
			local label = node :: TextLabel
			local text = label.Text
			for word, replacement in ALCOHOL do
				text = string.gsub(text, word, replacement)
			end
			if text ~= label.Text then
				label.Text = text
				changed += 1
			end
		elseif node:IsA("BasePart") then
			for word, replacement in ALCOHOL do
				if string.find(node.Name, word, 1, true) then
					node.Name = string.gsub(node.Name, word, replacement)
				end
			end
		end
	end
	return changed
end

-- No tobacco either (the maturity questionnaire asks about drugs, alcohol and tobacco together): the
-- cigarettes come out of the standing ashtrays, which then read as bins; the smoking lounge becomes a
-- quiet lounge; the no-smoking pictogram goes.
local TOBACCO_TEXT = { { "NO SMOKING", "QUIET ZONE" }, { "SMOKING", "QUIET" } }
function Fixes.NoTobacco(room: Model): number
	local changed = 0
	for _, node in room:GetDescendants() do
		if node:IsA("BasePart") and (node.Name == "Cigarette" or node.Name == "NoSmoking") then
			node:Destroy()
			changed += 1
		elseif node:IsA("TextLabel") or node:IsA("TextButton") then
			local label = node :: TextLabel
			local text = label.Text
			for _, pair in TOBACCO_TEXT do
				text = string.gsub(text, pair[1], pair[2])
			end
			if text ~= label.Text then
				label.Text = text
				changed += 1
			end
		end
	end
	return changed
end

function Fixes.Apply(room: Model)
	Fixes.NoAlcohol(room)
	Fixes.NoTobacco(room)
	Fixes.CoveredVehicles(room)
	Fixes.CardSpots(room)
	Fixes.PizzaSpots(room)
	Fixes.AlignDeskChairs(room)
	Fixes.UsableChairs(room)
	Fixes.AlignLinkedSeats(room)
	Fixes.SeatPayphones(room)
	if room:GetAttribute("DetailFixRevision") == 1 then return end
	for _, p in room:GetDescendants() do
		if p:IsA("BasePart") then
			if p.Name == "ClockFace" then fixClock(p)
			elseif p.Name == "Vending" then fixVending(room, p) end
		end
	end
	room:SetAttribute("DetailFixRevision", 1)
end

return Fixes
