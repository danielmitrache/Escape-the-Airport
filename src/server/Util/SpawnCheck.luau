--!strict
-- Studio-only check that every spawn point of a room template rests on something real, so nothing
-- floats in a run: suitcases and batteries above a surface, cards inside or on furniture, props on
-- the floor. It reads geometry directly (no workspace, no raycasts), so CanQuery does not hide parts.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.Config) :: any

local SpawnCheck = {}

local TOLERANCE = 0.3
-- A hidden card may sit inside a bin, a drawer or under a seat: any part close around it will do.
local HIDDEN_REACH = 0.8

-- Whether the point stands on a top face: inside the part's footprint, a little above its top.
local function restsOn(part: BasePart, point: Vector3): boolean
	local localPoint = part.CFrame:PointToObjectSpace(point)
	local half = part.Size / 2
	if part.CFrame.UpVector.Y < 0.9 then
		return false
	end
	return math.abs(localPoint.X) <= half.X + 0.1
		and math.abs(localPoint.Z) <= half.Z + 0.1
		and math.abs(localPoint.Y - half.Y) <= TOLERANCE
end

local function isNear(part: BasePart, point: Vector3): boolean
	local localPoint = part.CFrame:PointToObjectSpace(point)
	local half = part.Size / 2 + Vector3.one * HIDDEN_REACH
	return math.abs(localPoint.X) <= half.X and math.abs(localPoint.Y) <= half.Y and math.abs(localPoint.Z) <= half.Z
end

local function findSupport(parts: { BasePart }, point: Vector3, test: (BasePart, Vector3) -> boolean): boolean
	for _, part in parts do
		if part.Transparency < 1 or part.CanCollide then
			if test(part, point) then
				return true
			end
		end
	end
	return false
end

-- The previous room's door swings open into this one: two 6-stud leaves turning about the edges of
-- the 12-stud doorway, sweeping the first 6 studs behind the entrance. Anything standing there is cut
-- through by the opening door. Returns the names of the parts in that space.
function SpawnCheck.CheckDoorway(template: Model): { string }
	local entrance = template.PrimaryPart
	local found: { string } = {}
	if not entrance then
		return found
	end
	local half = entrance.Size.Y / 2
	for _, d in template:GetDescendants() do
		if not d:IsA("BasePart") or d == entrance or d.Name == "Floor" or (d.Transparency >= 1 and not d.CanCollide) then
			continue
		end
		if d:FindFirstAncestor("Door") then
			continue
		end
		-- The part's exact box in the entrance's space (the room runs towards -Z), from its corners.
		local low, high = Vector3.one * math.huge, -Vector3.one * math.huge
		for _, sx in { -1, 1 } do
			for _, sy in { -1, 1 } do
				for _, sz in { -1, 1 } do
					local corner = entrance.CFrame:PointToObjectSpace((d.CFrame * CFrame.new(d.Size.X / 2 * sx, d.Size.Y / 2 * sy, d.Size.Z / 2 * sz)).Position)
					low, high = low:Min(corner), high:Max(corner)
				end
			end
		end
		-- The swing space: 12 wide, door high, from behind the entrance wall (z -1) to 6.3 in.
		local inX = low.X < 5.9 and high.X > -5.9
		local inY = low.Y < half - 0.3 and high.Y > -half + 0.3
		local inZ = low.Z < -1.1 and high.Z > -6.3
		if inX and inY and inZ then
			table.insert(found, `{d.Name}@{math.floor(low.X)},{math.floor(low.Y + half)},{math.floor(high.Z)}`)
		end
	end
	return found
end

-- The way out: a 10-wide, 6-deep walking space in front of the exit, inside the room. A solid part
-- there (DeadLetterOffice once had a pigeonhole cabinet across it) blocks the run.
function SpawnCheck.CheckExit(template: Model): { string }
	local exit = template:FindFirstChild("Exit")
	local found: { string } = {}
	if not exit or not exit:IsA("BasePart") then
		return found
	end
	local entrance = template.PrimaryPart
	-- Into the room: the side of the exit plane the entrance is on.
	local inward = exit.CFrame.LookVector
	if entrance and (entrance.Position - exit.Position):Dot(inward) < 0 then
		inward = -inward
	end
	local right = exit.CFrame.RightVector
	local floorY = exit.Position.Y - exit.Size.Y / 2
	for _, d in template:GetDescendants() do
		if not d:IsA("BasePart") or not d.CanCollide or d == exit or d == entrance or d.Name == "Floor" then
			continue
		end
		if d:FindFirstAncestor("Door") or d:FindFirstAncestor("ExitDoor") then
			continue
		end
		-- Blocking means filling most of the way across (3 of 5 lanes), not grazing its edge.
		for depth = 1, 6 do
			local lanes = 0
			for x = -4, 4, 2 do
				for _, y in { 1.5, 3.5, 5.5 } do
					local point = exit.Position + inward * depth + right * x
					point = Vector3.new(point.X, floorY + y, point.Z)
					local l = d.CFrame:PointToObjectSpace(point)
					local half = d.Size / 2
					if math.abs(l.X) <= half.X and math.abs(l.Y) <= half.Y and math.abs(l.Z) <= half.Z then
						lanes += 1
						break
					end
				end
			end
			if lanes >= 3 then
				table.insert(found, `{d.Name}@{depth}`)
				break
			end
		end
	end
	return found
end

-- Signs whose canvas does not match the face they are drawn on: the text comes out stretched.
function SpawnCheck.CheckSigns(template: Model): { string }
	local found: { string } = {}
	for _, gui in template:GetDescendants() do
		if not gui:IsA("SurfaceGui") or gui.SizingMode ~= Enum.SurfaceGuiSizingMode.FixedSize then
			continue
		end
		local part = gui.Adornee or gui.Parent
		if not part or not part:IsA("BasePart") then
			continue
		end
		local s, face = part.Size, gui.Face
		local w, h
		if face == Enum.NormalId.Front or face == Enum.NormalId.Back then
			w, h = s.X, s.Y
		elseif face == Enum.NormalId.Left or face == Enum.NormalId.Right then
			w, h = s.Z, s.Y
		else
			w, h = s.X, s.Z
		end
		local ratio = (w / h) / (gui.CanvasSize.X / gui.CanvasSize.Y)
		if ratio > 1.15 or ratio < 0.87 then
			table.insert(found, `{part.Name}({string.format("%.2f", ratio)})`)
		end
	end
	return found
end

-- Returns the names of the points that rest on nothing.
function SpawnCheck.Check(template: Model): { string }
	local parts: { BasePart } = {}
	for _, d in template:GetDescendants() do
		if d:IsA("BasePart") and d.Name ~= "Entrance" and d.Name ~= "Exit" then
			table.insert(parts, d)
		end
	end
	local floating: { string } = {}
	local spawns = template:FindFirstChild("Spawns")
	if not spawns then
		return floating
	end
	local itemHeight = Config.Pizza.PointHeight :: number
	for _, point in spawns:GetChildren() do
		if not point:IsA("Attachment") then
			continue
		end
		local position = point.WorldPosition
		local ok = true
		if string.match(point.Name, "^Item_") then
			if point:GetAttribute("Hidden") == true then
				local drop = (point:GetAttribute("CardDrop") :: number?) or 0
				local shift = (point:GetAttribute("CardShift") :: Vector3?) or Vector3.zero
				local card = (point.WorldCFrame * CFrame.new(shift.X, -drop, shift.Z)).Position
				ok = findSupport(parts, card, isNear)
			else
				ok = findSupport(parts, position - Vector3.new(0, itemHeight, 0), restsOn)
			end
		elseif string.match(point.Name, "^Prop_") or point.Name == "ExitDoor" or string.match(point.Name, "^Queue_") then
			ok = findSupport(parts, position, restsOn)
		end
		if not ok then
			table.insert(floating, point.Name)
		end
	end
	return floating
end

return SpawnCheck

