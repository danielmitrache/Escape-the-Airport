--!strict
-- Server attributes own membership, target selection and the revive deadline. This only renders.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local SecondWind = require(script.Parent.SecondWindController)
local Visibility = require(script.Parent.SpectateVisibility)
local Config = require(ReplicatedStorage.Shared.Config) :: any
local SpectateController = {}

function SpectateController.Start()
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui") :: PlayerGui
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local selectRemote = remotes:WaitForChild("SpectateTarget") :: RemoteEvent
	local buyRemote = remotes:WaitForChild("BuySecondWind") :: RemoteEvent
	local giveUpRemote = remotes:WaitForChild("GiveUp") :: RemoteEvent
	local lookRemote = remotes:WaitForChild("CameraLook") :: UnreliableRemoteEvent
	local view: { userId: number, rotation: CFrame, fov: number, at: number, received: number }? = nil
	lookRemote.OnClientEvent:Connect(function(userId: number, rotation: CFrame, fov: number, at: number)
		if userId ~= player:GetAttribute("SpectateTarget") or typeof(rotation) ~= "CFrame"
			or typeof(fov) ~= "number" or typeof(at) ~= "number" then return end
		if view and view.userId == userId and at <= view.at then return end
		view = { userId = userId, rotation = rotation.Rotation, fov = fov, at = at, received = os.clock() }
	end)
	-- Report only when another participant is actually watching. Solo still sends only Queue input.
	task.spawn(function()
		while true do
			task.wait(Config.Coop.SpectateViewInterval)
			if player:GetAttribute("RunId") == nil or player:GetAttribute("Downed") == true
				or player:GetAttribute("ExitBlackout") == true then continue end
			local watched = false
			for _, member in Players:GetPlayers() do
				if member ~= player and member:GetAttribute("RunId") == player:GetAttribute("RunId")
					and member:GetAttribute("Spectating") == true and member:GetAttribute("SpectateTarget") == player.UserId then
					watched = true; break
				end
			end
			local camera = workspace.CurrentCamera
			if watched and camera then
				local cf = camera.CFrame
				lookRemote:FireServer(cf.Position, cf.LookVector, cf.UpVector, camera.FieldOfView)
			end
		end
	end)
	local preview: Model? = nil
	local previewRotation: CFrame? = nil
	if RunService:IsStudio() then
		local tester = Instance.new("BindableFunction")
		tester.Name = "CoopViewTester"
		tester.OnInvoke = function(character: Model?, rotation: CFrame?)
			assert(character == nil or player:GetAttribute("Spectating") == true, "Enter spectate before previewing")
			preview, previewRotation = character, rotation
			return true
		end
		tester.Parent = playerGui
	end
	local gui = Instance.new("ScreenGui")
	gui.Name, gui.ResetOnSpawn, gui.DisplayOrder, gui.Enabled = "SpectateHUD", false, 80, false
	gui.Parent = playerGui
	local function textButton(name: string, caption: string, position: UDim2, size: UDim2): TextButton
		local button = Instance.new("TextButton")
		button.Name, button.Text, button.Position, button.Size = name, caption, position, size
		button.BackgroundColor3 = Color3.fromRGB(25, 30, 40)
		button.TextColor3, button.Font, button.TextSize = Color3.fromRGB(240, 235, 220), Enum.Font.FredokaOne, 18
		button.BorderSizePixel = 0
		button.TextScaled = true
		local sizeLimit = Instance.new("UITextSizeConstraint")
		sizeLimit.MinTextSize, sizeLimit.MaxTextSize, sizeLimit.Parent = 10, 18, button
		local corner = Instance.new("UICorner")
		corner.CornerRadius, corner.Parent = UDim.new(0, 8), button
		button.Parent = gui
		return button
	end
	local price: number? = nil
	for _, product in Config.Monetization.Products do
		if product.Id == "SecondWind" and (product.ProductId or 0) > 0 then price = product.Price end
	end
	local controls = Instance.new("Frame")
	controls.Name, controls.BackgroundTransparency = "ReviveControls", 1
	controls.AnchorPoint, controls.Position = Vector2.new(0.5, 0), UDim2.new(0.5, 0, 0, 24)
	controls.Size, controls.Parent = UDim2.fromOffset(620, 120), gui
	local controlScale = Instance.new("UIScale")
	controlScale.Parent = controls
	local countdown = Instance.new("TextLabel")
	countdown.Name, countdown.BackgroundTransparency = "Countdown", 1
	countdown.Size = UDim2.new(1, 0, 0, 44)
	countdown.FontFace = Font.new("rbxasset://fonts/families/Oswald.json", Enum.FontWeight.Bold)
	countdown.TextColor3, countdown.TextSize = Color3.fromRGB(236, 226, 222), 36
	countdown.Parent = controls
	local reason = Instance.new("TextLabel")
	reason.Name, reason.BackgroundTransparency = "Reason", 1
	reason.Position, reason.Size = UDim2.fromOffset(0, 130), UDim2.new(1, 0, 0, 40)
	reason.Font, reason.TextSize, reason.TextWrapped = Enum.Font.FredokaOne, 16, true
	reason.TextColor3, reason.Parent = Color3.fromRGB(235, 215, 210), controls
	local row, revive, giveUp, priceLabel = SecondWind.CreateButtons(controls)
	row.Position, row.Size = UDim2.fromOffset(0, 50), UDim2.new(1, 0, 0, 70)
	revive:SetAttribute("PriceText", if price then tostring(price) else "—")
	revive:SetAttribute("Available", price ~= nil)
	local previous = textButton("Previous", "◀", UDim2.new(0.05, 0, 1, -76), UDim2.fromOffset(54, 46))
	local nextButton = textButton("Next", "▶", UDim2.new(0.95, -54, 1, -76), UDim2.fromOffset(54, 46))
	local name = Instance.new("TextLabel")
	name.Name, name.BackgroundTransparency, name.TextColor3 = "TargetName", 1, Color3.new(1, 1, 1)
	name.Font, name.TextSize = Enum.Font.FredokaOne, 20
	name.TextScaled = true
	name.Position, name.Size = UDim2.new(0.2, 0, 1, -76), UDim2.new(0.6, 0, 0, 46)
	name.Parent = gui
	local function cycle(direction: number)
		if not gui.Enabled then return end
		local targets: { Player } = {}
		for _, target in Players:GetPlayers() do
			if target ~= player and target:GetAttribute("RunId") == player:GetAttribute("RunId")
				and target:GetAttribute("Spectating") ~= true and target:GetAttribute("ExitBlackout") ~= true then
				table.insert(targets, target)
			end
		end
		table.sort(targets, function(a, b) return a.UserId < b.UserId end)
		if #targets == 0 then return end
		local index = 1
		for i, target in targets do if target.UserId == player:GetAttribute("SpectateTarget") then index = i; break end end
		selectRemote:FireServer(targets[(index - 1 + direction) % #targets + 1].UserId)
	end
	previous.Activated:Connect(function() cycle(-1) end)
	nextButton.Activated:Connect(function() cycle(1) end)
	revive.Activated:Connect(function()
		if not gui.Enabled or not revive.Visible then return end
		-- A saved revive first; Robux only when there is none.
		if ((player:GetAttribute("ReviveTokens") :: number?) or 0) > 0 then
			(remotes:WaitForChild("UseRevive") :: RemoteEvent):FireServer()
		elseif price then
			buyRemote:FireServer()
		end
	end)
	giveUp.Activated:Connect(function() if gui.Enabled then giveUpRemote:FireServer() end end)
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed or UserInputService:GetFocusedTextBox() then return end
		-- On a controller the D-pad moves between REVIVE and GIVE UP (GamepadController), so the
		-- bumpers switch players too.
		if input.KeyCode == Enum.KeyCode.Left or input.KeyCode == Enum.KeyCode.DPadLeft or input.KeyCode == Enum.KeyCode.ButtonL1 then cycle(-1)
		elseif input.KeyCode == Enum.KeyCode.Right or input.KeyCode == Enum.KeyCode.DPadRight or input.KeyCode == Enum.KeyCode.ButtonR1 then cycle(1) end
	end)
	local saved: { [ScreenGui]: boolean } = {}
	local suppressed: { [string]: boolean } = { RunHUD = true, ToolbeltHUD = true, TouchButtonsHUD = true, CrosshairHUD = true,
		MalaiseHUD = true, FlashlightHUD = true, KeycardHUD = true, PizzaHUD = true, SeatHUD = true,
		SuitcaseHUD = true, BlindSpotHUD = true, InspectionHUD = true, WardHUD = true, FeedbackHUD = true, TogetherHUD = true }
	local active = false
	local previousType: Enum.CameraType? = nil
	local previousFov = 70
	local visibility = Visibility.New()
	local followed: Model? = nil
	local shownRotation: CFrame? = nil
	RunService:BindToRenderStep("SpectateView", Enum.RenderPriority.Camera.Value + 20, function(dt: number)
		local camera = workspace.CurrentCamera
		local spectating = player:GetAttribute("Spectating") == true and player:GetAttribute("RunId") ~= nil
		gui.Enabled = spectating
		if spectating then
			if not active then
				previousType, previousFov = Enum.CameraType.Custom, camera.FieldOfView
				SecondWind.Close()
			end
			active = true
			for _, screen in playerGui:GetChildren() do
				if screen:IsA("ScreenGui") and suppressed[screen.Name] then
					if saved[screen] == nil then saved[screen] = screen.Enabled end
					screen.Enabled = false
				end
			end
			local untilTime = (player:GetAttribute("DownedUntil") :: number?) or 0
			local left = math.max(0, math.ceil(untilTime - workspace:GetServerTimeNow()))
			revive.Visible = player:GetAttribute("CoopReviveOpen") == true and left > 0
			countdown.Visible = revive.Visible
			countdown.Text = string.format("%d:%02d", math.floor(left / 60), left % 60)
			reason.Text = string.upper((player:GetAttribute("DownedReason") :: string?) or "")
			controlScale.Scale = math.min(1, camera.ViewportSize.X * 0.9 / 620)
			local id = player:GetAttribute("SpectateTarget")
			local target = if typeof(id) == "number" then Players:GetPlayerByUserId(id) else nil
			name.Text = if target then target.DisplayName elseif preview then "STUDIO PREVIEW" else "WAITING FOR TEAMMATE"
			camera.CameraType = Enum.CameraType.Scriptable
			local character = if preview then preview else target and target.Character
			local head = character and character:FindFirstChild("Head")
			Visibility.Follow(visibility, character)
			Visibility.ShowOwn(visibility, player.Character)
			if character ~= followed then shownRotation, followed = nil, character end
			if head and head:IsA("BasePart") then
				local packet = if view and view.userId == id and os.clock() - view.received <= Config.Coop.SpectateViewStale then view else nil
				local rotation = previewRotation or (packet and packet.rotation) or head.CFrame.Rotation
				shownRotation = if shownRotation then shownRotation:Lerp(rotation, 1 - math.exp(-Config.Coop.SpectateViewSmoothing * dt)) else rotation
				camera.CFrame = CFrame.new(head.Position) * (shownRotation :: CFrame)
				camera.Focus = camera.CFrame * CFrame.new(0, 0, -12)
				camera.FieldOfView = if packet then packet.fov else previousFov
			end
		elseif active then
			active = false
			Visibility.Clear(visibility)
			followed, shownRotation, view, preview, previewRotation = nil, nil, nil, nil, nil
			for screen, enabled in saved do
				if screen.Parent then
					screen.Enabled = enabled and (screen.Name == "FeedbackHUD" or player:GetAttribute("RunId") ~= nil)
				end
			end
			table.clear(saved)
			camera.CameraType, camera.FieldOfView = previousType or Enum.CameraType.Custom, previousFov
			local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
			if humanoid then camera.CameraSubject = humanoid end
		end
	end)
end

return SpectateController
