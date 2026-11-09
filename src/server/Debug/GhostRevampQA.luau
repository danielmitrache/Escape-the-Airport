--!strict
-- Disposable gallery and geometry checks. Does not award ghosts or touch any profile.
local RS = game:GetService("ReplicatedStorage")
local Config = require(RS.Shared.Config) :: any
local GhostService = require(script.Parent.Parent.Services.GhostService) :: any
local QA = {}
local ORIGIN = Vector3.new(0, 80, 400)

function QA.Gallery(): Model
	local previous = workspace:FindFirstChild("GhostRevampGallery")
	if previous then previous:Destroy() end
	local gallery = Instance.new("Model")
	gallery.Name, gallery.Parent = "GhostRevampGallery", workspace
	local index = 0
	local places = { {-28, -19}, {-17, -19}, {-6, -19}, {5, -19}, {17, -19},
		{-24, 2}, {-10, 2}, {5, 2}, {20, 2}, {-26, 30}, {0, 30}, {29, 30} }
	for _, rarity in Config.Suitcases.Rarities do
		for _, kind in Config.Ghosts.Types[rarity.Name] do
			index += 1
			local p = places[index]
			local pos = ORIGIN + Vector3.new(p[1], 0, p[2])
			local pad = Instance.new("Part")
			pad.Name, pad.Size, pad.CFrame = "Stage" .. index, Vector3.new(if index >= 10 then 18 else 9, 0.25, if index >= 10 then 15 else 9), CFrame.new(pos)
			pad.Anchored, pad.Color, pad.Material = true, Color3.fromRGB(31, 37, 51), Enum.Material.SmoothPlastic
			pad.Parent = gallery
			local data = { type = kind.Name, rarity = rarity.Name, era = "Modern", mutation = "None", destination = "TOKYO", gate = 1,
				id = `QA{index}`, height = 180, weight = 75, year = 2020 }
			local model = GhostService.Spawn(data, CFrame.new(pos + Vector3.new(0, 0.125, 0)), gallery, nil)
			model:SetAttribute("QA", true)
			local labelPart = Instance.new("Part")
			labelPart.Name, labelPart.Size, labelPart.CFrame = "Label" .. index, Vector3.new(if index >= 10 then 12 else 8, 1.05, 0.14), CFrame.new(pos + Vector3.new(0, 0.75, if index >= 10 then -6 else -4))
			labelPart.Color, labelPart.Anchored, labelPart.CanCollide, labelPart.Parent = rarity.Color, true, false, gallery
			local surface = Instance.new("SurfaceGui")
			surface.Face, surface.CanvasSize, surface.LightInfluence, surface.Parent = Enum.NormalId.Front, Vector2.new(500, 65), 0, labelPart
			local label = Instance.new("TextLabel")
			label.Size, label.BackgroundTransparency, label.TextScaled = UDim2.fromScale(1, 1), 1, true
			label.Font, label.TextColor3, label.Text = Enum.Font.FredokaOne, Color3.new(1, 1, 1), `{kind.Name} / {rarity.Name}`
			label.TextStrokeTransparency, label.Parent = 0.1, surface
			task.wait()
		end
	end
	for _, x in { -25, 25 } do
		local light = Instance.new("Part")
		light.Name, light.Size, light.CFrame = "PhotoLight", Vector3.one, CFrame.new(ORIGIN + Vector3.new(x, 23, -4))
		light.Transparency, light.Anchored, light.CanCollide, light.Parent = 1, true, false, gallery
		local point = Instance.new("PointLight")
		point.Color, point.Range, point.Brightness, point.Parent = Color3.fromRGB(225, 235, 255), 60, 2, light
	end
	return gallery
end

local function coplanar(model: Model): { string }
	local parts, warnings = {}, {}
	for _, node in model:GetDescendants() do
		if node:IsA("Part") and node.Shape == Enum.PartType.Block and node.Transparency < 0.9 then table.insert(parts, node) end
	end
	for i = 1, #parts do
		local a = parts[i]
		for j = i + 1, #parts do
			local b = parts[j]
			if a.CFrame.RightVector:Dot(b.CFrame.RightVector) > 0.9999 and a.CFrame.UpVector:Dot(b.CFrame.UpVector) > 0.9999 then
				local d = a.CFrame:PointToObjectSpace(b.Position)
				local av, bv, dv = {a.Size.X, a.Size.Y, a.Size.Z}, {b.Size.X, b.Size.Y, b.Size.Z}, {d.X, d.Y, d.Z}
				for axis = 1, 3 do
					local u, v = axis % 3 + 1, (axis + 1) % 3 + 1
					if (av[u] + bv[u]) / 2 - math.abs(dv[u]) > 0.05 and (av[v] + bv[v]) / 2 - math.abs(dv[v]) > 0.05 then
						local gap = math.min(math.abs(dv[axis] + av[axis] / 2 - bv[axis] / 2), math.abs(dv[axis] + av[axis] / 2 + bv[axis] / 2),
							math.abs(dv[axis] - av[axis] / 2 - bv[axis] / 2), math.abs(dv[axis] - av[axis] / 2 + bv[axis] / 2))
						if gap < 0.008 then table.insert(warnings, `{a.Name}/{b.Name} axis{axis} gap{string.format("%.4f", gap)}`) end
					end
				end
			end
		end
	end
	return warnings
end

function QA.Audit(): any
	local folder = RS:WaitForChild("GhostPreviews", 10)
	assert(folder, "Previews missing")
	local report = {}
	for _, model in (folder :: Instance):GetChildren() do
		local m = model :: Model
		local torso, head = m:FindFirstChild("UpperTorso") :: BasePart, m:FindFirstChild("GhostHead") :: Part
		assert(head and torso and head.Shape == Enum.PartType.Cylinder)
		assert(math.abs(head.Size.Y / torso.Size.X - 0.64) < 0.0001, m.Name .. " has distorted head")
		assert((m:FindFirstChild("Head") :: BasePart).Transparency == 1)
		assert(not head:FindFirstChildOfClass("SpecialMesh"), "Head has a second scale path")
		local count, joints = 0, 0
		for _, p in m:GetDescendants() do
			if p:IsA("BasePart") then
				count += 1
				assert(not p.CanCollide and not p.CanTouch and not p.CanQuery, m.Name .. " blocks the player")
			elseif p:IsA("Motor6D") and p.Part1 and p.Part1.Parent == m then joints += 1 end
		end
		assert(joints == 15, `{m.Name} has {joints} body joints`)
		assert(count <= 150, m.Name .. " has too much geometry")
		local data = GhostService.ReadData(m)
		assert(data.type == m.Name and data.rarity == m:GetAttribute("rarity"))
		local warnings = coplanar(m)
		assert(#warnings == 0, m.Name .. " has close parallel surfaces: " .. table.concat(warnings, ", "))
		table.insert(report, { Name = m.Name, Rarity = data.rarity, Scale = m:GetScale(), HeadRatio = head.Size.Y / torso.Size.X,
			Parts = count, Effects = m:GetAttribute("AnimatedEffectCount"), Footprint = m:GetAttribute("FootprintRadius"), Coplanar = warnings, Size = tostring(m:GetExtentsSize()) })
		task.wait()
	end
	assert(#report == 12, "Missing ghost types")
	return report
end

function QA.Roam(): any
	local Roam = require(RS.Shared.GhostRoam)
	local cell = Instance.new("Model")
	cell.Name = "Cell_999"
	local floor = Instance.new("Part")
	floor.Size, floor.CFrame, floor.Parent = Vector3.new(32, 0.3, 34), CFrame.new(), cell
	cell.PrimaryPart = floor
	local slots = Instance.new("Folder")
	slots.Name, slots.Parent = "GhostSlots", cell
	for i = 1, 12 do
		local slot = Instance.new("Part")
		slot.Name, slot.Position = `Slot_{i}`, Vector3.new(-6 + ((i - 1) % 4) * 6, 0.25, 5 - math.floor((i - 1) / 4) * 7)
		slot.Parent = slots
	end
	local result = {}
	local ok, message = pcall(function()
		for _, source in RS.GhostPreviews:GetChildren() do
			local model = source:Clone() :: Model
			model.Parent = slots.Slot_12
			local radius = model:GetAttribute("FootprintRadius") :: number
			local route = Roam.Route(model, CFrame.new(12, 7, -9))
			assert(route)
			for i = 0, 280 do
				local cf = Roam.Sample(route :: any, i * 1.5)
				assert(math.abs(cf.X) + radius < 15.5 and math.abs(cf.Z) + radius < 16.5, source.Name .. " crosses a cell boundary")
			end
			table.insert(result, { Name = source.Name, Radius = radius, Samples = 281 })
			model:Destroy()
		end
	end)
	cell:Destroy()
	assert(ok, tostring(message))
	return result
end

function QA.Aura(): any
	local Presentation = require(RS.Shared.GhostPresentation)
	local folder = RS:WaitForChild("GhostPreviews", 10) :: Folder
	local report, previousRate = {}, 0
	for rank, rarity in Config.Suitcases.Rarities do
		local rateForTier = 0
		for _, kind in Config.Ghosts.Types[rarity.Name] do
			local model = (folder:FindFirstChild(kind.Name) :: Model):Clone()
			local rate, rings, trails = 0, 0, 0
			local scale = model:GetScale()
			for _, node in model:GetDescendants() do
				if node:IsA("ParticleEmitter") and node:GetAttribute("GhostAura") then rate += node.Rate
				elseif node:IsA("Beam") and node:GetAttribute("GhostAura") then
					if node.Name == "AuroraRibbon" then rings += 1 end
					assert(node.Attachment0 and node.Attachment1 and node.Attachment0.Parent == model.PrimaryPart)
					assert(math.abs(node.Width0 - (node:GetAttribute("BaseWidth") :: number) * scale) < 0.0001, "Aura width failed to scale")
				elseif node:IsA("Trail") and node:GetAttribute("GhostAura") then trails += 1 end
			end
			assert(rate > previousRate and rate < 60, "Aura particle budget/progression failed")
			assert(rings == math.max(0, rank - 3) * 4 and trails == (if rank >= 4 then rank - 2 else 0))
			local state = Presentation.New(model)
			Presentation.Step(state, 1, 0)
			local positions = {}
			for _, item in state.AuraNodes do positions[item.Node] = item.Node.Position end
			Presentation.Step(state, 2, 0)
			for _, item in state.AuraNodes do
				assert((item.Node.Position - positions[item.Node]).Magnitude > 0.001, "Frozen aura")
				assert(Vector2.new(item.Node.Position.X, item.Node.Position.Z).Magnitude < (model:GetAttribute("FootprintRadius") :: number), "Aura crosses footprint")
			end
			Presentation.Step(state, 3, 100)
			for _, node in state.Emitters do assert(not node.Enabled, "Distant emitter still active") end
			for _, node in state.Ribbons do assert(not node.Enabled, "Distant ribbon still active") end
			Presentation.Step(state, 4, 10)
			for _, node in state.Emitters do assert(node.Enabled, "Nearby emitter did not recover") end
			for _, node in state.Ribbons do assert(node.Enabled, "Nearby ribbon did not recover") end
			table.insert(report, {Name = kind.Name, Rarity = rarity.Name, Rate = rate, Rings = rings / 4, Trails = trails, AnimatedNodes = #state.AuraNodes})
			rateForTier = rate
			model:Destroy()
		end
		previousRate = rateForTier
	end
	return report
end

return QA
