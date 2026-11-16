--!strict
-- Renders only server-owned separation attributes.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Config = (require(game:GetService("ReplicatedStorage").Shared.Config) :: any).Coop
local TogetherController = {}

function TogetherController.Start()
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")
	local gui = Instance.new("ScreenGui")
	gui.Name, gui.ResetOnSpawn, gui.IgnoreGuiInset, gui.DisplayOrder = "TogetherHUD", false, true, 15
	gui.Enabled, gui.Parent = false, playerGui
	local edges = playerGui:WaitForChild("MalaiseHUD"):WaitForChild("Vignette"):Clone()
	edges.Name, edges.Parent = "Edges", gui
	local panel = Instance.new("Frame")
	panel.Name, panel.BackgroundTransparency = "Warning", 0.2
	panel.BackgroundColor3, panel.BorderSizePixel = Color3.fromRGB(19, 22, 28), 0
	panel.AnchorPoint, panel.Position = Vector2.new(0.5, 0), UDim2.fromScale(0.5, 0.24)
	panel.Size, panel.Parent = UDim2.new(0.84, 0, 0, 76), gui
	local limit = Instance.new("UISizeConstraint")
	limit.MaxSize, limit.Parent = Vector2.new(520, 76), panel
	local corner = Instance.new("UICorner")
	corner.CornerRadius, corner.Parent = UDim.new(0, 8), panel
	local function label(name: string, height: number, y: number, size: number): TextLabel
		local text = Instance.new("TextLabel")
		text.Name, text.BackgroundTransparency = name, 1
		text.Position, text.Size = UDim2.fromOffset(12, y), UDim2.new(1, -24, 0, height)
		text.Font, text.TextSize, text.TextScaled = Enum.Font.FredokaOne, size, true
		text.TextColor3, text.TextWrapped, text.Parent = Color3.fromRGB(255, 211, 145), true, panel
		local textLimit = Instance.new("UITextSizeConstraint")
		textLimit.MaxTextSize, textLimit.Parent = size, text
		return text
	end
	local title = label("Title", 34, 8, 28)
	title.Text = "STAY TOGETHER"
	local detail = label("Detail", 22, 46, 16)
	RunService.RenderStepped:Connect(function()
		local gap = (player:GetAttribute("CoopGap") :: number?) or 0
		gui.Enabled = player:GetAttribute("RunId") ~= nil and player:GetAttribute("Downed") ~= true
			and player:GetAttribute("Spectating") ~= true and player:GetAttribute("ExitBlackout") ~= true and gap > Config.MaxRoomGap
		if not gui.Enabled then return end
		local behind = player:GetAttribute("CoopRear") == true
		title.TextColor3 = if behind then Color3.fromRGB(255, 100, 93) else Color3.fromRGB(255, 211, 145)
		local names = player:GetAttribute("CoopRearNames") :: string?
		detail.Text = if names then `WAIT FOR {names}` elseif behind then "CATCH UP WITH YOUR GROUP" else "KEEP YOUR GROUP CLOSE"
		local strength = if behind then Config.TogetherEdgeStrength * (0.85 + 0.15 * math.sin(os.clock() * 3)) else 0
		for _, edge in edges:GetChildren() do
			if edge:IsA("Frame") then
				edge.BackgroundColor3, edge.BackgroundTransparency = Color3.fromRGB(170, 18, 24), 1 - strength
			end
		end
	end)
end

return TogetherController
