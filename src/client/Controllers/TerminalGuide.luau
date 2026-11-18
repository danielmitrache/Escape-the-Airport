--!strict
-- Floor chevrons from the player to a terminal they can use, shown after they try a locked one
-- (Feedback "TerminalGuide" from the server). Purely visual: entry stays server-authoritative.
-- The path comes from Pathfinding in the background and is drawn every frame from the player's feet.
local Players = game:GetService("Players")
local PathfindingService = game:GetService("PathfindingService")
local RunService = game:GetService("RunService")
local Config = (require(game.ReplicatedStorage.Shared.Config) :: any).Terminals.Guide

local CHEVRON_ARM = 2.2
local CHEVRON_ANGLE = math.rad(48)
local FLOOR_LIFT = 0.08
local STOP_SHORT = 2.5
local OFF_PATH = 6

local Guide = {}
local player = Players.LocalPlayer
local folder: Folder? = nil
local chevrons: { Model } = {}
local shown = 0
local target: Vector3? = nil
local color = Color3.new(1, 1, 1)
local expires = 0
local version = 0
local cachedPath: { Vector3 }? = nil
local pathDirty = true

local function getFolder(): Folder
	if not folder then
		local f = Instance.new("Folder")
		f.Name = "TerminalGuideArrows"
		f.Parent = workspace
		folder = f
	end
	return folder :: Folder
end

local function getChevron(i: number): Model
	local chevron = chevrons[i]
	if chevron then return chevron end
	chevron = Instance.new("Model")
	chevron.Name = "Chevron"
	local function newPart(name: string, size: Vector3): Part
		local part = Instance.new("Part")
		part.Name, part.Size = name, size
		part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = true, false, false, false, false
		part.Material = Enum.Material.Neon
		part.Parent = chevron
		return part
	end
	local tip = newPart("Tip", Vector3.new(0.2, 0.2, 0.2))
	tip.Transparency = 1
	chevron.PrimaryPart = tip
	for _, side in { -1, 1 } do
		local arm = newPart("Arm", Vector3.new(0.5, 0.1, CHEVRON_ARM))
		arm.CFrame = CFrame.Angles(0, side * CHEVRON_ANGLE, 0) * CFrame.new(0, 0, CHEVRON_ARM / 2)
	end
	chevron.Parent = getFolder()
	chevrons[i] = chevron
	return chevron
end

local function hideFrom(first: number)
	for i = first, #chevrons do
		chevrons[i]:PivotTo(CFrame.new(0, -1000, 0))
	end
	shown = math.min(shown, first - 1)
end

local function floorAt(position: Vector3): Vector3?
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local exclude: { Instance } = { getFolder() }
	if player.Character then table.insert(exclude, player.Character) end
	params.FilterDescendantsInstances = exclude
	local hit = workspace:Raycast(position + Vector3.new(0, 3, 0), Vector3.new(0, -12, 0), params)
	return hit and hit.Position + hit.Normal * FLOOR_LIFT
end

local function computePath(from: Vector3, to: Vector3): { Vector3 }
	local path = PathfindingService:CreatePath({ AgentRadius = 1.5, AgentHeight = 5, AgentCanJump = true, WaypointSpacing = 2 })
	local ok = pcall(function() path:ComputeAsync(from, to) end)
	if ok and path.Status == Enum.PathStatus.Success then
		local points = {}
		for _, waypoint in path:GetWaypoints() do table.insert(points, waypoint.Position) end
		if #points >= 2 then return points end
	end
	return { from, to }
end

-- The cached path from the player's feet on: nil when they have wandered off it.
local function trailFrom(points: { Vector3 }, feet: Vector3): { Vector3 }?
	local best, bestIndex = math.huge, #points
	for i = 2, #points do
		local a, b = points[i - 1], points[i]
		local ab = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
		local ap = Vector3.new(feet.X - a.X, 0, feet.Z - a.Z)
		local t = if ab.Magnitude > 0.01 then math.clamp(ap:Dot(ab) / ab:Dot(ab), 0, 1) else 0
		local distance = (ap - ab * t).Magnitude
		if distance < best then best, bestIndex = distance, i end
	end
	if best > OFF_PATH then return nil end
	local trail = { feet }
	for i = bestIndex, #points do table.insert(trail, points[i]) end
	return trail
end

local function draw(points: { Vector3 })
	local total, lengths = 0, {}
	for i = 2, #points do
		lengths[i] = (points[i] - points[i - 1]).Magnitude
		total += lengths[i]
	end
	local count, distance, walked, segment = 0, Config.Start, 0, 2
	while distance < total - STOP_SHORT and count < Config.MaxArrows and segment <= #points do
		local length = lengths[segment]
		if walked + length >= distance and length > 0 then
			local a, b = points[segment - 1], points[segment]
			local direction = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
			local floor = floorAt(a:Lerp(b, (distance - walked) / length))
			if floor and direction.Magnitude > 0.01 then
				count += 1
				getChevron(count):PivotTo(CFrame.lookAt(floor, floor + direction.Unit))
			end
			distance += Config.Spacing
		else
			walked += length
			segment += 1
		end
	end
	hideFrom(count + 1)
	shown = count
end

local function rootPart(): BasePart?
	return player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

function Guide.Hide()
	target, cachedPath = nil, nil
	version += 1
	hideFrom(1)
end

function Guide.Show(position: Vector3, arrowColor: Color3)
	target, color, expires = position, arrowColor, os.clock() + Config.Seconds
	cachedPath, pathDirty = nil, true
	version += 1
	for _, chevron in chevrons do
		for _, part in chevron:GetChildren() do (part :: BasePart).Color = color end
	end
	local mine = version
	task.spawn(function()
		local last = -math.huge
		while version == mine and target do
			local root = rootPart()
			if root and (pathDirty or os.clock() - last >= Config.PathInterval) then
				pathDirty, last = false, os.clock()
				local points = computePath(root.Position - Vector3.new(0, 2.5, 0), target)
				if version == mine then cachedPath = points end
			end
			task.wait(0.05)
		end
	end)
end

RunService.RenderStepped:Connect(function()
	if not target then return end
	local root = rootPart()
	local done = root == nil or os.clock() > expires or player:GetAttribute("RunId") ~= nil
		or player:GetAttribute("BoardingTerminal") ~= nil
		or (root and Vector3.new(root.Position.X - target.X, 0, root.Position.Z - target.Z).Magnitude <= Config.ArriveDistance)
	if done then Guide.Hide() return end
	if not cachedPath or not root then return end
	local trail = trailFrom(cachedPath, root.Position - Vector3.new(0, 2.5, 0))
	if not trail then pathDirty = true return end
	draw(trail)
	local t = os.clock()
	for i = 1, shown do
		local wave = (math.sin(i * 0.7 - t * 6) + 1) / 2
		for _, part in chevrons[i]:GetChildren() do
			if part.Name == "Arm" then
				(part :: BasePart).Color = color;
				(part :: BasePart).Transparency = 0.1 + wave * 0.65
			end
		end
	end
end)

return Guide
