--!strict
-- Inside a locker in a Cleaner wing. The server hides the player (Hidden, facing the locker's door:
-- HiddenFacing) and anchors them in the locker's middle; a locker is one solid part, and from inside
-- a part nothing of it is drawn, so here a local inside is built around the camera: walls, a roof, a
-- floor and a door with slats at eye level to peek through. The camera stays put, looking out
-- through the slats, and a big LEAVE button sits in front (E on a keyboard) through Remotes/LeaveLocker.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local M = require(script.Parent:WaitForChild("MenuVisuals") :: ModuleScript) :: any

local LockerController = {}

local INSET = 0.12
local WALL = 0.1
local METAL = Color3.fromRGB(62, 68, 74)
local ACTION = "LeaveLocker"
local RENDER_STEP = "LockerView"

local player: Player
local leaveRemote: RemoteEvent
local inside: Model? = nil
local gui: ScreenGui? = nil
local hiddenPrompt: ProximityPrompt? = nil
local previousMouse: Enum.MouseBehavior? = nil

-- The locker the player stands in: the hiding spot whose box holds their root.
local function findLocker(root: BasePart): BasePart?
	local runs = workspace:FindFirstChild("Runs")
	if not runs then
		return nil
	end
	for _, folder in runs:GetDescendants() do
		if folder.Name == "HidingSpots" then
			for _, spot in folder:GetChildren() do
				if spot:IsA("BasePart") then
					local p = spot.CFrame:PointToObjectSpace(root.Position)
					local half = spot.Size / 2 + Vector3.new(0.5, 0.5, 0.5)
					if math.abs(p.X) <= half.X and math.abs(p.Y) <= half.Y and math.abs(p.Z) <= half.Z then
						return spot
					end
				end
			end
		end
	end
	return nil
end

local function slab(parent: Instance, size: Vector3, cframe: CFrame)
	local p = Instance.new("Part")
	p.Size, p.CFrame = size, cframe
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Material = Enum.Material.Metal
	p.Color = METAL
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.Parent = parent
end

-- The inside of the locker, in a frame that looks out of its door (-Z is the door).
local function buildInside(locker: BasePart, facing: Vector3, eyeY: number): Model
	local model = Instance.new("Model")
	model.Name = "LockerInside"
	local frame = CFrame.lookAt(locker.Position, locker.Position + facing)
	-- The locker's extent along the door's direction and across it.
	local function extent(direction: Vector3): number
		local d = locker.CFrame:VectorToObjectSpace(direction)
		return math.abs(d.X) * locker.Size.X + math.abs(d.Y) * locker.Size.Y + math.abs(d.Z) * locker.Size.Z
	end
	local depth = extent(frame.LookVector) / 2 - INSET
	local width = extent(frame.RightVector) / 2 - INSET
	local height = locker.Size.Y / 2 - INSET
	slab(model, Vector3.new(width * 2, height * 2, WALL), frame * CFrame.new(0, 0, depth))
	slab(model, Vector3.new(WALL, height * 2, depth * 2), frame * CFrame.new(-width, 0, 0))
	slab(model, Vector3.new(WALL, height * 2, depth * 2), frame * CFrame.new(width, 0, 0))
	slab(model, Vector3.new(width * 2, WALL, depth * 2), frame * CFrame.new(0, height, 0))
	slab(model, Vector3.new(width * 2, WALL, depth * 2), frame * CFrame.new(0, -height, 0))
	-- The door: solid above and below a band of slats around the eyes.
	local bandTop, bandBottom = eyeY + 0.55, eyeY - 0.45
	local door = frame * CFrame.new(0, 0, -depth)
	slab(model, Vector3.new(width * 2, height - bandTop, WALL), door * CFrame.new(0, (height + bandTop) / 2, 0))
	slab(model, Vector3.new(width * 2, bandBottom + height, WALL), door * CFrame.new(0, (bandBottom - height) / 2, 0))
	local slat, gap = 0.1, 0.1
	local y = bandBottom + slat / 2
	while y < bandTop do
		slab(model, Vector3.new(width * 2, slat, WALL), door * CFrame.new(0, y, 0) * CFrame.Angles(math.rad(-25), 0, 0))
		y += slat + gap
	end
	-- A little light, so the walls are seen and not just felt.
	local glow = Instance.new("Part")
	glow.Transparency, glow.Size = 1, Vector3.one
	glow.Anchored, glow.CanCollide, glow.CanQuery, glow.CanTouch = true, false, false, false
	glow.CFrame = frame * CFrame.new(0, height - 0.5, depth * 0.3)
	local light = Instance.new("PointLight")
	light.Color, light.Range, light.Brightness, light.Shadows = Color3.fromRGB(170, 190, 210), 6, 0.35, false
	light.Parent = glow
	glow.Parent = model
	model.Parent = workspace.CurrentCamera
	return model
end

local function leave()
	leaveRemote:FireServer()
end

local function exitView()
	RunService:UnbindFromRenderStep(RENDER_STEP)
	ContextActionService:UnbindAction(ACTION)
	if inside then
		inside:Destroy()
		inside = nil
	end
	if gui then
		gui:Destroy()
		gui = nil
	end
	if hiddenPrompt then
		hiddenPrompt.Enabled = true
		hiddenPrompt = nil
	end
	local camera = workspace.CurrentCamera
	camera.CameraType = Enum.CameraType.Custom
	if previousMouse then
		UserInputService.MouseBehavior = previousMouse
		previousMouse = nil
	end
end

local function enterView()
	exitView()
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not character or not root then
		return
	end
	-- The server moves the root into the locker in the same step it sets Hidden; let it land here.
	local locker: BasePart? = nil
	for _ = 1, 20 do
		locker = findLocker(root)
		if locker or player:GetAttribute("Hidden") ~= true then
			break
		end
		task.wait(0.05)
	end
	if not locker or player:GetAttribute("Hidden") ~= true then
		return
	end
	local facing = (player:GetAttribute("HiddenFacing") :: Vector3?) or root.CFrame.LookVector
	facing = Vector3.new(facing.X, 0, facing.Z)
	facing = if facing.Magnitude > 0.01 then facing.Unit else Vector3.new(0, 0, -1)
	local head = character:FindFirstChild("Head") :: BasePart?
	local eye = if head then head.Position.Y else root.Position.Y + 1.5
	local eyeY = math.clamp(eye - locker.Position.Y, -locker.Size.Y / 2 + 1, locker.Size.Y / 2 - 0.8)
	inside = buildInside(locker, facing, eyeY)
	-- Its own prompt is behind the camera now; the LEAVE button takes its place.
	local prompt = locker:FindFirstChildOfClass("ProximityPrompt")
	if prompt then
		prompt.Enabled = false
		hiddenPrompt = prompt
	end

	local camera = workspace.CurrentCamera
	camera.CameraType = Enum.CameraType.Scriptable
	local eyePosition = Vector3.new(locker.Position.X, locker.Position.Y + eyeY, locker.Position.Z)
	local started = os.clock()
	RunService:BindToRenderStep(RENDER_STEP, Enum.RenderPriority.Camera.Value + 1, function()
		-- Breathing, and a slow look from one slat to the next.
		local t = os.clock() - started
		local breath = Vector3.new(0, math.sin(t * 1.4) * 0.03, 0)
		local look = CFrame.Angles(math.rad(-4 + math.sin(t * 0.7) * 1.5), math.rad(math.sin(t * 0.35) * 6), 0)
		camera.CFrame = CFrame.lookAt(eyePosition + breath, eyePosition + facing) * look
		for _, part in character:GetDescendants() do
			if part:IsA("BasePart") then
				part.LocalTransparencyModifier = 1
			end
		end
	end)
	previousMouse = UserInputService.MouseBehavior
	UserInputService.MouseBehavior = Enum.MouseBehavior.Default

	local screen = Instance.new("ScreenGui")
	screen.Name = "LockerHUD"
	screen.IgnoreGuiInset = true
	screen.ResetOnSpawn = false
	screen.DisplayOrder = 30
	screen.Parent = player:WaitForChild("PlayerGui")
	gui = screen
	local touch = UserInputService.TouchEnabled
	local width, height = if touch then 220 else 260, if touch then 76 else 84
	local button = M.Action(screen, "Leave", if touch then "LEAVE" else "[E] LEAVE", M.Green, UDim2.fromOffset(width, height), UDim2.new(0.5, -width / 2, 1, -(height + (if touch then 150 else 70))), 34)
	;(button.Root :: GuiButton).Activated:Connect(leave)
	ContextActionService:BindAction(ACTION, function(_, state: Enum.UserInputState)
		if state == Enum.UserInputState.Begin then
			leave()
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.KeyCode.E, Enum.KeyCode.ButtonX)
end

function LockerController.Start()
	player = Players.LocalPlayer
	leaveRemote = (ReplicatedStorage:WaitForChild("Remotes") :: Folder):WaitForChild("LeaveLocker") :: RemoteEvent
	player:GetAttributeChangedSignal("Hidden"):Connect(function()
		if player:GetAttribute("Hidden") == true then
			task.spawn(enterView)
		else
			exitView()
		end
	end)
	player.CharacterRemoving:Connect(exitView)
end

return LockerController
