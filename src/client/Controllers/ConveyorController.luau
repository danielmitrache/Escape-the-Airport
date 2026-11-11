--!strict
-- Bags riding the belts in the baggage halls, client only: each BeltRider model slides along its
-- belt at the belt's speed and wraps round to the start. The belts themselves carry players on the
-- server (their AssemblyLinearVelocity); this is only what it looks like. Only nearby belts move.
local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")

local ConveyorController = {}

type Rider = { Model: Model, Belt: BasePart, Offset: number, Half: number, Speed: number, Dir: Vector3, Rest: CFrame }

local riders: { [Model]: Rider } = {}
local ACTIVE_DISTANCE = 140

local function add(model: Instance)
	if not model:IsA("Model") then
		return
	end
	task.spawn(function()
		-- A big room replicates in pieces: wait for the link and the belt it points at.
		local link = model:WaitForChild("BeltLink", 10) :: ObjectValue?
		local deadline = os.clock() + 10
		while link and not link.Value and os.clock() < deadline and model.Parent do
			task.wait(0.2)
		end
		local belt = link and link.Value
		if not belt or not belt:IsA("BasePart") then
			return
		end
		-- Stored in the belt's own space: the room may have been turned when it was placed.
		local dir = belt.CFrame:VectorToWorldSpace((belt:GetAttribute("BeltDirection") :: Vector3?) or Vector3.xAxis)
		local speed = (belt:GetAttribute("BeltSpeed") :: number?) or 6
		local localDir = belt.CFrame:VectorToObjectSpace(dir)
		local length = math.abs(localDir.X) * belt.Size.X + math.abs(localDir.Y) * belt.Size.Y + math.abs(localDir.Z) * belt.Size.Z
		local pivot = model:GetPivot()
		-- Where along the belt it is now, from the belt's centre.
		local offset = (pivot.Position - belt.Position):Dot(dir)
		riders[model] = {
			Model = model,
			Belt = belt,
			Offset = offset,
			Half = length / 2,
			Speed = speed,
			Dir = dir,
			Rest = pivot - dir * offset,
		}
	end)
end

function ConveyorController.Start()
	CollectionService:GetInstanceAddedSignal("BeltRider"):Connect(add)
	CollectionService:GetInstanceRemovedSignal("BeltRider"):Connect(function(model)
		riders[model :: Model] = nil
	end)
	for _, model in CollectionService:GetTagged("BeltRider") do
		add(model)
	end
	RunService.Heartbeat:Connect(function(dt: number)
		local camera = workspace.CurrentCamera.CFrame.Position
		for model, rider in riders do
			if not model.Parent then
				riders[model] = nil
				continue
			end
			if (rider.Belt.Position - camera).Magnitude > ACTIVE_DISTANCE then
				continue
			end
			rider.Offset += rider.Speed * dt
			local margin = 1.5
			if rider.Offset > rider.Half - margin then
				rider.Offset = -rider.Half + margin
			end
			model:PivotTo(rider.Rest + rider.Dir * rider.Offset)
		end
	end)
end

return ConveyorController
