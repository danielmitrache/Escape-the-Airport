--!strict
-- Pass real module factories; expose the controller's sweep as _Sweep in the test factory.
return function(controllerFactory: any, perksFactory: any, runUtilFactory: any, pickup: any, config: any): any
	local checks = 0
	local function check(value: boolean, message: string)
		checks += 1
		assert(value, message)
	end
	local function signal()
		local listeners = {}
		return {
			Connect = function(_, fn) table.insert(listeners, fn) end,
			Fire = function(_, ...) for _, fn in listeners do fn(...) end end,
		}
	end
	local world = Instance.new("Folder")
	local character = Instance.new("Model")
	local ok, failure = pcall(function()
		local attrs, signals = {}, {}
		local player: any = { UserId = 123, Character = character, CharacterRemoving = signal() }
		function player:GetAttribute(key) return attrs[key] end
		function player:GetAttributeChangedSignal(key)
			if not signals[key] then signals[key] = signal() end
			return signals[key]
		end
		function player:SetAttribute(key, value)
			attrs[key] = value
			self:GetAttributeChangedSignal(key):Fire()
		end
		local root = Instance.new("Part")
		root.Name, root.Position, root.Parent = "HumanoidRootPart", Vector3.zero, character
		Instance.new("Humanoid").Parent = character
		local function folder(name, parent)
			local item = Instance.new("Folder")
			item.Name, item.Parent = name, parent
			return item
		end
		local runs = folder("Runs", world)
		local run = folder("Run_1", runs)
		local rooms = folder("Rooms", run)
		local function room(index, parent)
			local item = Instance.new("Model")
			item.Name, item.Parent = `Room_{index}`, parent
			item:SetAttribute("RoomIndex", index)
			item:SetAttribute("RoomBoundsCFrame", CFrame.new((index - 1) * 100, 0, 0))
			item:SetAttribute("RoomBoundsSize", Vector3.new(40, 20, 40))
			return item
		end
		local current, future = room(1, rooms), room(2, rooms)
		local wing = room(3, folder("Wings", run))
		wing.Name = "Wing_7"
		local other = room(1, folder("Rooms", folder("Run_2", runs)))
		local function pizza(parent, owner)
			local item = Instance.new("Model")
			item.Name, item.Parent = "PizzaSlice", parent
			local part = Instance.new("Part")
			part.Parent, item.PrimaryPart = item, part
			if owner then item:SetAttribute("PickupOwner", owner) end
			return item
		end
		local slice, ahead, elsewhere, wingSlice = pizza(current), pizza(future), pizza(other), pizza(wing)
		local ownRescue, otherRescue = pizza(current, player.UserId), pizza(current, 456)
		local hidden = pizza(current)
		hidden:SetAttribute("Taken_123", true)
		local function child(self, name) return assert(self[name], name) end
		local shared = { WaitForChild = child, Perks = "perks", RunUtil = "runs", PersonalPickup = "pickup" }
		local modules = { config = config, pickup = pickup }
		local environment = setmetatable({
			game = { GetService = function(_, name)
				if name == "Players" then return { LocalPlayer = player } end
				assert(name == "ReplicatedStorage")
				return { WaitForChild = child, Shared = shared }
			end },
			workspace = {
				FindFirstChild = function(_, name) return world:FindFirstChild(name) end,
				GetServerTimeNow = function() return 100 end,
			},
			script = { Parent = { WaitForChild = function() return "config" end } },
			require = function(key) return assert(modules[key], key) end,
			task = { spawn = function() end },
		}, { __index = getfenv() })
		setfenv(perksFactory, environment)
		modules.perks = perksFactory()
		setfenv(runUtilFactory, environment)
		modules.runs = runUtilFactory()
		setfenv(controllerFactory, environment)
		local controller = controllerFactory()
		controller.Start()
		local function marked(item) return item:FindFirstChild("PizzaXrayOutline") ~= nil end
		player:SetAttribute("RunId", 1)
		check(not marked(slice), "Unowned pass shows pizza")
		player:SetAttribute("Pass_PizzaXray", true)
		check(marked(slice) and marked(ownRescue), "Owned pass missed current-room pizza")
		check(not marked(ahead) and not marked(elsewhere), "Future room or another run leaked")
		check(not marked(otherRescue) and not marked(hidden), "Hidden personal pickup leaked")
		local highlight = slice:FindFirstChild("PizzaXrayOutline") :: Highlight
		check(highlight.Adornee == slice and highlight.DepthMode == Enum.HighlightDepthMode.AlwaysOnTop, "Not a wall-visible outline")
		check(highlight.FillTransparency == 1 and highlight.OutlineTransparency == 0, "Pizza fill is visible or outline is missing")
		for _, item in slice:GetDescendants() do
			check(not item:IsA("BillboardGui") and not item:IsA("SurfaceGui"), "Pizza gained a marker")
		end
		controller._Sweep()
		check(#slice:GetChildren() == 2, "Repeated sweep duplicated the highlight")
		root.Position = Vector3.new(100, 0, 0)
		controller._Sweep()
		check(not marked(slice) and marked(ahead), "Physical room transition kept the wrong outlines")
		root.Position = Vector3.new(500, 0, 0)
		controller._Sweep()
		check(not marked(ahead), "Outlines survived leaving room bounds")
		root.Position = Vector3.zero
		controller._Sweep()
		player:SetAttribute("PassOff_PizzaXray", true)
		check(not marked(slice), "Turning pass off kept outlines")
		player:SetAttribute("PassOff_PizzaXray", nil)
		check(marked(slice), "Turning pass on did not restore outlines")
		for _, attribute in { "Downed", "Spectating", "ExitBlackout" } do
			player:SetAttribute(attribute, true)
			check(not marked(slice), attribute .. " kept outlines")
			player:SetAttribute(attribute, nil)
		end
		player:SetAttribute("InWing", 7)
		check(marked(wingSlice) and not marked(slice), "Wing scope leaked into rooms")
		player:SetAttribute("InWing", nil)
		check(not marked(wingSlice) and marked(slice), "Leaving wing kept its outline")
		ownRescue:SetAttribute("Taken_123", true)
		controller._Sweep()
		check(not marked(ownRescue), "Taken pizza retained its outline")
		slice:Destroy()
		controller._Sweep()
		player:SetAttribute("RunId", 2)
		check(marked(elsewhere), "Changing runs did not scope to the new run")
		player.CharacterRemoving:Fire()
		player.Character = nil
		check(not marked(elsewhere), "Respawn retained outlines")
		controller._Sweep()
		player:SetAttribute("RunId", nil)
		check(not marked(ahead), "Hangar retained an outline")
		local pass
		for _, entry in config.Monetization.Passes do if entry.Id == "PizzaXray" then pass = entry end end
		check(pass and pass.GamePassId == 2089733662 and pass.Price == 99 and pass.Toggle == true, "Wrong pizza pass in catalog")
	end)
	world:Destroy()
	character:Destroy()
	assert(ok, tostring(failure))
	return { Checks = checks, Failures = {} }
end
