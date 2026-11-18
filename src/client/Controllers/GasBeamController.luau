--!strict
-- Purge gas and the flashlight: the fog is a grid of cells (GasKit.Fog, tag "PurgeFogCell"). While the
-- local player's flashlight is on, the cells inside its beam fade towards clear, so you can see
-- through the gas where you point; everywhere else it stays as thick as before. Purely local visuals.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local AllConfig = require(game.ReplicatedStorage.Shared.Config) :: any
local Config = AllConfig.Purge
local Flashlight = AllConfig.Flashlight

local TAG = "PurgeFogCell"
local STEP = 1 / 20

type Cell = { part: BasePart, emitter: ParticleEmitter?, alpha: number, applied: number }

local GasBeamController = {}
local cells: { [BasePart]: Cell } = {}

local function sequence(middle: number): NumberSequence
	return NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.15, middle),
		NumberSequenceKeypoint.new(0.85, middle),
		NumberSequenceKeypoint.new(1, 1),
	})
end

local function add(instance: Instance)
	if instance:IsA("BasePart") then
		cells[instance] = { part = instance, emitter = nil, alpha = 0, applied = 0 }
	end
end

-- How much the beam clears a cell (0..1): inside the cone and range, softened at the edges.
local function beamShare(cell: BasePart, origin: Vector3, look: Vector3): number
	local size = cell.Size
	local radius = math.max(size.X, size.Z) * 0.5
	local offset = cell.Position - origin
	-- The beam is a horizontal-ish torch: compare on the cell's height band, not its centre.
	offset = Vector3.new(offset.X, math.clamp(offset.Y, -size.Y / 2, size.Y / 2) * 0.3, offset.Z)
	local distance = offset.Magnitude
	if distance > Flashlight.Range + radius then return 0 end
	if distance < radius * 0.8 then return 1 end -- standing in it
	local angle = math.deg(math.acos(math.clamp(offset.Unit:Dot(look), -1, 1)))
	local limit = Flashlight.Angle / 2 + Config.BeamExtraAngle + math.deg(math.atan(radius / distance))
	if angle > limit then return 0 end
	local edge = math.clamp((limit - angle) / 8, 0, 1)
	local far = math.clamp((Flashlight.Range + radius - distance) / 10, 0, 1)
	return edge * far
end

function GasBeamController.Start()
	local player = Players.LocalPlayer
	for _, instance in CollectionService:GetTagged(TAG) do add(instance) end
	CollectionService:GetInstanceAddedSignal(TAG):Connect(add)
	CollectionService:GetInstanceRemovedSignal(TAG):Connect(function(instance)
		cells[instance :: BasePart] = nil
	end)
	local elapsed = 0
	RunService.RenderStepped:Connect(function(dt)
		elapsed += dt
		if elapsed < STEP then return end
		local step = elapsed
		elapsed = 0
		if next(cells) == nil then return end
		local camera = workspace.CurrentCamera
		local on = player:GetAttribute("FlashlightOn") == true
		local origin, look = camera.CFrame.Position, camera.CFrame.LookVector
		for part, cell in cells do
			local emitter = cell.emitter
			if not emitter or emitter.Parent ~= part then
				emitter = part:FindFirstChildOfClass("ParticleEmitter")
				cell.emitter = emitter
			end
			if not emitter then continue end
			local target = if on then beamShare(part, origin, look) else 0
			local rate = Config.BeamFadeSpeed * step
			cell.alpha += math.clamp(target - cell.alpha, -rate, rate)
			if math.abs(cell.alpha - cell.applied) > 0.03 or (cell.alpha == 0 and cell.applied ~= 0) then
				cell.applied = cell.alpha
				emitter.Transparency = sequence(Config.FogTransparency + (Config.BeamClearTransparency - Config.FogTransparency) * cell.alpha)
			end
		end
	end)
end

return GasBeamController
