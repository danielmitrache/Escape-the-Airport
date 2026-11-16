--!strict
-- A visible, horizontal body during the co-op rescue minute. The real character and inventory
-- stay in place; restoring the pose happens while its root is still anchored.
local DownedBody = {}

function DownedBody.LieDown(character: Model): () -> ()
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not root or not humanoid then return function() end end
	require(script.Parent.Teleport).Unseat(character)
	local upright = character:GetPivot()
	local autoRotate, platformStand = humanoid.AutoRotate, humanoid.PlatformStand
	local collisions: { [BasePart]: boolean } = {}
	for _, part in character:GetDescendants() do
		if part:IsA("BasePart") then collisions[part] = part.CanCollide; part.CanCollide = false end
	end
	local animator = humanoid:FindFirstChildOfClass("Animator")
	if animator then
		for _, track in animator:GetPlayingAnimationTracks() do track:Stop(0) end
	end
	humanoid.Sit, humanoid.AutoRotate, humanoid.PlatformStand = false, false, true
	root.Anchored = true
	root.AssemblyLinearVelocity, root.AssemblyAngularVelocity = Vector3.zero, Vector3.zero
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local characters: { Instance } = { character }
	for _, player in game:GetService("Players"):GetPlayers() do
		if player.Character then table.insert(characters, player.Character) end
	end
	params.FilterDescendantsInstances, params.RespectCanCollide = characters, true
	local hit = workspace:Raycast(root.Position + Vector3.new(0, 2, 0), Vector3.new(0, -20, 0), params)
	local height = if hit then hit.Position.Y + 0.85 else root.Position.Y - humanoid.HipHeight
	local look = upright.LookVector
	local heading = Vector3.new(look.X, 0, look.Z)
	if heading.Magnitude < 0.01 then heading = Vector3.new(0, 0, -1) end
	local position = Vector3.new(root.Position.X, height, root.Position.Z)
	character:PivotTo(CFrame.lookAt(position, position + heading) * CFrame.Angles(math.pi / 2, 0, 0))
	return function()
		if not character.Parent then return end
		-- RunService teleports to the hangar before its leave callbacks. Never undo that move.
		if (root.Position - position).Magnitude < 6 then character:PivotTo(upright) end
		humanoid.Sit, humanoid.AutoRotate, humanoid.PlatformStand = false, autoRotate, platformStand
		for part, collides in collisions do if part.Parent then part.CanCollide = collides end end
	end
end

return DownedBody
