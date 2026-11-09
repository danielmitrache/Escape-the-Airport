--!strict
-- One continuous diagonal gradient: no tiled bitmap edges, at any panel size.
local Texture = {}
function Texture.Stripes(image: ImageLabel, opacity: number)
	image.Image = ""
	image.BackgroundColor3 = Color3.new(1, 1, 1)
	image.BackgroundTransparency = opacity
	local gradient = Instance.new("UIGradient")
	gradient.Name, gradient.Rotation = "ContinuousStripes", 25
	local keys = { NumberSequenceKeypoint.new(0, 1) }
	for i = 0, 3 do
		local start = 0.04 + i * 0.25
		table.insert(keys, NumberSequenceKeypoint.new(start, 1))
		table.insert(keys, NumberSequenceKeypoint.new(start + 0.002, 0))
		table.insert(keys, NumberSequenceKeypoint.new(start + 0.10, 0))
		table.insert(keys, NumberSequenceKeypoint.new(start + 0.102, 1))
	end
	table.insert(keys, NumberSequenceKeypoint.new(1, 1))
	gradient.Transparency, gradient.Parent = NumberSequence.new(keys), image
end
return Texture
