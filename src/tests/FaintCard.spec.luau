--!strict
-- Run the real server explanation flow with a deterministic clock and mocked service boundaries.
return function(source: string, config: any, causes: any): any
	local checks = 0
	local function check(value: boolean, message: string)
		checks += 1
		assert(value, message)
	end
	local now, packets = 0, {}
	local attrs = { FaintCards = "Announcement,Eye" }
	local player: any = {
		Parent = true,
		GetAttribute = function(_, name) return attrs[name] end,
		SetAttribute = function(_, name, value) attrs[name] = value end,
	}
	local function child(self, name) return self[name] or name end
	local util = { WaitForChild = child, SpectatorBody = "SpectatorBody", DownedBody = "DownedBody" }
	local services = { WaitForChild = child, Parent = { WaitForChild = child, Util = util }, RoomService = "RoomService" }
	local modules: any = {
		Config = config, FaintCauses = causes,
		Perks = {}, RunService = {}, ExitService = {}, MalaiseService = {}, MonetizationService = {},
		SpectatorBody = {}, DownedBody = {}, RoomService = {},
		Feedback = { Send = function(_, kind, payload) table.insert(packets, { kind = kind, payload = payload }) end },
	}
	local environment = setmetatable({
		game = { GetService = function(_, name)
			return if name == "ReplicatedStorage" then { WaitForChild = child, Shared = { WaitForChild = child } } else {}
		end },
		script = { Parent = services },
		require = function(name) return assert(modules[name], name) end,
		os = { clock = function() return now end },
		task = { wait = function() return coroutine.yield() end },
	}, { __index = getfenv() })
	local compiled = assert(loadstring((source:gsub("return ReviveService%s*$", [[
ReviveService.Explain = explain
ReviveService.Complete = function(player) if cardDone[player] then cardDone[player]() end end
return ReviveService
]]))))
	setfenv(compiled, environment)
	local service = compiled()
	local function resume(thread)
		local ok, failure = coroutine.resume(thread)
		assert(ok, tostring(failure))
	end
	local function show(reason: string, expected: string)
		local previous = #packets
		local thread = coroutine.create(function() service.Explain(player, reason, Vector3.new(1, 2, 3)) end)
		resume(thread)
		check(#packets == previous + 1, "Missing card for " .. reason)
		local packet = packets[#packets]
		check(packet.kind == "FaintCard" and packet.payload.cause == expected, "Wrong cause")
		check(packet.payload.at == Vector3.new(1, 2, 3), "Lost faint location")
		check(coroutine.status(thread) == "suspended", "Run did not wait for CONTINUE")
		return thread
	end
	for _, cause in { "Announcement", "Announcement", "Eye", "Eye" } do
		local thread = show(if cause == "Eye" then "was taken by The Eye" else "fainted in The Announcement", cause)
		service.Complete(player)
		resume(thread)
		check(coroutine.status(thread) == "dead", "CONTINUE did not complete the card")
	end
	check(attrs.FaintCards == "Announcement,Eye", "Old save history was rewritten")
	local thread = show("fainted in The Announcement", "Announcement")
	now += config.FaintCard.MaxSeconds + 0.1
	resume(thread)
	check(coroutine.status(thread) == "dead", "Timeout did not complete the card")
	local previous = #packets
	service.Explain(player, "unknown cause", nil)
	player.Parent = nil
	service.Explain(player, "was taken by The Eye", nil)
	check(#packets == previous, "Unknown cause or departed player produced a card")
	return { Checks = checks, Result = "PASS" }
end
