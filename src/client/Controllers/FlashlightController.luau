--!strict
-- Flashlight input, aiming and HUD. The server owns the battery and whether the light is on;
-- aiming and the low-battery dip are local, so other players see a steady beam from the head.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = (require(Shared:WaitForChild("Config") :: ModuleScript) :: any).Flashlight

local ACTION = "ToggleFlashlight"
local NORMAL_COLOR = Color3.fromRGB(245, 190, 70)
local LOW_COLOR = Color3.fromRGB(205, 60, 50)

local FlashlightController = {}

local player: Player
local nextDip = 0
local rng = Random.new()

local function getBattery(): number
	return (player:GetAttribute("FlashlightBattery") :: number?) or 0
end

local function updateLight()
	local character = player.Character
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

function FlashlightController.Start()
	player = Players.LocalPlayer
	local remote = (ReplicatedStorage:WaitForChild("Remotes") :: Folder):WaitForChild("ToggleFlashlight") :: RemoteEvent

	local gui = (player:WaitForChild("PlayerGui") :: PlayerGui):WaitForChild("FlashlightHUD")
	local fill = gui:WaitForChild("Bar"):WaitForChild("Fill") :: Frame
	local label = gui:WaitForChild("Label") :: TextLabel
	if not UserInputService.KeyboardEnabled then
		label.Text = "FLASHLIGHT"
	end

	local function refreshHud()
		local battery = getBattery()
		fill.Size = UDim2.fromScale(battery / Config.MaxBattery, 1)
		fill.BackgroundColor3 = if battery < Config.LowBattery then LOW_COLOR else NORMAL_COLOR
	end
	player:GetAttributeChangedSignal("FlashlightBattery"):Connect(refreshHud)
	refreshHud()

	ContextActionService:BindAction(ACTION, function(_, state: Enum.UserInputState)
		if state == Enum.UserInputState.Begin then
			remote:FireServer()
		end
		return Enum.ContextActionResult.Sink
	end, true, Enum.KeyCode.F)
	ContextActionService:SetTitle(ACTION, "Light")

	RunService.RenderStepped:Connect(updateLight)
end

return FlashlightController
