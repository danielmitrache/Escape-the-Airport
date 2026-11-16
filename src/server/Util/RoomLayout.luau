--!strict
-- Repairs run on complete templates, after dressing and before any pickup is selected.
local Layout = {}
local FaceSeparator = require(script.Parent.FaceSeparator)
local DetailFixes = require(script.Parent.RoomDetailFixes)
local V = Vector3.new
local WALKABLE: {[string]: boolean} = {Floor = true, Landing = true, ViewingDeck = true, ObservationDeck = true,
	XRayBridge = true, Walkway = true, GratedCrossing = true}

local function box(frame: CFrame, p: BasePart): (Vector3, Vector3)
	local cf = frame:ToObjectSpace(p.CFrame)
	local h = p.Size / 2
	local right, up, back = cf.RightVector, cf.UpVector, cf.ZVector
	local extent = V(math.abs(right.X)*h.X + math.abs(up.X)*h.Y + math.abs(back.X)*h.Z,
		math.abs(right.Y)*h.X + math.abs(up.Y)*h.Y + math.abs(back.Y)*h.Z,
		math.abs(right.Z)*h.X + math.abs(up.Z)*h.Y + math.abs(back.Z)*h.Z)
	return cf.Position - extent, cf.Position + extent
end

local function overlaps(a: Vector3, b: Vector3, low: Vector3, high: Vector3): boolean
	return a.X < high.X and b.X > low.X and a.Y < high.Y and b.Y > low.Y and a.Z < high.Z and b.Z > low.Z
end


local function parts(root: Instance): {BasePart}
	local found: {BasePart} = {}
	for _, p in root:GetDescendants() do
		if p:IsA("BasePart") and p.Transparency < 0.98 then table.insert(found, p) end
	end
	return found
end

local function piece(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3): Part
	local p = Instance.new("Part")
	p.Name, p.Size, p.CFrame, p.Color = name, size, cf, color
	p.Anchored, p.CanCollide, p.CanTouch = true, false, false
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.Material = Enum.Material.Metal
	p.Parent = parent
	return p
end

-- Imported revisions contained identical conduits, seals and hangers in the same folder.
local function removeDuplicates(room: Model)
	local seen: {[Instance]: {[string]: BasePart}} = {}
	for _, p in parts(room) do
		if #p:GetChildren() > 0 or #p:GetTags() > 0 or not p:IsA("Part") then continue end
		local key = `{p.Name}/{p.Shape}/{p.Size}/{p.CFrame}/{p.Color}/{p.Material}/{p.MaterialVariant}/{p.Transparency}/{p.CanCollide}/{p.CanQuery}`
		local parent = assert(p.Parent)
		seen[parent] = seen[parent] or {}
		if seen[parent][key] then p:Destroy() else seen[parent][key] = p end
	end
end

local function removeGenericSearchCabinet(room: Model)
	local spawns = room:FindFirstChild("Spawns")
	local search = spawns and spawns:FindFirstChild("Item_Search")
	if not search or not search:IsA("Attachment") then return end
	for _, base in parts(room) do
		if base.Name ~= "Cabinet" or math.abs(base.Size.X - 4) > 0.1 or math.abs(base.Size.Z - 3) > 0.1
			or (base.Position - search.WorldPosition).Magnitude > 2 then continue end
		local frame = base.CFrame
		local names: {[string]: boolean} = {Cabinet = true, Worktop = true, SteelWorktop = true, DrawerFront = true,
			DrawerPull = true, CabinetHandle = true, InspectionForm = true}
		for _, p in parts(room) do
			local pos = frame:PointToObjectSpace(p.Position)
			if names[p.Name] and math.abs(pos.X) < 2.6 and math.abs(pos.Z) < 2 and math.abs(pos.Y) < 2.3 then p:Destroy() end
		end
		for _, point in assert(spawns):GetChildren() do
			if point:IsA("Attachment") and point.Name:match("^Item_") then
				local pos = frame:PointToObjectSpace(point.WorldPosition)
				if math.abs(pos.X) < 2.5 and math.abs(pos.Z) < 2 and math.abs(pos.Y) < 4 then point:Destroy() end
			end
		end
		break
	end
end

local function cabinets(room: Model)
	local bases: {BasePart} = {}
	for _, p in parts(room) do
		if p.Name == "Cabinet" then table.insert(bases, p) end
	end
	-- Rebuild fronts and their pulls together; the old fixed pitch overhung narrow cabinets.
	for _, p in parts(room) do
		if p.Name == "DrawerFront" or p.Name == "DrawerPull" or p.Name == "CabinetHandle" then p:Destroy() end
	end
	if #bases == 0 then return end
	local folder = Instance.new("Folder")
	folder.Name, folder.Parent = "FittedCabinetFronts", room
	for _, base in bases do
		local width, depth = base.Size.X, base.Size.Z
		local frame = base.CFrame
		if depth > width * 1.4 then
			local entrance = assert(room.PrimaryPart)
			local side = if entrance.CFrame:PointToObjectSpace(base.Position).X > 0 then -1 else 1
			frame *= CFrame.Angles(0, side * math.pi / 2, 0)
			width, depth = depth, width
		end
		local count = math.max(1, math.floor(width / 1.9))
		local pitch = (width - 0.24) / count
		for i = 1, count do
			local x = (i - (count + 1) / 2) * pitch
			piece(folder, "DrawerFront", V(pitch - 0.08, base.Size.Y - 0.3, 0.08),
				frame * CFrame.new(x, 0, depth / 2 + 0.065), base.Color:Lerp(Color3.new(0, 0, 0), 0.08))
			piece(folder, "DrawerPull", V(math.min(0.7, pitch * 0.5), 0.09, 0.18),
				frame * CFrame.new(x, base.Size.Y * 0.25, depth / 2 + 0.18), Color3.fromRGB(42, 55, 57))
		end
	end
end

local function joinIntakeScreen(room: Model)
	if room.Name ~= "InspectionIntake" then return end
	local geometry = room:FindFirstChild("Geometry")
	if not geometry then return end
	-- The observation booth ended two studs short of the right wall, too narrow for a passage.
	for _, p in geometry:GetChildren() do
		if p:IsA("BasePart") and (p.Name == "ObservationGlass" or p.Name == "ObservationSill" or p.Name == "WindowSillSeal") then
			p.Size += V(2.05, 0, 0)
			p.CFrame *= CFrame.new(1.025, 0, 0)
		end
	end
end

local function clearVolume(all: {BasePart}, frame: CFrame, low: Vector3, high: Vector3): boolean
	for _, p in all do
		if p.Name == "Entrance" or p.Name == "Exit" then continue end
		local a, b = box(frame, p)
		if overlaps(a, b, low, high) then return false end
	end
	return true
end

-- A bench needs a level footprint, room for a standing player and a wall behind its backrest.
local function benchFits(all: {BasePart}, frame: CFrame): boolean
	local supported, wall = false, false
	for _, p in all do
		local a, b = box(frame, p)
		if p.CanCollide and p.CFrame.UpVector.Y > 0.99 and math.abs(b.Y) < 0.12
			and a.X <= -2.6 and b.X >= 2.6 and a.Z <= -3.6 and b.Z >= 1.4 then supported = true end
		-- A closed door is not a wall: it opens, and the doorway must stay free.
		if p.CanCollide and p.Size.Y > 7 and a.X < -2.5 and b.X > 2.5
			and a.Y < 1 and b.Y > 6 and a.Z >= 1.6 and a.Z <= 3.3
			and not p:FindFirstAncestor("Door") then wall = true end
	end
	return supported and wall and clearVolume(all, frame, V(-2.65, 0.15, -3.6), V(2.65, 6.3, 1.45))
end

local function awayFromPoints(room: Model, frame: CFrame): boolean
	local points: {{position: Vector3, door: boolean}} = {}
	local spawns = room:FindFirstChild("Spawns")
	if spawns then
		for _, point in spawns:GetChildren() do
			if point:IsA("Attachment") then
				table.insert(points, {position = point.WorldPosition, door = point.Name:find("Door") ~= nil})
			end
		end
	end
	-- The room's own door (to the next gate) is not a spawn point, but needs the same clearance.
	local exit, door = room:FindFirstChild("Exit"), room:FindFirstChild("Door")
	if exit and exit:IsA("BasePart") then table.insert(points, {position = exit.Position, door = true}) end
	if door and door:IsA("Model") then table.insert(points, {position = door:GetPivot().Position, door = true}) end
	for _, point in points do
		local p = frame:PointToObjectSpace(point.position)
		local isDoor = point.door
		if math.abs(p.Y) < (if isDoor then 12 else 5) and math.abs(p.X) < (if isDoor then 8 else 4)
			and p.Z > -8 and p.Z < 5 then return false end
	end
	return true
end

local function buildBench(room: Model, frame: CFrame)
	local bench = Instance.new("Model")
	bench.Name = "WallSeating"
	local fabric, steel = Color3.fromRGB(61, 92, 87), Color3.fromRGB(65, 77, 76)
	for _, x in {-1.3, 1.3} do
		local seat = Instance.new("Seat")
		seat.Name, seat.Anchored = "Seat", true
		seat.Size, seat.CFrame = V(2.3, 0.5, 2.2), frame * CFrame.new(x, 1.4, 0)
		seat.Color, seat.Material = fabric, Enum.Material.Fabric
		seat.CanTouch = false
		seat.Parent = bench
		piece(bench, "Backrest", V(2.3, 2, 0.25), frame * CFrame.new(x, 2.65, 1), fabric).Material = Enum.Material.Fabric
		for _, z in {-0.8, 0.8} do
			piece(bench, "Foot", V(0.25, 1.15, 0.3), frame * CFrame.new(x, 0.575, z), steel)
		end
	end
	bench.Parent = assert(room:FindFirstChild("Seats"))
end

local function seating(room: Model)
	local entrance = assert(room.PrimaryPart)
	local folder = assert(room:FindFirstChild("Seats"))
	local geometry = room:FindFirstChild("Geometry")
	if room.Name == "ObservationTheatre" and geometry then
		-- The gallery rows look at the subject dais, rather than the wall at the far end.
		for _, x in {-25, 25} do
			for _, z in {-49, -60} do
				local centre = entrance.CFrame * CFrame.new(x, 2.5, z)
				local turn = centre * CFrame.Angles(0, if x > 0 then math.pi / 2 else -math.pi / 2, 0) * centre:Inverse()
				for _, p in parts(room) do
					local d = centre:PointToObjectSpace(p.Position)
					if (p:IsA("Seat") or p.Parent == geometry and p.Name:match("^Bench"))
						and math.abs(d.X) < 4.2 and math.abs(d.Y) < 3 and math.abs(d.Z) < 1.8 then p.CFrame = turn * p.CFrame end
				end
			end
		end
	end
	local old: {Seat} = {}
	for _, p in folder:GetDescendants() do if p:IsA("Seat") then table.insert(old, p) end end
	-- Keep the office/break-room work chairs and the theatre's subject and gallery chairs.
	local retained: {[Seat]: boolean} = {}
	for _, seat in old do
		local pos = entrance.CFrame:PointToObjectSpace(seat.Position)
		if DetailFixes.IsDeskChair(room, seat)
			or room.Name == "ObservationTheatre" and (pos.Y > 0 or math.abs(pos.X) < 5) then retained[seat] = true end
	end
	local removed: {Seat} = {}
	for _, seat in old do if not retained[seat] then table.insert(removed, seat) end end
	-- Old furniture lived outside Seats; remove only the matching bench/chair components.
	if geometry then
		for _, p in geometry:GetChildren() do
			if not p:IsA("BasePart") then continue end
			local furniture = p.Name:match("^Bench") or p.Name == "SeatBack" or p.Name == "ChairBack"
				or p.Name == "Part" and p.Size.Magnitude < 4
			if not furniture then continue end
			for _, seat in removed do
				local d = seat.CFrame:PointToObjectSpace(p.Position)
				if math.abs(d.X) < 3.2 and math.abs(d.Y) < 3 and math.abs(d.Z) < 1.8 then p:Destroy(); break end
			end
		end
	end
	for _, seat in removed do seat:Destroy() end
	local count = 0
	for _ in retained do count += 1 end
	if count >= 2 then return end
	local all = parts(room)
	local candidates: {{frame: CFrame, score: number}} = {}
	local floors: {{low: Vector3, high: Vector3}} = {}
	for _, slab in all do
		if WALKABLE[slab.Name] and slab.CanCollide and slab.CFrame.UpVector.Y > 0.99 and slab.Size.X >= 6 and slab.Size.Z >= 6 and slab.Size.Y <= 2 then
			local a, b = box(entrance.CFrame, slab)
			table.insert(floors, {low = a, high = b})
		end
	end
	-- Sample the perimeter instead of scanning the entire floor at server startup.
	for _, wall in all do
		if not wall.CanCollide or wall.Size.Y < 7 then continue end
		local a, b = box(entrance.CFrame, wall)
		local alongZ = b.X - a.X < 1.8 and b.Z - a.Z > 7
		local alongX = b.Z - a.Z < 1.8 and b.X - a.X > 7
		if not alongZ and not alongX then continue end
		for _, floor in floors do
			if floor.high.Y < a.Y - 0.2 or floor.high.Y + 6 > b.Y then continue end
			local first = if alongZ then math.max(a.Z, floor.low.Z) else math.max(a.X, floor.low.X)
			local last = if alongZ then math.min(b.Z, floor.high.Z) else math.min(b.X, floor.high.X)
			for offset = math.ceil(first + 3), math.floor(last - 3), 4 do
				for _, side in {-1, 1} do
					local x = if alongZ then (if side < 0 then a.X - 2 else b.X + 2) else offset
					local z = if alongZ then offset else (if side < 0 then a.Z - 2 else b.Z + 2)
					local yaw = if alongZ then -side * math.pi / 2 else (if side < 0 then 0 else math.pi)
					local frame = entrance.CFrame * CFrame.new(x, floor.high.Y, z) * CFrame.Angles(0, yaw, 0)
					if awayFromPoints(room, frame) and benchFits(all, frame) then
						table.insert(candidates, {frame = frame, score = math.abs(z - (floor.low.Z + floor.high.Z) / 2) + math.abs(x) * 0.02})
					end
				end
			end
		end
	end
	table.sort(candidates, function(a, b) return a.score < b.score end)
	if candidates[1] then
		buildBench(room, candidates[1].frame)
	else
		-- Keep the diagnostic explicit: never silently put a chair inside machinery or a ramp.
		warn(`[RoomLayout] {room.Name}: no clear wall seating position`)
	end
end

local SEARCH_SURFACES: {[string]: boolean} = {
	Cabinet = true, EvidenceShelf = true, Worktop = true, SteelWorktop = true,
	ArchiveCrate = true, CaseFile = true, Shelf = true, TableTop = true,
	IslandWorktop = true, CableCabinet = true, SpecimenLocker = true,
	StorageShelf = true, Tray = true, IsolationBench = true, ObserverConsole = true,
	LockerBody = true, RelayCabinet = true, PackingTop = true, ExhibitStand = true,
	TransformerBase = true, ControlBack = true, RadiographCabinet = true,
	Seat = true,
}

local function hidingPlaces(room: Model)
	local spawns = assert(room:FindFirstChild("Spawns"))
	local entrance = assert(room.PrimaryPart)
	local sources: {BasePart} = {}
	for _, p in parts(room) do
		if SEARCH_SURFACES[p.Name] and p.CFrame.UpVector.Y > 0.99 and p.Size.X >= 1.2 and p.Size.Z >= 0.8 then table.insert(sources, p) end
	end
	table.sort(sources, function(a, b)
		local pa, pb = entrance.CFrame:PointToObjectSpace(a.Position), entrance.CFrame:PointToObjectSpace(b.Position)
		if pa.Z ~= pb.Z then return pa.Z < pb.Z end
		if pa.X ~= pb.X then return pa.X < pb.X end
		if pa.Y ~= pb.Y then return pa.Y < pb.Y end
		return a.Name < b.Name
	end)
	local positions: {Vector3} = {}
	for _, source in sources do
		-- Just behind a cabinet front, or on the front edge of an existing shelf/worktop.
		local cabinet = source.Name:find("Cabinet") ~= nil or source.Name == "LockerBody" or source.Name == "SpecimenLocker"
		local offset = V(0, if cabinet then 0 else source.Size.Y / 2 + 0.08, source.Size.Z / 2 - 0.22)
		if source:IsA("Seat") then offset = V(0, -1.1, 0) end
		if source.Name == "ControlBack" then offset = V(0, -1.5, source.Size.Z / 2 - 0.12) end
		if source.Name == "Cabinet" and source.Size.Z > source.Size.X * 1.4 then
			local side = if entrance.CFrame:PointToObjectSpace(source.Position).X > 0 then -1 else 1
			offset = V(side * (source.Size.X / 2 - 0.12), 0, 0)
		end
		local position = source.CFrame * offset
		local duplicate = false
		for _, other in positions do if (position - other).Magnitude < 5 then duplicate = true; break end end
		if duplicate or (position - entrance.Position).Magnitude < 9 then continue end
		-- A prompt must be reachable from a real walking surface, not from beneath a gallery.
		local floorNear = false
		for _, floor in parts(room) do
			if WALKABLE[floor.Name] and floor.CanCollide and floor.CFrame.UpVector.Y > 0.99 and floor.Size.Y <= 2 and floor.Size.X > 5 and floor.Size.Z > 5 then
				local localPos = floor.CFrame:PointToObjectSpace(position)
				local above = localPos.Y - floor.Size.Y / 2
				if above >= 0.2 and above <= 4.8 and math.abs(localPos.X) < floor.Size.X / 2 and math.abs(localPos.Z) < floor.Size.Z / 2 then floorNear = true; break end
			end
		end
		if not floorNear then continue end
		table.insert(positions, position)
		local point = Instance.new("Attachment")
		point.Name = `Item_Search_{#positions}`
		point.CFrame = entrance.CFrame:ToObjectSpace(CFrame.new(position) * source.CFrame.Rotation)
		point:SetAttribute("Hidden", true)
		point:SetAttribute("CardDrop", 0)
		point:SetAttribute("AllowsBattery", false)
		point.Parent = spawns
	end
	-- Replace the single universal spot once the room has a useful pool of real furnishings.
	local original = spawns:FindFirstChild("Item_Search")
	if #positions >= 2 and original then original:Destroy() end
	room:SetAttribute("SearchSpotCount", #positions + (if original and original.Parent then 1 else 0))
end

local function wallPanels(room: Model)
	local dressing = room:FindFirstChild("AeroDressing")
	if not dressing then return end
	local all = parts(room)
	for _, model in dressing:GetChildren() do
		if not model:IsA("BasePart") or (model.Name ~= "WellnessSign" and model.Name ~= "SimulatedSky") then continue end
		local cf, size = model.CFrame, model.Size
		local blocked = false
		for _, p in all do
			if p:IsDescendantOf(dressing) then continue end
			local low, high = box(cf, p)
			-- Thin wall mounted art still occupies a face: mirrors, notices and screens count.
			if overlaps(low, high, -size / 2 - V(0.1, 0.1, 0.08), size / 2 + V(0.1, 0.1, 0.08))
				and (p.Name:find("Mirror") or p.Name == "Sign" or p.Name == "Monitor" or p.Name:find("Glass")) then blocked = true; break end
		end
		if blocked then
			local backingName = if model.Name == "WellnessSign" then "SignBack" else "SkyFrame"
			local backing = dressing:FindFirstChild(backingName)
			if backing then backing:Destroy() end
			model:Destroy()
		end
	end
end

function Layout.Apply(room: Model)
	if room:GetAttribute("LayoutRevision") == 1 then
		DetailFixes.Apply(room)
		return
	end
	removeDuplicates(room)
	if tostring(room:GetAttribute("Districts")) == "3" then
		joinIntakeScreen(room)
		removeGenericSearchCabinet(room)
		cabinets(room)
		wallPanels(room)
		seating(room)
		hidingPlaces(room)
	end
	local separated = FaceSeparator.Separate(room, "Face", 0.012, 0.035, function(p: Part): boolean
		return not p:FindFirstAncestor("Door") and not p:FindFirstAncestor("FanRotor")
			and not p:FindFirstChildWhichIsA("ProximityPrompt", true)
	end)
	room:SetAttribute("SeparatedFaces", separated)
	DetailFixes.Apply(room)
	room:SetAttribute("LayoutRevision", 1)
end

function Layout.FixProps(root: Instance)
	for _, model in root:GetDescendants() do
		if not model:IsA("Model") or model.Name ~= "WetFloor" or model:GetAttribute("FrameFixed") then continue end
		local frame = model:GetPivot()
		for _, name in {"PanelA", "PanelB"} do
			local panel = model:FindFirstChild(name)
			if panel and panel:IsA("BasePart") then
				local position = frame:PointToObjectSpace(panel.Position)
				panel.CFrame = frame * CFrame.new(position) * CFrame.Angles(math.rad(if name == "PanelA" then -14 else 14), 0, 0)
			end
		end
		model:SetAttribute("FrameFixed", true)
	end
end

return Layout
