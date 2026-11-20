--!strict
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Zone = require(game.ReplicatedStorage.Shared.CounterZone)
local ReleaseCinematic = require(script.Parent.ReleaseCinematic)
local Counter = {}

function Counter.Watch(counter: BasePart, open: () -> (), close: () -> ())
	local player = Players.LocalPlayer
	local inside, opened = false, false
	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed < 0.1 then return end
		elapsed = 0
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		local ready = player:GetAttribute("DataLoaded") == true and player:GetAttribute("TutorialStep") == "Done"
			and player:GetAttribute("RunId") == nil and player:GetAttribute("BoardingTerminal") == nil
			and player:GetAttribute("ExitBlackout") ~= true and humanoid ~= nil and humanoid.Health > 0
			and not ReleaseCinematic.IsPlaying()
		local within = ready and root ~= nil and Zone.Contains(counter, root.Position, if inside then Zone.ExitMargin else 0)
		if within and not inside then
			inside, opened = true, true
			open()
		elseif not within and inside then
			inside = false
			if opened then close() end
			opened = false
		end
	end)
end

return Counter
