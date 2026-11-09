--!strict
local Players = game:GetService("Players")
local Style = require(script.Parent.UIStyle)
local Controller = {}
local accents = {
	ItemShopHUD = Style.Gold, ShopHUD = Style.Gold, RegistryHUD = Style.Blue,
	InventoryHUD = Style.Pink, GhostsHUD = Style.Pink, GhostBuyerHUD = Style.Green,
	RackFullHUD = Style.Gold, SecondWindHUD = Color3.fromRGB(255, 52, 79),
}
function Controller.Start()
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local function watch(gui: Instance)
		if not gui:IsA("ScreenGui") then return end
		local accent = accents[gui.Name]
		if not accent then return end
		-- Preserve the controllers' card names and button connections while allowing narrow screens to scroll.
		local canvas = gui:FindFirstChild("CanvasFrame")
		local window = canvas and canvas:FindFirstChild("Window")
		local face = window and window:FindFirstChild("Face")
		local cards = face and face:FindFirstChild("Cards")
		if cards and cards:IsA("Frame") then
			local scroll = Instance.new("ScrollingFrame")
			scroll.Name = "Cards"
			scroll.BackgroundTransparency = 1
			scroll.BorderSizePixel = 0
			scroll.AnchorPoint = cards.AnchorPoint
			scroll.Position = cards.Position
			scroll.Size = UDim2.new(1, -48, 1, -244)
			scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
			scroll.CanvasSize = UDim2.new()
			scroll.ScrollBarThickness = 6
			scroll.ScrollBarImageColor3 = accent
			scroll.ScrollingDirection = Enum.ScrollingDirection.Y
			for _, child in cards:GetChildren() do child.Parent = scroll end
			cards:Destroy()
			scroll.Parent = face
		end
		local queued = false
		local function schedule()
			if queued then return end
			queued = true
			task.delay(0.15, function()
				if gui.Parent then Style.Apply(gui, accent) end
				queued = false
			end)
		end
		gui.DescendantAdded:Connect(schedule)
		schedule()
	end
	for _, child in playerGui:GetChildren() do watch(child) end
	playerGui.ChildAdded:Connect(watch)
end
return Controller
