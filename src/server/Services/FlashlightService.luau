--!strict
-- The flashlight: battery and on/off state are server-owned attributes on the Player.
-- The client only asks to toggle it; aiming and the HUD are its own business. It works only in a
-- run, and every run starts with a full battery.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = (require(Shared:WaitForChild("Config") :: ModuleScript) :: any).Flashlight
local RunService = require(script.Parent:WaitForChild("RunService") :: ModuleScript) :: any
local ShopService = require(script.Parent:WaitForChild("ShopService") :: ModuleScript) :: any
local Perks = require(Shared:WaitForChild("Perks") :: ModuleScript) :: any
local PerkEvents = require(script.Parent.Parent:WaitForChild("Util"):WaitForChild("PerkEvents") :: ModuleScript) :: any

-- The BIG FLASHLIGHT (locker): a longer beam (a SpotLight reaches 60 at most) and a little wider.
local function shapeBeam(player: Player, light: SpotLight)
	local reach = Perks.Get(player, "FlashlightRange")
	light.Range = math.min(60, Config.Range * reach)
	light.Angle = math.min(90, Config.Angle * (1 + (reach - 1) / 2))
end

local FlashlightService = {}

local lights: { [Player]: SpotLight } = {}
local lastToggle: { [Player]: number } = {}

local function setOn(player: Player, on: boolean)
	player:SetAttribute("FlashlightOn", on)
	local light = lights[player]
	if light then
		light.Enabled = on
	end
end

local function attachLight(player: Player, character: Model)
	local head = character:WaitForChild("Head") :: BasePart
	local mount = Instance.new("Attachment")
	mount.Name = "FlashlightMount"
	mount.Position = Vector3.new(0, 0, -0.7)
	mount.Parent = head

	local light = Instance.new("SpotLight")
	light.Name = "Flashlight"
	light.Face = Enum.NormalId.Front
	shapeBeam(player, light)
	light.Brightness = Config.Brightness
	light.Color = Config.Color
	light.Shadows = true
	light.Enabled = player:GetAttribute("FlashlightOn") == true
	light.Parent = mount
	lights[player] = light
end

local function onPlayerAdded(player: Player)
	player:SetAttribute("FlashlightBattery", Config.MaxBattery)
	player:SetAttribute("FlashlightOn", false)
	player.CharacterAdded:Connect(function(character: Model)
		attachLight(player, character)
	end)
	if player.Character then
		attachLight(player, player.Character)
	end
end

local function onToggleRequest(player: Player)
	local now = os.clock()
	if now - (lastToggle[player] or 0) < Config.ToggleCooldown then
		return
	end
	lastToggle[player] = now

	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 or not RunService.GetRun(player) then
		return
	end
	local on = player:GetAttribute("FlashlightOn") == true
	if not on and ((player:GetAttribute("FlashlightBattery") :: number) <= 0 or player:GetAttribute("Hidden") == true) then
		return
	end
	setOn(player, not on)
end

function FlashlightService.TurnOff(player: Player)
	setOn(player, false)
end

local function drain(seconds: number)
	for _, player in Players:GetPlayers() do
		if player:GetAttribute("FlashlightOn") == true then
			local battery = player:GetAttribute("FlashlightBattery") :: number
			-- A bigger battery (shop) lasts longer: the same drain spread over more time.
			local drain = Config.DrainPerSecond / (1 + ShopService.GetBonus(player, "Battery"))
			local remaining = math.max(battery - drain * seconds, 0)
			player:SetAttribute("FlashlightBattery", remaining)
			if remaining == 0 then
				setOn(player, false)
			end
		end
	end
end

-- Returns false when the battery is already full, so a pickup is not wasted.
function FlashlightService.AddBattery(player: Player, amount: number): boolean
	local battery = player:GetAttribute("FlashlightBattery") :: number?
	if not battery or battery >= Config.MaxBattery then
		return false
	end
	player:SetAttribute("FlashlightBattery", math.min(battery + amount, Config.MaxBattery))
	return true
end

function FlashlightService.Init()
	PerkEvents.OnChanged(function(player: Player)
		local light = lights[player]
		if light and light.Parent then
			shapeBeam(player, light)
		end
	end)
	local remote = (ReplicatedStorage:WaitForChild("Remotes") :: Folder):WaitForChild("ToggleFlashlight") :: RemoteEvent
	remote.OnServerEvent:Connect(onToggleRequest)
	RunService.OnPlayerLeftRun(function(_run, player: Player)
		if player.Parent then
			setOn(player, false)
			player:SetAttribute("FlashlightBattery", Config.MaxBattery)
		end
	end)

	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(function(player: Player)
		lights[player] = nil
		lastToggle[player] = nil
	end)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
end

function FlashlightService.Start()
	task.spawn(function()
		while true do
			drain(task.wait(Config.DrainTick))
		end
	end)
end

return FlashlightService
