--!strict
-- The terminal gates in the hangar. Boarding has no button: the glass doors slide open as soon as
-- someone who may use the terminal comes up to them, and stepping up to them (BoardDistance) puts that
-- player and their whole party in the boarding passage behind (the others from wherever they are in
-- the hangar); the doors close behind them. A short countdown runs there (BoardingStartsAt; the client shows it with a LEAVE button,
-- Remotes/BoardingLeave), then the group goes into one run. Each group in a passage only sees itself
-- (BoardingGroup, hidden on the client). Access is checked when boarding and again at entry
-- (RunService.EnterGroup); anyone who may not board is put back in front of the doors.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Shared = ReplicatedStorage.Shared
local Config = (require(Shared.Config) :: any).Terminals
local Progression = require(Shared.TerminalProgression)
local RunService = require(script.Parent.RunService) :: any
local PartyService = require(script.Parent.PartyService) :: any
local Feedback = require(script.Parent.Parent.Util.Feedback) :: any
local Gates = require(script.Parent.Parent.Util.TerminalGates)
local Pads = require(script.Parent.Parent.Util.DeparturePads)
local Teleport = require(script.Parent.Parent.Util.Teleport)
local TerminalService = {}
local Boarding = Config.Boarding
local boardingDoors: {[Model]: any} = {}

type Group = { id: number, gate: Model, departure: any, members: { Player }, startsAt: number }
local groups: { [number]: Group } = {}
local memberGroup: { [Player]: Group } = {}
local nextGroupId = 1
local lastRefusal: { [Player]: number } = {}
local gatesByStart: { [number]: Model } = {}
local lastPlay: { [Player]: number } = {}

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

local function alive(player: Player): boolean
	local humanoid=player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	return humanoid~=nil and humanoid.Health>0
end

local function rootOf(player: Player): BasePart?
	local character=player.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

-- The gate's own frame (TerminalBoardingGates builds it around this): +Z is the hangar side, the
-- boarding passage runs from the doors (Z = 0) back to Z = -21.
local function frameOf(gate: Model): CFrame
	local panel=gate.PrimaryPart :: BasePart
	return panel.CFrame*CFrame.new(0,-6.6,-0.7)
end

local function inPassage(gate: Model, position: Vector3): boolean
	local p=frameOf(gate):PointToObjectSpace(position)
	return math.abs(p.X)<Boarding.PassageHalfWidth and p.Z< -Boarding.PassageFrom and p.Z> -Boarding.PassageTo
		and p.Y> -2 and p.Y<20
end

local function nearDoors(gate: Model, position: Vector3): boolean
	local p=frameOf(gate):PointToObjectSpace(position)
	return math.abs(p.X)<Boarding.OpenHalfWidth and p.Z>= -Boarding.PassageFrom and p.Z<Boarding.OpenDistance
		and p.Y> -2 and p.Y<20
end

-- Right up at the doors: close enough to board.
local function atDoors(gate: Model, position: Vector3): boolean
	local p=frameOf(gate):PointToObjectSpace(position)
	return math.abs(p.X)<Boarding.BoardHalfWidth and p.Z>= -Boarding.PassageFrom and p.Z<Boarding.BoardDistance
		and p.Y> -2 and p.Y<20
end

-- Where the n-th member of a group stands in the passage, facing in.
local function passageSpot(gate: Model, n: number): CFrame
	local spot=Boarding.Spots[((n-1)%#Boarding.Spots)+1]
	local frame=frameOf(gate)
	local position=(frame*CFrame.new(spot.X,3,spot.Z)).Position
	return CFrame.lookAt(position,position+frame.LookVector)
end

-- In front of the doors, facing them.
local function frontSpot(gate: Model): CFrame
	local frame=frameOf(gate)
	local position=(frame*CFrame.new(0,3,Boarding.LeaveDistance)).Position
	local doors=(frame*CFrame.new(0,3,0)).Position
	return CFrame.lookAt(position,doors)
end

local function refuse(player: Player, reason: string)
	local now=os.clock()
	if now-(lastRefusal[player] or -math.huge)<Boarding.RefusalCooldown then return end
	lastRefusal[player]=now
	Feedback.Send(player,"PurchaseFailed",{reason=reason})
end

-- Why this player may not board from this terminal now (nil when they may).
local function refusal(player: Player, departure: any): string?
	local tutorial=player:GetAttribute("TutorialStep")
	if tutorial and tutorial~="Done" and tutorial~="Terminal" then return "FINISH THE HIGHLIGHTED TUTORIAL STEP FIRST" end
	if player:GetAttribute("DataLoaded")~=true or player:GetAttribute("RunId")~=nil or not alive(player)
		or RunService.IsInTransition(player) or player:GetAttribute("ExitBlackout")==true then return "" end
	if not Progression.IsUnlocked((player:GetAttribute("BestGate") :: number?) or 0,departure.StartGate) then
		return `REACH GATE {departure.UnlockGate} TO UNLOCK`
	end
	return nil
end

-- A party departs together: the doors stay shut while any member who would come lacks this terminal.
local function partyRefusal(player: Player, departure: any): string?
	local blockers=Progression.Blockers(PartyService.GetMembers(player),departure.StartGate)
	local index=table.find(blockers,player)
	if index then table.remove(blockers,index) end
	if #blockers==0 then return nil end
	return `LOCKED FOR {Progression.BlockerNames(blockers)}`
end

local function fullRefusal(player: Player, departure: any): string?
	return refusal(player,departure) or partyRefusal(player,departure)
end

local function clearBoarding(player: Player)
	memberGroup[player]=nil
	if player.Parent then
		player:SetAttribute("BoardingTerminal",nil)
		player:SetAttribute("BoardingGroup",nil)
		player:SetAttribute("BoardingStartsAt",nil)
	end
end

local function removeMember(group: Group, player: Player)
	local index=table.find(group.members,player)
	if index then table.remove(group.members,index) end
	clearBoarding(player)
	if #group.members==0 then groups[group.id]=nil end
end

local function putOutside(player: Player, gate: Model)
	local character=player.Character
	if character and alive(player) then task.spawn(Teleport.To,character,frontSpot(gate)) end
end

local function join(group: Group, player: Player)
	table.insert(group.members,player)
	memberGroup[player]=group
	player:SetAttribute("BoardingTerminal",group.departure.StartGate)
	player:SetAttribute("BoardingGroup",group.id)
	player:SetAttribute("BoardingStartsAt",group.startsAt)
end

local function bringIn(player: Player, gate: Model, n: number)
	local character=player.Character
	if character then task.spawn(Teleport.To,character,passageSpot(gate,n)) end
end

-- Someone stepped up to the doors (or got into the passage): they and every party member who may
-- come are put in the passage. A party already boarding takes them into its group instead, if they
-- may use its terminal. Returns whether the player is now boarding.
local function startBoarding(player: Player, gate: Model, departure: any): boolean
	local members=PartyService.GetMembers(player)
	for _,member in members do
		local existing=memberGroup[member]
		if existing then
			local why=refusal(player,existing.departure)
			if why~=nil then
				if why~="" then refuse(player,why) end
				return false
			end
			join(existing,player)
			bringIn(player,existing.gate,#existing.members)
			return true
		end
	end
	local group: Group={ id=nextGroupId, gate=gate, departure=departure, members={}, startsAt=workspace:GetServerTimeNow()+Boarding.Countdown }
	nextGroupId+=1
	groups[group.id]=group
	join(group,player)
	bringIn(player,gate,1)
	for _,member in members do
		if member==player or member.Parent~=Players then continue end
		local why=refusal(member,departure)
		if why==nil then
			join(group,member)
			bringIn(member,gate,#group.members)
		elseif why~="" then
			Feedback.Send(member,"PurchaseFailed",{reason=why})
		end
	end
	print(`[TerminalService] boarding group {group.id}: {#group.members} player(s) for gate {departure.StartGate}`)
	return true
end

local function launch(group: Group)
	groups[group.id]=nil
	local going={}
	for _,member in group.members do
		clearBoarding(member)
		if member.Parent==Players and refusal(member,group.departure)==nil then table.insert(going,member) end
	end
	local ok,result=pcall(RunService.EnterGroup,going,group.departure.StartGate)
	if not ok then warn(`[TerminalService] Boarding failed: {result}`) end
	local went: { Player }=if ok then result else {}
	for _,member in going do
		if not table.find(went,member) then putOutside(member,group.gate) end
	end
end

local function tick(gates: { Model })
	local now=workspace:GetServerTimeNow()
	-- Groups: anyone gone, dead or already in a run leaves; at zero, the rest go.
	for _,group in groups do
		for i=#group.members,1,-1 do
			local member=group.members[i]
			if member.Parent~=Players or not alive(member) or member:GetAttribute("RunId")~=nil then removeMember(group,member) end
		end
		if groups[group.id] and now>=group.startsAt then launch(group) end
	end
	for _,gate in gates do
		local departure=Progression.Find(gate:GetAttribute("TerminalStartGate"))
		if not departure then continue end
		local wanted=false
		for _,player in Players:GetPlayers() do
			local root=rootOf(player)
			if not root or player:GetAttribute("RunId")~=nil or memberGroup[player] or RunService.IsInTransition(player) then continue end
			local position=root.Position
			local why=fullRefusal(player,departure)
			if inPassage(gate,position) then
				if why==nil then
					if not startBoarding(player,gate,departure) then putOutside(player,gate) end
				else
					-- Slipped in behind someone else: back out, with the reason.
					putOutside(player,gate)
					if why~="" then refuse(player,why) end
				end
			elseif nearDoors(gate,position) then
				if why==nil then
					wanted=true
					-- Stepping up to them: in, and the doors shut behind the group.
					if atDoors(gate,position) then startBoarding(player,gate,departure) end
				elseif why~="" then
					refuse(player,why)
				end
			end
		end
		local state=boardingDoors[gate]
		if wanted then
			state.LastWanted=now
			setBoardingDoors(gate,true)
		elseif state.Open and now-(state.LastWanted or 0)>=Boarding.CloseDelay then
			setBoardingDoors(gate,false)
		end
	end
end

-- The deepest departure open to the player and every party member who would come with them.
local function bestCommon(player: Player): any?
	local members=PartyService.GetMembers(player)
	if not table.find(members,player) then table.insert(members,player) end
	return Progression.BestCommon(members)
end

-- The HUD chooses no gate; the server resolves the deepest departure open to the whole party.
function TerminalService.PlayBest(player: Player): boolean
	local now = os.clock()
	if now - (lastPlay[player] or -math.huge) < 1.5 then return false end
	lastPlay[player] = now
	if player:GetAttribute("TutorialStep") ~= "Done" then return false end
	if memberGroup[player] or player:GetAttribute("BoardingTerminal") ~= nil then return false end
	local departure = bestCommon(player)
	local gate = departure and gatesByStart[departure.StartGate]
	if not departure or not gate then return false end
	local why = fullRefusal(player, departure)
	if why ~= nil then
		if why ~= "" then refuse(player, why) end
		return false
	end
	return startBoarding(player, gate, departure)
end

function TerminalService.Init()
	local gates=Gates.Build(workspace:WaitForChild("Hangar") :: Model)
	for _, gate in gates do gatesByStart[gate:GetAttribute("TerminalStartGate") :: number] = gate end
	local play = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("PlayBestTerminal") :: RemoteEvent
	play.OnServerEvent:Connect(function(player: Player) TerminalService.PlayBest(player) end)
	for _,gate in gates do
		local state={Leaves={},Open=false,Version=0,LastWanted=0}
		boardingDoors[gate]=state
		gate:SetAttribute("BoardingOpen",false)
		for _,leaf in gate:GetChildren() do
			local distance=leaf:GetAttribute("BoardingSlide")
			if not distance then continue end
			for _,p in leaf:GetDescendants() do
				if p:IsA("BasePart") then table.insert(state.Leaves,{Part=p,Closed=p.CFrame,Distance=distance,Axis=leaf:GetAttribute("SlideAxis"),Solid=p.CanCollide}) end
			end
		end
	end
	task.spawn(function()
		while true do
			task.wait(Boarding.CheckInterval)
			local ok,failure=pcall(tick,gates)
			if not ok then warn(`[TerminalService] {failure}`) end
		end
	end)
	-- LEAVE during the countdown: only this player, back in front of the doors.
	local leave=(ReplicatedStorage:WaitForChild("Remotes") :: Folder):WaitForChild("BoardingLeave",10) :: RemoteEvent?
	if leave then
		leave.OnServerEvent:Connect(function(player: Player)
			local group=memberGroup[player]
			if not group then return end
			removeMember(group,player)
			putOutside(player,group.gate)
		end)
	else
		warn("[TerminalService] Remotes/BoardingLeave is missing (restart rojo serve): LEAVE will not work")
	end
	-- Access follows the deepest gate reached (BestGate, RecordService), extracted or not. The moment a
	-- run reaches a terminal's UnlockGate, the player hears of it; a snapshot taken at the start of each
	-- run keeps loading and /setgate from replaying old unlocks.
	local runStartBest: {[Player]: number} = {}
	-- DEPARTURES EXPRESS kiosks: their prompt takes a player from the far cells straight to where the
	-- doors of the deepest terminal open to their whole party. Checked here like any other request.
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
				or player:GetAttribute("BoardingTerminal")~=nil or memberGroup[player] or not alive(player) then return end
			local departure=bestCommon(player)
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
	Players.PlayerRemoving:Connect(function(player)
		lastPlay[player]=nil
		runStartBest[player]=nil
		lastRefusal[player]=nil
		local group=memberGroup[player]
		if group then removeMember(group,player) end
	end)
end

function TerminalService.Start() end
return TerminalService
