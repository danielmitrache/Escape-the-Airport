--!strict
-- Distinct resting points, shared by every viewer. Paths are allowed to cross.
local GhostRoam = {}
export type Route = { frame: CFrame, anchors: { Vector3 }, index: number, seed: number, height: number, minX: number, maxX: number, minZ: number, maxZ: number, segment: number?, start: Vector3?, finish: Vector3? }

function GhostRoam.Route(model: Model, base: CFrame): Route?
    local pad = model.Parent
    local slots = pad and pad.Parent
    local cell = slots and slots.Parent
    if not cell or not cell:IsA("Model") or not cell.PrimaryPart or not slots or slots.Name ~= "GhostSlots" then return nil end
    local sorted = {}
    for _, slot in slots:GetChildren() do
        if slot:IsA("BasePart") and string.match(slot.Name, "^Slot_%d+$") then table.insert(sorted, slot) end
    end
    table.sort(sorted, function(a, b) return (tonumber(string.match(a.Name, "%d+")) :: number) < (tonumber(string.match(b.Name, "%d+")) :: number) end)
    local anchors = {}
    local index = 1
    local frame = cell.PrimaryPart.CFrame
    local lowZ, highZ = math.huge, -math.huge
    for _, slot in sorted do
        local z = frame:PointToObjectSpace(slot.Position).Z
        lowZ, highZ = math.min(lowZ, z), math.max(highZ, z)
    end
    -- The collector is gone: extend the clear roaming area toward the front railing.
    -- At most 60% of the half-cell on each side: a ghost wider than that (The Tower's planes reach
    -- 15.7 in a 32-wide cell) still gets room to roam, and min never passes max, which made clamp
    -- throw and stopped every ghost in the cell from moving and animating.
    local clearance = math.max(2.2, (model:GetAttribute("FootprintRadius") :: number?) or 1.8) + 0.55
    local halfX, halfZ = cell.PrimaryPart.Size.X / 2, cell.PrimaryPart.Size.Z / 2
    local clearX, clearZ = math.min(clearance, halfX * 0.6), math.min(clearance, halfZ * 0.6)
    local minX, maxX = -halfX + clearX, halfX - clearX
    local minZ, maxZ = -halfZ + clearZ, halfZ - clearZ
    local front = math.max(-cell.PrimaryPart.Size.Z / 2 + 3, minZ)
    for i, slot in sorted do
        local p = frame:PointToObjectSpace(slot.Position)
        local z = if highZ > lowZ then front + (p.Z - lowZ) / (highZ - lowZ) * (highZ - front) else p.Z
        anchors[i] = Vector3.new(math.clamp(p.X, minX, maxX), p.Y, math.clamp(z, minZ, maxZ))
        if slot == pad then index = i end
    end
    if #anchors == 0 then return nil end
    local seed = 0
    for i = 1, #cell.Name do seed = (seed * 31 + string.byte(cell.Name, i)) % 1000000007 end
    return { frame = frame, anchors = anchors, index = index, seed = seed, height = frame:PointToObjectSpace(base.Position).Y,
        minX = minX, maxX = maxX, minZ = minZ, maxZ = maxZ }
end

local function point(route: Route, segment: number): Vector3
    local rng = Random.new((route.seed + segment * 7919) % 1000000007)
    local order = table.create(#route.anchors)
    for i = 1, #route.anchors do order[i] = i end
    for i = #order, 2, -1 do
        local j = rng:NextInteger(1, i)
        order[i], order[j] = order[j], order[i]
    end
    local anchor = route.anchors[order[route.index]]
    local center = Vector3.zero
    for _, p in route.anchors do center += p end
    center /= #route.anchors
    anchor = anchor:Lerp(center, 0.08)
    local jitter = Random.new((route.seed + segment * 104729 + route.index * 997) % 1000000007)
    return Vector3.new(math.clamp(anchor.X + jitter:NextNumber(-0.35, 0.35), route.minX, route.maxX), route.height,
        math.clamp(anchor.Z + jitter:NextNumber(-0.35, 0.35), route.minZ, route.maxZ))
end

function GhostRoam.Sample(route: Route, time: number): (CFrame, boolean)
    local clock = time + route.seed % 120
    local segment = math.floor(clock / 14)
    local progress = clock % 14
    if route.segment ~= segment then
        route.start = if route.segment == segment - 1 then route.finish else point(route, segment)
        route.finish = point(route, segment + 1)
        route.segment = segment
    end
    local start, finish = route.start :: Vector3, route.finish :: Vector3
    local alpha = math.clamp(progress / 10, 0, 1)
    local position = start:Lerp(finish, alpha * alpha * (3 - 2 * alpha))
    local direction = finish - start
    local pose = if direction.Magnitude > 0.01 then CFrame.lookAt(position, position + direction) else CFrame.new(position)
    return route.frame * pose, progress < 10 and direction.Magnitude > 0.2
end
return GhostRoam
