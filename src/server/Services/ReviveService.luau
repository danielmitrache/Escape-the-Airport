--!strict
-- Getting back up after fainting, where it happened, with everything carried. Two ways:
--   GUARDIAN ANGEL (pass): Perks Revives free revives per run, used at once;
--   SECOND WIND (product): a revive token, bought ahead or on the spot. A saved one is never used by
--   itself: the faint screen offers USE REVIVE (n LEFT) in place of the Robux price.
-- Solo waits 8 s. Co-op spectates immediately with a visible fallen body and 60 s for rescue.
-- After that minute only spectating remains, until GIVE UP or the last active teammate leaves.
-- Getting up: Malaise to ReviveMalaise and ReviveShieldSeconds in which nothing makes them faint.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AllConfig = require(Shared:WaitForChild("Config") :: ModuleScript) :: any
local Config = AllConfig.Monetization
local Coop = AllConfig.Coop
local Perks = require(Shared:WaitForChild("Perks") :: ModuleScript) :: any
local Services = script.Parent
local RunService = require(Services:WaitForChild("RunService") :: ModuleScript) :: any
local ExitService = require(Services:WaitForChild("ExitService") :: ModuleScript) :: any
local MalaiseService = require(Services:WaitForChild("MalaiseService") :: ModuleScript) :: any
local MonetizationService = require(Services:WaitForChild("MonetizationService") :: ModuleScript) :: any
local Feedback = require(Services.Parent:WaitForChild("Util"):WaitForChild("Feedback") :: ModuleScript) :: any

local FaintCauses = require(Shared:WaitForChild("FaintCauses") :: ModuleScript) :: any
local CardConfig = AllConfig.FaintCard
local SpectatorBody = require(Services.Parent.Util.SpectatorBody)
local DownedBody = require(Services.Parent.Util.DownedBody)
local Rooms = require(Services.RoomService) :: any

local ReviveService = {}

-- Free revives used in the current run, and players who gave up while down.
local used: { [Player]: number } = {}
local gaveUp: { [Player]: boolean } = {}
local teammateUsed: { [Player]: boolean } = {}
-- Native completion emits HoldEnded before Triggered, occasionally just short of five seconds
-- on the server. Preserve that finished input briefly, but never shorten the server's hold timer.
local HOLD_EVENT_GRACE = 0.2
type HelpHold = { since: number, ended: boolean?, completed: boolean? }
type Down = { run: any, prompt: ProximityPrompt?, holds: { [Player]: HelpHold }, deadline: number,
	spectating: boolean?, restoreBody: (() -> ())?, restorePose: (() -> ())?, reason: string?, where: Vector3? }
local down: { [Player]: Down } = {}

-- Every time a player faints for good (no revive), the client shows what got them, why and how
-- to beat it, over a shot of where they fell (FaintCardController), including repeated causes.
-- The run ends only once they press CONTINUE, or after CardConfig.MaxSeconds.
local cardDone: { [Player]: () -> () } = {}
local function explain(player: Player, reason: string?, where: Vector3?)
	local cause = FaintCauses.FromReason(reason)
	if not cause or not player.Parent then return end
	local done = false
	cardDone[player] = function() done = true end
	Feedback.Send(player, "FaintCard", { cause = cause, at = where })
	local untilTime = os.clock() + CardConfig.MaxSeconds
	while not done and player.Parent and os.clock() < untilTime do task.wait(0.1) end
	cardDone[player] = nil
end

local function clearDown(player: Player)
	local state = down[player]
	down[player] = nil
	if state and state.prompt then state.prompt:Destroy() end
	if state and state.restoreBody then state.restoreBody() end
	if state and state.restorePose then state.restorePose() end
	player.ReplicationFocus = nil
	player:SetAttribute("Spectating", nil)
	player:SetAttribute("SpectateTarget", nil)
	player:SetAttribute("TeammateReviveAvailable", nil)
	player:SetAttribute("CoopReviveOpen", nil)
	player:SetAttribute("DownedReason", nil)
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then root else nil
end
-- REVIVE pressed while down: the clock stops (left: the seconds it had) while the purchase window is
-- open, and for a while after a purchase, for the receipt. It never stops for longer than CHECKOUT_MAX.
type Checkout = { left: number, since: number, receiptBy: number? }
local checkouts: { [Player]: Checkout } = {}
local CHECKOUT_MAX = 120
local RECEIPT_WAIT = 20

local function secondWindId(): number
	for _, entry in Config.Products do
		if entry.Id == "SecondWind" then
			return entry.ProductId or 0
		end
	end
	return 0
end

local function setFrozen(player: Player, frozen: boolean)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		root.Anchored = frozen
	end
end

local function getUp(player: Player, how: string, destination: CFrame?)
	clearDown(player)
	if destination and player.Character then player.Character:PivotTo(destination) end
	player:SetAttribute("CoopDowned", nil)
	checkouts[player] = nil
	player:SetAttribute("DownedUntil", nil)
	player:SetAttribute("Downed", nil)
	setFrozen(player, false)
	MalaiseService.Set(player, Config.ReviveMalaise)
	player:SetAttribute("ReviveShieldUntil", workspace:GetServerTimeNow() + Config.ReviveShieldSeconds)
	Feedback.Send(player, "Revived", { how = how, shield = Config.ReviveShieldSeconds })
	print(`[ReviveService] {player.Name} got back up ({how})`)
end

-- Only standing teammates can be watched or used as a paid respawn destination.
local function targetsFor(player: Player, state: Down): { Player }
	local targets = {}
	for _, target in state.run.players do
		if target ~= player and target.Parent and RunService.GetRun(target) == state.run
			and target:GetAttribute("Downed") ~= true and not RunService.IsInTransition(target)
			and rootOf(target) then
			table.insert(targets, target)
		end
	end
	table.sort(targets, function(a: Player, b: Player) return a.UserId < b.UserId end)
	return targets
end

local function frontTarget(player: Player, state: Down): Player?
	local front: Player? = nil
	local furthest = -math.huge
	for _, target in targetsFor(player, state) do
		local index = Rooms.GetPlayerRoomIndex(state.run, target)
		if index and index > furthest then front, furthest = target, index end
	end
	return front
end

local function selectedTarget(player: Player, state: Down): Player?
	local targets = targetsFor(player, state)
	local selected = player:GetAttribute("SpectateTarget")
	for _, target in targets do
		if target.UserId == selected then player.ReplicationFocus = rootOf(target); return target end
	end
	local target = targets[1]
	player.ReplicationFocus = if target then rootOf(target) else nil
	player:SetAttribute("SpectateTarget", if target then target.UserId else nil)
	return target
end

local function selectTarget(player: Player, userId: unknown): boolean
	local state = down[player]
	if not state or not state.spectating or typeof(userId) ~= "number" then return false end
	for _, target in targetsFor(player, state) do
		if target.UserId == userId then
			player.ReplicationFocus = rootOf(target)
			player:SetAttribute("SpectateTarget", userId)
			return true
		end
	end
	return false
end

local function endSpectator(player: Player, state: Down)
	if down[player] ~= state or RunService.GetRun(player) ~= state.run then return end
	explain(player, state.reason, state.where)
	if down[player] ~= state or RunService.GetRun(player) ~= state.run then return end
	-- Bypass interception and debug invulnerability: this is the final end, not another hazard.
	RunService.End(player, "Fainted", state.reason or "could not return to the group")
end

local function reviveSpectator(player: Player): boolean
	local state = down[player]
	if not state or not state.spectating or gaveUp[player] or state.run.ended
		or RunService.IsInTransition(player) or workspace:GetServerTimeNow() >= state.deadline then return false end
	if player:GetAttribute("CoopReviveOpen") ~= true then return false end
	local target = frontTarget(player, state)
	local root = target and rootOf(target)
	local character = player.Character
	if not target or not root or not character or not rootOf(player)
		or target:GetAttribute("ExitBlackout") == true then return false end
	local wingIndex = target:GetAttribute("InWing")
	local wing = if wingIndex then state.run.wings:FindFirstChild(`Wing_{wingIndex}`) else nil
	local Mimic = require(Services.MimicService)
	if wingIndex and not wing then return false end
	if wing and wing:GetAttribute("Mimic") == true and not Mimic.CanEnterWing(wing) then return false end
	-- Use the exact teammate position (plus a small vertical offset), avoiding wall/edge offsets.
	local destination = require(Services.CleanerService).GetReviveCFrame(target) or root.CFrame
	if not MonetizationService.UseReviveToken(player) then return false end
	player:SetAttribute("InWing", wingIndex)
	if wing and wing:GetAttribute("Mimic") == true then Mimic.EnterWing(player, wing)
	else Mimic.LeaveWing(player) end
	if wing and wing:GetAttribute("Lab") == true then require(Services.LabService).EnterWing(player, wing) end
	-- Pose/body restoration precedes the destination; the anchored root prevents client rollback.
	getUp(player, "SecondWind", destination + Vector3.new(0, 0.5, 0))
	return true
end

local function startSpectating(player: Player, state: Down)
	if down[player] ~= state or not player.Parent or RunService.GetRun(player) ~= state.run then return end
	if state.spectating then return end
	state.spectating = true
	player:SetAttribute("CoopReviveOpen", true)
	player:SetAttribute("Spectating", true)
	checkouts[player], gaveUp[player] = nil, nil
	require(Services.CleanerService).ReleaseForSpectate(player)
	setFrozen(player, true)
	local character = player.Character
	if character then state.restorePose = DownedBody.LieDown(character) end
	selectedTarget(player, state)
	Feedback.Send(player, "Spectating", {})
	task.spawn(function()
		while down[player] == state and player.Parent and RunService.GetRun(player) == state.run do
			if gaveUp[player] then break end
			local target = selectedTarget(player, state)
			local now = workspace:GetServerTimeNow()
			local checkout = checkouts[player]
			if checkout and (now - checkout.since > CHECKOUT_MAX or (checkout.receiptBy and now > checkout.receiptBy)) then
				checkouts[player] = nil
			end
			if now < state.deadline then
				if reviveSpectator(player) then return end
			elseif player:GetAttribute("CoopReviveOpen") == true then
				-- Rescue expires once. It never starts a second timer or returns a spectator home.
				player:SetAttribute("CoopReviveOpen", nil)
				player:SetAttribute("DownedUntil", nil)
				player:SetAttribute("TeammateReviveAvailable", nil)
				teammateUsed[player] = true
				player:SetAttribute("TeammateReviveUsed", true)
				if state.prompt then state.prompt:Destroy(); state.prompt = nil end
				table.clear(state.holds)
				checkouts[player] = nil
				require(Services.MimicService).LeaveWing(player)
				player:SetAttribute("InWing", nil)
				if character then
					state.restoreBody = SpectatorBody.Hide(character)
					character:PivotTo(state.run.origin * CFrame.new(0, 100, 0))
				end
			end
			if not target then
				local revivable = false
				for _, member in state.run.players do
					local pending = down[member]
					-- Preserve a teammate travelling between rooms and the final rescue minute.
					if (member:GetAttribute("Downed") ~= true and (rootOf(member) or RunService.IsInTransition(member)))
						or (pending and now < pending.deadline) then
						revivable = true; break
					end
				end
				if not revivable then break end
			end
			task.wait(0.1)
		end
		if down[player] == state and player.Parent then endSpectator(player, state) end
	end)
end

-- Every hold is timed and revalidated by the server; client Triggered is never proof of 5 s.
local function canHelp(helper: Player, target: Player, state: Down): boolean
	local root, targetRoot = rootOf(helper), rootOf(target)
	if helper == target or down[target] ~= state or teammateUsed[target] or gaveUp[target]
		or target:GetAttribute("Downed") ~= true or helper:GetAttribute("Downed") == true
		or helper:GetAttribute("Hidden") == true or state.run.ended
		or RunService.GetRun(helper) ~= state.run or RunService.GetRun(target) ~= state.run
		or RunService.IsInTransition(helper) or RunService.IsInTransition(target)
		or helper:GetAttribute("InWing") ~= target:GetAttribute("InWing")
		or workspace:GetServerTimeNow() >= state.deadline
		or not root or not targetRoot or (root.Position - targetRoot.Position).Magnitude > Coop.ReviveDistance then return false end
	local humanoid = (helper.Character :: Model):FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.SeatPart ~= nil then return false end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { helper.Character :: Model, target.Character :: Model }
	return workspace:Raycast(root.Position, targetRoot.Position - root.Position, params) == nil
end

local function beginHelp(helper: Player, target: Player): boolean
	local state = down[target]
	if not state or not state.prompt or not canHelp(helper, target, state) then return false end
	-- Repeated begin events cannot restart or accelerate an existing hold.
	local hold = state.holds[helper]
	if not hold or hold.ended then state.holds[helper] = { since = os.clock() } end
	return true
end

local function finishHelp(helper: Player, target: Player, state: Down): boolean
	local hold = state.holds[helper]
	if not hold or (hold.ended and not hold.completed) or os.clock() - hold.since < Coop.ReviveHoldSeconds
		or not canHelp(helper, target, state) then return false end
	teammateUsed[target] = true
	target:SetAttribute("TeammateReviveUsed", true)
	getUp(target, "Teammate")
	return true
end

local function stopHelp(helper: Player, target: Player)
	local state = down[target]
	if not state or finishHelp(helper, target, state) then return end
	local hold = state.holds[helper]
	if not hold then return end
	hold.ended = true
	if os.clock() - hold.since < Coop.ReviveHoldSeconds - HOLD_EVENT_GRACE then
		state.holds[helper] = nil
		return
	end
	-- A real release without Triggered must still cancel. The captured identity prevents an old
	-- end event's delayed cleanup from deleting a newly restarted attempt.
	task.delay(HOLD_EVENT_GRACE, function()
		if down[target] == state and state.holds[helper] == hold and not hold.completed then
			state.holds[helper] = nil
		end
	end)
end

local function completeHelp(helper: Player, target: Player, state: Down)
	local hold = state.holds[helper]
	if not hold or os.clock() - hold.since < Coop.ReviveHoldSeconds - HOLD_EVENT_GRACE
		or not canHelp(helper, target, state) then return end
	hold.completed = true
	-- If the native timer finished a frame early, the server loop waits out the remaining time.
	finishHelp(helper, target, state)
end

local function offerHelp(player: Player, state: Down)
	local root = rootOf(player)
	if not root or teammateUsed[player] then return end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "TeammateRevive"
	prompt.ObjectText, prompt.ActionText = player.DisplayName, "Revive"
	prompt.HoldDuration, prompt.MaxActivationDistance = Coop.ReviveHoldSeconds, Coop.ReviveDistance
	prompt.RequiresLineOfSight = false -- server raycasts between both characters
	prompt:SetAttribute("ReviveTarget", player.UserId)
	state.prompt = prompt
	prompt.PromptButtonHoldBegan:Connect(function(helper: Player) beginHelp(helper, player) end)
	prompt.PromptButtonHoldEnded:Connect(function(helper: Player) stopHelp(helper, player) end)
	prompt.Triggered:Connect(function(helper: Player) completeHelp(helper, player, state) end)
	prompt.Parent = root
	player:SetAttribute("TeammateReviveAvailable", true)
	task.spawn(function()
		while down[player] == state and state.prompt and player.Parent do
			for helper in state.holds do
				if not canHelp(helper, player, state) then
					state.holds[helper] = nil
				elseif finishHelp(helper, player, state) then
					return
				end
			end
			task.wait(0.05)
		end
	end)
end

local function intercept(player: Player, reason: string): boolean
	local run = RunService.GetRun(player)
	if not run or run.tutorial then
		return false
	end
	local free = Perks.Get(player, "Revives") - (used[player] or 0)
	if free > 0 then
		used[player] = (used[player] or 0) + 1
		getUp(player, "GuardianAngel")
		return true
	end
	-- Saved revives (SECOND WIND tokens) are no longer used by themselves: the player goes down and
	-- chooses USE REVIVE on the faint screen (useRevive below). Only GUARDIAN ANGEL is automatic.
	-- Group identity is fixed at boarding, even after other members extract.
	player:SetAttribute("Downed", true)
	local group = (run.data.CoopGroupSize or 1) > 1
	local duration = if group then Coop.DownedSeconds else Config.DownedSeconds
	local deadline = workspace:GetServerTimeNow() + duration
	local fallenAt = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local state: Down = { run = run, prompt = nil, holds = {}, deadline = deadline, reason = reason,
		where = fallenAt and fallenAt.Position }
	down[player] = state
	player:SetAttribute("DownedDuration", duration)
	player:SetAttribute("DownedReason", reason)
	player:SetAttribute("CoopDowned", if group then true else nil)
	setFrozen(player, true)
	player:SetAttribute("DownedUntil", deadline)
	Feedback.Send(player, "Downed", { deadline = deadline, reason = reason, duration = duration, teammate = group and not teammateUsed[player] })
	gaveUp[player] = nil
	checkouts[player] = nil
	if group then
		startSpectating(player, state)
		offerHelp(player, state)
		return true
	end
	task.spawn(function()
		while down[player] == state and player.Parent and RunService.GetRun(player) == run
			and player:GetAttribute("Downed") == true and not gaveUp[player] do
			local now = workspace:GetServerTimeNow()
			local checkout = checkouts[player]
			if checkout then
				-- Stopped: the deadline moves with the clock.
				deadline = now + checkout.left
				player:SetAttribute("DownedUntil", deadline)
				state.deadline = deadline
				if now - checkout.since > CHECKOUT_MAX or (checkout.receiptBy and now > checkout.receiptBy) then
					checkouts[player] = nil
					Feedback.Send(player, "Downed", { deadline = deadline, reason = reason, duration = duration, teammate = group and not teammateUsed[player] })
				end
			elseif now >= deadline then
				break
			end
			task.wait(0.2)
		end
		if down[player] ~= state then return end
		-- Still down and frozen where they fell while the card is up.
		explain(player, reason, state.where)
		if down[player] ~= state then return end
		clearDown(player)
		player:SetAttribute("CoopDowned", nil)
		gaveUp[player] = nil
		checkouts[player] = nil
		player:SetAttribute("DownedUntil", nil)
		if player.Parent and player:GetAttribute("Downed") == true then
			player:SetAttribute("Downed", nil)
			setFrozen(player, false)
			ExitService.EndFaint(player, reason)
		end
	end)
	return true
end

-- USE REVIVE on the faint screen (solo) or while spectating (co-op): spends one saved revive.
local function useRevive(player: Player)
	if player:GetAttribute("Spectating") == true then reviveSpectator(player); return end
	local state = down[player]
	if not state or gaveUp[player] or checkouts[player] or RunService.IsInTransition(player)
		or workspace:GetServerTimeNow() >= state.deadline then return end
	if player:GetAttribute("Downed") == true and RunService.GetRun(player) and MonetizationService.UseReviveToken(player) then
		getUp(player, "SecondWind")
	end
end

-- A token bought while down gets the player up at once; bought any other time, it waits for the
-- next faint.
local function onReviveBought(player: Player)
	if player:GetAttribute("Spectating") == true then reviveSpectator(player); return end
	local state = down[player]
	local now = workspace:GetServerTimeNow()
	local checkout = checkouts[player]
	-- Checkout pauses solo's deadline immediately, even between the downed loop's timer ticks.
	local paused = checkout and now - checkout.since <= CHECKOUT_MAX
		and (not checkout.receiptBy or now <= checkout.receiptBy)
	if not state or gaveUp[player] or RunService.IsInTransition(player)
		or RunService.GetRun(player) ~= state.run or state.run.ended or not rootOf(player)
		or (now >= state.deadline and not paused) then return end
	if player:GetAttribute("Downed") == true and MonetizationService.UseReviveToken(player) then
		getUp(player, "SecondWind")
	end
end

function ReviveService.Init()
	ExitService.SetFaintInterceptor(intercept)
	local spectateRemote = ReplicatedStorage.Remotes:WaitForChild("SpectateTarget") :: RemoteEvent
	spectateRemote.OnServerEvent:Connect(function(player: Player, userId: unknown) selectTarget(player, userId) end)
	MonetizationService.OnReviveBought(onReviveBought)
	-- GIVE UP on the SECOND WIND window: no need to wait out the seconds.
	local remote = (ReplicatedStorage:WaitForChild("Remotes") :: Folder):WaitForChild("GiveUp") :: RemoteEvent
	remote.OnServerEvent:Connect(function(player: Player)
		if player:GetAttribute("Downed") == true then
			gaveUp[player] = true
		end
	end)
	local cardRemote = ReplicatedStorage.Remotes:WaitForChild("FaintCardDone") :: RemoteEvent
	cardRemote.OnServerEvent:Connect(function(player: Player)
		local finish = cardDone[player]
		if finish then finish() end
	end)
	-- Studio: /faintcard <cause> shows a cause's card here and now (nothing waits on it).
	if game:GetService("RunService"):IsStudio() then
		local command = Instance.new("TextChatCommand")
		command.Name, command.PrimaryAlias = "FaintCardCommand", "/faintcard"
		command.Triggered:Connect(function(source: TextSource, message: string)
			local player = Players:GetPlayerByUserId(source.UserId)
			local cause = string.match(message, "^%S+%s+(%a+)")
			if not player or not cause or not FaintCauses.Causes[cause] then
				local names = {}
				for key in FaintCauses.Causes do table.insert(names, key) end
				table.sort(names)
				warn(`[ReviveService] Usage: /faintcard <{table.concat(names, " | ")}>`)
				return
			end
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
			Feedback.Send(player, "FaintCard", { cause = cause, at = root and root.Position, preview = true })
		end)
		command.Parent = game:GetService("TextChatService")
	end
	local useRemote = ReplicatedStorage.Remotes:WaitForChild("UseRevive") :: RemoteEvent
	useRemote.OnServerEvent:Connect(useRevive)
	-- REVIVE on the faint screen: the server opens the purchase window, and stops the clock meanwhile.
	local buy = (ReplicatedStorage:WaitForChild("Remotes") :: Folder):WaitForChild("BuySecondWind") :: RemoteEvent
	buy.OnServerEvent:Connect(function(player: Player)
		local id = secondWindId()
		local state = down[player]
		if state and state.spectating and (player:GetAttribute("CoopReviveOpen") ~= true or not frontTarget(player, state)) then return end
		if gaveUp[player] or RunService.IsInTransition(player) then return end
		if player:GetAttribute("Downed") ~= true or checkouts[player] or id <= 0 or not RunService.GetRun(player) then
			return
		end
		local now = workspace:GetServerTimeNow()
		local deadline = if state and state.spectating then state.deadline else (player:GetAttribute("DownedUntil") :: number?) or (now + 3)
		if deadline <= now then return end
		checkouts[player] = { left = math.max(3, deadline - now), since = now }
		-- Co-op's rescue minute is fixed; late receipts remain credit for the next run.
		if not state or not state.spectating then Feedback.Send(player, "DownedPaused", {}) end
		local ok = pcall(MarketplaceService.PromptProductPurchase, MarketplaceService, player, id)
		if not ok then
			checkouts[player] = nil
		end
	end)
	MarketplaceService.PromptProductPurchaseFinished:Connect(function(userId: number, productId: number, purchased: boolean)
		local player = Players:GetPlayerByUserId(userId)
		local checkout = player and checkouts[player]
		if not player or not checkout or productId ~= secondWindId() then
			return
		end
		if purchased then
			-- Still stopped until the receipt gets them up (or RECEIPT_WAIT runs out).
			checkout.receiptBy = workspace:GetServerTimeNow() + RECEIPT_WAIT
		else
			-- Closed without buying: the clock runs again from where it stopped.
			checkout.receiptBy = workspace:GetServerTimeNow()
		end
	end)
	RunService.OnPlayerEnteredRun(function(_run, player: Player)
		used[player] = 0
		teammateUsed[player] = nil
		clearDown(player)
		player:SetAttribute("TeammateReviveUsed", nil)
		player:SetAttribute("DownedDuration", nil)
		player:SetAttribute("CoopDowned", nil)
		player:SetAttribute("Downed", nil)
		player:SetAttribute("ReviveShieldUntil", nil)
	end)
	RunService.OnPlayerLeftRun(function(run: any, player: Player)
		local wasSpectating = player:GetAttribute("Spectating") == true
		clearDown(player)
		checkouts[player], gaveUp[player] = nil, nil
		player:SetAttribute("Downed", nil)
		player:SetAttribute("CoopDowned", nil)
		player:SetAttribute("DownedUntil", nil)
		setFrozen(player, false)
		-- Detached/dead/extracted last standing member: end every spectator, including when
		-- another member is still down and could otherwise retain them for another minute.
		task.defer(function()
			-- A spectator giving up is not the final loss of an active teammate. Others may
			-- still watch a downed member whose own revival minute has not expired yet.
			if wasSpectating then return end
			for _, member in run.players do
				if member:GetAttribute("Downed") ~= true and not RunService.IsInTransition(member) and rootOf(member) then return end
			end
			for _, member in table.clone(run.players) do
				local state = down[member]
				if state and state.spectating then task.spawn(endSpectator, member, state) end
			end
		end)
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		cardDone[player] = nil
		clearDown(player)
		teammateUsed[player] = nil
		used[player], gaveUp[player], checkouts[player] = nil, nil, nil
	end)
end

-- Studio hooks exercise the same guards, cancellation and real server timer as the prompt.
function ReviveService.DebugHelp(helper: Player, target: Player, cancel: boolean?): boolean
	assert(game:GetService("RunService"):IsStudio(), "Studio only")
	if cancel then stopHelp(helper, target); return true end
	return beginHelp(helper, target)
end

function ReviveService.DebugSpectate(player: Player): boolean
	assert(game:GetService("RunService"):IsStudio(), "Studio only")
	local state = down[player]
	if not state or (state.run.data.CoopGroupSize or 1) <= 1 then return false end
	startSpectating(player, state)
	return true
end

function ReviveService.DebugSelectTarget(player: Player, userId: unknown): boolean
	assert(game:GetService("RunService"):IsStudio(), "Studio only")
	return selectTarget(player, userId)
end

function ReviveService.Start() end

return ReviveService
