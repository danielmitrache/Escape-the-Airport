--!strict
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Presentation = require(game:GetService("ReplicatedStorage").Shared.GhostPresentation)
local Controller = {}

function Controller.Start()
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local previews: { [Model]: any } = {}
	local function watch(node: Instance)
		if not node:IsA("Model") or node:GetAttribute("GhostVisualVersion") ~= 2 then return end
		local view = node:FindFirstAncestorOfClass("ViewportFrame")
		if not view then return end
		previews[node] = { View = view, State = Presentation.New(node) }
		node.Destroying:Connect(function() previews[node] = nil end)
	end
	playerGui.DescendantAdded:Connect(watch)
	for _, node in playerGui:GetDescendants() do watch(node) end
	local elapsed = 0
	RunService.RenderStepped:Connect(function(dt)
		elapsed += dt
		if elapsed < 1 / 30 then return end
		elapsed = 0
		for model, entry in previews do
			local node: Instance? = entry.View
			local visible = true
			while node and node ~= playerGui do
				if (node:IsA("GuiObject") and not node.Visible) or (node:IsA("ScreenGui") and not node.Enabled) then visible = false break end
				node = node.Parent
			end
			local view = entry.View :: ViewportFrame
			if visible and model.Parent and view.AbsolutePosition.Y + view.AbsoluteSize.Y > 0 and view.AbsolutePosition.Y < workspace.CurrentCamera.ViewportSize.Y then
				Presentation.Step(entry.State, workspace:GetServerTimeNow())
			end
		end
	end)
end

return Controller
