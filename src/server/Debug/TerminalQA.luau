--!strict
-- Run through RunTester so tests share the initialized game module environment.
local Services=script.Parent.Parent.Services
local Runs=require(Services.RunService) :: any
local Rooms=require(Services.RoomService) :: any
local Rules=require(game.ReplicatedStorage.Shared.TerminalProgression)
local QA={}

function QA.Generation(): any
	local report={}
	for _,start in {1,11,26,51,81} do
		local run=Runs.CreateDetached(start)
		assert(run,"No test run slot available")
		local ok,result=pcall(function()
			assert(Runs.GetGate(run)==start,"Wrong initial gate")
			assert(#run.rooms:GetChildren()==5,"Skipped rooms were generated")
			assert(not Rooms.GetRoom(run,start-1),"Earlier rooms exist")
			assert(Rooms.GetRoom(run,start):FindFirstChild("EntrancePlug"),"Arrival entrance not sealed")
			local finish=if start==1 then 20 else start+10
			Rooms.GenerateUpTo(run,finish)
			local exits={}
			for i=start,finish do
				local room=Rooms.GetRoom(run,i)
				assert(room,`Generation gap at {i}`)
				if Rules.RequiresExit(run,i) then
					assert(room:FindFirstChild("ExitDoor"),`Guaranteed exit missing at {i}`)
					table.insert(exits,i)
				end
				if start>1 and i<start+6 then assert(not room:FindFirstChild("ExitDoor"),`Early exit at {i}`) end
				if Rules.IsArrival(run,i) then
					assert(not room:FindFirstChild("Suitcase"),"Arrival loot")
					assert(not run.data.Keycards.locks[i],"Arrival door locked")
					assert(room:GetAttribute("Queue")~=true,"Arrival Queue")
					assert(room:GetAttribute("Dark")~=true,"Arrival dark")
					assert(not room:FindFirstChild("WingDoor"),"Arrival wing")
				end
			end
			return {Start=start,Rooms=#run.rooms:GetChildren(),GuaranteedExits=exits}
		end)
		Runs.DestroyDetached(run)
		assert(ok,tostring(result))
		table.insert(report,result)
		task.wait()
	end
	for _,test in {{19,11,false},{20,11,true},{34,26,false},{35,26,true},{59,51,false},{60,51,true},{89,81,false},{90,81,true},{100,50,false}} do
		assert(Rules.IsUnlocked(test[1],test[2])==test[3],"Unlock boundary mismatch")
	end
	assert(Rules.RewardGates(81,81)==0,"Arrival paid skipped gates")
	assert(Rules.RewardGates(81,90)==9,"Wrong advanced run payout")
	assert(Rules.RewardGates(1,20)==20,"Original gate-1 economy changed")
	return {Generation=report,UnlockAndRewardBoundaries="PASS"}
end

function QA.Integration(): any
	local player=game.Players:GetPlayers()[1]
	assert(player and player:GetAttribute("DataLoaded")==true,"A loaded Studio player is required")
	assert(not Runs.GetRun(player),"Leave the current run before integration QA")
	local attributes=player:GetAttributes()
	local arrival=player.Character and player.Character:GetPivot()
	local paid=0
	local report={}
	local ok,result=pcall(function()
		player:SetAttribute("BestExtractionGate",0)
		player:SetAttribute("TutorialStep","Done")
		assert(not Runs.Enter(player,81),"Locked departure admitted a player")
		assert(not Runs.Enter(player,12),"Unknown departure admitted a player")
		player:SetAttribute("DataLoaded",false)
		assert(not Runs.Enter(player,1),"Unloaded profile admitted a player")
		player:SetAttribute("DataLoaded",true)
		player:SetAttribute("BestExtractionGate",90)
		player:SetAttribute("TutorialStep","Terminal")
		assert(not Runs.Enter(player,11),"Tutorial escaped into an advanced terminal")
		player:SetAttribute("BestExtractionGate",0)
		player:SetAttribute("TutorialStep","Done")
		for _,test in {{1,20},{11,35},{26,60},{51,90},{81,95}} do
			local start,depth=test[1],test[2]
			assert(Runs.Enter(player,start),`Could not board gate {start}`)
			task.wait(1.6)
			local run=Runs.GetRun(player)
			assert(run and run.startGate==start and Runs.GetGate(run)==start,"Wrong arrival gate")
			local first=Rooms.GetRoom(run,start)
			local root=player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
			assert(root and (root.Position-first.PrimaryPart.Position).Magnitude<12,"Wrong arrival position")
			-- Simulate attained depth; generation and guaranteed exits are exercised separately above.
			run.state:SetAttribute("Gate",depth)
			player:SetAttribute("ReachedGate",depth)
			local kind=if start==81 then "Fainted" else "Extracted"
			local before=(player:GetAttribute("BestExtractionGate") :: number?) or 0
			local multiplier=require(game.ReplicatedStorage.Shared.Perks).Get(player,"MilesMult")
			local expected=math.floor(Rules.RewardGates(start,depth)*require(game.ReplicatedStorage.Shared.Config).Runs.MilesPerGate*(if kind=="Fainted" then 0.5 else 1)*multiplier)
			Runs.End(player,kind,"terminal integration QA")
			paid+=expected
			assert(player:GetAttribute("LastRunMiles")==expected,"Wrong end-of-run payment")
			assert(not Runs.GetRun(player),"Run survived extraction")
			assert(player:GetAttribute("BestExtractionGate")== (if kind=="Extracted" then depth else before),"Extraction progression mismatch")
			assert(Rules.IsUnlocked(player:GetAttribute("BestExtractionGate") :: number, start),"Death revoked terminal access")
			table.insert(report,{Start=start,Depth=depth,Result=kind,Reward=expected})
		end
		return {Security="PASS",ArrivalsAndExtractions=report,DeathPreservesUnlocks="PASS"}
	end)
	if Runs.GetRun(player) then
		while Runs.IsInTransition(player) do task.wait(0.1) end
		Runs.End(player,"Left","terminal QA cleanup")
	end
	local finalMiles=((player:GetAttribute("Miles") :: number?) or 0)-paid
	for name in player:GetAttributes() do if attributes[name]==nil then player:SetAttribute(name,nil) end end
	for name,value in attributes do player:SetAttribute(name,value) end
	player:SetAttribute("Miles",finalMiles)
	if arrival and player.Character then player.Character:PivotTo(arrival) end
	local profile=require(Services.DataService).GetProfile(player)
	if profile then
		profile.Data.BestExtractionGate=attributes.BestExtractionGate or 0
		profile.Data.BestGate=attributes.BestGate or 0
	end
	assert(ok,tostring(result))
	return result
end

function QA.Gallery(): any
	local h=workspace.Hangar
	-- {board, x, z}: west boards face +X, east boards -X.
	for _,test in {{"Leaderboard_Gate",-98,68},{"Leaderboard_Earners",-98,94},{"Leaderboard_Rarest",98,68},{"Leaderboard_Collectors",98,94}} do
		local cf=h.Leaderboards[test[1]]:GetBoundingBox()
		assert((cf.Position-Vector3.new(test[2],7.45,test[3])).Magnitude<0.01,`{test[1]} outside its side-wall records area`)
		for _,d in h.Leaderboards[test[1]]:GetDescendants() do
			if d:IsA("BasePart") and d:GetAttribute("Board") then assert(d.CFrame.LookVector.X*math.sign(-test[2])>0.99,`{test[1]} faces away from the hangar`) end
		end
	end
	assert(h:FindFirstChild("TerminalFrontage"),"Hangar frontage missing")
	assert(h.TerminalFrontage.NorthUpperWall.MaterialVariant==h.Shell.WallWest.MaterialVariant,"Original hangar wall finish was lost")
	for _,p in h.TerminalFrontage:GetChildren() do
		if p.Name=="SharedGateColumn" then assert(p.Size.Z>=6 and p.Position.Z+p.Size.Z/2> -72,"Gate divider has no depth") end
	end
	assert((h.Details.Clock.Position-Vector3.new(-76,34.5,-74.3)).Magnitude<0.01,"Wall clock is not above the left gate")
	assert(not h:FindFirstChild("TerminalGallery") and not h:FindFirstChild("TerminalEntrance"),"Old transfer hall remains")
	assert(not h.Shell:FindFirstChild("WallNorthL"),"Original wall still blocks gate openings")
	local count=0
	local themes={}
	for _,gate in h:GetChildren() do
		if gate:GetAttribute("TerminalStartGate") then
			count+=1
			assert(math.abs(gate.PrimaryPart.Position.Z+74.9)<0.01,"Gate is not integrated into the hangar wall")
			assert(not gate:FindFirstChild("PortalSurface",true),"A portal surface remains")
			assert(gate:FindFirstChild("LeftBoardingDoor") and gate:FindFirstChild("RightBoardingDoor"),"Glass boarding doors missing")
			assert(gate.LeftBoardingDoor.SlidingGlass.Material==Enum.Material.Glass,"Door must be glass")
			assert(gate:FindFirstChild("Status",true),"Personal unlock sign missing")
			assert(not gate:FindFirstChild("AircraftFuselage",true),"Cross-like glass emblem remains")
			local theme=gate:GetAttribute("BackdropTheme")
			assert(theme and not themes[theme],"Each gate needs a distinct passage scene")
			themes[theme]=true
		end
	end
	assert(count==5,"Expected five boarding gates")
	local player=game.Players:GetPlayers()[1]
	assert(player and player.Character and not Runs.GetRun(player),"Loaded player outside a run required")
	local original=player.Character:GetPivot()
	local ok,result=pcall(function()
		for _,start in {1,11,26,51,81} do
			local gate=h:FindFirstChild(if start==1 then "TerminalGate" else `TerminalGate_{start}`) :: Model
			local target=(gate.PrimaryPart :: BasePart).Position+Vector3.new(0,-2.5,4)
			local path=game:GetService("PathfindingService"):CreatePath({AgentRadius=2,AgentHeight=6,AgentCanJump=false})
			path:ComputeAsync(Vector3.new(0,4,50),target)
			assert(path.Status==Enum.PathStatus.Success,`No walking route from spawn to gate {start}`)
		end
		for _,board in h.Leaderboards:GetChildren() do
			local cf=board:GetBoundingBox()
			local path=game:GetService("PathfindingService"):CreatePath({AgentRadius=2,AgentHeight=6,AgentCanJump=false})
			-- In front of the board, towards the middle of the hangar.
			path:ComputeAsync(Vector3.new(0,4,50),Vector3.new(cf.X-6*math.sign(cf.X),4,cf.Z))
			assert(path.Status==Enum.PathStatus.Success,"Records area cannot be reached from spawn")
		end
		return {Boards="Rear side walls (west and east), facing inward",GlassBoardingGates=count,DirectGateRoutes="PASS",RecordsRoutes="PASS"}
	end)
	if player.Character then player.Character:PivotTo(original) end
	assert(ok,tostring(result))
	return result
end

return QA
