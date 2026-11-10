--!strict
-- The counter NPCs (NpcService) as this player sees them: they turn towards the player when near,
-- breathe a little, and say a line in a chat bubble when their window opens.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TextChatService = game:GetService("TextChatService")

local NEAR = 22
local MAX_TURN = math.rad(65)
local TURN_SPEED = 4
local BREATH = 0.04

-- Which window belongs to which booth, and what is said when it opens.
local LINES: { [string]: { Window: string, Lines: { string } } } = {
	Shop = { Window = "ShopHUD", Lines = {
		"Welcome to the Miles Desk!",
		"Upgrades for every traveller.",
		"Spend those Miles, they don't fly themselves!",
		"Deeper gates, better luggage. Trust me.",
	} },
	GhostBuyer = { Window = "GhostBuyerHUD", Lines = {
		"Ooh... what have you brought me?",
		"Every ghost has a price.",
		"Don't worry, I'll take good care of them.",
		"Rare ones fetch the best Miles...",
	} },
}

type Npc = { Model: Model, Root: BasePart, Base: CFrame, Yaw: number, Waist: Motor6D?, WaistC0: CFrame? }

local NpcController = {}

local npcs: { Npc } = {}

local function add(model: Instance)
	if not model:IsA("Model") or not model:GetAttribute("Npc") then
		return
	end
	local root = model:WaitForChild("HumanoidRootPart", 5) :: BasePart?
	if not root then
		return
	end
	local upper = model:FindFirstChild("UpperTorso")
	local waist = upper and upper:FindFirstChild("Waist") :: Motor6D?
	table.insert(npcs, { Model = model, Root = root, Base = root.CFrame, Yaw = 0, Waist = waist, WaistC0 = waist and waist.C0 })
end

local function say(booth: string)
	for _, npc in npcs do
		if npc.Model:GetAttribute("Npc") == booth then
			local head = npc.Model:FindFirstChild("Head")
			local lines = LINES[booth].Lines
			if head then
				pcall(TextChatService.DisplayBubble, TextChatService, head, lines[math.random(#lines)])
			end
		end
	end
end

function NpcController.Start()
	local player = Players.LocalPlayer
	task.spawn(function()
		local hangar = workspace:WaitForChild("Hangar")
		local folder = hangar:WaitForChild("Npcs")
		folder.ChildAdded:Connect(add)
		for _, child in folder:GetChildren() do
			task.spawn(add, child)
		end
	end)
	local playerGui = player:WaitForChild("PlayerGui")
	for booth, entry in LINES do
		task.spawn(function()
			local window = playerGui:WaitForChild(entry.Window) :: ScreenGui
			window:GetPropertyChangedSignal("Enabled"):Connect(function()
				if window.Enabled then
					say(booth)
				end
			end)
		end)
	end
	RunService.RenderStepped:Connect(function(dt: number)
		local character = player.Character
		local me = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		for _, npc in npcs do
			local target = 0
			if me then
				local offset = npc.Base:PointToObjectSpace(me.Position)
				if offset.Magnitude <= NEAR and offset.Z < 0 then
					target = math.clamp(math.atan2(-offset.X, -offset.Z), -MAX_TURN, MAX_TURN)
				end
			end
			npc.Yaw += (target - npc.Yaw) * math.min(1, dt * TURN_SPEED)
			npc.Root.CFrame = npc.Base * CFrame.Angles(0, npc.Yaw, 0)
			if npc.Waist and npc.WaistC0 then
				npc.Waist.C0 = npc.WaistC0 * CFrame.new(0, math.sin(os.clock() * 1.6) * BREATH, 0)
			end
		end
	end)
end

return NpcController
