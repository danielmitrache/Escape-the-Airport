--!strict
return function(funnelSource: string, serviceSource: string, config: any): any
	local checks, studio, guid = 0, false, 0
	local onboarding, runs, custom = {}, {}, {}
	local function check(value, message) checks += 1; assert(value, message) end
	local function signal()
		local listeners = {}
		return { Connect = function(_, fn)
			local connection = { Connected = true }
			function connection:Disconnect() self.Connected = false end
			table.insert(listeners, {fn, connection}); return connection
		end, Fire = function(_, ...) for _, listener in listeners do if listener[2].Connected then listener[1](...) end end end }
	end
	local analytics = {
		LogOnboardingFunnelStepEvent = function(_, player, step, name) table.insert(onboarding, {player, step, name}) end,
		LogFunnelStepEvent = function(_, player, name, session, step) table.insert(runs, {player, session, step, name}) end,
		LogCustomEvent = function(_, player, name, value, fields) table.insert(custom, {player, name, fields}) end,
	}
	local modules: any = { config = config }
	local engine = { AnalyticsService = analytics, RunService = { IsStudio = function() return studio end },
		HttpService = { GenerateGUID = function() guid += 1; return tostring(guid) end }, Players = { PlayerRemoving = signal() },
		ReplicatedStorage = { Shared = { Config = "config" } } }
	local environment = setmetatable({ game = { GetService = function(_, name) return engine[name] end },
		require = function(key) return modules[key] end, task = { spawn = function(fn) fn() end },
	}, { __index = getfenv() })
	local factory = assert(loadstring(funnelSource)); setfenv(factory, environment)
	local funnels = factory(); modules.funnels = funnels
	local function player()
		local attrs, events = {}, {}
		return { GetAttribute = function(_, key) return attrs[key] end,
			SetAttribute = function(self, key, value) attrs[key] = value; self:GetAttributeChangedSignal(key):Fire() end,
			GetAttributeChangedSignal = function(_, key) events[key] = events[key] or signal(); return events[key] end }
	end
	local first, second = player(), player()
	funnels.Onboarding(first, "Terminal"); funnels.Onboarding(first, "Terminal")
	funnels.Onboarding(first, "PizzaEat")
	check(#onboarding == 2 and onboarding[1][2] == 1 and onboarding[2][2] == 5, "Wrong onboarding milestones or duplicates")
	funnels.Skipped(first, "PizzaEat")
	check(#onboarding == 2 and #custom == 1 and custom[1][3].CustomField01 == "PizzaEat", "Skip falsely completed the funnel")
	funnels.Onboarding(second, "Done")
	check(onboarding[3][2] == 14, "Completion milestone missing")
	local tutorial = { tutorial = true, data = {} }
	funnels.RunStep(first, tutorial, 1)
	check(#runs == 0, "Tutorial polluted ordinary run funnel")
	local entered, opened, left
	local membership = {}
	modules.runs = { OnPlayerEnteredRun = function(fn) entered = fn end, GetRun = function(p) return membership[p] end,
		OnPlayerLeftRun = function(fn) left = fn end }
	modules.rooms = { OnDoorOpened = function(fn) opened = fn end }
	environment.script = { Parent = { RunService = "runs", RoomService = "rooms", Parent = { Util = { AnalyticsFunnels = "funnels" } } } }
	factory = assert(loadstring(serviceSource)); setfenv(factory, environment); factory().Init()
	local run = { tutorial = false, data = {} }
	membership[first], membership[second] = run, run
	entered(run, first); entered(run, second)
	check(#runs == 2 and runs[1][2] == runs[2][2], "Run session did not persist across teammates")
	opened(1, first, run); opened(2, first, run)
	check(#runs == 3 and runs[3][3] == 2, "Door milestones duplicated")
	first:SetAttribute("SuitcaseCount", 1); first:SetAttribute("SuitcaseCount", 2)
	check(#runs == 4 and runs[4][3] == 3, "Suitcase milestone missing or duplicated")
	first:SetAttribute("LastRunSuitcases", 1); left(run, first, "Extracted")
	check(#runs == 5 and runs[5][3] == 4, "Extraction with loot not recorded")
	second:SetAttribute("LastRunSuitcases", 0); left(run, second, "Extracted")
	check(#runs == 5, "Empty extraction completed loot funnel")
	local nextRun = { tutorial = false, data = {} }; membership[first] = nextRun; entered(nextRun, first)
	check(runs[6][2] ~= runs[1][2], "Separate runs reused their session ID")
	left(nextRun, first, "Fainted")
	check(#runs == 6, "Fainting completed the extraction funnel")
	check(custom[#custom][2] == "RunEnded" and custom[#custom][3].CustomField01 == "Fainted", "The run's end was not reported")
	-- The first real run after the tutorial: once per player ever; the onboarding step only after a
	-- completed tutorial (a skipper's last step would mark every tutorial step done).
	local finished, skipper = player(), player()
	finished:SetAttribute("DataLoaded", true); finished:SetAttribute("TutorialOutcome", "completed")
	skipper:SetAttribute("DataLoaded", true); skipper:SetAttribute("TutorialOutcome", "skipped")
	local onboardingBefore, customBefore = #onboarding, #custom
	local partyRun = { tutorial = false, data = { CoopGroupSize = 2 }, players = {} }
	membership[finished], membership[skipper] = partyRun, partyRun
	entered(partyRun, finished); entered(partyRun, skipper)
	check(#onboarding == onboardingBefore + 1 and onboarding[#onboarding][2] == 15, "First real run missing from onboarding, or logged after a skip")
	check(#custom == customBefore + 2 and custom[customBefore + 1][3].CustomField01 == "completed"
		and custom[customBefore + 2][3].CustomField01 == "skipped" and custom[customBefore + 2][3].CustomField02 == "party",
		"First real run custom event has the wrong breakdown")
	local soloRun = { tutorial = false, data = { CoopGroupSize = 1 }, players = {} }
	membership[finished] = soloRun; entered(soloRun, finished)
	check(#custom == customBefore + 2 and #onboarding == onboardingBefore + 1, "First real run reported twice")
	local before = #onboarding
	studio = true; funnels.Onboarding(player(), "Terminal")
	check(#onboarding == before, "Studio sent production analytics")
	return { Checks = checks, Failures = {} }
end
