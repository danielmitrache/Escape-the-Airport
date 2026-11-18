--!strict
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local Shared = game.ReplicatedStorage.Shared
local Config = (require(Shared.Config) :: any).Terminals
local Progression = require(Shared.TerminalProgression)
local RunService = require(script.Parent.RunService) :: any
local PartyService = require(script.Parent.PartyService) :: any
local Feedback = require(script.Parent.Parent.Util.Feedback) :: any
local Gates = require(script.Parent.Parent.Util.TerminalGates)
local Pads = require(script.Parent.Parent.Util.DeparturePads)
local Teleport = require(script.Parent.Parent.Util.Teleport)
local TerminalService = {}
local lastAttempt: {[Player]: number} = {}
local pendingBoarding: {[Player]: boolean} = {}
local boardingDoors: {[Model]: any} = {}

local function setBoardingDoors(gate: Model,value: boolean)
	local state=boardingDoors[gate]
	if not state or state.Open==value then return end
	state.Open=value
	state.Version+=1
	local version=state.Version
	gate:SetAttribute("BoardingOpen",value)
	for _,leaf in state.Leaves do
		if leaf.Tween then leaf.Tween:Cancel() end
		leaf.Part.CanCollide=false
		local target=leaf.Closed+leaf.Axis*(if value then leaf.Distance else 0)
		local tween=TweenService:Create(leaf.Part,TweenInfo.new(0.65,Enum.EasingStyle.Quad,Enum.EasingDirection.InOut),{CFrame=target})
		leaf.Tween=tween
		if leaf.Solid then
			tween.Completed:Connect(function()
				if state.Version==version and not state.Open then leaf.Part.CanCollide=true end
			end)
		end
		tween:Play()
	end
end

local function nearGate(player: Player, gate: Model, distance: number): boolean
	local root=player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local humanoid=player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	return root~=nil and humanoid~=nil and humanoid.Health>0 and gate.PrimaryPart~=nil
		and (root.Position-gate.PrimaryPart.Position).Magnitude<=distance
end

local function alive(player: Player): boolean
	local humanoid=player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	return humanoid~=nil and humanoid.Health>0
end

-- ENTER: alone, or the leader with every party member in the hangar. Open real glass doors, then fade
-- into one run. Access is checked again at entry (RunService.EnterGroup).
local function board(player: Player, gate: Model)
	local tutorial = player:GetAttribute("TutorialStep")
	if tutorial and tutorial ~= "Done" and tutorial ~= "Terminal" then
		Feedback.Send(player,"PurchaseFailed",{reason="FINISH THE HIGHLIGHTED TUTORIAL STEP FIRST"})
		return
	end
	local clock=os.clock()
	if pendingBoarding[player] or clock-(lastAttempt[player] or 0)<0.7 then return end
	lastAttempt[player]=clock
	local humanoid=player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.SeatPart or player:GetAttribute("DataLoaded")~=true
		or player:GetAttribute("RunId")~=nil or not nearGate(player,gate,14) then return end
	local departure=Progression.Find(gate:GetAttribute("TerminalStartGate"))
	if not departure then return end
	-- No access of their own: say why and guide them (floor arrows) to the deepest terminal they can use.
	local best=(player:GetAttribute("BestGate") :: number?) or 0
	if not Progression.IsUnlocked(best,departure.StartGate) then
		Feedback.Send(player,"PurchaseFailed",{reason=`REACH GATE {departure.UnlockGate} TO UNLOCK`})
		local guide=Progression.BestUnlocked(best)
		if guide then Feedback.Send(player,"TerminalGuide",{gate=guide.StartGate}) end
		return
	end
	if PartyService.GetLeader(player)~=player then
		Feedback.Send(player,"PurchaseFailed",{reason="ONLY THE PARTY LEADER CAN DEPART"})
		return
	end
	local going={}
	for _,member in PartyService.GetMembers(player) do
		if member.Parent and member:GetAttribute("DataLoaded")==true and member:GetAttribute("RunId")==nil
			and not pendingBoarding[member] and alive(member) then
			table.insert(going,member)
		end
	end
	for _,member in going do
		if not Progression.IsUnlocked((member:GetAttribute("BestGate") :: number?) or 0, departure.StartGate) then
			Feedback.Send(player,"PurchaseFailed",{reason=if member==player then `REACH GATE {departure.UnlockGate} TO UNLOCK` else `{string.upper(member.DisplayName)} HAS NOT UNLOCKED THIS TERMINAL`})
			return
		end
	end
	for _,member in going do
		pendingBoarding[member]=true
		member:SetAttribute("BoardingTerminal",departure.StartGate)
	end
	gate:SetAttribute("BoardingUntil",workspace:GetServerTimeNow()+2)
	setBoardingDoors(gate,true)
	task.delay(0.4,function()
		for _,member in going do pendingBoarding[member]=nil end
		local ok,message=pcall(function()
			-- The leader must still be at the doors; the others come from wherever they are in the hangar.
			if nearGate(player,gate,14) then RunService.EnterGroup(going,departure.StartGate) end
		end)
		for _,member in going do
			if member.Parent then member:SetAttribute("BoardingTerminal",nil) end
		end
		if not ok then warn(`[TerminalService] Boarding failed: {message}`) end
	end)
	task.delay(2.2,function()
		if gate.Parent and workspace:GetServerTimeNow()>=((gate:GetAttribute("BoardingUntil") :: number?) or 0) then setBoardingDoors(gate,false) end
	end)
end

function TerminalService.Init()
	local gates=Gates.Build(workspace:WaitForChild("Hangar") :: Model)
	for _,gate in gates do
		local state={Leaves={},Open=false,Version=0}
		boardingDoors[gate]=state
		gate:SetAttribute("BoardingOpen",false)
		for _,leaf in gate:GetChildren() do
			local distance=leaf:GetAttribute("BoardingSlide")
			if not distance then continue end
			for _,p in leaf:GetDescendants() do
				if p:IsA("BasePart") then table.insert(state.Leaves,{Part=p,Closed=p.CFrame,Distance=distance,Axis=leaf:GetAttribute("SlideAxis"),Solid=p.CanCollide}) end
			end
		end
		local panel=gate.PrimaryPart :: BasePart
		;(panel:FindFirstChildOfClass("ProximityPrompt") :: ProximityPrompt).Triggered:Connect(function(player) board(player,gate) end)
		;(panel:FindFirstChildOfClass("ClickDetector") :: ClickDetector).MouseClick:Connect(function(player) board(player,gate) end)
	end
	-- Access follows the deepest gate reached (BestGate, RecordService), extracted or not. The moment a
	-- run reaches a terminal's UnlockGate, the player hears of it; a snapshot taken at the start of each
	-- run keeps loading and /setgate from replaying old unlocks.
	local runStartBest: {[Player]: number} = {}
	-- DEPARTURES EXPRESS kiosks: their prompt takes a player from the far cells straight to the front of
	-- their deepest unlocked terminal. Checked here like any other request.
	local lastPad: {[Player]: number} = {}
	local byStart: {[number]: Model}={}
	for _,gate in gates do byStart[gate:GetAttribute("TerminalStartGate") :: number]=gate end
	for _,prompt in Pads.Build(workspace:WaitForChild("Hangar") :: Model) do
		local post=prompt.Parent :: BasePart
		prompt.Triggered:Connect(function(player: Player)
			local character=player.Character
			local root=character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
			local now=os.clock()
			if not character or not root or now-(lastPad[player] or -math.huge)<Config.Pads.Cooldown then return end
			if (root.Position-post.Position).Magnitude>prompt.MaxActivationDistance+4 then return end
			if player:GetAttribute("DataLoaded")~=true or player:GetAttribute("RunId")~=nil
				or player:GetAttribute("BoardingTerminal")~=nil or pendingBoarding[player] or not alive(player) then return end
			local departure=Progression.BestUnlocked((player:GetAttribute("BestGate") :: number?) or 0)
			local gate=departure and byStart[departure.StartGate]
			local panel=gate and gate.PrimaryPart
			if not panel then return end
			lastPad[player]=now
			-- The panel faces into the wall (-LookVector is the hangar side).
			local front=panel.Position-panel.CFrame.LookVector*Config.Pads.Landing
			front=Vector3.new(front.X,root.Position.Y,front.Z)
			Teleport.To(character,CFrame.lookAt(front,Vector3.new(panel.Position.X,front.Y,panel.Position.Z)))
		end)
	end
	Players.PlayerRemoving:Connect(function(player) lastPad[player]=nil end)

	RunService.OnPlayerEnteredRun(function(_run, player)
		runStartBest[player]=(player:GetAttribute("BestGate") :: number?) or 0
	end)
	local function watch(player: Player)
		player:GetAttributeChangedSignal("BestGate"):Connect(function()
			local previous=runStartBest[player]
			if previous==nil or player:GetAttribute("RunId")==nil then return end
			local best=(player:GetAttribute("BestGate") :: number?) or 0
			for _,departure in Config.Departures do
				if departure.UnlockGate>previous and departure.UnlockGate<=best then
					Feedback.Send(player,"TerminalUnlocked",{name=departure.Name,gate=departure.StartGate,rarity=departure.Rarity})
				end
			end
			runStartBest[player]=math.max(previous,best)
		end)
	end
	Players.PlayerAdded:Connect(watch)
	for _,player in Players:GetPlayers() do watch(player) end
	Players.PlayerRemoving:Connect(function(player) runStartBest[player]=nil end)
	Players.PlayerRemoving:Connect(function(player) lastAttempt[player]=nil pendingBoarding[player]=nil end)
end

function TerminalService.Start() end
return TerminalService
