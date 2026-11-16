--!strict
-- Unlock displays are personal. Entry remains server-authoritative.
local Players=game:GetService("Players")
local RunService=game:GetService("RunService")
local Shared=game.ReplicatedStorage.Shared
local Progression=require(Shared.TerminalProgression)
local Config=(require(Shared.Config) :: any).Terminals
local Feedback=require(script.Parent.FeedbackController) :: any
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
			table.insert(gates,{Model=model,Departure=departure,Status=status,Prompt=prompt,Motions=motions,Emitters=emitters,Lights=lights})
		end
		local function partySize(): number
			local members=(player:GetAttribute("PartyMembers") :: string?) or ""
			local n=0
			for _ in string.gmatch(members,"[^,]+") do n+=1 end
			return n
		end
		local function refresh()
			local loaded=player:GetAttribute("DataLoaded")==true
			local best=(player:GetAttribute("BestExtractionGate") :: number?) or 0
			local size=partySize()
			local follower=size>1 and player:GetAttribute("PartyLeader")~=player.UserId
			for _,gate in gates do
				local departure=gate.Departure
				local unlocked=Progression.IsUnlocked(best,departure.StartGate)
				gate.Status.Text=if not loaded then "LOADING YOUR DEPARTURES..." elseif unlocked and gate.Model:GetAttribute("BoardingOpen")==true then "BOARDING  /  PLEASE STAND CLEAR" elseif unlocked then "ENTER  /  ACCESS PERMANENT" else `LOCKED  /  EXTRACT AT GATE {departure.UnlockGate}+`
				gate.Status.TextColor3=if unlocked then departure.Color else Color3.fromRGB(205,210,224)
				if gate.Prompt then
					gate.Prompt.ActionText=if not unlocked then "LOCKED" elseif follower then "LEADER DEPARTS" elseif size>1 then `ENTER WITH PARTY ({size})` else "ENTER"
					gate.Prompt.ObjectText=if unlocked then `{departure.Name} - GATE {departure.StartGate}` else `Extract at gate {departure.UnlockGate}+ to unlock`
					gate.Prompt.Enabled=loaded and player:GetAttribute("RunId")==nil and player:GetAttribute("BoardingTerminal")==nil
				end
			end
		end
		player:GetAttributeChangedSignal("BestExtractionGate"):Connect(refresh)
		player:GetAttributeChangedSignal("DataLoaded"):Connect(refresh)
		player:GetAttributeChangedSignal("RunId"):Connect(refresh)
		player:GetAttributeChangedSignal("BoardingTerminal"):Connect(refresh)
		player:GetAttributeChangedSignal("PartyMembers"):Connect(refresh)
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
			for _,gate in gates do
				local distance=if root then (root.Position-(gate.Model.PrimaryPart :: BasePart).Position).Magnitude else math.huge
				local active=inHangar and distance<115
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
		if kind~="TerminalUnlocked" then return end
		Feedback.Banner("NEW TERMINAL UNLOCKED",`{payload.name}  /  START AT GATE {payload.gate}`,Feedback.GetRarityColor(payload.rarity),1.2)
		Feedback.PlaySound((require(Shared.Config) :: any).Feedback.RecordSoundId,0.8)
	end)
end

return Controller
