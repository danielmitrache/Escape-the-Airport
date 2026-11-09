--!strict
-- The SECOND WIND window (StarterGui/SecondWindHUD, from ui/build_ui.py with the roblox-ui skill).
-- When the player faints with no free revive, the server keeps them down for a few seconds
-- (Feedback "Downed" with the deadline). This counts down and offers SECOND WIND (Robux; the server
-- gets the player up when the purchase comes through) or GIVE UP (Remotes/GiveUp: the run ends now).

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = (require(Shared:WaitForChild("Config") :: ModuleScript) :: any).Monetization
local WindowUtil = require(script.Parent:WaitForChild("WindowUtil") :: ModuleScript) :: any

local SecondWindController = {}

local player: Player
local gui: ScreenGui
local face: Frame
local deadline = 0
local product: any = nil

local function close()
	gui.Enabled = false
	deadline = 0
end

local function open(endsAt: number)
	deadline = endsAt
	local available = product ~= nil and (product.ProductId or 0) > 0
	WindowUtil.SetText(face, "Summary", "Get back up right here, suitcases and all?")
	WindowUtil.SetButton(
		face:FindFirstChild("Buy") :: GuiButton,
		if available then `REVIVE · R$ {product.Price}` else "NOT AVAILABLE YET",
		if available then WindowUtil.Colors.Gold else WindowUtil.Colors.Grey
	)
	WindowUtil.Open(gui)
end

function SecondWindController.Start()
	player = Players.LocalPlayer
	gui = player:WaitForChild("PlayerGui"):WaitForChild("SecondWindHUD") :: ScreenGui
	gui.Enabled = false
	face = WindowUtil.Face(WindowUtil.Window(gui))
	for _, entry in Config.Products do
		if entry.Id == "SecondWind" then
			product = entry
			break
		end
	end
	local buy = face:WaitForChild("Buy") :: GuiButton
	-- The mouse is free while it is open, even in first person.
	buy.Modal = true
	buy.Activated:Connect(function()
		if product and (product.ProductId or 0) > 0 then
			MarketplaceService:PromptProductPurchase(player, product.ProductId)
		end
	end)
	;(face:WaitForChild("GiveUp") :: GuiButton).Activated:Connect(function()
		((ReplicatedStorage:WaitForChild("Remotes") :: Folder):WaitForChild("GiveUp") :: RemoteEvent):FireServer()
		close()
	end)
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		WindowUtil.Fit(gui)
	end)
	;((ReplicatedStorage:WaitForChild("Remotes") :: Folder):WaitForChild("Feedback") :: RemoteEvent).OnClientEvent:Connect(
		function(kind: string, payload: any)
			if kind == "Downed" and type(payload) == "table" and type(payload.deadline) == "number" then
				open(payload.deadline)
			elseif kind == "Revived" then
				close()
			end
		end
	)
	-- Counts down; closes when the player is up again or the run is over.
	RunService.Heartbeat:Connect(function()
		if not gui.Enabled then
			return
		end
		local left = deadline - workspace:GetServerTimeNow()
		if left <= 0 or player:GetAttribute("Downed") ~= true and left < Config.DownedSeconds - 1 then
			close()
			return
		end
		WindowUtil.SetText(face, "Countdown", tostring(math.ceil(left)))
	end)
end

return SecondWindController
