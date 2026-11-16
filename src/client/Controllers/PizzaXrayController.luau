--!strict
-- PIZZA XRAY: outline available slices in the physically occupied room or wing.
-- Lookahead rooms are never searched; pickup ownership stays on the server.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Perks = require(Shared:WaitForChild("Perks") :: ModuleScript) :: any
local RunUtil = require(Shared:WaitForChild("RunUtil") :: ModuleScript) :: any
local PersonalPickup = require(Shared:WaitForChild("PersonalPickup") :: ModuleScript)

local PizzaXrayController = {}
local CHECK_INTERVAL = 0.1
local COLOR = Color3.fromRGB(255, 195, 65)
local player: Player
local marked: { [Model]: Highlight } = {}

local function currentArea(): Instance?
	if not Perks.Has(player, "PizzaXray") or player:GetAttribute("Spectating") == true
		or player:GetAttribute("Downed") == true or player:GetAttribute("ExitBlackout") == true then
		return nil
	end
	local runs = workspace:FindFirstChild("Runs")
	local runId = RunUtil.GetMyRunId()
	local run = runId and runs and runs:FindFirstChild(`Run_{runId}`)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not run or not root or not humanoid or humanoid.Health <= 0 then return nil end
	local wing = player:GetAttribute("InWing") :: number?
	if wing then
		local wings = run:FindFirstChild("Wings")
		return wings and wings:FindFirstChild(`Wing_{wing}`)
	end
	return RunUtil.FindRoomAt(run, root.Position)
end

local function sweep()
	local area = currentArea()
	local found: { [Model]: boolean } = {}
	for _, slice in if area then area:GetDescendants() else {} do
		if slice:IsA("Model") and slice.Name == "PizzaSlice" and slice.PrimaryPart
			and not PersonalPickup.IsHidden(slice, player.UserId) then
			found[slice] = true
			local highlight = marked[slice]
			if not highlight then
				highlight = Instance.new("Highlight")
				highlight.Name = "PizzaXrayOutline"
				highlight.Adornee = slice
				highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
				highlight.FillTransparency = 1
				highlight.OutlineColor = COLOR
				highlight.OutlineTransparency = 0
				highlight.Parent = slice
				marked[slice] = highlight
			end
			highlight.Enabled = true
		end
	end
	for slice, highlight in marked do
		if not found[slice] then
			highlight:Destroy()
			marked[slice] = nil
		end
	end
end

function PizzaXrayController.Start()
	player = Players.LocalPlayer
	for _, attribute in { "Pass_PizzaXray", "PassOff_PizzaXray", "RunId", "InWing", "Spectating", "Downed", "ExitBlackout" } do
		player:GetAttributeChangedSignal(attribute):Connect(sweep)
	end
	player.CharacterRemoving:Connect(function()
		for slice, highlight in marked do
			highlight:Destroy()
			marked[slice] = nil
		end
	end)
	task.spawn(function()
		while true do
			sweep()
			task.wait(CHECK_INTERVAL)
		end
	end)
end

return PizzaXrayController
