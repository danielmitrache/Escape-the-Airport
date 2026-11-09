--!strict
-- Keep the visible capsules centered on the back wall, including vacant cells.
local Config = require(game:GetService("ReplicatedStorage").Shared.Config) :: any
local CellLayout = {}

function CellLayout.Refresh(cell: Model)
	local floor = cell.PrimaryPart
	local folder = cell:FindFirstChild("HatchSlots")
	if not floor or not folder then return end
	local open = if cell:GetAttribute("OwnerUserId") then (cell:GetAttribute("OpenMachines") or Config.Cell.Machines) else Config.Cell.Machines
	local machines: { BasePart } = {}
	local visible: { BasePart } = {}
	for _, machine in folder:GetChildren() do
		if machine:IsA("BasePart") then table.insert(machines, machine) end
	end
	table.sort(machines, function(a, b) return (tonumber(string.match(a.Name, "%d+")) :: number) < (tonumber(string.match(b.Name, "%d+")) :: number) end)
	for index, machine in machines do
		if machine:GetAttribute("LayoutOriginalCFrame") == nil then machine:SetAttribute("LayoutOriginalCFrame", machine.CFrame) end
		-- A saved hatch in an extra machine stays accessible until released.
		local occupied = (machine:GetAttribute("State") or "Empty") ~= "Empty"
		if index <= open or occupied then table.insert(visible, machine) end
	end
	for _, machine in machines do
		local index = table.find(visible, machine)
		local shown = index ~= nil
		if index then
			local original = machine:GetAttribute("LayoutOriginalCFrame") :: CFrame
			local localPosition = floor.CFrame:PointToObjectSpace(original.Position)
			local position = floor.CFrame:PointToWorldSpace(Vector3.new((index - (#visible + 1) / 2) * 6, localPosition.Y, localPosition.Z))
			local target = CFrame.new(position) * original.Rotation
			if (machine.Position - position).Magnitude > 0.001 then
				local delta = target * machine.CFrame:Inverse()
				for _, part in machine:GetDescendants() do
					if part:IsA("BasePart") then part.CFrame = delta * part.CFrame end
				end
				machine.CFrame = target
			end
		end
		machine:SetAttribute("CapsuleVisible", shown)
		local function visibility(part: BasePart)
			if part:GetAttribute("LayoutTransparency") == nil then
				part:SetAttribute("LayoutTransparency", part.Transparency)
				part:SetAttribute("LayoutCanCollide", part.CanCollide)
			end
			part.Transparency = if shown then part:GetAttribute("LayoutTransparency") :: number else 1
			part.CanCollide = shown and part:GetAttribute("LayoutCanCollide") == true
		end
		visibility(machine)
		for _, child in machine:GetDescendants() do
			if child:IsA("BasePart") then visibility(child)
			elseif child:IsA("BillboardGui") or child:IsA("SurfaceGui") then child.Enabled = shown and child.Name ~= "LockTag"
			elseif child:IsA("ProximityPrompt") and child.Name == "ReleasePrompt" then child.Enabled = shown and machine:GetAttribute("State") == "Ready" end
		end
	end
end

return CellLayout
