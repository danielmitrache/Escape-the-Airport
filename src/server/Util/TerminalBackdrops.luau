--!strict
-- Each boarding passage is a small airport scene, visible through the glass frontage.
local A=require(script.Parent.TerminalArt)
local Backdrops={}
local THEMES={"ApronLounge","AbandonedCheckIn","SecurityPlant","MidnightLounge","LostBaggageVault"}

function Backdrops.Build(gate: Model,origin: CFrame,tier: number,accent: Color3,metal: Color3)
	local scene=Instance.new("Model")
	scene.Name="GateBackdrop"
	scene:SetAttribute("Theme",THEMES[tier])
	gate:SetAttribute("BackdropTheme",THEMES[tier])
	local colors={Color3.fromRGB(126,147,157),Color3.fromRGB(57,45,75),Color3.fromRGB(58,76,75),Color3.fromRGB(22,30,49),Color3.fromRGB(30,27,46)}
	local back=gate:FindFirstChild("BoardingPassageBack") :: BasePart
	back.Color=colors[tier]
	local function p(name: string,size: Vector3,pos: Vector3,color: Color3,neon: boolean?,rotation: CFrame?,class: string?): BasePart
		return A.Part(scene,name,size,origin*CFrame.new(pos)*(rotation or CFrame.identity),color,if neon then Enum.Material.Neon else Enum.Material.SmoothPlastic,class)
	end
	local function label(name: string,text: string,pos: Vector3,width: number,height: number,color: Color3): TextLabel
		return A.Text(p(name,Vector3.new(width,height,0.12),pos,A.Ink),text,color,name)
	end
	local function bag(pos: Vector3,color: Color3)
		p("RecoveredSuitcase",Vector3.new(1.7,2.25,0.8),pos,color)
		for _,side in {-1,1} do p("LuggageHandle",Vector3.new(0.1,0.4,0.1),pos+Vector3.new(side*0.38,1.3,0),metal) end
		p("LuggageHandle",Vector3.new(0.86,0.1,0.1),pos+Vector3.new(0,1.5,0),metal)
		p("LuggageTag",Vector3.new(0.32,0.5,0.05),pos+Vector3.new(0.4,0.3,0.43),A.White)
	end
	local function bench(x: number,z: number,color: Color3)
		p("LoungeSeat",Vector3.new(6.2,0.35,1.8),Vector3.new(x,1.9,z),color)
		p("LoungeSeatBack",Vector3.new(6.2,1.5,0.3),Vector3.new(x,2.7,z-0.75),color)
		for _,side in {-1,1} do p("SeatLeg",Vector3.new(0.25,1.7,1.1),Vector3.new(x+side*2.5,0.95,z),metal) end
	end
	local function dust(pos: Vector3,color: Color3,rate: number,smoke: boolean?)
		local source=p("BackdropEmitter",Vector3.new(0.3,0.2,0.3),pos,color)
		source.Transparency=1
		local emitter=Instance.new("ParticleEmitter")
		emitter.Name,emitter.Texture=if smoke then "VentSteam" else "ArtifactDust",if smoke then "rbxasset://textures/particles/smoke_main.dds" else "rbxasset://textures/particles/sparkles_main.dds"
		emitter.Rate,emitter.Lifetime,emitter.Speed=rate,NumberRange.new(1,1.8),NumberRange.new(0.2,0.5)
		emitter.Color,emitter.LightEmission=ColorSequence.new(color),0.65
		emitter.Size=NumberSequence.new({NumberSequenceKeypoint.new(0,0),NumberSequenceKeypoint.new(0.35,if smoke then 1.2 else 0.25),NumberSequenceKeypoint.new(1,0)})
		emitter.Transparency=NumberSequence.new({NumberSequenceKeypoint.new(0,1),NumberSequenceKeypoint.new(0.3,if smoke then 0.86 else 0.25),NumberSequenceKeypoint.new(1,1)})
		emitter.Parent=source
	end
	local function clock(x: number,y: number,z: number,name: string,phase: number)
		local cf=origin*CFrame.new(x,y,z)
		local dial=A.Part(scene,"TimezoneDial",Vector3.new(0.18,3.15,3.15),cf*CFrame.Angles(0,math.pi/2,0),A.Ink) :: Part
		dial.Shape=Enum.PartType.Cylinder
		A.Ring(scene,"TimezoneBezel",cf,1.65,1.65,0.15,A.Gold,28)
		for j=1,12 do
			A.Part(scene,"TimezoneMark",Vector3.new(0.075,0.2,0.06),cf*CFrame.Angles(0,0,j/12*math.pi*2)*CFrame.new(0,1.35,0.15),accent,Enum.Material.Neon)
		end
		for j=1,2 do
			local hand=Instance.new("Model") hand.Name="TimezoneHand"
			A.Part(hand,"Hand",Vector3.new(0.08,if j==1 then 0.9 else 1.25,0.08),cf*CFrame.Angles(0,0,phase)*CFrame.new(0,if j==1 then 0.4 else 0.58,0.2),A.White,Enum.Material.Neon)
			hand.WorldPivot=cf hand:SetAttribute("TerminalOrbit",if j==1 then -0.035 else -0.13) hand.Parent=scene
		end
		label("TimezoneCity",name,Vector3.new(x,y-2.1,z+0.2),4.8,0.8,accent)
	end

	if tier==1 then
		-- Daylight apron window, runway markings, a control tower and a small waiting area.
		local sky=p("ApronPanorama",Vector3.new(24,9.5,0.15),Vector3.new(0,8,-20.45),Color3.fromRGB(97,148,177))
		local gui=Instance.new("SurfaceGui") gui.Face=Enum.NormalId.Back gui.CanvasSize=Vector2.new(960,380) gui.LightInfluence=0 gui.Parent=sky
		local frame=Instance.new("Frame") frame.Size=UDim2.fromScale(1,1) frame.BackgroundColor3=Color3.new(1,1,1) frame.BorderSizePixel=0 frame.Parent=gui
		local gradient=Instance.new("UIGradient") gradient.Rotation=90 gradient.Color=ColorSequence.new(Color3.fromRGB(69,117,157),Color3.fromRGB(216,192,151)) gradient.Parent=frame
		p("ApronTarmac",Vector3.new(24,2.5,0.1),Vector3.new(0,4.55,-20.25),Color3.fromRGB(73,80,84))
		for j=1,7 do p("RunwayMarking",Vector3.new(1.5,0.09,0.08),Vector3.new((j-4)*3,4.65,-20.13),A.White) end
		p("ControlTowerShaft",Vector3.new(1,3.8,0.14),Vector3.new(-8.5,7.5,-20.1),Color3.fromRGB(64,80,95))
		p("ControlTowerCab",Vector3.new(3,1.1,0.18),Vector3.new(-8.5,9.8,-20.05),Color3.fromRGB(48,70,88))
		for _,x in {-6,0,6} do p("WindowMullion",Vector3.new(0.15,9.6,0.18),Vector3.new(x,8,-19.95),metal) end
		label("ApronHeader","APRON  /  NOW BOARDING",Vector3.new(0,13.8,-20.1),22,1.3,accent)
		bench(-8,-12,Color3.fromRGB(86,116,134))
		bag(Vector3.new(8,1.35,-14),Color3.fromRGB(169,130,78))
		bag(Vector3.new(10.3,1.35,-14.5),Color3.fromRGB(89,113,131))
	elseif tier==2 then
		label("AbandonedHeader","ABANDONED CHECK-IN",Vector3.new(0,13.5,-20.3),24,1.4,accent)
		p("OldFlightBoard",Vector3.new(23,8.6,0.25),Vector3.new(0,8,-20.4),A.Ink)
		local rows={"HP 011     YESTERDAY       DELAYED","HP 024     ATLANTIS        DELAYED","HP 079     NOWHERE         LAST CALL","HP 101     HOME            CANCELLED"}
		for j,text in rows do
			local line=label("OldFlightRow",text,Vector3.new(0,11.2-j*1.65,-20.15),21.8,1.1,if j==3 then A.White else Color3.fromRGB(206,170,239))
			if j==3 then line:SetAttribute("TerminalTextFlicker",j) end
		end
		for _,side in {-1,1} do
			p("AmethystDisplayPlinth",Vector3.new(3.7,1.6,3),Vector3.new(side*8.5,0.9,-13.5),metal)
			local glass=p("AmethystDisplayGlass",Vector3.new(3.5,4.8,2.8),Vector3.new(side*8.5,4.1,-13.5),accent)
			glass.Material,glass.Transparency=Enum.Material.Glass,0.82
			A.Crystal(scene,"LostAmethyst",origin*CFrame.new(side*8.5,4.15,-13.4),0.65,3.2,accent,true)
			dust(Vector3.new(side*8.5,4.2,-12),accent,2)
		end
		bag(Vector3.new(-3,1.35,-15),Color3.fromRGB(118,76,135))
	elseif tier==3 then
		label("SecurityHeader","SECURITY  /  AUTHORIZED STAFF",Vector3.new(0,14,-20.2),24,1.4,accent)
		p("ServiceBulkhead",Vector3.new(11,11,0.35),Vector3.new(0,6.6,-20.45),Color3.fromRGB(81,96,96))
		for j=1,7 do p("BulkheadRib",Vector3.new(10.7,0.22,0.2),Vector3.new(0,1+j*1.4,-20.12),metal) end
		for _,side in {-1,1} do
			for j=1,8 do p("HazardMark",Vector3.new(0.6,0.85,0.1),Vector3.new(side*5.8,0.9+j*1.3,-20),A.Gold,false,CFrame.Angles(0,0,-0.45)) end
			local tank=p("ServiceTank",Vector3.new(7.8,2.5,2.5),Vector3.new(side*8.7,5.2,-14.5),Color3.fromRGB(95,117,112),false,CFrame.Angles(0,0,math.pi/2)) :: Part
			tank.Shape=Enum.PartType.Cylinder
			for j=1,5 do local charge=p("TankCharge",Vector3.new(1.5,0.16,0.2),Vector3.new(side*8.7,1.6+j*1.15,-13.15),accent,true) charge:SetAttribute("TerminalPulse",j) end
			p("FeedPipe",Vector3.new(0.35,4.5,0.35),Vector3.new(side*8.7,11,-14.5),metal)
			p("FeedPipe",Vector3.new(6,0.35,0.35),Vector3.new(side*5.8,13.1,-14.5),metal)
			local fan=Instance.new("Model") fan.Name="VentilationFan"
			local cf=origin*CFrame.new(side*11.2,10.5,-20)
			A.Ring(fan,"FanGrille",cf,1.6,1.6,0.16,metal,20)
			for j=1,4 do A.Part(fan,"FanBlade",Vector3.new(0.35,1.35,0.12),cf*CFrame.Angles(0,0,j*math.pi/2)*CFrame.new(0,0.65,0.1),accent,Enum.Material.Metal) end
			fan.WorldPivot=cf fan:SetAttribute("TerminalOrbit",side*0.6) fan.Parent=scene
			dust(Vector3.new(side*8.7,9.2,-14.5),A.White,2,true)
		end
		label("ServiceWarning","CLEARANCE REQUIRED",Vector3.new(0,7,-19.9),9,1.3,A.Gold)
	elseif tier==4 then
		label("MidnightHeader","MIDNIGHT DEPARTURES",Vector3.new(0,14,-20.1),24,1.4,accent)
		p("MidnightWindow",Vector3.new(25,12,0.12),Vector3.new(0,8.5,-20.45),Color3.fromRGB(21,32,61))
		clock(-7.5,9,-20,"LONDON",0.8)
		clock(0,9,-20,"TOKYO",-1.8)
		clock(7.5,9,-20,"HOME",2.3)
		for j=1,9 do
			local a=Vector3.new(-11+(j-1)*2.75,3.2+math.sin((j-1)/8*math.pi)*1.2,-20.1)
			local b=Vector3.new(-11+j*2.75,3.2+math.sin(j/8*math.pi)*1.2,-20.1)
			A.Link(scene,"NightFlightRoute",origin:PointToWorldSpace(a),origin:PointToWorldSpace(b),0.05,0.05,accent,true)
		end
		bench(-8,-12,Color3.fromRGB(95,80,131))
		bench(8,-12,Color3.fromRGB(95,80,131))
		for _,side in {-1,1} do dust(Vector3.new(side*9,4,-13),A.Gold,2) end
	else
		label("VaultHeader","LOST BAGGAGE  /  RESTRICTED",Vector3.new(0,14,-20.1),25,1.3,accent)
		p("ObsidianVault",Vector3.new(15,12.5,0.3),Vector3.new(0,7,-20.4),Color3.fromRGB(38,37,56))
		for _,side in {-1,1} do
			p("VaultReinforcement",Vector3.new(0.45,12,0.25),Vector3.new(side*6.3,7,-20.15),metal)
			for j=1,6 do p("VaultBolt",Vector3.new(0.35,0.35,0.2),Vector3.new(side*6.3,1+j*1.7,-19.95),A.Gold) end
			p("CrystalBed",Vector3.new(4,0.7,4),Vector3.new(side*10,0.5,-14),A.Stone)
			for j=1,3 do A.Crystal(scene,"VaultCrystal",origin*CFrame.new(side*(8.8+j*0.7),1.3+j*0.65,-14)*CFrame.Angles(0,0,-side*j*0.16),0.5,2+j*0.6,if j==2 then Color3.fromRGB(156,116,237) else accent) end
			local capsule=p("RelicContainmentGlass",Vector3.new(3.3,4.8,2.2),Vector3.new(side*4.3,6,-10.5),accent)
			capsule.Material,capsule.Transparency=Enum.Material.Glass,0.87
			for _,y in {3.5,8.5} do p("ContainmentCap",Vector3.new(3.5,0.25,2.4),Vector3.new(side*4.3,y,-10.5),metal) end
			A.Crystal(scene,"SuspendedRelic",origin*CFrame.new(side*4.3,6,-10.4),0.65,3.15,accent,true)
			dust(Vector3.new(side*4.3,5.5,-9.5),accent,3)
		end
		local message=label("CancelledFlight","NO SCHEDULED FLIGHTS",Vector3.new(0,9.2,-20.02),12,1.5,Color3.fromRGB(222,141,167))
		message:SetAttribute("TerminalTextFlicker",2)
		label("FinalDeparture","THE LAST DEPARTURE",Vector3.new(0,6.5,-20.01),12,1.1,accent)
		p("BaggageConveyor",Vector3.new(12,0.7,4),Vector3.new(0,0.7,-13),Color3.fromRGB(52,61,66))
		for j=1,5 do bag(Vector3.new((j-3)*2.1,2.15,-13),if j%2==0 then Color3.fromRGB(117,86,108) else Color3.fromRGB(102,109,113)) end
	end
	local fill=p("BackdropFill",Vector3.new(0.2,0.2,0.2),Vector3.new(0,11,-11),accent)
	fill.Transparency=1
	local light=Instance.new("PointLight")
	light.Color,light.Range,light.Brightness,light.Shadows=accent:Lerp(A.White,0.65),23,1.35,false
	light:SetAttribute("TerminalLight",tier)
	light:SetAttribute("TerminalLightBase",1.35)
	light.Parent=fill
	-- Roblox glass obscures other translucent geometry behind it. Use opaque crystal facets
	-- inside the passages, so their silhouettes and emissive cores survive the glass frontage.
	for _,d in scene:GetDescendants() do
		if d:IsA("BasePart") then
			if d.Name=="CrystalFacet" or d.Name=="CrystalTip" then
				d.Material,d.Transparency=Enum.Material.SmoothPlastic,0
			elseif d.Name=="LuminousVein" then
				d.Transparency=0
			elseif d.Name=="AmethystDisplayGlass" or d.Name=="RelicContainmentGlass" then
				d.Material,d.Transparency=Enum.Material.SmoothPlastic,0.94
			end
		end
	end
	scene.Parent=gate
end

return Backdrops
