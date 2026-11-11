--!strict
-- Airport glass boarding doors. Rarity is expressed in architectural details and restrained VFX.
local A=require(script.Parent.TerminalArt)
local Backdrops=require(script.Parent.TerminalBackdrops)
local BoardingGates={}

function BoardingGates.Build(departure: any,tier: number,origin: CFrame): Model
	local model=Instance.new("Model")
	model.Name=if tier==1 then "TerminalGate" else `TerminalGate_{departure.StartGate}`
	model:SetAttribute("TerminalStartGate",departure.StartGate)
	model:SetAttribute("TerminalUnlockGate",departure.UnlockGate)
	model:SetAttribute("TerminalTier",tier)
	local accent: Color3=departure.Color
	local metal=if tier==1 then Color3.fromRGB(151,166,177) elseif tier==2 then Color3.fromRGB(85,74,111) elseif tier==3 then Color3.fromRGB(97,111,110) elseif tier==4 then Color3.fromRGB(158,125,70) else Color3.fromRGB(36,40,54)
	local glassColor=if tier==1 then Color3.fromRGB(152,189,200) elseif tier==2 then Color3.fromRGB(161,150,191) elseif tier==3 then Color3.fromRGB(141,185,176) elseif tier==4 then Color3.fromRGB(174,162,190) else Color3.fromRGB(87,124,137)
	local function part(name: string,size: Vector3,pos: Vector3,color: Color3,neon: boolean?,rotation: CFrame?,parent: Instance?): BasePart
		return A.Part(parent or model,name,size,origin*CFrame.new(pos)*(rotation or CFrame.identity),color,if neon then Enum.Material.Neon else Enum.Material.Metal)
	end
	local function solid(p: BasePart): BasePart
		p.CanCollide,p.CanQuery=true,true
		return p
	end
	local function glass(name: string,size: Vector3,pos: Vector3,parent: Instance?): BasePart
		local p=solid(part(name,size,pos,glassColor,false,nil,parent))
		p.Material,p.Transparency,p.Reflectance=Enum.Material.Glass,if tier==5 then 0.38 else 0.55,0.035
		return p
	end
	local function motes(pos: Vector3,color: Color3,rate: number,mist: boolean?)
		local source=part("CorniceEmitter",Vector3.new(0.3,0.3,0.3),pos,color)
		source.Transparency=1
		local e=Instance.new("ParticleEmitter")
		e.Name,e.Texture=if mist then "FloorWisp" else "SpectralDust",if mist then "rbxasset://textures/particles/smoke_main.dds" else "rbxasset://textures/particles/sparkles_main.dds"
		e.Rate,e.Lifetime,e.Speed=rate,NumberRange.new(1,1.8),NumberRange.new(0.15,0.4)
		e.Color,e.LightEmission=ColorSequence.new(color,A.White),0.8
		e.Size=if mist then NumberSequence.new({NumberSequenceKeypoint.new(0,0.4),NumberSequenceKeypoint.new(1,2.1)}) else NumberSequence.new({NumberSequenceKeypoint.new(0,0),NumberSequenceKeypoint.new(0.3,0.18+tier*0.035),NumberSequenceKeypoint.new(1,0)})
		e.Transparency=NumberSequence.new({NumberSequenceKeypoint.new(0,1),NumberSequenceKeypoint.new(0.3,0.3),NumberSequenceKeypoint.new(1,1)})
		e.Acceleration,e.SpreadAngle=Vector3.new(0,-0.15,0),Vector2.new(30,30)
		if mist then e.Transparency=NumberSequence.new({NumberSequenceKeypoint.new(0,1),NumberSequenceKeypoint.new(0.4,0.84),NumberSequenceKeypoint.new(1,1)}) e.Acceleration=Vector3.new(0,0.1,0) end
		e.Parent=source
	end

	-- A visible boarding passage behind each set of glass doors gives them physical depth.
	local back=solid(part("BoardingPassageBack",Vector3.new(29.5,20.6,0.6),Vector3.new(0,10.4,-21),Color3.fromRGB(47,58,73)))
	back.Material=Enum.Material.SmoothPlastic
	for _,side in {-1,1} do
		local wall=solid(part("BoardingPassageSide",Vector3.new(0.45,20.6,21),Vector3.new(side*14.75,10.4,-10.5),Color3.fromRGB(71,79,93)))
		wall.Material=Enum.Material.SmoothPlastic
		part("PassageHandrail",Vector3.new(0.12,0.18,20),Vector3.new(side*14.4,4.1,-10.5),metal)
		part("PassageLight",Vector3.new(0.15,0.12,18),Vector3.new(side*13.8,0.2,-10.5),accent,true)
	end
	solid(part("BoardingPassageRoof",Vector3.new(30,0.5,22),Vector3.new(0,21,-10.5),Color3.fromRGB(67,75,89)))
	for _,z in {-6,-15} do
		part("PassageCeilingPanel",Vector3.new(10,0.12,1.1),Vector3.new(0,20.6,z),A.White,true)
	end
	Backdrops.Build(model,origin,tier,accent,metal)

	-- A continuous frontage: twin glass leaves, side windows, transom and departure signage.
	for _,x in {-14.4,-8,8,14.4} do
		solid(part("FacadeMullion",Vector3.new(0.48,20.4,0.75),Vector3.new(x,10.3,0),metal))
	end
	for _,side in {-1,1} do
		glass("SideWindow",Vector3.new(5.8,19.8,0.24),Vector3.new(side*11.2,10.3,-0.12))
		for _,y in {3.6,8.1} do
			local stripe=part("WindowFrost",Vector3.new(5.7,0.22,0.05),Vector3.new(side*11.2,y,0.05),A.White)
			stripe.Material,stripe.Transparency=Enum.Material.SmoothPlastic,0.35
		end
		-- Frosted boarding-pass outline, barcode and directional chevrons.
		local ticketX=side*11.2
		for _,y in {10.55,12.05} do part("TicketEtching",Vector3.new(2.8,0.065,0.045),Vector3.new(ticketX,y,0.08),A.White) end
		for _,x in {-1.4,1.4} do part("TicketEtching",Vector3.new(0.065,1.5,0.045),Vector3.new(ticketX+x,11.3,0.08),A.White) end
		for j=1,6 do
			part("TicketBarcode",Vector3.new(if j%2==0 then 0.07 else 0.11,0.9,0.045),Vector3.new(ticketX-1.15+j*0.16,11.3,0.09),A.White)
		end
		for j=1,2 do
			for _,sideY in {-1,1} do part("TicketChevron",Vector3.new(0.5,0.075,0.045),Vector3.new(ticketX+0.25+j*0.42,11.3+sideY*0.15,0.09),accent,false,CFrame.Angles(0,0,-sideY*0.65)) end
		end
		local sill=part("WindowSill",Vector3.new(6,0.4,1),Vector3.new(side*11.2,0.45,0),metal)
		sill.CanCollide=true
	end
	glass("TransomGlass",Vector3.new(15.5,6.8,0.26),Vector3.new(0,16.8,-0.15))
	part("DoorHeader",Vector3.new(16.5,0.65,1.2),Vector3.new(0,12.9,0.15),metal)
	part("Threshold",Vector3.new(16,0.08,1.3),Vector3.new(0,0.17,0.1),metal)
	part("Canopy",Vector3.new(30.5,0.65,3.2),Vector3.new(0,21.1,0.6),metal)
	part("CanopyUnderglow",Vector3.new(27.8,0.08,0.15),Vector3.new(0,20.7,1.9),accent,true)
	local sign=part("DepartureNumber",Vector3.new(21,3.1,0.5),Vector3.new(0,17.8,0.7),A.Ink)
	A.Text(sign,`GATE {string.format("%02d",departure.StartGate)}`,if tier==1 then A.White else accent,"GateNumber")
	local nameplate=part("Nameplate",Vector3.new(23,1.25,0.4),Vector3.new(0,20,0.65),A.Ink)
	A.Text(nameplate,departure.Name,A.White,"TerminalName")
	local status=part("DepartureStatus",Vector3.new(22.5,1.2,0.4),Vector3.new(0,14.5,0.65),A.Ink)
	A.Text(status,if tier==1 then "BOARD NOW" else `EXTRACT AT GATE {departure.UnlockGate}+ TO UNLOCK`,accent,"Status")
	for _,side in {-1,1} do
		local leaf=Instance.new("Model")
		leaf.Name=if side<0 then "LeftBoardingDoor" else "RightBoardingDoor"
		leaf:SetAttribute("BoardingSlide",side*7.7)
		leaf:SetAttribute("SlideAxis",origin.RightVector)
		local body=glass("SlidingGlass",Vector3.new(7.5,12,0.28),Vector3.new(side*3.85,6.6,0.12),leaf)
		leaf.PrimaryPart=body
		for _,y in {0.65,12.55} do
			part("DoorRail",Vector3.new(7.65,0.24,0.48),Vector3.new(side*3.85,y,0.15),metal,false,nil,leaf)
		end
		part("DoorHandle",Vector3.new(0.2,2.4,0.35),Vector3.new(side*0.6,6.3,0.48),metal,false,nil,leaf)
		local stripe=part("DoorFrostBand",Vector3.new(7.5,0.38,0.05),Vector3.new(side*3.85,4.5,0.3),A.White,false,nil,leaf)
		stripe.Material,stripe.Transparency=Enum.Material.SmoothPlastic,0.2
		local label=part("DoorDecal",Vector3.new(5.1,0.9,0.07),Vector3.new(side*3.85,8.8,0.32),A.Ink,false,nil,leaf)
		label.Transparency=0.32
		A.Text(label,"BOARDING",A.White,"BoardingLabel")
		part("DoorEdgeLight",Vector3.new(0.08,10.9,0.08),Vector3.new(side*0.12,6.6,0.34),accent,true,nil,leaf)
		leaf.Parent=model
	end
	-- Ticket reader stays outside the opening; the player interacts with the door itself.
	part("ReaderPedestal",Vector3.new(0.6,3.5,0.65),Vector3.new(-9.25,1.85,2.3),metal)
	local reader=part("BoardingReader",Vector3.new(1.65,1.4,0.65),Vector3.new(-9.25,4.1,2.3),A.Ink)
	A.Text(reader,"SCAN",accent,"Scan")
	for j=1,tier do
		part("ClearancePip",Vector3.new(0.18,0.13,0.05),Vector3.new(-9.85+j*0.2,3.7,2.66),accent,true)
	end

	if tier>=2 then
		for _,side in {-1,1} do
			local scanner=part("WindowScan",Vector3.new(5.35,0.035,0.05),Vector3.new(side*11.2,6,0.13),accent,true)
			scanner.Transparency=0.45
			scanner:SetAttribute("TerminalScan",side+tier*2)
			motes(Vector3.new(side*13.6,18,0.8),accent,if tier>=3 then (tier-1)*2.5 else 2)
		end
	end
	if tier>=3 then
		for _,side in {-1,1} do
			local packet=part("CanopyLightPacket",Vector3.new(1.1,0.15,0.16),Vector3.new(-13,20.68,2.02),accent,true)
			packet:SetAttribute("TerminalTravel",Vector3.new(26,0,0))
			packet:SetAttribute("TravelPhase",side*0.25)
			packet:SetAttribute("TravelSpeed",0.09+tier*0.015)
		end
	end
	if tier==2 then
		-- Violet flight trim and amethyst inserts inside the jambs.
		for _,side in {-1,1} do
			for j=1,3 do A.Crystal(model,"AmethystInlay",origin*CFrame.new(side*14.4,3+j*4.2,0.55),0.2,2.1,accent) end
			for j=1,3 do
				part("FlightFin",Vector3.new(2.4,0.2,0.8),Vector3.new(side*(9+j*1.2),21.7+(3-j)*0.22,0.3),accent,false,CFrame.Angles(0,0,side*0.12))
			end
		end
	elseif tier==3 then
		for _,side in {-1,1} do
			for j=1,7 do
				part("ReactorVent",Vector3.new(1.05,0.14,0.5),Vector3.new(side*14.3,3+j*1.85,0.55),A.Gold)
			end
			local casing=part("CanisterHousing",Vector3.new(8,0.85,0.85),Vector3.new(side*13.65,7.5,0.5),metal,false,CFrame.Angles(0,0,math.pi/2)) :: Part
			casing.Shape=Enum.PartType.Cylinder
			for j=1,4 do local charge=part("CanisterCharge",Vector3.new(0.5,0.22,0.09),Vector3.new(side*13.65,4+j*1.4,1),accent,true) charge:SetAttribute("TerminalPulse",j+side) end
			part("GoldJamb",Vector3.new(0.16,19.3,0.12),Vector3.new(side*8.35,10,0.4),A.Gold)
		end
		for j=1,8 do
			part("SecurityStripe",Vector3.new(0.55,0.04,1.2),Vector3.new((j-4.5)*1.6,0.19,1.6),A.Gold,false,CFrame.Angles(0,-0.35,0))
		end
	elseif tier==4 then
		local clock=origin*CFrame.new(0,23.7,0.8)
		local face=A.Part(model,"ClockFace",Vector3.new(0.3,4,4),clock*CFrame.Angles(0,math.pi/2,0),A.Ink) :: Part
		face.Shape=Enum.PartType.Cylinder
		A.Ring(model,"ClockBezel",clock,2.15,2.15,0.23,A.Gold,36)
		for j=1,12 do
			local a=j/12*math.pi*2
			A.Part(model,"ClockTick",Vector3.new(0.09,0.25,0.08),clock*CFrame.Angles(0,0,a)*CFrame.new(0,1.8,0.2),accent,Enum.Material.Neon)
		end
		for j=1,2 do
			local hand=Instance.new("Model") hand.Name="ClockHand"
			A.Part(hand,"Hand",Vector3.new(0.11,if j==1 then 1.35 else 1.9,0.1),clock*CFrame.new(0,if j==1 then 0.6 else 0.9,0.28),accent,Enum.Material.Neon)
			hand.WorldPivot=clock
			hand:SetAttribute("TerminalOrbit",if j==1 then -0.045 else -0.18)
			hand.Parent=model
		end
		for _,side in {-1,1} do
			local gear=A.Ring(model,"ClockworkEscapement",origin*CFrame.new(side*13.6,16,0.65),0.9,0.9,0.15,A.Gold,12)
			gear:SetAttribute("TerminalOrbit",side*0.12)
			A.Crystal(model,"ChronoInsert",origin*CFrame.new(side*14.4,8.5,0.5),0.22,3,Color3.fromRGB(160,120,240))
		end
	elseif tier==5 then
		for _,side in {-1,1} do motes(Vector3.new(side*13.3,0.5,1.6),accent,1.5,true) end
		for j=-2,2 do
			A.Crystal(model,"CrownInlay",origin*CFrame.new(j*1.25,22.4+(2-math.abs(j))*0.3,0.3),0.25,1.6+(2-math.abs(j))*0.45,accent)
		end
		for _,side in {-1,1} do
			for j=1,3 do
				A.Crystal(model,"ObsidianCrystalInlay",origin*CFrame.new(side*14.4,3+j*4.3,0.48),0.25,2.6,if j%2==0 then Color3.fromRGB(153,120,240) else accent)
			end
			local points={Vector3.new(side*10.1,14,0.15),Vector3.new(side*12.5,15.2,0.15),Vector3.new(side*10.9,17,0.15),Vector3.new(side*12.8,18.3,0.15)}
			for j,p in points do
				local star=part("ConstellationPin",Vector3.new(0.12,0.12,0.08),p,A.White,true)
				star:SetAttribute("TerminalTwinkle",j+side*0.4)
				if j>1 then
					local link=A.Link(model,"ConstellationEtching",origin:PointToWorldSpace(points[j-1]),origin:PointToWorldSpace(p),0.025,0.025,accent,true)
				link.Transparency=0.55
			end
			end
		end
	end
	local glow=Instance.new("PointLight")
	glow.Color,glow.Range,glow.Brightness,glow.Shadows=accent,13,0.45,false
	glow:SetAttribute("TerminalLight",tier)
	glow.Parent=reader
	local panel=part("Panel",Vector3.new(15.7,11.8,0.7),Vector3.new(0,6.6,0.7),A.Ink)
	panel.Transparency,panel.CanQuery=1,true
	model.PrimaryPart=panel
	local prompt=Instance.new("ProximityPrompt")
	prompt.Name,prompt.ActionText,prompt.ObjectText="BoardTerminal","ENTER",`{departure.Name} - GATE {departure.StartGate}`
	prompt.MaxActivationDistance,prompt.RequiresLineOfSight,prompt.HoldDuration=10,false,0.4
	prompt.Parent=panel
	local click=Instance.new("ClickDetector")
	click.MaxActivationDistance,click.Parent=12,panel
	return model
end

return BoardingGates
