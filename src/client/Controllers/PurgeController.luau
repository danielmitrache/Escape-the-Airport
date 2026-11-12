--!strict
-- THE PURGE, on screen: while the server says the player stands in gas (the Player's GasSlow
-- attribute, PurgeService), the view blurs a little and takes a sickly green. The fog, the vents
-- and their sounds are the room's own, replicated from the server.
local Players = game:GetService("Players")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = (require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config") :: ModuleScript) :: any).Purge

local PurgeController = {}

function PurgeController.Start()
	local player = Players.LocalPlayer
	local blur = Instance.new("BlurEffect")
	blur.Name = "PurgeBlur"
	blur.Size = 0
	blur.Parent = Lighting
	local tint = Instance.new("ColorCorrectionEffect")
	tint.Name = "PurgeTint"
	tint.TintColor = Color3.new(1, 1, 1)
	tint.Parent = Lighting
	local function update()
		local inGas = player:GetAttribute("GasSlow") ~= nil
		local info = TweenInfo.new(if inGas then 1.5 else 0.8)
		TweenService:Create(blur, info, { Size = if inGas then Config.BlurSize else 0 }):Play()
		TweenService:Create(tint, info, {
			TintColor = if inGas then Color3.fromRGB(242, 238, 222) else Color3.new(1, 1, 1),
			Saturation = if inGas then -0.25 else 0,
		}):Play()
	end
	player:GetAttributeChangedSignal("GasSlow"):Connect(update)
	update()
end

return PurgeController
