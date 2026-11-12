--!strict
-- Local scan cues and the authored scan bar. Detection and clearance stay on the server.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = (require(Shared.Config) :: any).Inspection
local RunUtil = require(Shared.RunUtil)
local Feedback = require(script.Parent.FeedbackController)

local InspectionController = {}
local GREEN = Color3.fromRGB(149, 255, 207)
local RED = Color3.fromRGB(245, 71, 57)
local AMBER = Color3.fromRGB(237, 187, 94)
local current: Model? = nil
local phase: string? = nil
local bar: BasePart? = nil
local barRest = CFrame.identity
local signals: { BasePart } = {}
local drone: Sound
local partConnection: RBXScriptConnection? = nil

local function reset()
	if partConnection then partConnection:Disconnect(); partConnection = nil end
	if bar and bar.Parent then bar.CFrame, bar.Transparency = barRest, 1 end
	drone:Stop()
	current, phase, bar = nil, nil, nil
	table.clear(signals)
end

local function findRoom(): Model?
	local player = Players.LocalPlayer
	if player:GetAttribute("InWing") ~= nil or player:GetAttribute("Downed") == true then return nil end
	local run = RunUtil.GetMyRun()
	local rooms = run and run:FindFirstChild("Rooms")
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not rooms or not root then return nil end
	for _, room in rooms:GetChildren() do
		if room:IsA("Model") and room:GetAttribute("RunChallenge") == "InspectionSweep" then
			local box, size = room:GetBoundingBox()
			local p = box:PointToObjectSpace(root.Position)
			if math.abs(p.X) < size.X / 2 and math.abs(p.Y) < size.Y / 2 and math.abs(p.Z) < size.Z / 2 then return room end
		end
	end
	return nil
end

local function refresh()
	local room = findRoom()
	if room ~= current then
		reset()
		current = room
		if room then
			local function added(d: Instance)
				if not d:IsA("BasePart") then return end
				if d.Name == "ScanBar" then bar, barRest = d, d.CFrame end
				if d:GetAttribute("InspectionSignal") == true then table.insert(signals, d) end
			end
			partConnection = room.DescendantAdded:Connect(added)
			for _, d in room:GetDescendants() do added(d) end
		end
	end
	if not room then return end
	local value = room:GetAttribute("InspectionPhase") :: string?
	if value ~= phase then
		phase = value
		local color = if value == "Scan" or value == "Failed" then RED elseif value == "Warning" then AMBER else GREEN
		for _, signal in signals do
			signal.Color = color
			for _, light in signal:GetChildren() do if light:IsA("Light") then light.Color = color end end
		end
		if value == "Warning" then
			Feedback.PlaySound(Config.WarningSoundId, Config.WarningVolume)
			Feedback.Toast("SCAN INCOMING · Stop moving before the lights turn red.", AMBER)
		end
		if value == "Scan" then drone:Play() else drone:Stop() end
	end
	if bar then
		bar.Transparency = if phase == "Scan" then 0.15 else 1
		if phase == "Scan" then
			local started = (room:GetAttribute("InspectionPhaseAt") :: number?) or workspace:GetServerTimeNow()
			local untilTime = (room:GetAttribute("InspectionPhaseUntil") :: number?) or started + Config.ScanSeconds
			local alpha = math.clamp((workspace:GetServerTimeNow() - started) / math.max(0.01, untilTime - started), 0, 1)
			bar.CFrame = barRest * CFrame.new(0, 0, -82 * alpha)
		end
	end
end

function InspectionController.Start()
	drone = Instance.new("Sound")
	drone.Name, drone.SoundId = "InspectionScan", Config.ScanSoundId
	drone.Looped, drone.Volume = true, Config.ScanVolume
	drone.Parent = SoundService
	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt: number)
		elapsed += dt
		if elapsed < 0.05 then return end
		elapsed = 0
		refresh()
	end)
	ReplicatedStorage.Remotes.Feedback.OnClientEvent:Connect(function(kind: string, payload: any)
		if kind == "InspectionViolation" and type(payload) == "table" then
			Feedback.PlaySound(Config.ViolationSoundId, 0.7)
			Feedback.Alert("MOTION DETECTED", `Violation {payload.count}/{payload.max} · Freeze during red scans`)
		end
	end)
end

return InspectionController
