--!strict
-- Keep the living character for purchases/revival, but remove all physical and visible presence.
local SpectatorBody = {}

function SpectatorBody.Hide(character: Model): () -> ()
	local saved: { [Instance]: { [string]: any } } = {}
	local function hide(instance: Instance)
		if saved[instance] then return end
		local properties: { [string]: any } = {}
		if instance:IsA("BasePart") then
			properties = { Transparency = instance.Transparency, CanCollide = instance.CanCollide,
				CanQuery = instance.CanQuery, CanTouch = instance.CanTouch }
			instance.Transparency = 1
			-- CanQuery=false requires CanCollide=false first; do not depend on assignment order.
			instance.CanCollide = false
			instance.CanQuery = false
			instance.CanTouch = false
		elseif instance:IsA("Decal") then
			properties.Transparency = instance.Transparency
			instance.Transparency = 1
		elseif instance:IsA("Light") or instance:IsA("ParticleEmitter") or instance:IsA("Trail")
			or instance:IsA("Beam") or instance:IsA("BillboardGui") or instance:IsA("SurfaceGui") then
			properties.Enabled = (instance :: any).Enabled
			;(instance :: any).Enabled = false
		end
		saved[instance] = properties
	end
	for _, instance in character:GetDescendants() do hide(instance) end
	local added = character.DescendantAdded:Connect(hide)
	return function()
		added:Disconnect()
		for instance, properties in saved do
			if instance.Parent then
				for property, value in properties do (instance :: any)[property] = value end
			end
		end
	end
end

return SpectatorBody
