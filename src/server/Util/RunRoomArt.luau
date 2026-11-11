--!strict
local RS = game:GetService("ReplicatedStorage")
local Revamp = require(RS.Shared.RunRevamp)
local Art = require(script.Parent.TerminalArt)
local RoomArt = {}

local palettes = {
	{Floor = "PH_ConcreteFloor", Wall = "PH_PlasteredWall", Steel = "PH_BluePlate", Color = Color3.fromRGB(135, 180, 210), Light = Color3.fromRGB(212, 231, 242), Door = Color3.fromRGB(46, 73, 94), Text = "MAIN TERMINAL"},
	{Floor = "PH_DamagedFloor", Wall = "PH_GreyPlaster", Steel = "PH_MetalPlate", Color = Color3.fromRGB(163, 116, 185), Light = Color3.fromRGB(177, 162, 198), Door = Color3.fromRGB(71, 58, 85), Text = "ABANDONED TERMINAL"},
	{Floor = "PH_LightConcreteFloor", Wall = "PH_WhitePlaster", Steel = "PH_BluePlateB", Color = Color3.fromRGB(85, 195, 172), Light = Color3.fromRGB(181, 228, 216), Door = Color3.fromRGB(41, 83, 81), Text = "RESTRICTED ACCESS"},
	{Floor = "PH_ConcreteFloor", Wall = "PH_BeigeWall", Steel = "PH_MetalPlate", Color = Color3.fromRGB(231, 170, 74), Light = Color3.fromRGB(234, 201, 148), Door = Color3.fromRGB(91, 70, 47), Text = "NIGHT TERMINAL"},
	{Floor = "PH_DamagedConcrete", Wall = "PH_GreyPlaster", Steel = "PH_GreenMetalRust", Color = Color3.fromRGB(106, 226, 164), Light = Color3.fromRGB(145, 213, 178), Door = Color3.fromRGB(36, 75, 61), Text = "FORBIDDEN TERMINAL"},
}

function RoomArt.Apply(room: Model, index: number)
	local district = Revamp.District(index)
	local tier = Revamp.DistrictIndex(index)
	local style = palettes[tier]
	room:SetAttribute("District", district.Name)
	room:SetAttribute("DistrictStart", district.StartGate)
	local geometry = room:FindFirstChild("Geometry")
	if geometry then
		for _, p in geometry:GetDescendants() do
			if not p:IsA("BasePart") then continue end
			if p.Name == "CeilingPanel" then
				p.Color = style.Light
				local light = p:FindFirstChildWhichIsA("Light")
				if light then light.Color = style.Light end
			elseif p.Name == "Floor" and p.Material == Enum.Material.Concrete then
				p.MaterialVariant = style.Floor
			elseif p.Material == Enum.Material.Plaster and p.Name ~= "Ceiling" then
				p.MaterialVariant = style.Wall
				p.Color = p.Color:Lerp(style.Color, 0.19)
			elseif p.Material == Enum.Material.Glass then
				p.Color = p.Color:Lerp(style.Color, 0.34)
			elseif p.Name == "WallBand" then
				p.Color = style.Door:Lerp(style.Color, 0.32)
			end
		end
	end
	local nextTier = Revamp.DistrictIndex(index + 1)
	local nextStyle = palettes[nextTier]
	local transition = nextTier ~= tier
	local door = room.Door :: Model
	local panel = door.PrimaryPart :: BasePart
	door:SetAttribute("LeadsToDistrict", Revamp.District(index + 1).Name)
	panel.Color, panel.Material, panel.MaterialVariant = nextStyle.Door, Enum.Material.Metal, nextStyle.Steel
	for _, p in door:GetDescendants() do
		if p:IsA("BasePart") and p ~= panel then
			if p.Name == "Window" or p.Name == "WindowTrim" then
				p.Color = p.Color:Lerp(nextStyle.Color, 0.58)
			elseif p.Name == "KickPlate" then
				p.Color = nextStyle.Door:Lerp(Art.Ink, 0.25)
			end
		end
	end
	local frame = Instance.new("Folder", room)
	frame.Name = "GateTrim"
	local cf = panel.CFrame
	local x, y = panel.Size.X / 2, panel.Size.Y / 2
	local inward = panel.Size.Z / 2 + 0.12
	for _, side in {-1, 1} do
		local stile = Art.Part(frame, "Stile", Vector3.new(0.35, y * 2, 0.35), cf * CFrame.new(side * (x + 0.24), 0, inward), nextStyle.Door)
		stile.MaterialVariant = nextStyle.Steel
		local bottom = if nextTier == 2 then -1.5 else 0
		Art.Part(frame, "GateLamp", Vector3.new(0.14, if nextTier >= 4 then 9.5 else 6.8, 0.16), cf * CFrame.new(side * (x + 0.26), bottom, inward + 0.2), nextStyle.Color, Enum.Material.Neon)
	end
	local header = Art.Part(frame, "GateHeader", Vector3.new(if transition then 13.7 else 10.2, 1.65, 0.32), cf * CFrame.new(0, y + 1.15, inward), Art.Ink)
	Art.Text(header, if transition then `GATE {index + 1}  /  {nextStyle.Text}` else `GATE {index + 1}`, nextStyle.Color, "GateTitle", Enum.NormalId.Back)
	if transition then
		Art.Part(frame, "ThresholdLight", Vector3.new(x * 2 + 0.7, 0.22, 0.25), cf * CFrame.new(0, y + 2.08, inward + 0.19), nextStyle.Color, Enum.Material.Neon)
	end
	if nextTier == 2 then
		local patch = Art.Part(frame, "RepairPlate", Vector3.new(1.12, 4.6, 0.18), cf * CFrame.new(-x - 0.7, -1.65, inward + 0.16) * CFrame.Angles(0, 0, math.rad(-5)), Color3.fromRGB(105, 73, 63), Enum.Material.CorrodedMetal)
		patch.MaterialVariant = "PH_RustySheet"
	elseif nextTier == 3 then
		local reader = Art.Part(frame, "SecurityReader", Vector3.new(1.1, 1.8, 0.35), cf * CFrame.new(x + 0.82, -1.8, inward + 0.36), Art.Ink)
		Art.Text(reader, "SCAN", nextStyle.Color, "Reader", Enum.NormalId.Back)
		Art.Part(frame, "SecurityBar", Vector3.new(x * 2 + 1.7, 0.45, 0.58), cf * CFrame.new(0, y + 0.22, inward + 0.19), nextStyle.Door)
	elseif nextTier == 4 then
		for _, side in {-1, 1} do
			Art.Part(frame, "GuideBeacon", Vector3.new(0.55, 0.72, 0.7), cf * CFrame.new(side * (x + 0.65), y - 1.2, inward + 0.55), nextStyle.Color, Enum.Material.Neon)
		end
	elseif nextTier == 5 then
		for _, side in {-1, 1} do
			Art.Part(frame, "AngledBrace", Vector3.new(0.36, 4, 0.54), cf * CFrame.new(side * (x + 0.82), y - 1.3, inward + 0.39) * CFrame.Angles(0, 0, math.rad(side * 17)), nextStyle.Door)
		end
	end
	if index == district.StartGate and tier > 1 then
		local entrance = room.PrimaryPart :: BasePart
		local welcome = Art.Part(frame, "DistrictSign", Vector3.new(14.8, 1.9, 0.3), entrance.CFrame * CFrame.new(0, 4.65, -10), Art.Ink)
		Art.Text(welcome, district.Name, style.Color, "DistrictName", Enum.NormalId.Back)
	end
end

return RoomArt
