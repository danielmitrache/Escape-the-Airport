--!strict
-- What each ghost type wears and holds, built from parts on the R15 rig's own attachments (so it
-- fits any scale). Each piece: the attachment it hangs from, its size, an offset from that
-- attachment, a colour, and optionally a material or shape. Colours are kept plain; the era tints
-- the ghost's body, not its things.

export type Piece = {
	at: string,
	size: Vector3,
	offset: CFrame,
	color: Color3,
	material: Enum.Material?,
	shape: Enum.PartType?,
}

local WHITE = Color3.fromRGB(235, 235, 230)
local BLACK = Color3.fromRGB(30, 30, 34)
local NAVY = Color3.fromRGB(40, 50, 90)
local GOLD = Color3.fromRGB(220, 180, 70)
local RED = Color3.fromRGB(180, 50, 50)
local BROWN = Color3.fromRGB(120, 80, 50)
local KHAKI = Color3.fromRGB(170, 150, 100)

local A = CFrame.Angles
local function rad(d: number): number
	return math.rad(d)
end

local Costumes: { [string]: { Piece } } = {
	["The Napper"] = {
		-- neck pillow and a sleep mask
		{ at = "NeckAttachment", size = Vector3.new(1.6, 0.45, 1.2), offset = CFrame.new(0, 0.1, 0.1), color = Color3.fromRGB(120, 140, 200), material = Enum.Material.Fabric },
		{ at = "FaceFrontAttachment", size = Vector3.new(1.1, 0.3, 0.12), offset = CFrame.new(0, 0.15, -0.02), color = BLACK, material = Enum.Material.Fabric },
	},
	["Backpacker"] = {
		{ at = "BodyBackAttachment", size = Vector3.new(1.6, 1.9, 0.9), offset = CFrame.new(0, -0.1, 0.45), color = Color3.fromRGB(70, 110, 70), material = Enum.Material.Fabric },
		{ at = "HatAttachment", size = Vector3.new(0.5, 1.5, 1.5), offset = CFrame.new(0, 0.15, 0) * A(0, 0, rad(90)), color = KHAKI, material = Enum.Material.Fabric, shape = Enum.PartType.Cylinder },
	},
	["Lost Kid"] = {
		{ at = "RightGripAttachment", size = Vector3.new(0.06, 3.2, 0.06), offset = CFrame.new(0, 1.6, 0), color = WHITE },
		{ at = "RightGripAttachment", size = Vector3.new(1.2, 1.4, 1.2), offset = CFrame.new(0, 3.6, 0), color = RED, shape = Enum.PartType.Ball },
		{ at = "HatAttachment", size = Vector3.new(1.25, 0.35, 1.25), offset = CFrame.new(0, 0.1, 0), color = Color3.fromRGB(60, 120, 200) },
	},
	["Businessman"] = {
		{ at = "BodyFrontAttachment", size = Vector3.new(0.3, 1.3, 0.06), offset = CFrame.new(0, 0.1, -0.02), color = RED },
		{ at = "LeftGripAttachment", size = Vector3.new(0.4, 1.1, 1.5), offset = CFrame.new(0, -0.55, 0), color = BLACK, material = Enum.Material.Leather },
	},
	["The Surfer"] = {
		-- A board on the back (with its stripe) and a flower garland.
		{ at = "BodyBackAttachment", size = Vector3.new(1.3, 5, 0.18), offset = CFrame.new(0, 0.7, 0.3) * A(0, 0, rad(12)), color = Color3.fromRGB(60, 190, 220) },
		{ at = "BodyBackAttachment", size = Vector3.new(0.25, 5.02, 0.2), offset = CFrame.new(0, 0.7, 0.3) * A(0, 0, rad(12)), color = WHITE },
		{ at = "NeckAttachment", size = Vector3.new(1.35, 0.3, 0.95), offset = CFrame.new(0, -0.1, -0.05), color = Color3.fromRGB(255, 90, 140), material = Enum.Material.Fabric },
		{ at = "NeckAttachment", size = Vector3.new(0.3, 0.3, 0.3), offset = CFrame.new(0, -0.15, -0.5), color = Color3.fromRGB(255, 220, 80), shape = Enum.PartType.Ball },
	},
	["Influencer"] = {
		{ at = "RightGripAttachment", size = Vector3.new(0.1, 0.9, 0.5), offset = CFrame.new(0, 0.2, 0), color = BLACK, material = Enum.Material.Glass },
		{ at = "FaceFrontAttachment", size = Vector3.new(1.1, 0.25, 0.1), offset = CFrame.new(0, 0.15, -0.02), color = Color3.fromRGB(240, 90, 170), material = Enum.Material.Glass },
	},
	["Flight Attendant"] = {
		{ at = "HatAttachment", size = Vector3.new(0.35, 1.1, 1.1), offset = CFrame.new(0, 0.1, 0) * A(0, 0, rad(90)), color = NAVY, shape = Enum.PartType.Cylinder },
		{ at = "NeckAttachment", size = Vector3.new(1.3, 0.3, 0.9), offset = CFrame.new(0, -0.05, -0.05), color = RED, material = Enum.Material.Fabric },
	},
	["Pilot"] = {
		{ at = "HatAttachment", size = Vector3.new(0.45, 1.35, 1.35), offset = CFrame.new(0, 0.15, 0) * A(0, 0, rad(90)), color = NAVY, shape = Enum.PartType.Cylinder },
		{ at = "HatAttachment", size = Vector3.new(1.1, 0.08, 0.5), offset = CFrame.new(0, 0, -0.75), color = BLACK },
		{ at = "LeftShoulderAttachment", size = Vector3.new(0.6, 0.12, 0.5), offset = CFrame.new(0, 0.05, 0), color = GOLD, material = Enum.Material.Metal },
		{ at = "RightShoulderAttachment", size = Vector3.new(0.6, 0.12, 0.5), offset = CFrame.new(0, 0.05, 0), color = GOLD, material = Enum.Material.Metal },
	},
	["The DJ"] = {
		{ at = "HatAttachment", size = Vector3.new(1.5, 0.15, 0.25), offset = CFrame.new(0, 0.05, 0), color = BLACK },
		{ at = "FaceCenterAttachment", size = Vector3.new(0.25, 0.6, 0.6), offset = CFrame.new(-0.68, 0, 0), color = Color3.fromRGB(150, 80, 255), material = Enum.Material.Neon },
		{ at = "FaceCenterAttachment", size = Vector3.new(0.25, 0.6, 0.6), offset = CFrame.new(0.68, 0, 0), color = Color3.fromRGB(150, 80, 255), material = Enum.Material.Neon },
		{ at = "NeckAttachment", size = Vector3.new(1.0, 0.12, 0.7), offset = CFrame.new(0, -0.3, -0.1), color = GOLD, material = Enum.Material.Metal },
	},
	["The Cleaner"] = {
		{ at = "RightGripAttachment", size = Vector3.new(0.12, 4.6, 0.12), offset = CFrame.new(0, -0.6, 0), color = BROWN, material = Enum.Material.Wood },
		{ at = "RightGripAttachment", size = Vector3.new(1.4, 0.35, 0.7), offset = CFrame.new(0, -2.9, 0), color = Color3.fromRGB(200, 200, 190), material = Enum.Material.Fabric },
		{ at = "HatAttachment", size = Vector3.new(1.25, 0.35, 1.3), offset = CFrame.new(0, 0.05, -0.05), color = Color3.fromRGB(60, 120, 110) },
	},
	["Final Call"] = {
		{ at = "RightGripAttachment", size = Vector3.new(0.05, 0.6, 1.0), offset = CFrame.new(0, 0.3, 0), color = WHITE },
		{ at = "NeckAttachment", size = Vector3.new(1.3, 0.3, 0.9), offset = CFrame.new(0, -0.05, -0.05), color = GOLD, material = Enum.Material.Fabric },
	},
	["Still Waiting"] = {
		{ at = "BodyFrontAttachment", size = Vector3.new(1.8, 0.3, 1.8), offset = CFrame.new(0, -1.5, -0.9), color = Color3.fromRGB(236, 228, 210), material = Enum.Material.Cardboard },
	},
}

return Costumes
