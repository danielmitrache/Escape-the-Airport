--!strict
-- The doors between rooms, as seen here. The server lets players through and sets the Door model's
-- Open attribute (RoomService); this swings the door's two leaves open into the next room, with a
-- small overshoot, and closes them again when the server shuts the door behind the group.
-- A door is one wide Panel with its details on it (seam, windows, plates): here the panel is hidden
-- and two local half-panels stand in for it, each with the details on its side.

local TweenService = game:GetService("TweenService")

local OPEN_DEGREES = 92
local OPEN_SECONDS = 0.55
local CLOSE_SECONDS = 0.35

local DoorController = {}

type Leaf = { Hinge: CFrame, Sign: number, Parts: { { Part: BasePart, Rest: CFrame } } }
type Door = { Leaves: { Leaf }, Angle: NumberValue, Panel: BasePart }

local doors: { [Model]: Door } = {}

local function setAngle(door: Door, degrees: number)
	for _, leaf in door.Leaves do
		local turn = leaf.Hinge * CFrame.Angles(0, math.rad(degrees) * leaf.Sign, 0) * leaf.Hinge:Inverse()
		for _, entry in leaf.Parts do
			entry.Part.CFrame = turn * entry.Rest
		end
	end
end

local function build(model: Model): Door?
	local panel = model.PrimaryPart
	if not panel then
		return nil
	end
	local room = model.Parent
	local exit = room and room:FindFirstChild("Exit")
	-- Leaves swing away from the room the door is opened from, into the next one.
	local into = if exit and exit:IsA("BasePart") then exit.CFrame.LookVector else panel.CFrame.LookVector
	local half = panel.Size.X / 2
	local leaves: { Leaf } = {}
	for _, side in { -1, 1 } do
		local leafPart = panel:Clone()
		leafPart:ClearAllChildren()
		leafPart.Name = "Leaf"
		leafPart.Size = Vector3.new(half, panel.Size.Y, panel.Size.Z)
		leafPart.CFrame = panel.CFrame * CFrame.new(side * half / 2, 0, 0)
		leafPart.CanCollide, leafPart.CanQuery, leafPart.CanTouch = false, false, false
		leafPart.Parent = model
		local hinge = panel.CFrame * CFrame.new(side * half, 0, 0)
		-- Whichever way turns this leaf's middle towards the next room.
		local test = hinge * CFrame.Angles(0, math.rad(90), 0) * hinge:Inverse() * leafPart.CFrame
		local sign = if (test.Position - leafPart.Position):Dot(into) > 0 then 1 else -1
		table.insert(leaves, { Hinge = hinge, Sign = sign, Parts = { { Part = leafPart, Rest = leafPart.CFrame } } })
	end
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") and part ~= panel and part.Name ~= "Leaf" then
			local x = panel.CFrame:PointToObjectSpace(part.Position).X
			if math.abs(x) < 0.2 then
				-- The seam between the leaves goes with the left one.
				x = -1
			end
			local leaf = leaves[if x < 0 then 1 else 2]
			table.insert(leaf.Parts, { Part = part, Rest = part.CFrame })
		end
	end
	panel.LocalTransparencyModifier = 1
	local angle = Instance.new("NumberValue")
	local door: Door = { Leaves = leaves, Angle = angle, Panel = panel }
	angle.Changed:Connect(function(value: number)
		setAngle(door, value)
	end)
	return door
end

local function watch(model: Model)
	if doors[model] then
		return
	end
	-- The parts arrive with the model, but let them all be there.
	task.defer(function()
		if not model.Parent or doors[model] then
			return
		end
		local door = build(model)
		if not door then
			return
		end
		doors[model] = door
		local function refresh(animate: boolean)
			local open = model:GetAttribute("Open") == true
			local target = if open then OPEN_DEGREES else 0
			if not animate then
				door.Angle.Value = target
				return
			end
			-- A quick swing that overshoots a little and settles.
			local info = if open
				then TweenInfo.new(OPEN_SECONDS, Enum.EasingStyle.Back, Enum.EasingDirection.Out, 0, false, 0)
				else TweenInfo.new(CLOSE_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			TweenService:Create(door.Angle, info, { Value = target }):Play()
		end
		refresh(false)
		model:GetAttributeChangedSignal("Open"):Connect(function()
			refresh(true)
		end)
		model.Destroying:Connect(function()
			door.Angle:Destroy()
			doors[model] = nil
		end)
	end)
end

local function isDoor(instance: Instance): boolean
	return instance:IsA("Model") and instance.Name == "Door"
end

function DoorController.Start()
	local runs = workspace:WaitForChild("Runs")
	for _, instance in runs:GetDescendants() do
		if isDoor(instance) then
			watch(instance :: Model)
		end
	end
	runs.DescendantAdded:Connect(function(instance: Instance)
		if isDoor(instance) then
			watch(instance :: Model)
		end
	end)
end

return DoorController
