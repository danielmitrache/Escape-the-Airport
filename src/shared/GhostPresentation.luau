--!strict
-- The same mechanical accents animate in the cell and in anchored UI previews.
local P = {}

function P.Capture(model: Model)
	for _, node in model:GetDescendants() do
		if node:IsA("Motor6D") and node:GetAttribute("GhostMotion") then node:SetAttribute("RestC0", node.C0) end
		if node:IsA("Beam") and node:GetAttribute("GhostAura") then
			node.CurveSize0 = (node:GetAttribute("BaseCurve") :: number) * model:GetScale()
			node.CurveSize1 = node.CurveSize0
			node.Width0 = (node:GetAttribute("BaseWidth") :: number) * model:GetScale()
			node.Width1 = node.Width0
		end
	end
end

function P.New(model: Model): any
	local state = { Model = model, Scale = (model:GetAttribute("VisualScale") :: number?) or model:GetScale(), Static = model:GetAttribute("GhostPreview") == true,
		Motors = {}, Bars = {}, Emitters = {}, Lights = {}, Highlights = {}, Ribbons = {}, AuraNodes = {}, Detail = true }
	for _, node in model:GetDescendants() do
		if node:IsA("Attachment") and (node:GetAttribute("AuraOrbit") or node:GetAttribute("AuraRing")) then
			table.insert(state.AuraNodes, { Node = node, Ring = node:GetAttribute("AuraRing"), Radius = (node:GetAttribute("Radius") :: number) * state.Scale,
				Speed = node:GetAttribute("Speed"), Phase = node:GetAttribute("Phase"), Height = (node:GetAttribute("Height") or 0) * state.Scale,
				Tail = if node.Parent then node.Parent:FindFirstChild("SoulTail" .. string.gsub(node.Name, "SoulOrbit", "")) else nil })
		elseif (node:IsA("Beam") or node:IsA("Trail")) and node:GetAttribute("GhostAura") then table.insert(state.Ribbons, node)
		elseif node:IsA("Motor6D") and node:GetAttribute("GhostMotion") then
			local welds = {}
			if node.Part1 and node.Part1.Parent then
				for _, w in node.Part1.Parent:GetDescendants() do
					if w:IsA("WeldConstraint") and w.Part0 == node.Part1 and w.Part1 then
						table.insert(welds, { Part = w.Part1, Offset = node.Part1.CFrame:ToObjectSpace(w.Part1.CFrame) })
					end
				end
			end
			table.insert(state.Motors, { Motor = node, Base = node:GetAttribute("RestC0") or node.C0,
				Kind = node:GetAttribute("GhostMotion"), Speed = node:GetAttribute("Speed") or 1,
				Radius = (node:GetAttribute("Radius") or 0) * state.Scale, Phase = node:GetAttribute("Phase") or 0, Welds = welds })
		elseif node:IsA("BasePart") and node:GetAttribute("Equalizer") then
			table.insert(state.Bars, { Part = node, Size = node.Size, Phase = node:GetAttribute("Equalizer") })
		elseif node:IsA("ParticleEmitter") then table.insert(state.Emitters, node)
		elseif node:IsA("PointLight") then table.insert(state.Lights, node)
		elseif node:IsA("Highlight") then table.insert(state.Highlights, node) end
	end
	return state
end

function P.Step(state: any, time: number, distance: number?)
	local detail = not distance or distance < 95
	if detail ~= state.Detail then
		state.Detail = detail
		for _, e in state.Emitters do e.Enabled = detail end
		for _, l in state.Lights do l.Enabled = detail end
		for _, h in state.Highlights do h.Enabled = detail end
		for _, ribbon in state.Ribbons do
			ribbon.Enabled = detail
			if not detail and ribbon:IsA("Trail") then ribbon:Clear() end
		end
	end
	if not detail then return end
	local phase = (state.Model:GetAttribute("RarityRank") or 1) * 0.71
	for _, item in state.AuraNodes do
		local t = time * item.Speed + item.Phase
		local radius = item.Radius * (1 + math.sin(time * 0.8 + phase) * 0.035)
		if item.Ring then
			local tilt = CFrame.Angles(0.28 + item.Ring * 0.29, (time * item.Speed * 0.3) % (math.pi * 2), (item.Ring - 2) * 0.32)
			local tangent = Vector3.new(-math.sin(t), 0, math.cos(t))
			item.Node.CFrame = CFrame.new(0, (0.15 + math.sin(time * 0.7 + item.Ring) * 0.13) * state.Scale, 0) * tilt
				* CFrame.fromMatrix(Vector3.new(math.cos(t) * radius, 0, math.sin(t) * radius), tangent, Vector3.yAxis)
		else
			item.Node.Position = Vector3.new(math.cos(t) * radius, item.Height + math.sin(t * 1.5) * 0.6 * state.Scale, math.sin(t) * radius)
			if item.Tail then item.Tail.Position = item.Node.Position + Vector3.new(0, 0.12 * state.Scale, 0) end
		end
	end
	for _, light in state.Lights do
		local base = light:GetAttribute("AuraBrightness")
		if base then light.Brightness = base * (0.85 + math.sin(time * 1.25 + phase) * 0.15) end
	end
	for _, item in state.Motors do
		local m, base = item.Motor, item.Base
		if m.Parent and m.Part0 and m.Part1 then
			local t = time * item.Speed + item.Phase
			-- t comes from the server clock (about 1.7e9 s), so an angle is wrapped to one turn before it
			-- goes into a CFrame, whose float32 maths cannot resolve such a big number: the searchlight
			-- of The Tower stood still.
			local turn = t % (math.pi * 2)
			if item.Kind == "Orbit" then
				m.C0 = base * CFrame.new(math.cos(t) * item.Radius, math.sin(t * 1.7) * 0.12 * state.Scale, math.sin(t) * item.Radius) * CFrame.Angles(0, -turn, 0)
			elseif item.Kind == "Spin" then m.C0 = base * CFrame.Angles(0, 0, turn)
			elseif item.Kind == "Bob" then m.C0 = base * CFrame.new(0, math.sin(t) * 0.10 * state.Scale, 0) * CFrame.Angles(0, math.sin(t * 0.7) * 0.06, 0)
			-- Up and down the body, whatever way the piece itself faces.
			elseif item.Kind == "Lift" then m.C0 = CFrame.new(0, math.sin(t) * item.Radius, 0) * base
			-- Snaps from one spot to the next, Speed times a second: a picture that will not hold.
			elseif item.Kind == "Jitter" then
				-- Wrapped: math.noise returns 0 for inputs as big as the server clock.
				local step = math.floor(time * item.Speed) % 8192
				local function n(k: number): number return math.noise(step * 0.731, item.Phase * 3.1, k) * 2 end
				m.C0 = base * CFrame.new(n(1) * item.Radius, n(2) * item.Radius, n(3) * item.Radius) * CFrame.Angles(0, 0, n(4) * 0.4)
			end
			if state.Static then
				m.Part1.CFrame = m.Part0.CFrame * m.C0 * m.C1:Inverse()
				for _, w in item.Welds do if w.Part.Parent then w.Part.CFrame = m.Part1.CFrame * w.Offset end end
			end
		end
	end
	for _, bar in state.Bars do
		if bar.Part.Parent then bar.Part.Size = Vector3.new(bar.Size.X, bar.Size.Y * (0.55 + (math.sin(time * 4 + bar.Phase) + 1) * 0.35), bar.Size.Z) end
	end
end

-- Bake joints and their welded clothes before anchoring a preview. No reliance on a physics step.
function P.BakePose(model: Model, ghostType: string)
	local pose: { [string]: CFrame } = {}
	local a = CFrame.Angles
	if ghostType == "Still Waiting" then
		pose = { LeftHip = a(math.pi / 2, 0, 0), RightHip = a(math.pi / 2, 0, 0),
			LeftKnee = a(-math.pi / 2, 0, 0), RightKnee = a(-math.pi / 2, 0, 0),
			LeftShoulder = a(0.65, 0, -0.05), RightShoulder = a(0.65, 0, 0.05) }
	elseif ghostType == "Pilot" then pose = { RightShoulder = a(1.8, 0, 0.50), RightElbow = a(1.4, 0, 0) }
	elseif ghostType == "The DJ" then pose = { LeftShoulder = a(0.90, 0, -0.10), RightShoulder = a(1.05, 0, 0.10), RightElbow = a(0.25, 0, 0) }
	elseif ghostType == "The Cleaner" then pose = { RightShoulder = a(0.30, 0, 0.12), LeftShoulder = a(0.10, 0, -0.08) }
	elseif ghostType == "The Napper" then pose = { Neck = a(-0.25, 0, 0.12), Waist = a(-0.08, 0, 0) }
	elseif ghostType == "Influencer" then pose = { RightShoulder = a(1.80, 0, 0.15), RightElbow = a(0.35, 0, 0), LeftShoulder = a(0.45, 0, -0.25) }
	elseif ghostType == "Lost Kid" then pose = { RightShoulder = a(0.42, 0, 0.22) }
	elseif ghostType == "Final Call" then pose = { RightShoulder = a(0.85, 0, 0.16), RightElbow = a(0.40, 0, 0) }
	elseif ghostType == "The Surfer" then pose = { LeftShoulder = a(0.10, 0, -0.50), RightShoulder = a(0.10, 0, 0.50) }
	elseif ghostType == "The Shopper" then pose = { LeftShoulder = a(0, 0, -0.18), RightShoulder = a(0, 0, 0.18) }
	elseif ghostType == "Plane Spotter" then
		pose = { LeftShoulder = a(0.95, 0, -0.15), LeftElbow = a(0.50, 0, 0), RightShoulder = a(0.80, 0, 0.20), RightElbow = a(0.60, 0, 0), Neck = a(-0.30, 0, 0) }
	elseif ghostType == "Baggage Handler" then pose = { RightShoulder = a(2.70, 0, 0.35), RightElbow = a(1.20, 0, 0) }
	elseif ghostType == "Security Guard" then
		pose = { RightShoulder = a(0.90, 0, 0.15), RightElbow = a(0.20, 0, 0), LeftShoulder = a(0.70, 0, -0.10), LeftElbow = a(0.70, 0, 0) }
	elseif ghostType == "Sky Chef" then pose = { LeftShoulder = a(0, 0, -1.45), LeftElbow = a(0, 0, 1.45), RightShoulder = a(0.30, 0, 0.20) }
	elseif ghostType == "Air Traffic Controller" then pose = { LeftShoulder = a(0, 0, -2.30), RightShoulder = a(0, 0, 2.30) }
	elseif ghostType == "Lost Property" then pose = { RightShoulder = a(0.25, 0, 0.10), LeftShoulder = a(0.15, 0, -0.10), Neck = a(0.15, 0.30, 0) }
	elseif ghostType == "Jet Lag" then pose = { Neck = a(0.35, 0, 0.15), Waist = a(0.12, 0, 0), RightShoulder = a(1.00, 0, 0.10), RightElbow = a(0.90, 0, 0) }
	elseif ghostType == "Flight 404" then pose = { RightShoulder = a(2.20, 0, 0.45), RightElbow = a(1.70, 0, 0) }
	elseif ghostType == "The Carousel" then pose = { LeftShoulder = a(0.30, 0, -0.60), RightShoulder = a(0.30, 0, 0.60) }
	elseif ghostType == "The Gamer" then
		pose = { LeftShoulder = a(1.10, 0, 0.35), LeftElbow = a(0.60, 0, 0), RightShoulder = a(1.10, 0, -0.35), RightElbow = a(0.60, 0, 0), Neck = a(0.35, 0, 0) }
	elseif ghostType == "Duty Free Clerk" then
		pose = { RightShoulder = a(1.30, 0, 0.25), RightElbow = a(0.30, 0, 0), LeftShoulder = a(0.70, 0, -0.10), LeftElbow = a(0.70, 0, 0) }
	elseif ghostType == "The Honeymooners" then
		pose = { RightShoulder = a(0.25, 0, 0.60), LeftShoulder = a(0.60, 0, -0.10), LeftElbow = a(0.60, 0, 0), Neck = a(0, -0.30, 0) }
	elseif ghostType == "Customs Officer" then
		pose = { RightShoulder = a(1.70, 0, 0.20), RightElbow = a(0.60, 0, 0), LeftShoulder = a(0.70, 0, -0.10), LeftElbow = a(0.70, 0, 0) }
	elseif ghostType == "The Night Shift" then pose = { RightShoulder = a(0.50, 0, 0.15), RightElbow = a(0.40, 0, 0), LeftShoulder = a(0.05, 0, -0.10) }
	elseif ghostType == "The Tower" then pose = { LeftShoulder = a(0.20, 0, -0.35), RightShoulder = a(0.20, 0, 0.35) }
	elseif ghostType == "The Last Bus" then
		pose = { LeftShoulder = a(1.00, 0, 0.32), LeftElbow = a(0.40, 0, 0), RightShoulder = a(1.00, 0, -0.32), RightElbow = a(0.40, 0, 0) } end
	local motors, welds = {}, {}
	for _, item in model:GetDescendants() do
		if item:IsA("Motor6D") then table.insert(motors, item)
		elseif item:IsA("WeldConstraint") and item.Part0 and item.Part1 then
			table.insert(welds, { From = item.Part0, To = item.Part1, Offset = item.Part0.CFrame:ToObjectSpace(item.Part1.CFrame) })
		end
	end
	local done: { [BasePart]: boolean } = { [model.PrimaryPart :: BasePart] = true }
	for _ = 1, 18 do
		local changed = false
		for _, motor in motors do
			if motor.Part0 and motor.Part1 and done[motor.Part0] and not done[motor.Part1] then
				motor.Transform = pose[motor.Name] or CFrame.identity
				motor.Part1.CFrame = motor.Part0.CFrame * motor.C0 * motor.Transform * motor.C1:Inverse()
				done[motor.Part1], changed = true, true
			end
		end
		if not changed then break end
	end
	for _, weld in welds do weld.To.CFrame = weld.From.CFrame * weld.Offset end
end

return P
