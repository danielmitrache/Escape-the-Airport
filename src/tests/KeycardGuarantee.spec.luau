--!strict
-- Tests real templates and key prefabs; only service boundaries are replaced.
return function(source: string): any
	local checks, rooms, placements = 0, 0, 0
	local function check(ok, message) checks += 1; assert(ok, message) end
	local callbacks = {}
	local function child(self, name) return assert(self[name], name) end
	local shared = {WaitForChild = child, Config = "config", TerminalProgression = "progress", RunRevamp = "revamp", GodMode = "god"}
	local services = {WaitForChild = child, RoomService = "rooms", PowerService = "power", RunService = "runs",
		Parent = {WaitForChild = child, Util = {WaitForChild = child, Feedback = "feedback"}}}
	local config = require(game.ReplicatedStorage.Shared.Config)
	local modules = {
		config = config, progress = {}, revamp = {}, god = {IsActive = function() return false end},
		power = {}, feedback = {Send = function() end},
		rooms = {OnRoomGenerated = function(fn) callbacks.generated = fn end, SetDoorGuard = function(fn) callbacks.guard = fn end,
			OnDoorOpened = function(fn) callbacks.opened = fn end},
		runs = {OnRunCreated = function(fn) callbacks.created = fn end, OnPlayerLeftRun = function(fn) callbacks.left = fn end},
	}
	local storage = game.ServerStorage
	local engine = {ServerStorage = storage, ReplicatedStorage = {WaitForChild = child, Shared = shared},
		Players = {PlayerAdded = {Connect = function() end}, GetPlayers = function() return {} end}, RunService = {IsStudio = function() return true end}}
	local chunk = assert(loadstring(source)); setfenv(chunk, setmetatable({game = {GetService = function(_, name) return assert(engine[name], name) end},
		script = {Parent = services}, require = function(id) return assert(modules[id], id) end}, {__index = getfenv()}))
	local service = chunk(); service.Init()
	local container = Instance.new("Folder")
	local character = Instance.new("Model"); local root = Instance.new("Part"); root.Name = "HumanoidRootPart"; root.Parent = character
	local humanoid = Instance.new("Humanoid"); humanoid.Parent = character
	local attrs = {}; local player: any = {Name = "KeycardGuarantee", Character = character}
	function player:GetAttribute(id) return attrs[id] end
	function player:SetAttribute(id, value) attrs[id] = value end
	local ok, result = pcall(function()
		for _, template in storage.Rooms:GetChildren() do
			local points = {}
			for _, point in template.Spawns:GetChildren() do
				if point:IsA("Attachment") and point.Name:match("^Item_") and point:GetAttribute("Hidden") then table.insert(points, point) end
			end
			table.sort(points, function(a, b) return a.Name < b.Name end)
			rooms += 1
			for selected, marker in points do
				local room = template:Clone(); room.Parent = container
				room:PivotTo(CFrame.new(1000, 5000, 2000) * CFrame.Angles(0, selected * 0.7, 0))
				local run: any = {data = {Keycards = {locks = {}, pointRng = {NextInteger = function() return selected end}}}}
				check(service.LockRoom(room, 31, run) == true, template.Name .. ": lock failed")
				local card = assert(service.GetCardPart(run, 31)); local lock = run.data.Keycards.locks[31]
				check(card.Parent.Parent == room and card.Parent:GetAttribute("KeycardDoorIndex") == 31, "Wrong key/room")
				check(lock.point.Name == marker.Name, "Wrong hiding point")
				local point = lock.point
				local shift = point:GetAttribute("CardShift") or Vector3.zero
				local expected = point.WorldCFrame * CFrame.new(shift.X, -(point:GetAttribute("CardDrop") or 0), shift.Z)
				check((card.Position - expected.Position).Magnitude < 0.01, "Key did not move with rotated room")
				local prompt = card:FindFirstChildOfClass("ProximityPrompt")
				check(prompt and prompt.Enabled and not prompt.RequiresLineOfSight and prompt.MaxActivationDistance > 0, "Key not searchable")
				check(room.Door.PrimaryPart:FindFirstChildOfClass("ProximityPrompt").ObjectText == "STAFF ONLY", "Missing STAFF label")
				service.LockRoom(room, 31, run)
				check(service.GetCardPart(run, 31) == card, "Duplicate lock/card")
				card.Parent:Destroy(); task.wait()
				card = assert(service.GetCardPart(run, 31)); check(card.Parent.Parent == room, "Deleted key not rescued")
				check(not callbacks.guard(31, player, run), "Locked door opened without key")
				root.Position = card.Position; service.DebugTakeCard(player, run, 31)
				check(attrs.HasKeycard == true and service.GetCardPart(run, 31) == nil and callbacks.guard(31, player, run), "Key pickup failed")
				callbacks.left(run, player)
				card = assert(service.GetCardPart(run, 31)); check(attrs.HasKeycard == false, "Lost player's key not returned")
				root.Position = card.Position; service.DebugTakeCard(player, run, 31); callbacks.opened(31, player, run)
				check(not room:GetAttribute("Locked") and service.GetCardPart(run, 31) == nil and not attrs.HasKeycard, "Opening did not consume key")
				check(callbacks.guard(31, player, run), "Opened door blocked")
				room:Destroy(); placements += 1
			end
			task.wait()
		end
		local room = storage.Rooms.WaitingRoom_A:Clone(); room.Parent = container
		local run = {data = {Keycards = {locks = {}}}}
		room:SetAttribute("PurgeVents", true); service.LockRoom(room, 10, run)
		check(run.data.Keycards.locks[10] == nil and room:GetAttribute("Locked") ~= true, "Gas room locked")
		room:SetAttribute("PurgeVents", nil); room.Spawns:Destroy()
		check(service.LockRoom(room, 10, run) == false and run.data.Keycards.locks[10] == nil, "Door locked without key spawn")
		return {checks = checks, rooms = rooms, placements = placements}
	end)
	container:Destroy(); character:Destroy(); assert(ok, result)
	return result
end
