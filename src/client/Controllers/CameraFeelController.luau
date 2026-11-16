--!strict
-- First person in a run: a small dot in place of the mouse cursor, and a camera that moves a little
-- with the body (a bob with each step, a lean into strafes, a dip on landing, slow breathing when
-- still). All of it small and a little uneven, so it reads as a body and not as a boat or a
-- metronome (Config.CameraFeel). Visual only.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Config = (require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config") :: ModuleScript) :: any).CameraFeel
local MenuMouseController = require(script.Parent:WaitForChild("MenuMouseController") :: ModuleScript) :: any

local RENDER_STEP = "CameraFeel"
local RENDER_STEP_UNDO = "CameraFeelUndo"

local CameraFeelController = {}

local function makeDot(playerGui: PlayerGui): ScreenGui
	local screen = Instance.new("ScreenGui")
	screen.Name = "CrosshairHUD"
	screen.IgnoreGuiInset = true
	screen.ResetOnSpawn = false
	screen.DisplayOrder = 5
	screen.Enabled = false
	local dot = Instance.new("Frame")
	dot.Name = "Dot"
	dot.AnchorPoint = Vector2.new(0.5, 0.5)
	dot.Position = UDim2.fromScale(0.5, 0.5)
	dot.Size = UDim2.fromOffset(4, 4)
	dot.BackgroundColor3 = Color3.new(1, 1, 1)
	dot.BackgroundTransparency = 0.25
	dot.BorderSizePixel = 0
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = dot
	-- A thin dark ring so it stays visible on white walls.
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.new(0, 0, 0)
	stroke.Transparency = 0.6
	stroke.Thickness = 1
	stroke.Parent = dot
	dot.Parent = screen
	screen.Parent = playerGui
	return screen
end

-- Exponential smoothing that does not depend on the frame rate.
local function approach(current: number, target: number, rate: number, deltaTime: number): number
	return current + (target - current) * (1 - math.exp(-rate * deltaTime))
end

function CameraFeelController.Start()
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui") :: PlayerGui
	local crosshair = makeDot(playerGui)

	local touchFactor = if UserInputService.TouchEnabled then Config.TouchFactor else 1
	local phase = 0
	local walked = 0 -- steps taken, not wrapped; drives the noise so no two steps are the same
	local walk = 0 -- 0 still, 1 at full walking speed; eased
	local lean = 0
	local dip, dipVelocity = 0, 0
	local wasGrounded = true
	local lastFallSpeed = 0
	local wasActive = false

	-- Like the Malaise sway: the camera scripts build on the last CFrame, so this comes off before
	-- they run. It runs before MalaiseUndoSway (Camera - 1) and is applied after MalaiseEffects
	-- (Camera + 1), so the two unwind in the right order.
	local applied = CFrame.identity
	RunService:BindToRenderStep(RENDER_STEP_UNDO, Enum.RenderPriority.Camera.Value - 2, function()
		if applied ~= CFrame.identity then
			local camera = workspace.CurrentCamera
			camera.CFrame *= applied:Inverse()
			applied = CFrame.identity
		end
	end)

	RunService:BindToRenderStep(RENDER_STEP, Enum.RenderPriority.Camera.Value + 3, function(deltaTime: number)
		local camera = workspace.CurrentCamera
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local active = player:GetAttribute("RunId") ~= nil
			and camera.CameraType == Enum.CameraType.Custom
			and humanoid ~= nil and root ~= nil and humanoid.Health > 0
		local menuOpen = MenuMouseController.IsMenuOpen()

		-- The dot replaces the cursor only while the mouse is held in the middle.
		crosshair.Enabled = active and not menuOpen
		if active then
			UserInputService.MouseIconEnabled = menuOpen
		elseif wasActive then
			-- Out of the run, or a scripted camera (locker, cinematic): the cursor comes back.
			UserInputService.MouseIconEnabled = true
		end
		wasActive = active
		if not active or humanoid == nil or root == nil then
			walk, lean, dip, dipVelocity = 0, 0, 0, 0
			return
		end

		local velocity = root.AssemblyLinearVelocity
		local flat = Vector3.new(velocity.X, 0, velocity.Z)
		local grounded = humanoid.FloorMaterial ~= Enum.Material.Air
		local speed = flat.Magnitude
		local reference = math.max(humanoid.WalkSpeed, 1)
		local irregular = Config.Irregularity
		local now = os.clock()

		-- Steps: the phase moves with distance walked, so slower walking means slower steps. The
		-- rhythm and the size of each step wander a little (math.noise: about -0.5..0.5, smooth).
		walk = approach(walk, if grounded then math.clamp(speed / reference, 0, 1) else 0, 8, deltaTime)
		local stepsThisFrame = speed * deltaTime / Config.StrideStuds
		walked += stepsThisFrame
		local rhythm = 1 + irregular * 0.35 * math.noise(now * 0.6, 11.3)
		phase = (phase + stepsThisFrame * math.pi * rhythm) % (math.pi * 2)

		-- Lean a little into a strafe (sideways speed relative to where the camera looks).
		local side = camera.CFrame.RightVector:Dot(flat) / reference
		lean = approach(lean, math.clamp(side, -1, 1), 6, deltaTime)

		-- Landing: a dip that springs back.
		if grounded and not wasGrounded then
			local hit = math.min(lastFallSpeed * Config.LandDipPerSpeed, Config.LandDipMax)
			dipVelocity -= hit * 12
		end
		wasGrounded = grounded
		lastFallSpeed = math.max(0, -velocity.Y)
		local stiffness, damping = 90, 14
		dipVelocity += (-stiffness * dip - damping * dipVelocity) * deltaTime
		dip += dipVelocity * deltaTime
		dip = math.clamp(dip, -Config.LandDipMax, Config.LandDipMax)

		-- One up-down per step, one side-to-side per two steps; each step a bit bigger or smaller.
		local bobAmount = walk * touchFactor
		local stepSize = 1 + irregular * 1.2 * math.noise(walked * 0.8, 23.7)
		local swaySize = 1 + irregular * 1.2 * math.noise(walked * 0.5, 41.9)
		local up = math.abs(math.sin(phase)) * 2 - 1
		local height = up * Config.BobHeight * bobAmount * stepSize + dip * touchFactor
		local pitch = up * math.rad(Config.BobPitch) * bobAmount * stepSize
		local roll = math.sin(phase) * math.rad(Config.BobRoll) * bobAmount * swaySize
			- lean * math.rad(Config.StrafeRoll) * touchFactor
		-- Breathing is not a pure sine either; and the head drifts a hair, walking or still.
		local breathWave = math.sin(now * 1.5) * 0.7 + math.noise(now * 0.4, 57.1) * 0.6
		local breath = breathWave * math.rad(Config.IdleBreathPitch) * (1 - walk * 0.7) * touchFactor
		local drift = math.rad(0.25) * irregular * touchFactor
		local driftPitch = math.noise(now * 0.21, 73.5) * drift
		local driftYaw = math.noise(now * 0.17, 89.2) * drift

		applied = CFrame.new(0, height, 0) * CFrame.Angles(pitch * 0.5 + breath + driftPitch + dip * 0.04, driftYaw, roll)
		camera.CFrame *= applied
	end)
end

return CameraFeelController
