--!strict
-- THE SEALED LAB, on screen: when START is pressed (MorseStartedAt) the lamp blinks and beeps the code
-- once (MorseCode, set by LabService), timed by server time so every player sees the same blink; it goes
-- steady green once the lab is vented. The extraction fans spin up one by one as valves come right
-- (the wing's VentStage). Nothing here decides anything.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")

local Config = (require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config") :: ModuleScript) :: any).Lab

local LabController = {}

local MORSE: { [string]: string } = {
	A = ".-", B = "-...", C = "-.-.",
}
local BLUE = Color3.fromRGB(70, 150, 255)
local GREEN = Color3.fromRGB(110, 240, 150)
local DARK = Color3.fromRGB(20, 34, 54)

type Timeline = { total: number, spans: { { from: number, to: number } } }
local timelines: { [string]: Timeline } = {}

-- On-spans of one cycle: dot = 1 unit, dash = 3, 1 between marks, 3 between letters, then WordGap.
local function timeline(code: string): Timeline
	local cached = timelines[code]
	if cached then return cached end
	local unit = Config.Unit
	local t = 0
	local spans = {}
	for i = 1, #code do
		local marks = MORSE[string.sub(code, i, i)] or ""
		for j = 1, #marks do
			local length = if string.sub(marks, j, j) == "-" then 3 * unit else unit
			table.insert(spans, { from = t, to = t + length })
			t += length + unit
		end
		t += 2 * unit -- three units between letters (one already added)
	end
	local result = { total = t, spans = spans }
	timelines[code] = result
	return result
end

local function wingOf(instance: Instance): Model?
	local node = instance.Parent
	while node do
		if node:IsA("Model") and node:GetAttribute("MorseCode") ~= nil then
			return node
		end
		node = node.Parent
	end
	return nil
end

local beacons: { [BasePart]: boolean } = {}
local fans: { [Model]: CFrame } = {}

function LabController.Start()
	local function addBeacon(i: Instance) if i:IsA("BasePart") then beacons[i] = true end end
	local function addFan(i: Instance) if i:IsA("Model") then fans[i] = i:GetPivot() end end
	for _, i in CollectionService:GetTagged("MorseBeacon") do addBeacon(i) end
	for _, i in CollectionService:GetTagged("LabFan") do addFan(i) end
	CollectionService:GetInstanceAddedSignal("MorseBeacon"):Connect(addBeacon)
	CollectionService:GetInstanceAddedSignal("LabFan"):Connect(addFan)
	CollectionService:GetInstanceRemovedSignal("MorseBeacon"):Connect(function(i) beacons[i :: BasePart] = nil end)
	CollectionService:GetInstanceRemovedSignal("LabFan"):Connect(function(i) fans[i :: Model] = nil end)

	RunService.RenderStepped:Connect(function()
		if not next(beacons) and not next(fans) then return end
		local now = workspace:GetServerTimeNow()
		for beacon in beacons do
			local wing = wingOf(beacon)
			local code = wing and wing:GetAttribute("MorseCode") :: string?
			if wing and code then
				local light = beacon:FindFirstChildWhichIsA("Light")
				local tone = beacon:FindFirstChild("Tone") :: Sound?
				local on: boolean
				local vented = wing:GetAttribute("Vented") == true
				if vented then
					beacon.Color = GREEN
					on = true
				else
					-- Once, from the moment START was pressed.
					beacon.Color = BLUE
					local started = wing:GetAttribute("MorseStartedAt") :: number?
					local line = timeline(code)
					local t = if started then now - started else -1
					on = false
					if t >= 0 and t < line.total then
						for _, span in line.spans do
							if t >= span.from and t < span.to then on = true break end
						end
					end
				end
				beacon.Material = if on then Enum.Material.Neon else Enum.Material.SmoothPlastic
				if not on then beacon.Color = DARK end
				if light then
					light.Enabled = on
					light.Color = if vented then GREEN else BLUE
				end
				if tone then
					local beeping = on and not vented
					if beeping and not tone.IsPlaying then tone:Play() elseif not beeping and tone.IsPlaying then tone:Stop() end
				end
			end
		end
		for fan, rest in fans do
			local wing = wingOf(fan)
			local stage = (wing and wing:GetAttribute("VentStage") :: number?) or 0
			if stage >= ((fan:GetAttribute("Stage") :: number?) or 1) and fan.PrimaryPart then
				-- Round the world's vertical (the hub is a cylinder lying on its side).
				fan:PivotTo(CFrame.new(rest.Position) * CFrame.Angles(0, (now * 7) % (2 * math.pi), 0) * rest.Rotation)
			end
		end
	end)
end

return LabController
