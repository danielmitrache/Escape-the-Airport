--!strict
return function(source: string, perksSource: string, runSource: string, config: any): any
	local checks = 0
	local function check(ok: boolean, message: string) checks += 1; assert(ok, message) end
	local world, character = Instance.new("Folder"), Instance.new("Model")
	local attrs = { RunId = 1 }
	local player = { Character = character, GetAttribute = function(_, name) return attrs[name] end }
	local root = Instance.new("Part"); root.Name, root.Parent = "HumanoidRootPart", character
	local function folder(name, parent)
		local item = Instance.new("Folder"); item.Name, item.Parent = name, parent; return item
	end
	local runs = folder("Runs", world)
	local run = folder("Run_1", runs)
	local rooms, wings = folder("Rooms", run), folder("Wings", run)
	local function area(parent, index, x)
		local room = Instance.new("Model"); room.Name = `Wing_{index}`
		room:SetAttribute("RoomIndex", index)
		room:SetAttribute("RoomBoundsCFrame", CFrame.new(x, 0, 0))
		room:SetAttribute("RoomBoundsSize", Vector3.new(20, 20, 20)); room.Parent = parent
		local card = Instance.new("Model"); card.Name, card.Parent = "Keycard", room
		local part = Instance.new("Part"); part.Position, part.Parent, card.PrimaryPart = Vector3.new(x, 0, 0), card, part
		return card
	end
	local here, ahead, wing = area(rooms, 1, 0), area(rooms, 2, 100), area(wings, 7, 500)
	local function child(self, name) return self[name] or name end
	local shared = { WaitForChild = child }
	local modules: any = { Config = config }
	local environment = setmetatable({
		game = { GetService = function(_, name)
			return if name == "Players" then { LocalPlayer = player } else { WaitForChild = child, Shared = shared }
		end },
		script = { Parent = shared }, require = function(name) return assert(modules[name], name) end,
		workspace = { GetServerTimeNow = function() return 100 end,
			FindFirstChild = function(_, name) return world:FindFirstChild(name) end },
		task = { spawn = function() end },
	}, { __index = getfenv() })
	local function load(text)
		local fn = assert(loadstring(text)); setfenv(fn, environment); return fn()
	end
	local ok, failure = pcall(function()
		modules.Perks, modules.RunUtil = load(perksSource), load(runSource)
		local service = load((source:gsub("return KeycardXrayController%s*$", "KeycardXrayController.Sweep = sweep\nreturn KeycardXrayController")))
		service.Start(); service.Sweep()
		check(not here:FindFirstChild("XrayMark"), "Unowned xray active")
		attrs.Pass_KeycardXray = true; service.Sweep()
		check(here:FindFirstChild("XrayMark") ~= nil and not ahead:FindFirstChild("XrayMark"), "Current/future room scope wrong")
		service.Sweep(); check(#here:GetChildren() == 3, "Repeated sweep duplicated markers")
		root.Position = Vector3.new(100, 0, 0); service.Sweep()
		check(not here:FindFirstChild("XrayMark") and ahead:FindFirstChild("XrayMark") ~= nil, "Old room marker remained")
		attrs.InWing = 7; service.Sweep()
		check(wing:FindFirstChild("XrayMark") ~= nil and not ahead:FindFirstChild("XrayMark"), "Wing scope wrong")
		attrs.PassOff_KeycardXray = true; service.Sweep()
		check(not wing:FindFirstChild("XrayMark"), "Disabled xray remains active")
		attrs.PassOff_KeycardXray = nil; attrs.RunId = nil; service.Sweep()
		check(not wing:FindFirstChild("XrayMark"), "Hangar retains xray")
	end)
	world:Destroy(); character:Destroy()
	assert(ok, tostring(failure))
	return { Checks = checks, Result = "PASS" }
end
