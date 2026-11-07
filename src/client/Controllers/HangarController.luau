--!strict
-- The hangar side of the client: the run's HUD (Malaise, flashlight, keycards, pizza) only shows
-- inside a run, and coming back shows how the run ended. Lighting and the storm's loudness are
-- AtmosphereController's. The server owns RunId, LastRunResult and LastRunGate.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local RunUtil = require(Shared:WaitForChild("RunUtil") :: ModuleScript) :: any

local RUN_HUDS = { "MalaiseHUD", "FlashlightHUD", "KeycardHUD", "PizzaHUD", "SeatHUD", "SuitcaseHUD" }
local RESULT_SECONDS = 5
local RESULT_FADE = 0.6

local RESULTS = {
	Extracted = {
		title = "EXTRACTED",
		detail = "Back in the hangar from GATE %d",
		color = Color3.fromRGB(120, 220, 140),
	},
	Fainted = {
		title = "YOU FAINTED",
		detail = "Woke up in the hangar. You reached GATE %d",
		color = Color3.fromRGB(240, 110, 90),
	},
}

local HangarController = {}

local player: Player
local playerGui: PlayerGui
local resultVersion = 0

local function setRunHud(visible: boolean)
	for _, name in RUN_HUDS do
		local gui = playerGui:FindFirstChild(name) :: ScreenGui?
		if gui then
			gui.Enabled = visible
		end
	end
end

local function showResult()
	local kind = player:GetAttribute("LastRunResult") :: string?
	local gate = (player:GetAttribute("LastRunGate") :: number?) or 0
	local style = kind and RESULTS[kind]
	if not style then
		return
	end
	local card = playerGui:WaitForChild("ResultHUD"):WaitForChild("Card") :: Frame
	local title = card:WaitForChild("Title") :: TextLabel
	local detail = card:WaitForChild("Detail") :: TextLabel
	local stroke = card:WaitForChild("Stroke") :: UIStroke
	title.Text = style.title
	title.TextColor3 = style.color
	stroke.Color = style.color
	local brought = (player:GetAttribute("LastRunSuitcases") :: number?) or 0
	local lost = (player:GetAttribute("LastRunSuitcasesLost") :: number?) or 0
	local text = string.format(style.detail, gate)
	if brought > 0 then
		text ..= ` · {brought} suitcase{if brought == 1 then "" else "s"} to your cell`
	end
	if lost > 0 then
		text ..= ` · {lost} lost`
	end
	if player:GetAttribute("LastRunRecord") == true then
		text ..= " · NEW RECORD!"
	end
	detail.Text = text
	card.BackgroundTransparency = 0.15
	title.TextTransparency = 0
	detail.TextTransparency = 0
	stroke.Transparency = 0
	card.Visible = true

	resultVersion += 1
	local mine = resultVersion
	task.delay(RESULT_SECONDS, function()
		if mine ~= resultVersion then
			return
		end
		local info = TweenInfo.new(RESULT_FADE)
		TweenService:Create(card, info, { BackgroundTransparency = 1 }):Play()
		TweenService:Create(title, info, { TextTransparency = 1 }):Play()
		TweenService:Create(detail, info, { TextTransparency = 1 }):Play()
		TweenService:Create(stroke, info, { Transparency = 1 }):Play()
		task.wait(RESULT_FADE)
		if mine == resultVersion then
			card.Visible = false
		end
	end)
end

function HangarController.Start()
	player = Players.LocalPlayer
	playerGui = player:WaitForChild("PlayerGui") :: PlayerGui
	local wasInRun = false
	RunUtil.WatchMyRun(function(run: Instance?)
		setRunHud(run ~= nil)
		-- Back from a run, not just joined.
		if run == nil and wasInRun then
			-- The run's last attributes arrive with the RunId change; give them a moment.
			task.delay(0.2, showResult)
		end
		wasInRun = run ~= nil
	end)
	-- Some HUDs reset with the character and come back enabled.
	player.CharacterAdded:Connect(function()
		task.wait()
		setRunHud(RunUtil.GetMyRun() ~= nil)
	end)
end

return HangarController
