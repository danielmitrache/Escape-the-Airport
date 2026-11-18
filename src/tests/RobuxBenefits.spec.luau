--!strict
-- Exercise real benefit consumers using private instances, without purchases or player profiles.
return function(config: any, sources: { [string]: string }): any
	local checks, owned, deferred, lightingGoals = 0, {}, {}, {}
	local function check(ok: boolean, message: string) checks += 1; assert(ok, message) end
	local function item(class: string)
		local obj = Instance.new(class); table.insert(owned, obj); return obj
	end
	local function signal()
		return { Connect = function() end }
	end
	local attrs = { DataLoaded = true, CellIndex = 1, SuitcaseCount = 3, RunId = 1 }
	local character = item("Model")
	local root = item("Part"); root.Name, root.Parent = "HumanoidRootPart", character
	local humanoid = item("Humanoid"); humanoid.Parent = character
	local player: any = { Name = "BenefitAudit", UserId = 123, Parent = true, Character = character }
	function player:GetAttribute(name) return attrs[name] end
	function player:SetAttribute(name, value) attrs[name] = value end
	local cell = item("Model"); cell:SetAttribute("OwnerUserId", 123)
	local machines = item("Folder"); machines.Name, machines.Parent = "HatchSlots", cell
	local slots = item("Folder"); slots.Name, slots.Parent = "GhostSlots", cell
	local rack = item("Model"); rack.Name, rack.Parent = "LuggageRack", cell
	local spots = item("Part"); spots.Name, spots.Parent = "SpotHolder", rack
	for i = 1, 10 do local spot = item("Attachment"); spot.Name, spot.Parent = `Spot_{i}`, spots end
	for i = 1, 8 do local pad = item("Part"); pad.Name, pad.Parent = `Slot_{i}`, slots end
	for i = 1, 3 do local machine = item("Part"); machine.Name, machine.Parent = `Slot_{i}`, machines end
	local lighting = item("Folder")
	local function child(self, name) return self[name] end
	local proxy = { __index = function(_, name) return name end }
	local shared = setmetatable({ WaitForChild = child }, proxy)
	local util = setmetatable({ WaitForChild = child }, proxy)
	local services = setmetatable({ WaitForChild = child, Parent = { WaitForChild = child, Util = util } }, proxy)
	local studio = false
	local engine: any = {
		Players = { LocalPlayer = player, GetPlayerByUserId = function(_, id) return if id == 123 then player else nil end },
		ReplicatedStorage = { WaitForChild = child, Shared = shared }, ServerStorage = {},
		RunService = { IsStudio = function() return studio end },
		HttpService = { GenerateGUID = function() return "benefit-test" end },
		PhysicsService = { IsCollisionGroupRegistered = function() return true end, GetRegisteredCollisionGroups = function() return {} end },
		StarterPlayer = { CharacterJumpPower = 50, CharacterJumpHeight = 7.2 },
		CollectionService = {}, Lighting = lighting, SoundService = {},
		TweenService = { Create = function(_, _, _, goals) table.insert(lightingGoals, goals); return { Play = function() end } end },
	}
	local modules: any = { Config = config, HangarService = { GetCell = function(index) return if index == 1 then cell else nil end },
		Feedback = {}, PerkEvents = {}, CellLayout = {}, GhostPresentation = {}, GhostRig = {}, FaceSeparator = {},
		GhostCostumes = {}, GhostEffects = {}, GodMode = { IsActive = function() return false end }, RunUtil = {}, DistrictLook = { {} } }
	local environment = setmetatable({
		game = { GetService = function(_, name) return assert(engine[name], name) end, ReplicatedStorage = engine.ReplicatedStorage },
		script = { Parent = shared }, require = function(name) return assert(modules[name], name) end,
		workspace = { GetServerTimeNow = function() return 100 end },
		task = { defer = function(fn, ...) table.insert(deferred, { fn, table.pack(...) }) end },
		print = function() end,
	}, { __index = getfenv() })
	local function load(source)
		local fn = assert(loadstring(source)); setfenv(fn, environment); return fn()
	end
	local ok, failure = pcall(function()
		modules.Perks = load(sources.Perks)
		modules.Economy = load(sources.Economy)
		environment.script = { Parent = services }
		modules.GhostService = load(sources.Ghost)
		local hatch = load((sources.Hatch:gsub("return HatchService%s*$", [[
HatchService.Seconds = getSeconds
HatchService.Capacity = capacity
return HatchService
]])))
		for rarity, seconds in config.Hatch.Seconds do
			check(hatch.Seconds(rarity, player) == seconds, "Wrong base hatch duration")
			attrs.Pass_FastHatch = true
			check(hatch.Seconds(rarity, player) == seconds / 2, "Fast Hatch does not halve " .. rarity)
			attrs.Pass_FastHatch = nil
		end
		studio = true; attrs.RunId = nil
		check(string.find(hatch.DebugTestShop(player), "PASS", 1, true) ~= nil, "Selected-hatch safety checks failed")
		studio = false
		attrs.Pass_BiggerRack = true
		local _, _, capacity = hatch.Capacity(cell)
		check(capacity == 10, "Existing Bigger Rack owner did not receive ten physical spots")
		attrs.Pass_BiggerRack = nil
		_, _, capacity = hatch.Capacity(cell)
		check(capacity == 6, "Unowned rack is not six spots")
		attrs.RunId = 1
		local movement = load(sources.Movement)
		movement.Refresh(player)
		local original = humanoid.WalkSpeed
		check(original == 9.5 and modules.Perks.MaxSuitcases(player) == 3, "Wrong baseline carry behavior")
		attrs.Pass_BigBackpack = true
		movement.Refresh(player)
		check(humanoid.WalkSpeed == 11.75 and modules.Perks.MaxSuitcases(player) == 5, "Backpack carry/weight bonus missing")
		attrs.PassOff_BigBackpack = true; movement.Refresh(player)
		check(humanoid.WalkSpeed == original and modules.Perks.MaxSuitcases(player) == 3, "Disabled backpack still applies")
		attrs.CellIndex = nil
		hatch.GrantStarterGhost(player, "receipt-one")
		hatch.GrantStarterGhost(player, "receipt-one")
		local inventory = hatch.Export(player).GhostInventory
		local count = 0
		for _, ghost in inventory do
			count += 1
			check(ghost.type == "Jet Lag" and ghost.rarity == "Legendary" and ghost.mutation == "Soaked" and ghost.destination == "NEW YORK", "Wrong starter ghost")
		end
		check(count == 1, "Starter ghost duplicated or missing before visual callbacks")
		local atmosphere = load((sources.Atmosphere:gsub("return AtmosphereController%s*$", [[
AtmosphereController.TestDarkness = function(wave, dark, hangar)
waveActive, currentDarkRoom, inHangar = wave, dark, hangar
applyLighting(0)
end
return AtmosphereController
]])))
		atmosphere.TestDarkness(true, nil, false)
		check(lightingGoals[#lightingGoals].Brightness == 0, "Unowned player sees through darkness")
		attrs.Pass_NightVision = true
		atmosphere.TestDarkness(true, nil, false)
		check(lightingGoals[#lightingGoals].Brightness == 1.2 and lighting.NightVision.Enabled, "Night Vision does not light the wave")
		atmosphere.TestDarkness(false, {}, false)
		check(lightingGoals[#lightingGoals].Brightness == 1.2 and lighting.NightVision.Enabled, "Night Vision does not light dark rooms")
		atmosphere.TestDarkness(false, nil, true)
		check(not lighting.NightVision.Enabled, "Night Vision remains active in the hangar")
		attrs.PassOff_NightVision = true
		atmosphere.TestDarkness(true, nil, false)
		check(lightingGoals[#lightingGoals].Brightness == 0 and not lighting.NightVision.Enabled, "Disabled Night Vision still applies")
	end)
	for _, obj in owned do obj:Destroy() end
	assert(ok, tostring(failure))
	return { Checks = checks, Result = "PASS" }
end
