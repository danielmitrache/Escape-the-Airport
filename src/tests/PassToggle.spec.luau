--!strict
return function(source: string, config: any): any
	local checks, now = 0, 100
	local attrs, data = {}, { PassesOff = {} }
	local profile: any = { Data = data }
	local request, loaded
	local player = { GetAttribute = function(_, name) return attrs[name] end,
		SetAttribute = function(_, name, value) attrs[name] = value end }
	local function check(ok: boolean, message: string) checks += 1; assert(ok, message) end
	local function child(self, name) return self[name] or name end
	local util = { WaitForChild = child }
	local modules = { Config = config, PerkEvents = { Fire = function() end },
		DataService = { GetProfile = function() return profile end, OnLoaded = function(fn) loaded = fn end } }
	local remote = { OnServerEvent = { Connect = function(_, fn) request = fn end } }
	local environment = setmetatable({
		game = { GetService = function(_, name)
			if name == "Players" then return { PlayerRemoving = { Connect = function() end } } end
			return { WaitForChild = child, Shared = { WaitForChild = child }, Remotes = { WaitForChild = child, PassToggle = remote } }
		end },
		script = { Parent = { WaitForChild = child, Parent = { WaitForChild = child, Util = util } } },
		require = function(name) return assert(modules[name], name) end,
		os = { clock = function() return now end },
	}, { __index = getfenv() })
	local fn = assert(loadstring(source)); setfenv(fn, environment)
	fn().Init(); loaded(player, profile)
	local function toggle(id) now += 1; request(player, id) end
	for _, pass in config.Monetization.Passes do
		if pass.Toggle then
			toggle(pass.Id)
			check(data.PassesOff[pass.Id] == nil, "Unowned pass toggled")
			attrs[`Pass_{pass.Id}`] = true
			toggle(pass.Id)
			check(data.PassesOff[pass.Id] and attrs[`PassOff_{pass.Id}`], "OFF not saved/published: " .. pass.Id)
			attrs[`PassOff_{pass.Id}`] = nil; loaded(player, profile)
			check(attrs[`PassOff_{pass.Id}`], "Saved OFF lost on rejoin: " .. pass.Id)
			attrs.RunId = 1; toggle(pass.Id)
			check(attrs[`PassOff_{pass.Id}`], "Run allowed perk swapping")
			attrs.RunId = nil; toggle(pass.Id)
			check(not data.PassesOff[pass.Id] and not attrs[`PassOff_{pass.Id}`], "ON not restored: " .. pass.Id)
		end
	end
	toggle("DoubleMiles"); toggle("Missing"); toggle(123)
	check(next(data.PassesOff) == nil, "Invalid or non-toggle pass modified preferences")
	return { Checks = checks, Result = "PASS" }
end
