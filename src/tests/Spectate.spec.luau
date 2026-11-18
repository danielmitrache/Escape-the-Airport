--!strict
-- Standalone deterministic regression harness. The runner replaces LOAD_REVIVE_SERVICE with the
-- real ReviveService source inside loadService(); no copy of its state machine is tested here.
-- Roblox rendering/physics/replication are mocked and still require Studio playtesting.
local now = 0
local queue = {}
local errors = {}
local task = {}
function task.spawn(fn, ...)
	local co = coroutine.create(fn)
	table.insert(queue, { co = co, at = now, args = table.pack(...) })
end
task.defer = task.spawn
function task.wait(seconds) return coroutine.yield(seconds or 0.03) end
function task.delay(seconds, fn, ...)
	local args=table.pack(...)
	task.spawn(function() task.wait(seconds); fn(table.unpack(args,1,args.n)) end)
end
local function advance(seconds)
	local untilTime = now + seconds
	local steps = 0
	while true do
		table.sort(queue, function(a, b) return a.at < b.at end)
		local job = queue[1]
		if not job or job.at > untilTime then break end
		table.remove(queue, 1)
		now = math.max(now, job.at)
		local ok, delay = coroutine.resume(job.co, table.unpack(job.args or {}))
		assert(ok, tostring(delay))
		if coroutine.status(job.co) ~= "dead" then
			table.insert(queue, { co = job.co, at = now + (delay or 0.03) })
		end
		steps += 1
		assert(steps < 100000, "Scheduler loop")
	end
	now = untilTime
end
local os = { clock = function() return now end }
local function signal()
	local callbacks = {}
	return {
		Connect = function(_, fn) table.insert(callbacks, fn); return { Disconnect = function() end } end,
		Fire = function(_, ...) for _, fn in callbacks do fn(...) end end,
	}
end
local function object()
	local obj = { attributes = {}, Parent = true, destroyed = false }
	local changes = {}
	function obj:SetAttribute(key, value)
		local old = self.attributes[key]
		self.attributes[key] = value
		if old ~= value and changes[key] then changes[key]:Fire() end
	end
	function obj:GetAttributeChangedSignal(key)
		changes[key] = changes[key] or signal()
		return changes[key]
	end
	function obj:GetAttribute(key) return self.attributes[key] end
	function obj:Destroy() self.Parent, self.destroyed = nil, true end
	function obj:WaitForChild(key) return self[key] or key end
	return obj
end
local vec = {}
function vec:Dot(other) return self.X*other.X+self.Y*other.Y+self.Z*other.Z end
vec.__index = function(v, key)
	if key == "Magnitude" then return math.sqrt(v.X^2 + v.Y^2 + v.Z^2) end
	if key == "Unit" then local length=math.sqrt(v.X^2+v.Y^2+v.Z^2);return setmetatable({X=v.X/length,Y=v.Y/length,Z=v.Z/length},vec) end
	return vec[key]
end
local Vector3 = { new = function(x, y, z) return setmetatable({X=x, Y=y, Z=z}, vec) end }
Vector3.zero=Vector3.new(0,0,0)
local nativeTypeof=typeof
local function typeof(value) return if type(value)=="table" and getmetatable(value)==vec then "Vector3" else nativeTypeof(value) end
vec.__sub = function(a,b) return Vector3.new(a.X-b.X,a.Y-b.Y,a.Z-b.Z) end
vec.__add = function(a,b) return Vector3.new(a.X+b.X,a.Y+b.Y,a.Z+b.Z) end
local cf = {}
local CFrame = { new = function(x,y,z) return setmetatable({Position=Vector3.new(x,y,z)}, cf) end }
cf.__index=function(value,key) return if key=="Rotation" then value else nil end
CFrame.lookAt=function(origin,forward,up) return setmetatable({Position=origin,forward=forward,up=up},cf) end
cf.__mul = function(a,b) return CFrame.new(a.Position.X+b.Position.X,a.Position.Y+b.Position.Y,a.Position.Z+b.Position.Z) end
cf.__add = function(a,b) return CFrame.new(a.Position.X+b.X,a.Position.Y+b.Y,a.Position.Z+b.Z) end
local createdPrompts = {}
local Instance = { new = function()
	local prompt = object()
	prompt.PromptButtonHoldBegan, prompt.PromptButtonHoldEnded, prompt.Triggered = signal(), signal(), signal()
	table.insert(createdPrompts,prompt)
	return prompt
end }
local Enum = { RaycastFilterType = { Exclude = "Exclude" } }
local RaycastParams = { new = function() return {} end }
local raycastBlock = nil
local workspace = { GetServerTimeNow = function() return now end, Raycast = function() return raycastBlock end }
local Players = { list = {}, PlayerRemoving = signal(), PlayerAdded = signal() }
function Players:GetPlayers() return self.list end
function Players:GetPlayerByUserId(id)
	for _, player in self.list do if player.UserId == id then return player end end
	return nil
end
local Runs = { memberships = {}, entered = {}, left = {}, ends = {} }
function Runs.GetRun(player) return Runs.memberships[player] end
function Runs.IsInTransition(player) return player.transition == true end
function Runs.OnPlayerEnteredRun(fn) table.insert(Runs.entered, fn) end
function Runs.OnPlayerLeftRun(fn) table.insert(Runs.left, fn) end
function Runs.End(player, kind, reason)
	local run = Runs.memberships[player]
	if not run or player.transition then return end
	Runs.memberships[player], player.transition = nil, true
	table.remove(run.players, assert(table.find(run.players, player)))
	Runs.ends[player] = kind
	for _, fn in Runs.left do fn(run, player, kind) end
end
local Exits = { reasons = {} }
function Exits.SetFaintInterceptor(fn) Exits.intercept = fn end
function Exits.EndFaint(player, reason) Runs.End(player, "Fainted", reason) end
function Exits.Faint(player, reason)
	if player:GetAttribute("Downed") then return end
	Exits.reasons[player]=reason
	Exits.intercept(player, reason or "test hazard")
end
local Money = { bought = nil }
function Money.UseReviveToken(player)
	if player.tokens <= 0 then return false end
	player.tokens -= 1
	return true
end
function Money.OnReviveBought(fn) Money.bought = fn end
local function buyToken(player) player.tokens += 1; Money.bought(player) end
local function remote() return { OnServerEvent = signal() } end
local Remotes = object()
Remotes.GiveUp, Remotes.BuySecondWind, Remotes.SpectateTarget = remote(), remote(), remote()
Remotes.FaintCardDone = remote()
Remotes.CameraLook=remote()
local viewPackets={}
function Remotes.CameraLook:FireClient(watcher,...) table.insert(viewPackets,{watcher=watcher,args=table.pack(...)}) end
local prompted = 0
local Marketplace = { PromptProductPurchaseFinished = signal(), PromptProductPurchase = function() prompted += 1 end }
local Config = { Coop = { DownedSeconds=60, ReviveHoldSeconds=5, ReviveDistance=8,
	TogetherTick=1,MaxRoomGap=5,TogetherGraceSeconds=8,TogetherRisePerSecond=2,TogetherDoubleSeconds=4,TogetherMaxRise=100 },
	Malaise = {Max=100,RisePerSecond=.5,DarkRisePerSecond=1,Tick=.25},
	Monetization = { DownedSeconds=8, ReviveMalaise=30, ReviveShieldSeconds=5,
		Products = { { Id="SecondWind", ProductId=123 } } } }
Config.Coop.SpectateViewInterval,Config.Coop.SpectateMaxCameraDistance=.1,8
local modules = {
	Config = Config, RunService=Runs, ExitService=Exits, MonetizationService=Money,
	FaintCauses = { FromReason=function() return nil end, Causes={} },
	Perks = { Get=function(player,key) return if key=="Revives" then player.guardian or 0 else 1 end },
	GodMode = { IsActive=function(player) return player:GetAttribute("DebugGodMode")==true end },
	WardFixes = {}, DoorPlacement = {}, TerminalProgression = {},
	RunRevamp = { Difficulty=function() return {Malaise=1} end },
	ShopService = { GetBonus=function(player,key) return if key=="Malaise" then player.resistance or 0 else 0 end },
	MalaiseService = { Set=function(player,value) player:SetAttribute("Malaise",value) end },
	Feedback = { Send=function() end },
	SpectatorBody = { Hide=function(character)
		character.invisible=true
		return function() character.invisible=false end
	end },
	DownedBody = { LieDown=function(character)
		local original = character:FindFirstChild("HumanoidRootPart").CFrame
		character.prone = true
		character:FindFirstChildOfClass("Humanoid").Sit = false
		return function() character.prone = false; character:PivotTo(original) end
	end },
	RoomService = { GetPlayerRoomIndex=function(_, player) return player:GetAttribute("InWing") or player.roomIndex or 1 end,
		GetRoomAt=function() return nil end },
	CleanerService = { GetReviveCFrame=function() return nil end, ReleaseForSpectate=function() end },
	MimicService = { LeaveWing=function() end, CanEnterWing=function() return true end, EnterWing=function() return true end },
	LabService = { EnterWing=function() end },
}
local Services = object()
Services.Parent = object()
Services.Parent.Util = object()
Services.Parent.Util.Feedback, Services.Parent.Util.SpectatorBody = "Feedback", "SpectatorBody"
Services.Parent.Util.DownedBody, Services.RoomService = "DownedBody", "RoomService"
Services.Parent.Util.DoorPlacement = "DoorPlacement"
Services.RunService = "RunService"
Services.MimicService, Services.CleanerService, Services.LabService = "MimicService", "CleanerService", "LabService"
local Shared = object()
Shared.Config,Shared.RunRevamp,Shared.GodMode = "Config","RunRevamp","GodMode"
Shared.TerminalProgression = "TerminalProgression"
local Replicated = object()
Replicated.Shared, Replicated.Remotes = Shared, Remotes
local script = { Parent=Services }
local game = { GetService=function(_, name)
	return ({ Players=Players, ReplicatedStorage=Replicated, MarketplaceService=Marketplace,
		RunService={ IsStudio=function() return true end } })[name]
end }
local function require(name) return assert(modules[name], tostring(name)) end
local function loadService()
-- LOAD_REVIVE_SERVICE
end
local Revives = loadService()
Revives.Init()
local function loadExit()
-- LOAD_EXIT_SERVICE
end
local RealExits = loadExit()
RealExits.SetFaintInterceptor(function(player, reason) return Exits.intercept(player, reason) end)
local function loadBody()
-- LOAD_SPECTATOR_BODY
end
local realBody = loadBody()
local function loadTogether()
-- LOAD_TOGETHER_SERVICE
end
local Together = loadTogether()
Together.Init()
local function loadMalaise()
-- LOAD_MALAISE_SERVICE
end
local Malaise = loadMalaise()
local function loadView()
-- LOAD_SPECTATE_VIEW
end
local View=loadView()
View.Init()
function Runs.GetGate() return 1 end
local nextId = 0
local function makePlayer(run, x)
	nextId += 1
	local p = object()
	p.Name, p.DisplayName, p.UserId, p.tokens = `Player{nextId}`, `Player{nextId}`, nextId, 0
	table.insert(Players.list,p)
	Players.PlayerAdded:Fire(p)
	local root = {Position=Vector3.new(x,0,0), CFrame=CFrame.new(x,0,0), IsA=function() return true end}
	local humanoid = object()
	humanoid.Health = 100
	p.Character = { Parent=true, invisible=false,
		FindFirstChild=function() return root end, FindFirstChildOfClass=function() return humanoid end,
		PivotTo=function(_, to) root.CFrame,root.Position=to,to.Position end }
	Runs.memberships[p]=run
	table.insert(run.players,p)
	for _, fn in Runs.entered do fn(run,p) end
	return p,root
end
local function group(size)
	local run = {players={}, data={CoopGroupSize=size}, state=object(), origin=CFrame.new(0,2000,0),
		wings={FindFirstChild=function() return nil end}}
	local a,root = makePlayer(run,0)
	local b = if size>1 then makePlayer(run,2) else nil
	return a,b,run,root
end
local checks=0
local function check(condition, message) assert(condition, message); checks+=1 end

do -- Actual separation service: boundaries, grace, exponential pressure and per-player roles.
	local rear,front,run=group(2)
	front.roomIndex=6
	Together.DebugStep(run)
	check(not rear:GetAttribute("CoopGap"),"Exactly five rooms must not warn")
	front.roomIndex=7
	Together.DebugStep(run)
	check(rear:GetAttribute("CoopGap")==6 and rear:GetAttribute("CoopRear"),"Six-room separation not detected")
	check(front:GetAttribute("CoopFront") and front:GetAttribute("CoopRearNames")==rear.DisplayName,"Front did not learn who is behind")
	check(rear:GetAttribute("CoopPressure")==0 and not front:GetAttribute("CoopPressure"),"Pressure before grace or on front")
	advance(7.99);Together.DebugStep(run)
	check(rear:GetAttribute("CoopPressure")==0,"Grace shorter than eight seconds")
	advance(.02);Together.DebugStep(run)
	check(math.abs(rear:GetAttribute("CoopPressure")-2)<.01,"Initial pressure should be two per second")
	advance(4);Together.DebugStep(run)
	check(math.abs(rear:GetAttribute("CoopPressure")-4)<.01,"Pressure did not double after four seconds")
	local middle=makePlayer(run,4);middle.roomIndex=4
	Together.DebugStep(run)
	check(middle:GetAttribute("CoopGap")==6 and not middle:GetAttribute("CoopPressure"),"Middle should see warning without pressure")
	front.roomIndex=6;Together.DebugStep(run)
	check(not rear:GetAttribute("CoopPressure") and not front:GetAttribute("CoopGap"),"Regrouping did not clear warnings")
	front.roomIndex=8;Together.DebugStep(run)
	check(rear:GetAttribute("CoopPressure")==0,"New separation inherited old pressure")
	Exits.Faint(rear);Together.DebugStep(run)
	check(not rear:GetAttribute("CoopGap") and not front:GetAttribute("CoopGap"),"Downed member counted toward gap")
	Remotes.GiveUp.OnServerEvent:Fire(rear);advance(.3)
end
do -- Ties, wings, transitions and solo are handled without using maximum historical progress.
	local a,b,run=group(3)
	local c=makePlayer(run,4)
	b.roomIndex,c.roomIndex=10,1
	Together.DebugStep(run)
	check(a:GetAttribute("CoopRear") and c:GetAttribute("CoopRear"),"Tied rear members need the same pressure")
	check(b:GetAttribute("CoopRearNames"):find(c.DisplayName,1,true)~=nil,"Missing tied rear name")
	a:SetAttribute("InWing",6);c.roomIndex=6
	Together.DebugStep(run)
	check(not b:GetAttribute("CoopGap"),"Wing must count at its entrance gate")
	c.roomIndex=1;c.transition=true
	Together.DebugStep(run)
	check(not b:GetAttribute("CoopGap"),"Transitioning player counted toward separation")
	c.transition=nil
	Together.DebugStep(run)
	Runs.End(b,"Extracted","EXIT")
	check(not c:GetAttribute("CoopGap"),"Last front extraction left stale pressure")
	local solo,_,soloRun=group(1)
	Together.DebugStep(soloRun)
	check(not solo:GetAttribute("CoopGap"),"Solo was affected by Together")
end
do -- Real Malaise code applies pressure after upgrades and preserves the faint cause.
	local a,b,run=group(2)
	b.roomIndex=9;a.resistance=1
	Together.DebugStep(run);advance(8.01);Together.DebugStep(run)
	a:SetAttribute("Malaise",98.5)
	Malaise.DebugStep(a,1);advance(.01)
	check(a:GetAttribute("Downed"),"Resistance made separation pressure harmless")
	check(Exits.reasons[a]=="did not stay together with the group","Wrong separation faint cause")
	check(a:GetAttribute("DownedReason")=="did not stay together with the group","Separation reason missing from spectator HUD state")
	local before=a:GetAttribute("Malaise")
	Malaise.DebugStep(a,1)
	check(a:GetAttribute("Malaise")==before,"Downed Malaise did not stay frozen")
	check(not a:GetAttribute("CoopPressure"),"Downing did not immediately clear pressure")
	Remotes.GiveUp.OnServerEvent:Fire(a);advance(.3)
end
do -- Actual view relay only accepts finite, nearby camera data for the selected teammate.
	local a,b,run=group(3)
	local c=makePlayer(run,4)
	Exits.Faint(a)
	local origin=b.Character:FindFirstChild("Head").Position
	local forward,up=Vector3.new(0,0,-1),Vector3.new(0,1,0)
	check(View.DebugReport(b,origin,forward,up,70)==1,"Selected teammate view was not relayed")
	check(viewPackets[#viewPackets].watcher==a,"View leaked to a standing member")
	check(View.DebugReport(b,origin,forward,up,70)==0,"Camera relay ignored its rate limit")
	advance(.11)
	check(View.DebugReport(b,Vector3.new(999,0,0),forward,up,70)==0,"Remote camera position accepted")
	check(View.DebugReport(b,origin,Vector3.new(0/0,0,-1),up,70)==0,"NaN direction accepted")
	check(View.DebugReport(b,origin,forward,up,0/0)==0,"NaN FOV accepted")
	check(View.DebugReport(b,origin,forward,forward,70)==0,"Parallel camera axes accepted")
	check(View.DebugReport(b,origin,forward,nil,nil)==0,"Queue-only report relayed as spectator camera")
	check(View.DebugReport(c,c.Character:FindFirstChild("Head").Position,forward,up,70)==0,"Unselected teammate view relayed")
	check(Revives.DebugSelectTarget(a,c.UserId),"Could not switch camera target")
	advance(.11)
	check(View.DebugReport(c,c.Character:FindFirstChild("Head").Position,forward,up,80)==1,"Switched target's view not relayed")
	local solo,_,soloRun=group(1)
	check(View.DebugReport(solo,Vector3.zero,forward,up,70)==0,"Solo camera sent into co-op relay")
	Remotes.GiveUp.OnServerEvent:Fire(a);advance(.3)
end

do -- Native Studio order: HoldEnded immediately precedes Triggered at ~4.98 server seconds.
	local a,b=group(2)
	Exits.Faint(a)
	local prompt=createdPrompts[#createdPrompts]
	prompt.PromptButtonHoldBegan:Fire(b)
	advance(4.984)
	prompt.PromptButtonHoldEnded:Fire(b)
	prompt.Triggered:Fire(b)
	check(a:GetAttribute("Downed"),"Native completion bypassed five server seconds")
	advance(.1)
	check(not a:GetAttribute("Downed"),"Native HoldEnded-before-Triggered dropped the completed rescue")
end
do -- An interrupted near-complete hold still cancels, and its cleanup cannot erase a new hold.
	local a,b=group(2)
	Exits.Faint(a)
	local prompt=createdPrompts[#createdPrompts]
	prompt.PromptButtonHoldBegan:Fire(b)
	advance(4.984)
	prompt.PromptButtonHoldEnded:Fire(b)
	advance(.05)
	check(a:GetAttribute("Downed"),"Grace revived a cancelled hold without Triggered")
	prompt.PromptButtonHoldBegan:Fire(b)
	advance(.3)
	check(a:GetAttribute("Downed"),"Restart inherited elapsed time from the cancelled hold")
	advance(4.8)
	check(not a:GetAttribute("Downed"),"Old cancellation erased a restarted hold")
end
do -- Triggered alone and an early synthetic trigger cannot bypass the five seconds.
	local a,b=group(2)
	Exits.Faint(a)
	local prompt=createdPrompts[#createdPrompts]
	prompt.Triggered:Fire(b)
	advance(5.1)
	check(a:GetAttribute("Downed"),"Triggered without begin awarded a rescue")
	prompt.PromptButtonHoldBegan:Fire(b)
	advance(1)
	prompt.Triggered:Fire(b)
	prompt.PromptButtonHoldEnded:Fire(b)
	advance(5)
	check(a:GetAttribute("Downed"),"Early trigger was accepted as completed input")
	check(not a:GetAttribute("TeammateReviveUsed"),"Rejected input consumed rescue allowance")
end
do -- Keep checking walls/distance until the last server tick, even after native completion.
	local a,b=group(2)
	Exits.Faint(a)
	local prompt=createdPrompts[#createdPrompts]
	prompt.PromptButtonHoldBegan:Fire(b)
	advance(4.984)
	prompt.PromptButtonHoldEnded:Fire(b)
	prompt.Triggered:Fire(b)
	raycastBlock={}
	advance(.1)
	check(a:GetAttribute("Downed"),"Completed input bypassed a blocking wall")
	raycastBlock=nil
	check(Revives.DebugHelp(b,a),"Cannot restart after an interrupted native completion")
	advance(5.1)
	check(not a:GetAttribute("Downed"),"Valid rescue failed after wall was removed")
end
do -- Also accept the reverse event order without reducing the server duration.
	local a,b=group(2)
	Exits.Faint(a)
	local prompt=createdPrompts[#createdPrompts]
	prompt.PromptButtonHoldBegan:Fire(b)
	advance(4.984)
	prompt.Triggered:Fire(b)
	prompt.PromptButtonHoldEnded:Fire(b)
	check(a:GetAttribute("Downed"),"Reversed native events bypassed five server seconds")
	advance(.1)
	check(not a:GetAttribute("Downed"),"Reversed native completion did not revive")
end

do -- Solo and Guardian Angel remain immediate/8 seconds.
	local solo = group(1)
	Exits.Faint(solo)
	check(solo:GetAttribute("DownedDuration")==8,"Solo duration changed")
	advance(8.3)
	check(Runs.ends[solo]=="Fainted" and not solo:GetAttribute("Spectating"),"Solo entered spectate")
	local a = group(2)
	a.guardian=1
	Exits.Faint(a)
	check(not a:GetAttribute("Downed") and a:GetAttribute("Malaise")==30,"Guardian priority")
end
do -- Immediate spectate, a visible fallen body, and paid revive beside the front teammate.
	local a,b,run,root = group(2)
	a:SetAttribute("CarriedSuitcases","Epic,Rare")
	Exits.Faint(a)
	check(a:GetAttribute("Spectating")==true and Runs.GetRun(a)==run,"Spectate must begin immediately")
	check(a.Character.prone and not a.Character.invisible and root.Anchored,"Rescue body must be visible and prone")
	check(a:GetAttribute("CoopReviveOpen") and a:GetAttribute("DownedUntil")==now+60,"Rescue minute missing")
	check(not a:GetAttribute("TeammateReviveUsed"),"Spectating consumed the rescue allowance")
	check(Revives.DebugSelectTarget(a,b.UserId),"Valid teammate rejected")
	check(a.ReplicationFocus==b.Character:FindFirstChild("HumanoidRootPart"),"Streaming focus did not follow teammate")
	check(not Revives.DebugSelectTarget(a,a.UserId),"Self target accepted")
	local outsider=group(1)
	check(not Revives.DebugSelectTarget(a,outsider.UserId),"Foreign run accepted")
	b.transition = true
	b:SetAttribute("ExitBlackout",true)
	buyToken(a)
	advance(.3)
	check(a.tokens==1 and a:GetAttribute("Spectating"),"Token consumed during wing travel")
	b:SetAttribute("ExitBlackout",nil)
	b.transition = nil
	advance(.3)
	check(a.tokens==0 and not a:GetAttribute("Downed"),"Pending token did not revive on arrival")
	check(not a.Character.invisible and not root.Anchored,"Revive did not restore body")
	check(a.ReplicationFocus==nil,"Revive did not restore character streaming focus")
	check((root.Position-Vector3.new(2,.5,0)).Magnitude<.01,"Revive did not use followed teammate")
	check(a:GetAttribute("CarriedSuitcases")=="Epic,Rare","Revive lost luggage")
	check(not a:GetAttribute("TeammateReviveUsed"),"Paid revive consumed unused teammate rescue")
end
do -- At 60 seconds both rescue paths close; spectating has no second expiry.
	local a,b=group(2)
	Exits.Faint(a)
	Revives.DebugSpectate(a)
	advance(61)
	check(a:GetAttribute("Spectating")==true and not Runs.ends[a],"Rescue expiry ended spectating")
	check(not a:GetAttribute("CoopReviveOpen") and not a:GetAttribute("DownedUntil"),"Rescue timer remained open")
	check(a.Character.invisible,"Expired rescue retained a physical body")
	check(not Revives.DebugHelp(b,a),"Teammate rescued after the minute")
	buyToken(a)
	check(a.tokens==1 and a:GetAttribute("Spectating"),"Late paid revive bypassed expiry")
	advance(180)
	check(not Runs.ends[a] and a:GetAttribute("Spectating"),"Spectating gained another automatic timeout")
	Remotes.GiveUp.OnServerEvent:Fire(a); advance(.3)
end
do -- Give up, last extraction and all-down wipe.
	local a,b=group(2)
	Exits.Faint(a); Revives.DebugSpectate(a)
	Remotes.GiveUp.OnServerEvent:Fire(a)
	advance(.3)
	check(Runs.ends[a]=="Fainted","Give up failed")
	local c,d=group(2)
	Exits.Faint(c); Revives.DebugSpectate(c)
	Runs.End(d,"Extracted","EXIT")
	advance(.3)
	check(Runs.ends[c]=="Fainted","Last extraction retained spectator")
	local e,f=group(2)
	Exits.Faint(e); Exits.Faint(f)
	advance(61)
	check(Runs.ends[e]=="Fainted" and Runs.ends[f]=="Fainted","All-down group leaked")
	buyToken(e)
	check(e.tokens==1,"Late receipt consumed token after run ended")
end
do -- Hold cancellation is timed by the real service, not the mocked prompt.
	local a,b=group(2)
	Exits.Faint(a)
	check(Revives.DebugHelp(b,a),"Teammate hold could not start")
	advance(2)
	Revives.DebugHelp(b,a,true)
	advance(4)
	check(a:GetAttribute("Downed")==true,"Cancelled hold revived")
	check(Revives.DebugHelp(b,a),"Hold could not restart")
	advance(5.2)
	check(not a:GetAttribute("Downed"),"Five-second hold did not revive")
	check(not a.Character.prone and not a.Character.invisible,"Teammate rescue did not restore pose")
	check(a:GetAttribute("TeammateReviveUsed"),"Rescue allowance not consumed")
	Exits.Faint(a)
	check(a:GetAttribute("Spectating") and not Revives.DebugHelp(b,a),"Second teammate rescue allowed in one run")
end
do -- Selected target leaves: keep following another member in the same run.
	local a,b,run=group(3)
	local c,cRoot=makePlayer(run,7)
	Exits.Faint(a); Revives.DebugSpectate(a)
	check(Revives.DebugSelectTarget(a,c.UserId),"Cannot select second teammate")
	Runs.End(c,"Left","disconnect")
	advance(.3)
	check(a:GetAttribute("SpectateTarget")==b.UserId,"Disconnected target did not fall back")
	check(not Revives.DebugSelectTarget(a,0/0),"NaN target accepted")
	check(not Revives.DebugHelp(a,b),"Spectator could revive a teammate")
	Remotes.GiveUp.OnServerEvent:Fire(a)
	buyToken(a)
	check(a.tokens==1 and a:GetAttribute("Spectating"),"Receipt overrode accepted GIVE UP")
	advance(.3)
end
do -- Co-op checkout keeps the fixed minute; solo checkout still pauses the 8-second clock.
	local a,b=group(2)
	Exits.Faint(a); Revives.DebugSpectate(a)
	advance(10)
	local before=a:GetAttribute("DownedUntil")
	Remotes.BuySecondWind.OnServerEvent:Fire(a)
	advance(4)
	check(a:GetAttribute("DownedUntil")==before,"Co-op checkout extended the rescue minute")
	Marketplace.PromptProductPurchaseFinished:Fire(a.UserId,123,false)
	advance(.3)
	local resumed=a:GetAttribute("DownedUntil")
	advance(2)
	check(a:GetAttribute("DownedUntil")==resumed,"Cancelled purchase changed the rescue deadline")
	local previousPrompts=prompted
	Remotes.BuySecondWind.OnServerEvent:Fire(a)
	check(prompted==previousPrompts+1,"Cancelled co-op checkout blocked another purchase")
	Marketplace.PromptProductPurchaseFinished:Fire(a.UserId,123,false)
	advance(.3)
	buyToken(a)
	check(not a:GetAttribute("Spectating"),"Purchase after cancellation failed")
	local solo=group(1)
	Exits.Faint(solo)
	local soloDeadline=solo:GetAttribute("DownedUntil")
	Remotes.BuySecondWind.OnServerEvent:Fire(solo)
	advance(4)
	check(solo:GetAttribute("DownedUntil")>soloDeadline+3,"Solo checkout no longer pauses")
	Marketplace.PromptProductPurchaseFinished:Fire(solo.UserId,123,false)
	advance(9)
	check(Runs.ends[solo]=="Fainted","Solo checkout did not resume")
end
do -- Starting a hold near the deadline does not extend the rescue minute.
	local a,b=group(2)
	Exits.Faint(a)
	advance(57)
	check(Revives.DebugHelp(b,a),"Late rescue hold could not start")
	advance(5.2)
	check(a:GetAttribute("Downed") and a:GetAttribute("Spectating"),"Late hold extended rescue minute")
	check(not a:GetAttribute("TeammateReviveAvailable"),"Expired hold retained a rescue prompt")
	local previousPrompts=prompted
	Remotes.BuySecondWind.OnServerEvent:Fire(a)
	check(prompted==previousPrompts,"Purchase prompt opened after expiry")
end
do -- Respawn uses the furthest current room, even when watching a different teammate.
	local a,b,run,root=group(3)
	local c=makePlayer(run,20)
	b.roomIndex,c.roomIndex=2,8
	Exits.Faint(a)
	check(Revives.DebugSelectTarget(a,b.UserId),"Cannot watch rear teammate")
	buyToken(a)
	check((root.Position-Vector3.new(20,.5,0)).Magnitude<.01,"Paid respawn followed camera instead of front teammate")
	check(not a.Character.prone and not root.Anchored,"Paid respawn did not restore upright/unfreeze")
	local d,e,other,dRoot=group(3)
	local f=makePlayer(other,30)
	e.roomIndex,f.roomIndex=12,5
	e:SetAttribute("InWing",3)
	Exits.Faint(d);buyToken(d)
	check((dRoot.Position-Vector3.new(30,.5,0)).Magnitude<.01,"Wing ordering used historical progress")
end
do -- Downed GIVE UP must also win over a late receipt.
	local a,b=group(2)
	Exits.Faint(a)
	Remotes.GiveUp.OnServerEvent:Fire(a)
	buyToken(a)
	check(a.tokens==1 and a:GetAttribute("Downed"),"Downed GIVE UP consumed late token")
	advance(.3)
end
do -- One spectator leaving must not wipe another while an active member is still downed.
	local a,b,run=group(3)
	local c=makePlayer(run,3)
	Exits.Faint(a); Revives.DebugSpectate(a)
	Exits.Faint(b); Revives.DebugSpectate(b)
	Exits.Faint(c)
	Remotes.GiveUp.OnServerEvent:Fire(a)
	advance(.3)
	check(b:GetAttribute("Spectating")==true and not Runs.ends[b],"Spectator giving up wiped a revivable group")
	advance(61)
	check(Runs.ends[b]=="Fainted" and Runs.ends[c]=="Fainted","Final active loss did not release remaining spectators")
end
do -- Real body utility restores original flags, including descendants added during spectate.
	local function part(className)
		local p=object()
		p.Transparency,p.CanCollide,p.CanQuery,p.CanTouch,p.Enabled=.25,true,true,false,true
		p.IsA=function(_,name) return name==className end
		return p
	end
	local root,light,decal=part("BasePart"),part("Light"),part("Decal")
	local model={DescendantAdded=signal(),GetDescendants=function() return {root,light,decal} end}
	local restore=realBody.Hide(model)
	check(root.Transparency==1 and not root.CanCollide and not root.CanQuery,"Spectator physics not removed")
	check(not light.Enabled and decal.Transparency==1,"Spectator effects not hidden")
	local added=part("BasePart")
	model.DescendantAdded:Fire(added)
	check(added.Transparency==1,"New descendant visible during spectate")
	restore()
	check(root.Transparency==.25 and root.CanCollide and root.CanQuery and not root.CanTouch,"Original body flags not restored")
	check(light.Enabled and decal.Transparency==.25 and added.Transparency==.25,"Effects/new descendant not restored")
end
do -- A receipt can arrive before the next 0.2 s timer tick updates a paused solo deadline.
	local a = group(1)
	RealExits.Faint(a, "paused checkout race")
	advance(7.95)
	Remotes.BuySecondWind.OnServerEvent:Fire(a)
	now += 0.1 -- network event runs before the overdue timer coroutine
	buyToken(a)
	check(not a:GetAttribute("Downed") and a.tokens == 0, "Paused solo checkout rejected its valid revive between timer ticks")
	check(not a.Character:FindFirstChild("HumanoidRootPart").Anchored, "Paid revive left root anchored")
	advance(0.3)
	check(not Runs.ends[a], "Old downed coroutine ended a revived run")
end
do -- A character reset/despawn can precede run cleanup; preserve the paid token.
	for _, missing in { "character", "health", "root" } do
		local a = group(1)
		RealExits.Faint(a, "character disappearing during checkout")
		local character = a.Character
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		local findRoot = character.FindFirstChild
		if missing == "character" then a.Character = nil
		elseif missing == "health" then humanoid.Health = 0
		else character.FindFirstChild = function() return nil end end
		buyToken(a)
		check(a.tokens == 1 and a:GetAttribute("Downed"), "Consumed revive without a live " .. missing)
		a.Character, humanoid.Health, character.FindFirstChild = character, 100, findRoot
		Runs.End(a, "Fainted", "reset/despawn cleanup")
	end
end
do -- Real ExitService shields close together attacks and Guardian Angel precedes paid tokens.
	local a = group(1)
	a.guardian, a.tokens = 1, 2
	RealExits.Faint(a, "first hazard")
	check(a.tokens == 2 and not a:GetAttribute("Downed"), "Guardian consumed a paid token")
	local shield = a:GetAttribute("ReviveShieldUntil")
	for _ = 1, 5 do RealExits.Faint(a, "same-frame hazard") end
	check(a.tokens == 2 and a:GetAttribute("ReviveShieldUntil") == shield, "Shield consumed another revival")
	advance(5.01)
	RealExits.Faint(a, "hazard after shield")
	check(a.tokens == 1 and not a:GetAttribute("Downed"), "Shield never expired or Guardian was reused")
	Money.bought(a)
	check(a.tokens == 1, "Duplicate arrival callback consumed a second token")
	advance(5.01); RealExits.Faint(a, "last saved revive")
	check(a.tokens == 0 and not a:GetAttribute("Downed"), "Saved revive was not usable")
	advance(5.01); RealExits.Faint(a, "no revives remaining")
	check(a:GetAttribute("Downed") == true, "Exhausted revives left permanent immunity")
	Runs.End(a, "Fainted", "finish shield regression")
end
do -- A paid revive and a teammate finishing their hold can arrive in either order.
	local a,b = group(2)
	RealExits.Faint(a, "paid revive wins hold race")
	check(Revives.DebugHelp(b,a), "Teammate could not start rescue race")
	advance(4.99)
	buyToken(a)
	advance(0.2)
	check(not a:GetAttribute("Downed") and a.tokens == 0, "Paid rescue did not finish exactly once")
	check(not a:GetAttribute("TeammateReviveUsed"), "Losing teammate hold consumed its allowance")
	check(not a.Character.prone and not a.Character:FindFirstChild("HumanoidRootPart").Anchored, "Paid rescue retained downed pose")
	local c,d = group(2)
	RealExits.Faint(c, "teammate wins paid revive race")
	check(Revives.DebugHelp(d,c), "Teammate could not start opposite rescue race")
	advance(5.1)
	buyToken(c)
	check(not c:GetAttribute("Downed") and c.tokens == 1, "Late paid token was consumed after teammate rescue")
	check(c:GetAttribute("TeammateReviveUsed"), "Completed teammate rescue did not use its allowance")
end
print(`PASS: {checks} assertions against real revive, exit guards, separation, Malaise and camera services (mock Roblox boundary)`)
return { Checks = checks, Result = "PASS" }
