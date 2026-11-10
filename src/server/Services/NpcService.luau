--!strict
-- The people behind the hangar's counters, built like the ghosts (GhostRig, GhostCostumes): a
-- flight attendant of flesh and blood at the MILES DESK, and a ghost collector at the GHOST BUYER.
-- They stand behind the counter facing the hall; NpcController turns them towards whoever comes
-- near and gives them a line when their window opens.

local ServerScriptService = game:GetService("ServerScriptService")

local Util = ServerScriptService:WaitForChild("Server"):WaitForChild("Util")
local Rig = require(Util:WaitForChild("GhostRig") :: ModuleScript) :: any
local Costumes = require(Util:WaitForChild("GhostCostumes") :: ModuleScript) :: any

-- Booth: the hangar model whose Counter and BackWall they stand between. Ghost: see-through.
local NPCS = {
	{ Name = "DeskClerk", Booth = "Shop", Type = "Flight Attendant", Ghost = false,
		Color = Color3.fromRGB(240, 196, 160), Glow = Color3.fromRGB(255, 205, 60) },
	{ Name = "Collector", Booth = "GhostBuyer", Type = "Businessman", Ghost = true,
		Color = Color3.fromRGB(150, 235, 230), Glow = Color3.fromRGB(80, 240, 220) },
}
-- The rig's root is this far above the soles.
local STAND_HEIGHT = 2.89

local NpcService = {}

local function build(spec: any, hangar: Instance, folder: Instance)
	local booth = hangar:FindFirstChild(spec.Booth)
	local counter = booth and booth:FindFirstChild("Counter") :: BasePart?
	local back = booth and booth:FindFirstChild("BackWall") :: BasePart?
	local platform = booth and booth:FindFirstChild("Platform") :: BasePart?
	if not counter or not back or not platform then
		warn(`[NpcService] {spec.Booth}: no Counter, BackWall or Platform`)
		return
	end
	local model = Rig.Build(spec.Color, spec.Glow, if spec.Ghost then 3 else 1, spec.Type)
	model.Name = spec.Name
	Costumes.Build(model, spec.Type, spec.Glow)
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = part == model.PrimaryPart
			-- The clerk is solid; the rig's see-through look is for ghosts.
			if not spec.Ghost and part.Transparency > 0 and part.Transparency < 1 then
				part.Transparency = 0
			end
		end
	end
	-- Between the counter and the back wall, facing out over the counter.
	local spot = counter.Position:Lerp(back.Position, 0.45)
	local floor = platform.Position.Y + platform.Size.Y / 2
	local facing = Vector3.new(counter.Position.X - back.Position.X, 0, counter.Position.Z - back.Position.Z).Unit
	local position = Vector3.new(spot.X, floor + STAND_HEIGHT, spot.Z)
	model:PivotTo(CFrame.lookAt(position, position + facing))
	model:SetAttribute("Npc", spec.Booth)
	model.Parent = folder
end

function NpcService.Init() end

function NpcService.Start()
	task.spawn(function()
		local hangar = workspace:WaitForChild("Hangar")
		local folder = Instance.new("Folder")
		folder.Name = "Npcs"
		folder.Parent = hangar
		for _, spec in NPCS do
			build(spec, hangar, folder)
		end
	end)
end

return NpcService
