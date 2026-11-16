--!strict
-- The standard hold prompt supplies keyboard, gamepad and touch input. Only a standing teammate
-- sees it; ReviveService validates the run, distance, line of sight and elapsed hold on the server.
local Players = game:GetService("Players")
local player = Players.LocalPlayer
local CoopReviveController = {}
local prompts: { [ProximityPrompt]: boolean } = {}

local function refresh(prompt: ProximityPrompt)
	local targetId = prompt:GetAttribute("ReviveTarget")
	local target = if typeof(targetId) == "number" then Players:GetPlayerByUserId(targetId) else nil
	prompt.Enabled = target ~= nil and target ~= player and player:GetAttribute("RunId") ~= nil
		and target:GetAttribute("RunId") == player:GetAttribute("RunId")
		and player:GetAttribute("Downed") ~= true
		and target:GetAttribute("TeammateReviveAvailable") == true
end

function CoopReviveController.Start()
	-- BaseScript.Enabled is not replicated. Stop the owner's Animate locally so its sitting/fall
	-- tracks cannot bend the server's horizontal body; resume its original setting after rescue.
	local stopped: LocalScript? = nil
	local wasEnabled = false
	local function refreshAnimation()
		if player:GetAttribute("CoopDowned") == true then
			local character = player.Character
			local animate = character and character:FindFirstChild("Animate")
			if animate and animate:IsA("LocalScript") and stopped ~= animate then
				stopped, wasEnabled = animate, animate.Enabled
				animate.Enabled = false
				local humanoid = character and character:FindFirstChildOfClass("Humanoid")
				local animator = humanoid and humanoid:FindFirstChildOfClass("Animator")
				if animator then
					for _, track in animator:GetPlayingAnimationTracks() do track:Stop(0) end
				end
			end
		elseif stopped then
			if stopped.Parent then stopped.Enabled = wasEnabled end
			stopped = nil
		end
	end
	player:GetAttributeChangedSignal("CoopDowned"):Connect(refreshAnimation)
	player.CharacterAdded:Connect(function() task.defer(refreshAnimation) end)
	refreshAnimation()
	local function watch(instance: Instance)
		if not instance:IsA("ProximityPrompt") or instance.Name ~= "TeammateRevive" then return end
		prompts[instance] = true
		local changed = instance:GetAttributeChangedSignal("ReviveTarget"):Connect(function() refresh(instance) end)
		instance.Destroying:Once(function()
			prompts[instance] = nil
			changed:Disconnect()
		end)
		refresh(instance)
	end
	workspace.DescendantAdded:Connect(watch)
	for _, instance in workspace:GetDescendants() do watch(instance) end
	-- Availability can replicate after the prompt. Refresh the small set while any are present.
	task.spawn(function()
		while true do
			for prompt in prompts do refresh(prompt) end
			task.wait(0.1)
		end
	end)
end

return CoopReviveController
