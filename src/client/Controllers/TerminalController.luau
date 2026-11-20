--!strict
-- Unlock displays are personal. Entry remains server-authoritative.
local Players=game:GetService("Players")
local RunService=game:GetService("RunService")
local Shared=game.ReplicatedStorage.Shared
local Progression=require(Shared.TerminalProgression)
local Config=(require(Shared.Config) :: any).Terminals
local Feedback=require(script.Parent.FeedbackController) :: any
local Guide=require(script.Parent.TerminalGuide)
local DottedArc=require(Shared.DottedArc)
local Controller={}

function Controller.Start()
	local player=Players.LocalPlayer
	task.spawn(function()
		local hangar=workspace:WaitForChild("Hangar")
		local gates: {any}={}
		for _,departure in Config.Departures do
			local model=hangar:WaitForChild(if departure.StartGate==1 then "TerminalGate" else `TerminalGate_{departure.StartGate}`,30) :: Model?
			if not model then continue end
			local status=model:FindFirstChild("Status",true) :: TextLabel
			local prompt=model.PrimaryPart and model.PrimaryPart:FindFirstChildOfClass("ProximityPrompt")
			local motions,emitters,lights={},{},{}
			for _,child in model:GetDescendants() do
				local speed=child:GetAttribute("TerminalOrbit")
				if child:IsA("Model") and speed then
					table.insert(motions,{Object=child,Origin=child:GetPivot(),Speed=speed,Kind="orbit"})
				elseif child:IsA("Model") and child:GetAttribute("TerminalBob") then
					table.insert(motions,{Object=child,Origin=child:GetPivot(),Speed=child:GetAttribute("TerminalBob"),Kind="bob"})
				elseif child:IsA("BasePart") and child:GetAttribute("TerminalFloat") then
					table.insert(motions,{Object=child,Origin=child.CFrame,Speed=child:GetAttribute("TerminalFloat"),Kind="float"})
				elseif child:IsA("BasePart") and child:GetAttribute("TerminalScan") then
					table.insert(motions,{Object=child,Origin=child.CFrame,Speed=child:GetAttribute("TerminalScan"),Kind="scan"})
				elseif child:IsA("BasePart") and child:GetAttribute("TerminalTwinkle") then
					table.insert(motions,{Object=child,Speed=child:GetAttribute("TerminalTwinkle"),Kind="twinkle"})
				elseif child:IsA("BasePart") and child:GetAttribute("TerminalPulse") then
					table.insert(motions,{Object=child,Speed=child:GetAttribute("TerminalPulse"),Kind="pulse"})
				elseif child:IsA("BasePart") and child:GetAttribute("TerminalTravel") then
					table.insert(motions,{Object=child,Origin=child.CFrame,Travel=child:GetAttribute("TerminalTravel"),Speed=child:GetAttribute("TravelSpeed") or 0.15,Phase=child:GetAttribute("TravelPhase") or 0,Kind="travel"})
				elseif child:IsA("TextLabel") and child:GetAttribute("TerminalTextFlicker") then
					table.insert(motions,{Object=child,Speed=child:GetAttribute("TerminalTextFlicker"),Kind="text"})
				elseif child:IsA("ParticleEmitter") then
					table.insert(emitters,child)
				elseif child:IsA("PointLight") and child:GetAttribute("TerminalLight") then
					table.insert(lights,{Object=child,Base=child:GetAttribute("TerminalLightBase") or child.Brightness})
				end
			end
			-- What goes dark while the terminal is locked: its boarding passage and scene behind the glass,
			-- and every glowing accent on the frontage. Originals are kept to light it up again.
			local dims,screens={},{}
			for _,child in model:GetDescendants() do
				if child:IsA("BasePart") and child~=model.PrimaryPart then
					local scene=child:FindFirstAncestor("GateBackdrop")~=nil
					local passage=string.find(child.Name,"Passage")~=nil
					if scene or passage or child.Material==Enum.Material.Neon then
						table.insert(dims,{Part=child,Color=child.Color,Material=child.Material})
					end
				elseif child:IsA("SurfaceGui") and child:FindFirstAncestor("GateBackdrop") then
					table.insert(screens,child)
				end
			end
			-- The downlight over the doors lives on the shared frontage (TerminalGallery), above this gate.
			local frontLights={}
			local frontage=hangar:WaitForChild("TerminalFrontage",30)
			local gateX=(model.PrimaryPart :: BasePart).Position.X
			for _,child in if frontage then frontage:GetChildren() else {} do
				if child:IsA("BasePart") and (child.Name=="GateDownlight" or child.Name=="GateDiffuser") and math.abs(child.Position.X-gateX)<3 then
					table.insert(dims,{Part=child,Color=child.Color,Material=child.Material})
					local light=child:FindFirstChildOfClass("PointLight")
					if light then table.insert(frontLights,light) end
				end
			end
			-- The big GATE XX sign reads LOCKED, in red, while locked.
			local number=model:FindFirstChild("GateNumber",true) :: TextLabel?
			local panel=model.PrimaryPart :: BasePart
			local floorFrame=panel.CFrame*CFrame.new(0,-6.6,-0.7)
			local marks=DottedArc.Build(model,"BoardingMarks",floorFrame*CFrame.new(0,0,1.3)*CFrame.Angles(0,math.pi,0),7.5,Config.Boarding.BoardDistance-1.3,departure.Color,hangar,true)
			table.insert(gates,{Model=model,Departure=departure,Status=status,Prompt=prompt,Motions=motions,Emitters=emitters,Lights=lights,Dims=dims,Screens=screens,Locked=false,Marks=marks,
				FrontLights=frontLights,Number=number,NumberText=number and number.Text,NumberColor=number and number.TextColor3})
		end
		-- The other party members in this server (PartyMembers holds every member's UserId).
		local function partyOthers(): { Player }
			local others={}
			for id in string.gmatch((player:GetAttribute("PartyMembers") :: string?) or "","[^,]+") do
				local member=Players:GetPlayerByUserId(tonumber(id) or 0)
				if member and member~=player then table.insert(others,member) end
			end
			return others
		end
		local function setLocked(gate: any,locked: boolean)
			if gate.Locked==locked then return end
			gate.Locked=locked
			for _,dim in gate.Dims do
				dim.Part.Material=if locked and dim.Material==Enum.Material.Neon then Enum.Material.SmoothPlastic else dim.Material
				dim.Part.Color=if locked then dim.Color:Lerp(Color3.new(0,0,0),0.82) else dim.Color
			end
			for _,screen in gate.Screens do screen.Enabled=not locked end
			for _,light in gate.FrontLights do light.Enabled=not locked end
			if gate.Number then
				gate.Number.Text=if locked then "LOCKED" else gate.NumberText
				gate.Number.TextColor3=if locked then Color3.fromRGB(235,52,52) else gate.NumberColor
			end
		end
		-- Over the deepest terminal the player can use: where to go next (a friend was lost after the
		-- tutorial). Hangar only.
		local marker=Instance.new("BillboardGui")
		marker.Name="NextDepartureMarker"
		-- Sized in studs (scale), so it keeps its size in the world instead of growing on screen with distance.
		marker.Size,marker.AlwaysOnTop,marker.LightInfluence=UDim2.fromScale(15,7.7),true,0
		marker.StudsOffsetWorldSpace,marker.MaxDistance=Vector3.new(0,19.7,4),400
		marker.ResetOnSpawn=false
		local markerText=Instance.new("TextLabel")
		markerText.Name,markerText.BackgroundTransparency,markerText.Size="Label",1,UDim2.fromScale(1,0.36)
		markerText.Font,markerText.TextScaled,markerText.Text=Enum.Font.FredokaOne,true,"YOUR NEXT RUN"
		markerText.TextColor3,markerText.TextStrokeTransparency=Color3.new(1,1,1),0.2
		markerText.Parent=marker
		local markerArrow=Instance.new("TextLabel")
		markerArrow.Name,markerArrow.BackgroundTransparency="Arrow",1
		markerArrow.Position,markerArrow.Size=UDim2.fromScale(0,0.36),UDim2.fromScale(1,0.64)
		markerArrow.Font,markerArrow.TextScaled,markerArrow.Text=Enum.Font.FredokaOne,true,"▼"
		markerArrow.TextStrokeTransparency=0.2
		markerArrow.Parent=marker
		marker.Parent=player:WaitForChild("PlayerGui")
		local markedGate: any=nil
		local function refresh()
			local loaded=player:GetAttribute("DataLoaded")==true
			markedGate=nil
			local best=(player:GetAttribute("BestGate") :: number?) or 0
			local others=partyOthers()
			local size=if #others>0 then #others+1 else 0
			local follower=size>1 and player:GetAttribute("PartyLeader")~=player.UserId
			for _,gate in gates do
				local departure=gate.Departure
				local own=Progression.IsUnlocked(best,departure.StartGate)
				-- A party departs together: open only when every member who would come has it unlocked.
				local blockers=if own then Progression.Blockers(others,departure.StartGate) else {}
				local unlocked=own and #blockers==0
				local showMarks=loaded and unlocked and player:GetAttribute("RunId")==nil
				if gate.MarksVisible~=showMarks then
					gate.MarksVisible=showMarks
					for _,dot in gate.Marks:GetChildren() do (dot :: BasePart).Transparency=if showMarks then 0 else 1 end
				end
				setLocked(gate,loaded and not unlocked)
				if unlocked and (not markedGate or markedGate.Departure.StartGate<departure.StartGate) then markedGate=gate end
				gate.Status.Text=if not loaded then "LOADING YOUR DEPARTURES..." elseif unlocked and gate.Model:GetAttribute("BoardingOpen")==true then "BOARDING  /  PLEASE STAND CLEAR" elseif unlocked then "WALK IN TO BOARD  /  ACCESS PERMANENT" elseif own then `LOCKED FOR {Progression.BlockerNames(blockers)}` else `REACH GATE {departure.UnlockGate} TO UNLOCK`
				gate.Status.TextColor3=if unlocked then departure.Color elseif own then Color3.fromRGB(235,52,52) else Color3.fromRGB(205,210,224)
				if gate.Prompt then
					gate.Prompt.ActionText=if not unlocked then "LOCKED" elseif follower then "LEADER DEPARTS" elseif size>1 then `ENTER WITH PARTY ({size})` else "ENTER"
					gate.Prompt.ObjectText=if unlocked then `{departure.Name} - GATE {departure.StartGate}` elseif own then `Locked for {Progression.BlockerNames(blockers)}` else `Reach gate {departure.UnlockGate} to unlock`
					gate.Prompt.Enabled=loaded and player:GetAttribute("RunId")==nil and player:GetAttribute("BoardingTerminal")==nil
				end
			end
			marker.Adornee=if markedGate then markedGate.Model.PrimaryPart else nil
			marker.Enabled=loaded and markedGate~=nil and player:GetAttribute("RunId")==nil
			if markedGate then
				markerText.TextColor3=markedGate.Departure.Color:Lerp(Color3.new(1,1,1),0.35)
				markerArrow.TextColor3=markedGate.Departure.Color
			end
		end
		player:GetAttributeChangedSignal("BestGate"):Connect(refresh)
		player:GetAttributeChangedSignal("DataLoaded"):Connect(refresh)
		player:GetAttributeChangedSignal("RunId"):Connect(refresh)
		player:GetAttributeChangedSignal("BoardingTerminal"):Connect(refresh)
		-- What the other members have unlocked, and whether they would come now, changes the doors too.
		local memberWatch: { RBXScriptConnection }={}
		local function watchParty()
			for _,connection in memberWatch do connection:Disconnect() end
			table.clear(memberWatch)
			for _,member in partyOthers() do
				for _,name in { "BestGate", "RunId", "DataLoaded" } do
					table.insert(memberWatch,member:GetAttributeChangedSignal(name):Connect(refresh))
				end
			end
			refresh()
		end
		player:GetAttributeChangedSignal("PartyMembers"):Connect(watchParty)
		Players.PlayerRemoving:Connect(function() task.defer(watchParty) end)
		watchParty()
		player:GetAttributeChangedSignal("PartyLeader"):Connect(refresh)
		for _,gate in gates do gate.Model:GetAttributeChangedSignal("BoardingOpen"):Connect(refresh) end
		refresh()
		local elapsed=0
		local epoch=workspace:GetServerTimeNow()
		RunService.Heartbeat:Connect(function(dt)
			elapsed+=dt
			if elapsed<0.04 then return end
			elapsed=0
			local root=player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
			local inHangar=root~=nil and player:GetAttribute("RunId")==nil
			local t=workspace:GetServerTimeNow()-epoch
			marker.StudsOffsetWorldSpace=Vector3.new(0,19.7+math.abs(math.sin(t*2.6))*1.2,4)
			for _,gate in gates do
				local distance=if root then (root.Position-(gate.Model.PrimaryPart :: BasePart).Position).Magnitude else math.huge
				local active=inHangar and distance<115 and not gate.Locked
				for _,emitter in gate.Emitters do
					if emitter.Enabled~=active then emitter.Enabled=active if not active then emitter:Clear() end end
				end
				for _,light in gate.Lights do
					light.Object.Enabled=active
					if active then light.Object.Brightness=light.Base*(0.92+math.sin(t*1.4+gate.Departure.StartGate)*0.08) end
				end
				if not active then continue end
				for _,motion in gate.Motions do
					if motion.Kind=="float" then
						motion.Object.CFrame=motion.Origin*CFrame.new(0,math.sin(t*1.2+motion.Speed)*0.22,0)
					elseif motion.Kind=="bob" then
						motion.Object:PivotTo(motion.Origin*CFrame.new(0,math.sin(t*1.1+motion.Speed)*0.32,0)*CFrame.Angles(0,math.sin(t*0.4+motion.Speed)*0.1,0))
					elseif motion.Kind=="scan" then
						motion.Object.CFrame=motion.Origin*CFrame.new(0,math.sin(t*0.35+motion.Speed)*4.5,0)
						motion.Object.Transparency=0.6+math.sin(t*0.5+motion.Speed)*0.15
					elseif motion.Kind=="twinkle" then
						motion.Object.Transparency=0.2+(math.sin(t*1.1+motion.Speed)+1)*0.25
					elseif motion.Kind=="pulse" then
						motion.Object.Transparency=0.1+(math.sin(t*1.5+motion.Speed)+1)*0.22
					elseif motion.Kind=="travel" then
						motion.Object.CFrame=motion.Origin*CFrame.new(motion.Travel*((t*motion.Speed+motion.Phase)%1))
					elseif motion.Kind=="text" then
						motion.Object.TextTransparency=if (t+motion.Speed)%7<0.22 then 0.55 else 0.03
					else
						motion.Object:PivotTo(motion.Origin*CFrame.Angles(0,0,t*motion.Speed))
					end
				end
			end
		end)
	end)
	local remote=game.ReplicatedStorage.Remotes.Feedback
	remote.OnClientEvent:Connect(function(kind: string,payload: any)
		if kind=="TerminalGuide" then
			local departure=Progression.Find(payload.gate)
			local hangar=workspace:FindFirstChild("Hangar")
			local model=departure and hangar and hangar:FindFirstChild(if departure.StartGate==1 then "TerminalGate" else `TerminalGate_{departure.StartGate}`) :: Model?
			local panel=model and model.PrimaryPart
			-- In front of the doors, on the hangar side (+Z: the gates line the north wall).
			if panel then Guide.Show(panel.Position+Vector3.new(0,-6.5,8),departure.Color) end
			return
		end
		if kind~="TerminalUnlocked" then return end
		Feedback.Banner("NEW TERMINAL UNLOCKED",`{payload.name}  /  START AT GATE {payload.gate}`,Feedback.GetRarityColor(payload.rarity),1.2)
		Feedback.PlaySound((require(Shared.Config) :: any).Feedback.RecordSoundId,0.8)
	end)
end

return Controller
