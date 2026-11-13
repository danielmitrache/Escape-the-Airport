--!strict
-- Flashlight input and aiming (the bar is RunHudController's). The server owns the battery and whether the light is on;
-- aiming and the low-battery dip are local, so other players see a steady beam from the head.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = (require(Shared:WaitForChild("Config") :: ModuleScript) :: any).Flashlight
local FeedbackConfig = (require(Shared:WaitForChild("Config") :: ModuleScript) :: any).Feedback
local RunUtil = require(Shared:WaitForChild("RunUtil") :: ModuleScript) :: any
local Feedback = require(script.Parent:WaitForChild("FeedbackController") :: ModuleScript) :: any
local TouchButtons = require(script.Parent:WaitForChild("TouchButtons") :: ModuleScript) :: any

local ACTION = "ToggleFlashlight"

local FlashlightController = {}
-- Set in Start.
FlashlightController.Toggle = nil :: (() -> ())?

local player: Player
local lastClick = 0
local nextDip = 0
local rng = Random.new()

local function getBattery(): number
	return (player:GetAttribute("FlashlightBattery") :: number?) or 0
end

local function updateLight()
	local character = player.Character
	-- The torch in the character's hand is for other players; first person draws its own
	-- (ToolbeltController, Viewmodels/Flashlight).
	local inHand = character and character:FindFirstChild("HandFlashlight")
	if inHand then
		for _, part in inHand:GetDescendants() do
			if part:IsA("BasePart") then
				part.LocalTransparencyModifier = 1
			end
		end
	end
	local head = character and character:FindFirstChild("Head")
	local mount = head and head:FindFirstChild("FlashlightMount") :: Attachment?
	local light = mount and mount:FindFirstChild("Flashlight") :: SpotLight?
	if not mount or not light or not light.Enabled then
		return
	end

	local camera = workspace.CurrentCamera
	mount.WorldCFrame = CFrame.lookAlong(mount.WorldPosition, camera.CFrame.LookVector)

	if getBattery() >= Config.LowBattery then
		light.Brightness = Config.Brightness
	elseif os.clock() >= nextDip then
		nextDip = os.clock() + Config.LowFlickerStep
		light.Brightness = Config.Brightness * rng:NextNumber(Config.LowFlickerMin, 1)
	end
end

-- Everyone holding a lit torch (the server puts it in their right hand) raises that arm to point it:
-- laid over whatever the Animator set this frame, as R15 AnimationConstraints want (Transform, in
-- PreSimulation). Players' FlashlightOn attributes replicate, so this works for every character.
local ARM_RAISE = CFrame.Angles(math.rad(80), 0, 0)
local function raiseArms()
	for _, other in Players:GetPlayers() do
		if other:GetAttribute("FlashlightOn") == true then
			local character = other.Character
			local arm = character and character:FindFirstChild("RightUpperArm")
			local shoulder = arm and arm:FindFirstChild("RightShoulder")
			if shoulder and (shoulder:IsA("AnimationConstraint") or shoulder:IsA("Motor6D")) and character:FindFirstChild("HandFlashlight") then
				local joint = shoulder :: any
				joint.Transform = ARM_RAISE * joint.Transform
			end
		end
	end
end

function FlashlightController.Start()
	player = Players.LocalPlayer
	local remote = (ReplicatedStorage:WaitForChild("Remotes") :: Folder):WaitForChild("ToggleFlashlight") :: RemoteEvent

	local function toggle()
		remote:FireServer()
		-- The click plays here, on the key press, not when the server's answer comes back: that
		-- round trip is late enough to hear. Same limits as the server (in a run, its cooldown).
		local now = os.clock()
		if RunUtil.GetMyRunId() ~= nil and now - lastClick >= Config.ToggleCooldown then
			lastClick = now
			local on = player:GetAttribute("FlashlightOn") ~= true
			Feedback.PlaySound(FeedbackConfig.FlashlightSoundId, FeedbackConfig.FlashlightVolume, if on then 1.1 else 0.9)
		end
	end
	-- The toolbelt's USE goes through here too, so it clicks the same (ToolbeltController).
	FlashlightController.Toggle = toggle
	ContextActionService:BindAction(ACTION, function(_, state: Enum.UserInputState)
		if state == Enum.UserInputState.Begin then
			toggle()
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.KeyCode.F)
	local lightButton = TouchButtons.Add("Light", 1, toggle)
	local function refreshButton()
		TouchButtons.SetEnabled(lightButton, getBattery() > 0)
	end
	player:GetAttributeChangedSignal("FlashlightBattery"):Connect(refreshButton)
	refreshButton()

	RunService.RenderStepped:Connect(updateLight)
	RunService.PreSimulation:Connect(raiseArms)
end

return FlashlightController
