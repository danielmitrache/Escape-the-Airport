--!strict
-- Things held in the hand (ReplicatedStorage/Viewmodels, authored in Studio at full size): shrunk and
-- brought this much closer to the eye, so they look just as big but sit inside the player's own
-- body, where walls rarely reach. When a wall is closer still, the hand drops out of its way.
-- Roblox has no "draw on top" for parts, so this is how the hand stays in front.

local Viewmodel = {}

local SCALE = 0.4
-- How far ahead the hand needs to be clear, and how far it drops when it is not (held offsets are
-- full-size studs, before SCALE).
local CLEARANCE = 1.15
local DROP = CFrame.new(0, -0.9, 0.5) * CFrame.Angles(math.rad(-35), 0, 0)
local DROP_SMOOTHING = 14

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.RespectCanCollide = true

-- 0 (clear) to 1 (against a wall), eased per frame.
local dropped = 0

function Viewmodel.Make(prefab: Model, camera: Camera): Model
	local model = prefab:Clone()
	model:ScaleTo(SCALE)
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = true
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.CastShadow = false
		end
	end
	model.Parent = camera
	return model
end

-- Called once a frame per held thing: the CFrame to pivot it to, from a full-size hold offset.
function Viewmodel.Place(camera: Camera, hold: CFrame, deltaTime: number): CFrame
	local character = game:GetService("Players").LocalPlayer.Character
	rayParams.FilterDescendantsInstances = if character then { character, camera } else { camera }
	local origin = camera.CFrame.Position
	local ahead = camera.CFrame:VectorToWorldSpace(Vector3.new(0.35, -0.3, -1).Unit) * CLEARANCE
	local hit = workspace:Raycast(origin, ahead, rayParams)
	local want = if hit then math.clamp(1 - (hit.Distance - 0.45) / (CLEARANCE - 0.45), 0, 1) else 0
	dropped += (want - dropped) * math.min(1, deltaTime * DROP_SMOOTHING)
	local offset = hold:Lerp(DROP * hold, dropped)
	return camera.CFrame * (offset.Rotation + offset.Position * SCALE)
end

return Viewmodel
