--!strict
-- Real toolbelt and flashlight input; only engine I/O and visual-only dependencies are mocked.
return function(beltSource: string, flashlightSource: string, config: any): any
	local checks = 0
	local function check(value, message) checks += 1; assert(value, message) end
	local function signal() return { Connect = function() end } end
	local owned = Instance.new("Folder")
	local actions, touch, requests = {}, {}, {}
	local attrs = { FlashlightBattery = 100, Upgrade_Sensor = 1 }
	local player = { GetAttribute = function(_, key) return attrs[key] end, GetAttributeChangedSignal = function() return signal() end,
		WaitForChild = function() return owned end }
	local function child(self, key) return assert(self[key], key) end
	local remotes: any = { WaitForChild = child }
	for _, name in { "ToggleFlashlight", "ToggleSensor", "UseDelaySlip", "UseAdrenaline" } do
		remotes[name] = { FireServer = function() requests[name] = (requests[name] or 0) + 1 end }
	end
	local shared = { WaitForChild = child, Config = "config", RunUtil = "runs", UIAssets = "art" }
	local controllers = { WaitForChild = child, MenuVisuals = "menu", TouchButtons = "touch", FlashlightController = "flash",
		Viewmodel = "viewmodel", AdrenalineModel = "adrenaline", FeedbackController = "feedback" }
	local camera = { ViewportSize = Vector2.new(844, 390), GetPropertyChangedSignal = function() return signal() end }
	local modules: any = { config = config, art = { Energy = "", HeartbeatSensor = "", PAJammer = "", Adrenaline = "" },
		runs = { GetMyRunId = function() return 1 end, WatchMyRun = function(fn) fn({}) end },
		menu = { Ink = Color3.new(), Gold = Color3.new(1, 1, 0) }, viewmodel = {}, adrenaline = {},
		feedback = { PlaySound = function() end },
		touch = { Add = function(name, slot, callback)
			check(touch[name] == nil, "Duplicate mobile action")
			local button = Instance.new("TextButton"); button.Parent = owned
			touch[name] = { slot = slot, press = callback }; return button
		end, SetEnabled = function() end },
	}
	local engine = { Players = { LocalPlayer = player }, ReplicatedStorage = { WaitForChild = child, Shared = shared, Remotes = remotes },
		ContextActionService = { BindAction = function(_, name, callback) actions[name] = callback end },
		RunService = { RenderStepped = signal(), Heartbeat = signal(), PreSimulation = signal() },
		UserInputService = { TouchEnabled = true, InputBegan = signal() }, SoundService = owned }
	local environment = setmetatable({ game = { GetService = function(_, name) return engine[name] end },
		script = { Parent = controllers }, require = function(key) return assert(modules[key], key) end,
		workspace = { CurrentCamera = camera },
	}, { __index = getfenv() })
	local function load(source)
		local factory = assert(loadstring(source)); setfenv(factory, environment); return factory()
	end
	local ok, failure = pcall(function()
		modules.flash = load(flashlightSource)
		modules.flash.Start()
		check(touch.Light == nil, "Flashlight created a separate Light button")
		local belt = load(beltSource); belt.Start()
		check(touch.USE ~= nil and touch.USE.slot == 1, "Unified Use button missing or in wrong slot")
		check(belt.GetSelected() == "Flashlight", "Flashlight is not initially selected")
		touch.USE.press()
		check(requests.ToggleFlashlight == 1, "Use did not toggle selected flashlight exactly once")
		actions.ToolbeltSelect(nil, Enum.UserInputState.Begin, { KeyCode = Enum.KeyCode.Two })
		check(belt.GetSelected() == "Sensor", "Sensor selection failed")
		touch.USE.press()
		check(requests.ToggleFlashlight == 1, "Use toggled flashlight while another tool was selected")
		actions.ToolbeltSelect(nil, Enum.UserInputState.Begin, { KeyCode = Enum.KeyCode.One })
		touch.USE.press()
		check(requests.ToggleFlashlight == 2, "Reselecting flashlight lost Use binding")
		actions.ToggleFlashlight(nil, Enum.UserInputState.Begin)
		check(requests.ToggleFlashlight == 3, "Desktop F stopped toggling flashlight")
	end)
	owned:Destroy()
	assert(ok, tostring(failure))
	return { Checks = checks, Failures = {} }
end
