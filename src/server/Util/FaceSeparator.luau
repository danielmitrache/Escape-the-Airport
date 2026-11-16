--!strict
-- Two blocks whose faces lie in the same plane, facing the same way (a mark on a floor, a trim flush
-- with a wall, a sleeve flush with an arm), flicker against each other: z-fighting. Separate spaces
-- such faces at least `gap` apart, keeping their layering: of faces that touch, the one that was
-- further out stays further out (a rug stays over the floor joint it covers, the joint stays over
-- the floor), and faces are only ever pushed out, by as little as needed.
--   "Face" (anchored, static models: the hangar): only that face moves; the part is resized and
--          shifted so its other faces stay where they were.
--   "Grow" (jointed models: ghosts): the part grows evenly on that axis, so its centre (and every
--          joint on it) stays put.
-- Only blocks turned by right angles to each other can share a plane; other shapes are left alone.

local FaceSeparator = {}

local AXES = { "X", "Y", "Z" }

type Face = {
	Part: Part,
	Axis: string, -- the part's own axis the face is on
	Sign: number, -- +1 the positive face on it, -1 the negative one
	Area: number,
	Neighbours: { Face },
	At: number, -- how far out the face is, along the group's world normal
	NewAt: number,
	Done: boolean,
}

local function component(v: Vector3, axis: string): number
	return if axis == "X" then v.X elseif axis == "Y" then v.Y else v.Z
end

local function along(axis: string, amount: number): Vector3
	return Vector3.new(if axis == "X" then amount else 0, if axis == "Y" then amount else 0, if axis == "Z" then amount else 0)
end

local function worldBox(part: Part): (Vector3, Vector3)
	local cf, s = part.CFrame, part.Size
	local half = Vector3.new(
		math.abs(cf.RightVector.X) * s.X + math.abs(cf.UpVector.X) * s.Y + math.abs(cf.LookVector.X) * s.Z,
		math.abs(cf.RightVector.Y) * s.X + math.abs(cf.UpVector.Y) * s.Y + math.abs(cf.LookVector.Y) * s.Z,
		math.abs(cf.RightVector.Z) * s.X + math.abs(cf.UpVector.Z) * s.Y + math.abs(cf.LookVector.Z) * s.Z
	) / 2
	return part.Position - half, part.Position + half
end

-- Where a face is, along a world direction.
local function measure(face: Face, normal: Vector3): number
	local point = face.Part.CFrame:PointToWorldSpace(along(face.Axis, face.Sign * component(face.Part.Size, face.Axis) / 2))
	return point:Dot(normal)
end

-- Returns how many faces were moved.
function FaceSeparator.Separate(model: Instance, mode: "Face" | "Grow", epsilon: number, gap: number, includePart: ((Part) -> boolean)?): number
	type Box = { Part: Part, Min: Vector3, Max: Vector3 }
	local boxes: { Box } = {}
	for _, node in model:GetDescendants() do
		if node:IsA("Part") and node.Shape == Enum.PartType.Block and node.Transparency < 0.98
			and (not includePart or includePart(node))
			and not node:FindFirstChildOfClass("SpecialMesh") then
			local lo, hi = worldBox(node)
			table.insert(boxes, { Part = node, Min = lo, Max = hi })
		end
	end
	table.sort(boxes, function(a, b)
		return a.Min.X < b.Min.X
	end)

	local faces: { [Part]: { [string]: Face } } = {}
	local function faceOf(part: Part, axis: string, sign: number): Face
		faces[part] = faces[part] or {}
		local key = axis .. sign
		local face = faces[part][key]
		if not face then
			local size = part.Size
			local area = (size.X * size.Y * size.Z) / math.max(component(size, axis), 0.001)
			face = { Part = part, Axis = axis, Sign = sign, Area = area, Neighbours = {}, At = 0, NewAt = 0, Done = false }
			faces[part][key] = face
		end
		return face
	end

	-- Every two faces that share a plane, face the same way and overlap are linked.
	for i = 1, #boxes do
		local boxA = boxes[i]
		for j = i + 1, #boxes do
			local boxB = boxes[j]
			if boxB.Min.X > boxA.Max.X + epsilon then
				break
			end
			if boxB.Min.Y <= boxA.Max.Y + epsilon and boxB.Max.Y >= boxA.Min.Y - epsilon
				and boxB.Min.Z <= boxA.Max.Z + epsilon and boxB.Max.Z >= boxA.Min.Z - epsilon then
				local a, b = boxA.Part, boxB.Part
				local rel = a.CFrame.Rotation:Inverse() * b.CFrame.Rotation
				local bAxes = { rel.RightVector, rel.UpVector, -rel.LookVector }
				local aligned = true
				for _, v in bAxes do
					if math.max(math.abs(v.X), math.abs(v.Y), math.abs(v.Z)) < 0.9999 then
						aligned = false
						break
					end
				end
				if aligned then
					local center = a.CFrame:PointToObjectSpace(b.Position)
					local bSize = rel:VectorToWorldSpace(b.Size)
					bSize = Vector3.new(math.abs(bSize.X), math.abs(bSize.Y), math.abs(bSize.Z))
					local aMin, aMax, bMin, bMax = -a.Size / 2, a.Size / 2, center - bSize / 2, center + bSize / 2
					for k, axis in AXES do
						-- Overlapping by more than a speck (two floor joints crossing barely flicker).
						local area = 1
						for k2, other in AXES do
							if k2 ~= k then
								area *= math.max(0, math.min(component(aMax, other), component(bMax, other)) - math.max(component(aMin, other), component(bMin, other)))
							end
						end
						local overlapping = area > 0.02
						if overlapping then
							-- b's own axis along this one of a's, and whether it points the same way.
							local bAxis, flip = axis, 1
							for n, v in bAxes do
								local c = component(v, axis)
								if math.abs(c) > 0.999 then
									bAxis, flip = AXES[n], if c > 0 then 1 else -1
								end
							end
							for _, sign in { 1, -1 } do
								local aAt = component(if sign > 0 then aMax else aMin, axis)
								local bAt = component(if sign > 0 then bMax else bMin, axis)
								if math.abs(aAt - bAt) < epsilon then
									local faceA = faceOf(a, axis, sign)
									local faceB = faceOf(b, bAxis, sign * flip)
									table.insert(faceA.Neighbours, faceB)
									table.insert(faceB.Neighbours, faceA)
								end
							end
						end
					end
				end
			end
		end
	end

	-- Each group of linked faces, innermost first (the larger first on a tie): every face goes at
	-- least gap past each neighbour already placed.
	local moved = 0
	for _, byKey in faces do
		for _, start in byKey do
			if not start.Done then
				local group: { Face } = {}
				local stack = { start }
				local seen: { [Face]: boolean } = { [start] = true }
				while #stack > 0 do
					local face = table.remove(stack) :: Face
					table.insert(group, face)
					for _, other in face.Neighbours do
						if not seen[other] then
							seen[other] = true
							table.insert(stack, other)
						end
					end
				end
				local normal = start.Part.CFrame:VectorToWorldSpace(along(start.Axis, start.Sign))
				for _, face in group do
					face.At = measure(face, normal)
					face.NewAt = face.At
				end
				table.sort(group, function(x, y)
					if math.abs(x.At - y.At) > 0.005 then
						return x.At < y.At
					end
					return x.Area > y.Area
				end)
				for _, face in group do
					local target = face.At
					for _, other in face.Neighbours do
						if other.Done then
							target = math.max(target, other.NewAt + gap)
						end
					end
					face.NewAt = target
					face.Done = true
				end
				for _, face in group do
					local push = face.NewAt - face.At
					if push > 0.0005 then
						moved += 1
						if mode == "Face" then
							face.Part.Size += along(face.Axis, push)
							face.Part.CFrame *= CFrame.new(along(face.Axis, face.Sign * push / 2))
						else
							face.Part.Size += along(face.Axis, push * 2)
						end
					end
				end
			end
		end
	end
	return moved
end

return FaceSeparator
