--!strict
-- The Main Terminal (gates 1-10), cleaned up in its 14 everyday templates at server start (after
-- WardDressing), so every run gets the same rooms. In a room that lands in a later district the
-- changes are taken back (Strip, from RoomService once the room's district is known).
--   * Even light on the walls: the ceiling panels light the whole room (their 120 degree cone drew
--     bright and dark arcs high on the walls).
--   * The template's grime goes (Decor stains and grime: invisible parts with a decal that read as
--     odd patches of light and shade; the Main Terminal is the clean one).
--   * Plaster walls get their own copy of their material, laid out Organic and larger, so its
--     pattern no longer repeats visibly across a wall. The restrooms' grey plaster still read as
--     three panels on the door's wall: they take the waiting rooms' smooth plaster instead.
--   * A sound of its own per kind of room (TerminalAmbience; played by MainTerminalController).
-- Once a room stands in its run, the gate number over its door goes where the room's own sign (a
-- departures board) covers it (ResolveOverlaps, every room).
-- Tried on 2026-11-19 and taken out again after a room-by-room review: departures boards, CRTs,
-- vending machines and tipped trolleys built from parts, a blue band along the walls, recoloured
-- warm and cool lights and a red emergency lamp over the door. They looked cheap and clashed with
-- the rooms' own boards, posters and trim.
local MaterialService = game:GetService("MaterialService")
local ServerStorage = game:GetService("ServerStorage")

local MainTerminalDressing = {}

-- Each template's room sound (WardSoundBank's loops).
local AMBIENCE: { [string]: string } = {
	Corridor_A = "Clinical", Corridor_B = "Clinical",
	WaitingRoom_A = "Archive", WaitingRoom_B = "Archive",
	Security_A = "Power", Security_B = "Power",
	Baggage_A = "Plant", Baggage_B = "Plant",
	DutyFree_A = "Archive", DutyFree_B = "Archive",
	Restrooms_A = "Water", Restrooms_B = "Water",
	CornerLeft = "Clinical", CornerRight = "Clinical",
}
-- Names of what is added here carry this prefix.
local PREFIX = "MT_"
-- Plaster walls: a copy of their material laid out Organic (rotated and shifted per tile, so no
-- visible repeat) at this many times its tile size.
local WALL_TILE_SCALE = 2
local GRIME = { Stain = true, Grime = true }
-- Walls whose own plaster reads as panels even laid Organic: they take another room's instead (the
-- waiting rooms' smooth plaster), from the same Organic copy.
local REPLACE_WALL: { [string]: { [string]: string } } = {
	Restrooms_A = { PH_GreyPlaster = "PH_PlasteredWall" },
	Restrooms_B = { PH_GreyPlaster = "PH_PlasteredWall" },
}

local function evenLight(room: Model)
	for _, item in room:GetDescendants() do
		if item:IsA("SurfaceLight") and item.Parent and item.Parent.Name == "CeilingPanel" then
			item.Angle = 180
		end
	end
end

local function noGrime(room: Model)
	for _, item in room:GetDescendants() do
		if item:IsA("BasePart") and GRIME[item.Name] and item.Transparency >= 0.95 then
			item:Destroy()
		end
	end
end

-- The Organic, larger copy of a plaster MaterialVariant (made once, next to the original).
local wallVariants: { [string]: string } = {}
local function wallVariant(name: string): string?
	if wallVariants[name] then return wallVariants[name] end
	local original = MaterialService:FindFirstChild(name, true)
	if not original or not original:IsA("MaterialVariant") or original.BaseMaterial ~= Enum.Material.Plaster then
		return nil
	end
	local copy = original:Clone()
	copy.Name = PREFIX .. name
	copy.MaterialPattern = Enum.MaterialPattern.Organic
	copy.StudsPerTile = original.StudsPerTile * WALL_TILE_SCALE
	copy.Parent = original.Parent
	wallVariants[name] = copy.Name
	return copy.Name
end

local function walls(room: Model)
	local geometry = room:FindFirstChild("Geometry")
	local replace = REPLACE_WALL[room.Name] or {}
	for _, part in if geometry then geometry:GetDescendants() else {} do
		if part:IsA("BasePart") and part.MaterialVariant ~= "" and part.Size.Y >= 6 then
			local copy = wallVariant(replace[part.MaterialVariant] or part.MaterialVariant)
			if copy then
				part:SetAttribute("MainTerminalWallVariant", part.MaterialVariant)
				part.MaterialVariant = copy
			end
		end
	end
end

function MainTerminalDressing.Apply()
	local rooms = ServerStorage:WaitForChild("Rooms")
	local done = 0
	for name, ambience in AMBIENCE do
		local room = rooms:FindFirstChild(name)
		if not room or not room:IsA("Model") then
			warn(`[MainTerminalDressing] {name}: missing`)
			continue
		end
		evenLight(room)
		noGrime(room)
		walls(room)
		room:SetAttribute("TerminalAmbience", ambience)
		done += 1
	end
	print(`[MainTerminalDressing] cleaned up {done} Main Terminal rooms`)
end

-- Text on it (a departures board, a sign). Decals do not count: the hazard stripe over a door is one.
local function isSign(part: BasePart): boolean
	local gui = part:FindFirstChildWhichIsA("SurfaceGui", true)
	return gui ~= nil and gui:FindFirstChildWhichIsA("TextLabel", true) ~= nil
end

-- Does this part's box overlap that box (both oriented)? Close enough for flat signs: the corners
-- of one, in the other's space, against its half size.
local function boxesTouch(a: CFrame, aSize: Vector3, b: CFrame, bSize: Vector3): boolean
	local low, high = Vector3.one * math.huge, -Vector3.one * math.huge
	for _, x in { -1, 1 } do
		for _, y in { -1, 1 } do
			for _, z in { -1, 1 } do
				local p = b:PointToObjectSpace(a * (aSize * Vector3.new(x, y, z) / 2))
				low, high = low:Min(p), high:Max(p)
			end
		end
	end
	local half = bSize / 2
	return low.X < half.X and high.X > -half.X and low.Y < half.Y and high.Y > -half.Y and low.Z < half.Z and high.Z > -half.Z
end

-- The gate number over the door (RunRoomArt) goes where the room's own sign covers it: the board
-- already says the gate. Every part is checked by hand, since decor is often not queryable.
function MainTerminalDressing.ResolveOverlaps(room: Model)
	local trim = room:FindFirstChild("GateTrim")
	local header = trim and trim:FindFirstChild("GateHeader")
	if not header or not header:IsA("BasePart") then return end
	local reach = header.Size + Vector3.new(0, 0, 0.6)
	for _, other in room:GetDescendants() do
		if other:IsA("BasePart") and not other:IsDescendantOf(trim) and isSign(other)
			and boxesTouch(other.CFrame, other.Size, header.CFrame, reach) then
			header:Destroy()
			return
		end
	end
end

-- A room of these templates that landed outside the Main Terminal keeps its own walls and sound.
function MainTerminalDressing.Strip(room: Model)
	local tier = room:GetAttribute("DistrictTier")
	if tier == nil or tier == 1 then return end
	room:SetAttribute("TerminalAmbience", nil)
	for _, part in room:GetDescendants() do
		local original = part:IsA("BasePart") and part:GetAttribute("MainTerminalWallVariant")
		if original then (part :: BasePart).MaterialVariant = original end
	end
end

return MainTerminalDressing
