--!strict
-- Run instances as clients see them: Workspace/Runs/Run_<id>, each with Rooms, Wings, Exterior and
-- State. The local player's run is the one named by their RunId attribute; the server owns both.

local Players = game:GetService("Players")

local RunUtil = {}

function RunUtil.GetRunsFolder(): Instance
	return workspace:WaitForChild("Runs")
end

-- The run folder an instance sits in, if any.
function RunUtil.GetRunOf(instance: Instance): Instance?
	local runs = workspace:FindFirstChild("Runs")
	local current: Instance? = instance
	while current and current.Parent ~= runs do
		current = current.Parent
	end
	return if current and current.Parent == runs then current else nil
end

function RunUtil.GetRunFolder(id: number?): Instance?
	if not id then
		return nil
	end
	return RunUtil.GetRunsFolder():FindFirstChild(`Run_{id}`)
end

function RunUtil.GetMyRunId(): number?
	return Players.LocalPlayer:GetAttribute("RunId") :: number?
end

function RunUtil.GetMyRun(): Instance?
	return RunUtil.GetRunFolder(RunUtil.GetMyRunId())
end

-- Physical room membership, not the latest opened gate (lookahead rooms already exist).
-- Use the same bounds and lower-index tie break as RoomService on the server.
function RunUtil.FindRoomAt(run: Instance, position: Vector3): Model?
	local rooms = run:FindFirstChild("Rooms")
	local found: Model? = nil
	local lowest = math.huge
	if not rooms then return nil end
	for _, room in rooms:GetChildren() do
		if not room:IsA("Model") then continue end
		local center = room:GetAttribute("RoomBoundsCFrame") :: CFrame?
		local size = room:GetAttribute("RoomBoundsSize") :: Vector3?
		if not center or not size then center, size = room:GetBoundingBox() end
		local offset = (center :: CFrame):PointToObjectSpace(position)
		local half = (size :: Vector3) / 2
		local index = (room:GetAttribute("RoomIndex") :: number?) or math.huge
		if math.abs(offset.X) <= half.X and math.abs(offset.Y) <= half.Y and math.abs(offset.Z) <= half.Z
			and (not found or index < lowest) then
			found, lowest = room, index
		end
	end
	return found
end

-- Calls back with the local player's run folder (nil in the hangar) now and whenever it changes.
-- The folder may replicate a moment after the attribute, so it is waited for.
function RunUtil.WatchMyRun(callback: (run: Instance?) -> ())
	local player = Players.LocalPlayer
	local version = 0
	local function refresh()
		version += 1
		local mine = version
		local id = RunUtil.GetMyRunId()
		if not id then
			callback(nil)
			return
		end
		local folder = RunUtil.GetRunsFolder():WaitForChild(`Run_{id}`, 10)
		if mine == version then
			callback(folder)
		end
	end
	player:GetAttributeChangedSignal("RunId"):Connect(function()
		task.spawn(refresh)
	end)
	task.spawn(refresh)
end

-- Calls back for the named child (Rooms, Wings, State...) of every run, now and as runs appear.
function RunUtil.WatchRunChild(name: string, callback: (child: Instance, run: Instance) -> ())
	local runs = RunUtil.GetRunsFolder()
	local function watchRun(run: Instance)
		task.spawn(function()
			local child = run:WaitForChild(name, 10)
			if child and run.Parent then
				callback(child, run)
			end
		end)
	end
	runs.ChildAdded:Connect(watchRun)
	for _, run in runs:GetChildren() do
		watchRun(run)
	end
end

return RunUtil
