--!strict
-- Pass the real PropPlacement module; fixtures stay outside Workspace.
return function(placement: any): any
	local room = Instance.new("Model")
	local floor = Instance.new("Part")
	floor.Name, floor.Anchored = "Floor", true
	floor.Size, floor.CFrame = Vector3.new(20, 1, 20), CFrame.new(100, 2000, -300) * CFrame.Angles(0, math.pi / 2, 0)
	floor.Parent = room
	local prop = Instance.new("Model")
	local body = Instance.new("Part")
	body.Size, body.Anchored = Vector3.new(4, 2, 2), true
	body.Parent, prop.PrimaryPart = prop, body
	local checks = 0
	local function check(at: CFrame, expected: boolean, message: string)
		prop:PivotTo(floor.CFrame * at)
		assert(placement.Fits(room, prop) == expected, message)
		checks += 1
	end
	local ok, failure = pcall(function()
		check(CFrame.new(0, 1.5, 0), true, "Clutter at the centre must remain available")
		check(CFrame.new(7, 1.5, 0), true, "Clutter wholly inside an edge must fit")
		check(CFrame.new(8.1, 1.5, 0), false, "A centre inside the room cannot excuse an overhanging corner")
		check(CFrame.new(8, 1.5, 0) * CFrame.Angles(0, math.pi / 4, 0), false, "Rotation must not push clutter into the next room")
		check(CFrame.new(0, 6, 0), false, "Floating clutter must be rejected")
		check(CFrame.new(0, 0, 0), false, "Clutter embedded beneath the floor must be rejected")
		local other = floor:Clone()
		other.CFrame = floor.CFrame * CFrame.new(0, 0, -20)
		other.Parent = room
		check(CFrame.new(0, 1.5, -20), true, "An offset second floor slab must support clutter")
	end)
	room:Destroy()
	prop:Destroy()
	assert(ok, tostring(failure))
	return {Checks = checks, Result = "PASS"}
end
