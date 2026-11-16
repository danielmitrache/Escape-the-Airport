--!strict
-- Native UI illustrations: saturated faces, dark outlines and bright highlights.
local V = require(script.Parent.ShopVisuals)
local Art = {}
local INK = Color3.fromRGB(12, 20, 29)
local STEEL = Color3.fromRGB(120, 149, 164)
local GREEN = Color3.fromRGB(106, 249, 147)

local function part(parent: Instance, name: string, x: number, y: number, w: number, h: number, color: Color3, z: number, radius: number?): Frame
	local f = V.Frame(parent, name, UDim2.fromScale(w, h), UDim2.fromScale(x, y), color, z)
	V.Corner(f, radius or 8)
	V.Stroke(f, INK, 3)
	V.Gradient(f, color)
	return f
end

local function line(parent: Instance, a: Vector2, b: Vector2, color: Color3, z: number)
	local delta = b - a
	local f = V.Frame(parent, "Signal", UDim2.fromScale(delta.Magnitude, 0.025), UDim2.fromScale((a.X + b.X) / 2, (a.Y + b.Y) / 2), color, z)
	f.AnchorPoint, f.Rotation = Vector2.new(0.5, 0.5), math.deg(math.atan2(delta.Y, delta.X))
	V.Corner(f, 5)
end

function Art.New(parent: Instance, id: string): Frame
	local root = V.Frame(parent, "UpgradeArt", UDim2.fromOffset(180, 180), UDim2.fromOffset(9, 20), nil, 5)
	if id == "Respirator" then
		local strap = part(root, "Strap", 0.10, 0.25, 0.80, 0.46, INK, 5, 35)
		strap.BackgroundTransparency = 1
		part(root, "Mask", 0.27, 0.24, 0.46, 0.55, Color3.fromRGB(104, 139, 101), 6, 28)
		part(root, "Nose", 0.39, 0.22, 0.22, 0.20, STEEL, 7, 12)
		for _, x in {0.08, 0.65} do
			part(root, "Filter", x, 0.43, 0.27, 0.33, STEEL, 8, 20)
			for row = 0, 3 do
				part(root, "Vent", x + 0.055, 0.49 + row * 0.055, 0.16, 0.018, INK, 9, 2)
			end
		end
		part(root, "Valve", 0.41, 0.56, 0.18, 0.18, Color3.fromRGB(59, 78, 85), 9, 30)
	elseif id == "Sensor" then
		part(root, "Antenna", 0.68, 0.04, 0.055, 0.30, STEEL, 5, 5)
		part(root, "Body", 0.18, 0.24, 0.66, 0.65, STEEL, 6, 17)
		part(root, "Screen", 0.25, 0.32, 0.52, 0.37, Color3.fromRGB(15, 58, 46), 7, 8)
		local points = {Vector2.new(0.28, 0.52), Vector2.new(0.38, 0.52), Vector2.new(0.43, 0.44), Vector2.new(0.48, 0.60), Vector2.new(0.54, 0.39), Vector2.new(0.60, 0.52), Vector2.new(0.73, 0.52)}
		for i = 2, #points do line(root, points[i - 1], points[i], GREEN, 8) end
		part(root, "Dial", 0.28, 0.76, 0.10, 0.07, GREEN, 8, 20)
		part(root, "Switch", 0.57, 0.76, 0.15, 0.05, INK, 8, 5)
	elseif id == "Delay" then
		part(root, "Antenna", 0.28, 0.07, 0.055, 0.32, STEEL, 5, 4)
		part(root, "Body", 0.20, 0.33, 0.58, 0.55, Color3.fromRGB(244, 171, 63), 6, 15)
		part(root, "Speaker", 0.28, 0.41, 0.42, 0.24, Color3.fromRGB(69, 78, 88), 7, 8)
		for row = 0, 2 do
			part(root, "Grille", 0.33, 0.46 + row * 0.06, 0.32, 0.015, INK, 8, 2)
		end
		part(root, "JamButton", 0.39, 0.72, 0.18, 0.09, Color3.fromRGB(240, 74, 65), 8, 7)
		for i = 1, 3 do
			line(root, Vector2.new(0.51 + i * 0.065, 0.16), Vector2.new(0.51 + i * 0.065, 0.21 + i * 0.035), Color3.fromRGB(255, 233, 120), 7)
		end
	end
	root.Rotation = -8
	return root
end

function Art.Lock(parent: Instance): Frame
	local root = V.Frame(parent, "GateLock", UDim2.fromOffset(180, 180), UDim2.fromOffset(9, 20), nil, 15)
	-- Two crossing rows of steel links and a gold padlock.
	for _, slope in {-1, 1} do
		for i = 0, 5 do
			local link = part(root, "ChainLink", 0.04 + i * 0.15, 0.43 + slope * (i - 2.5) * 0.08, 0.17, 0.10, STEEL, 15, 9)
			link.BackgroundTransparency, link.Rotation = 0.25, slope * 28
		end
	end
	local shackle = part(root, "Shackle", 0.39, 0.31, 0.24, 0.27, STEEL, 16, 15)
	shackle.BackgroundTransparency = 1
	part(root, "Padlock", 0.33, 0.47, 0.36, 0.29, Color3.fromRGB(255, 202, 64), 17, 9)
	part(root, "Keyhole", 0.48, 0.56, 0.06, 0.10, INK, 18, 7)
	return root
end

return Art
