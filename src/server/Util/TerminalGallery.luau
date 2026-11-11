--!strict
-- Hangar-wall frontage and enclosed boarding passages. No separate transfer hall is needed.
local A=require(script.Parent.TerminalArt)
local Gallery={}

function Gallery.Build(hangar: Model): {CFrame}
	for _,name in {"TerminalGallery","TerminalEntrance","TerminalFacade","TerminalFrontage"} do
		local previous=hangar:FindFirstChild(name)
		if previous then previous:Destroy() end
	end
	local shell=hangar:FindFirstChild("Shell")
	local reference=shell and shell:FindFirstChild("WallWest") :: BasePart?
	local wallColor=if reference then reference.Color else Color3.fromRGB(68,65,57)
	local wallMaterial=if reference then reference.Material else Enum.Material.Metal
	local wallVariant=if reference then reference.MaterialVariant else "PH_HangarWall"
	if shell then
		for _,name in {"WallNorthL","WallNorthR","WallNorthTop","BandNorthL","BandNorthR"} do
			local old=shell:FindFirstChild(name)
			if old then old:Destroy() end
		end
	end
	local frontage=Instance.new("Model")
	frontage.Name="TerminalFrontage"
	local steel=Color3.fromRGB(77,82,86)
	local function build(name: string,size: Vector3,pos: Vector3,color: Color3,solid: boolean?,material: Enum.Material?): BasePart
		local p=A.Part(frontage,name,size,CFrame.new(pos),color,material or Enum.Material.Metal)
		p.CanCollide,p.CanQuery=solid==true,solid==true
		p.CastShadow=solid==true
		return p
	end
	-- Replace the old north wall with five real openings; retain the original outer shell finish.
	local upper=build("NorthUpperWall",Vector3.new(204,14.2,2),Vector3.new(0,33,-76),wallColor,true,wallMaterial)
	upper.MaterialVariant=wallVariant
	for _,side in {-1,1} do
		local wall=build("NorthReturnWall",Vector3.new(19,26,2),Vector3.new(side*90.5,13.1,-76),wallColor,true,wallMaterial)
		wall.MaterialVariant=wallVariant
	end
	local clerestory=build("UpperClerestory",Vector3.new(160,4.5,0.28),Vector3.new(0,23.65,-76.1),Color3.fromRGB(111,141,151),true,Enum.Material.Glass)
	clerestory.Transparency,clerestory.Reflectance=0.38,0.025
	-- The backing floor extends just beyond the original floor edge, below its top to avoid flicker.
	build("BoardingPassageFloor",Vector3.new(164,1.2,26),Vector3.new(0,-0.51,-87.6),Color3.fromRGB(88,91,97),true,Enum.Material.Concrete)
	local positions={}
	for tier=1,5 do table.insert(positions,CFrame.new((tier-3)*32,0.1,-75.6)) end
	for _,x in {-80,-48,-16,16,48,80} do
		local pillar=build("SharedGateColumn",Vector3.new(2.2,26,6),Vector3.new(x,13.1,-73.6),steel,true)
		pillar.MaterialVariant="PH_MetalPlate"
		build("ColumnFoot",Vector3.new(3.2,0.7,7.5),Vector3.new(x,0.45,-73.25),steel,true)
		build("ColumnCapital",Vector3.new(3,0.65,7.2),Vector3.new(x,26.35,-73.3),steel,true)
		build("ColumnInset",Vector3.new(1.35,23,0.14),Vector3.new(x,13.2,-70.53),A.Ink)
		for _,side in {-1,1} do
			build("ColumnReveal",Vector3.new(0.09,22.5,0.12),Vector3.new(x+side*0.83,13.2,-70.42),Color3.fromRGB(123,135,143))
		end
	end
	-- Keep all three pieces of the original live clock together, clear of the deeper left pier.
	local details=hangar:FindFirstChild("Details")
	local clock=details and details:FindFirstChild("Clock") :: BasePart?
	if clock and details then
		local offset=Vector3.new(-76,34.5,-74.3)-clock.Position
		for _,name in {"Clock","ClockRim","ClockFace"} do
			local piece=details:FindFirstChild(name)
			if piece and piece:IsA("BasePart") then piece.CFrame+=offset end
		end
	end
	for _,cf in positions do
		local housing=A.Part(frontage,"GateDownlight",Vector3.new(0.4,2.5,2.5),cf*CFrame.new(0,27.2,3.5)*CFrame.Angles(0,0,math.pi/2),steel) :: Part
		housing.Shape=Enum.PartType.Cylinder
		local diffuser=A.Part(frontage,"GateDiffuser",Vector3.new(0.08,2,2),cf*CFrame.new(0,26.95,3.5)*CFrame.Angles(0,0,math.pi/2),Color3.fromRGB(255,230,195),Enum.Material.Neon) :: Part
		diffuser.Shape=Enum.PartType.Cylinder
		local light=Instance.new("PointLight")
		light.Color,light.Range,light.Brightness,light.Shadows=Color3.fromRGB(255,229,197),24,0.8,false
		light.Parent=diffuser
	end
	local title=build("DeparturesTitle",Vector3.new(52,3.5,0.35),Vector3.new(0,33,-74.6),A.Ink)
	A.Text(title,"DEPARTURES",A.Gold,"DeparturesTitle")
	-- Keep the original airport decor, lifted clear of the new gate canopies.
	local decor=hangar:FindFirstChild("Decor")
	if decor then
		for _,child in decor:GetChildren() do
			if child:IsA("BasePart") and (child.Name=="DepartureBoard" or child.Name=="HangarSign") then
				child.Position=Vector3.new(child.Position.X,34,child.Position.Z)
			elseif child.Name=="Crate" or child.Name=="Drum" then
				local cf=if child:IsA("Model") then child:GetPivot() elseif child:IsA("BasePart") then child.CFrame else nil
				if cf and cf.Z< -59 then
					local offset=if cf.X>75 and cf.X<90 then 10 elseif cf.X< -75 and cf.X> -85 then -10 else 0
					if child:IsA("Model") then child:PivotTo(cf+Vector3.new(offset,0,0)) elseif child:IsA("BasePart") then child.CFrame=cf+Vector3.new(offset,0,0) end
				elseif cf and cf.X< -75 and cf.Z>58 and cf.Z<70 then
					-- Keep the side-wall records alcove and its approach clear of the old crate stack.
					local target=cf+Vector3.new(-8,0,47)
					if child:IsA("Model") then child:PivotTo(target) elseif child:IsA("BasePart") then child.CFrame=target end
				end
			end
		end
	end
	-- Two records corners in the rear of the hangar, outside the central aisle: FURTHEST GATE and TOP
	-- EARNERS against the west wall, RAREST GHOST and COLLECTORS against the east wall, facing them.
	-- An east board is placed as on the west wall, then turned half round the hangar's centre line
	-- (x = 0, z = RECORDS_Z), which takes (x, z) to (-x, 2 * RECORDS_Z - z): west z 94 lands on z 68.
	local RECORDS_Z=81
	local WEST_Z={Leaderboard_Gate=68,Leaderboard_Earners=94,Leaderboard_Rarest=94,Leaderboard_Collectors=68}
	local EAST={Leaderboard_Rarest=true,Leaderboard_Collectors=true}
	local toEast=CFrame.new(0,0,RECORDS_Z)*CFrame.Angles(0,math.pi,0)*CFrame.new(0,0,-RECORDS_Z)
	local boards=hangar:FindFirstChild("Leaderboards")
	if boards then
		for _,board in boards:GetChildren() do
			if board:IsA("Model") and WEST_Z[board.Name] then
				local bounds=board:GetBoundingBox()
				local screen: BasePart?=nil
				for _,d in board:GetDescendants() do if d:IsA("BasePart") and d:GetAttribute("Board") then screen=d break end end
				local forward=if screen then screen.CFrame.LookVector else bounds.LookVector
				local yaw=math.atan2(forward.Z,forward.X)
				local target=Vector3.new(-98,7.45,WEST_Z[board.Name])
				board:PivotTo(CFrame.new(target)*CFrame.Angles(0,yaw,0)*CFrame.new(-bounds.Position)*board:GetPivot())
				if EAST[board.Name] then
					board:PivotTo(toEast*board:GetPivot())
				end
			end
		end
	end
	for _,side in {{Prefix="",Title="RECORDS",East=false},{Prefix="East",Title="HALL OF FAME",East=true}} do
		local backing=build(side.Prefix.."RecordsWallPanel",Vector3.new(45,20.5,0.35),Vector3.new(-99.65,10.5,RECORDS_Z),Color3.fromRGB(34,39,44))
		backing.CFrame*=CFrame.Angles(0,math.pi/2,0)
		local records=build(side.Prefix.."RecordsSign",Vector3.new(45,2.2,0.3),Vector3.new(-97.8,21.5,RECORDS_Z),A.Ink)
		records.CFrame*=CFrame.Angles(0,math.pi/2,0)
		A.Text(records,side.Title,A.Gold,"RecordsTitle")
		local trim=build(side.Prefix.."RecordsHeaderTrim",Vector3.new(45,0.08,0.1),Vector3.new(-97.5,22.75,RECORDS_Z),A.Gold,false,Enum.Material.Neon)
		trim.CFrame*=CFrame.Angles(0,math.pi/2,0)
		if side.East then
			for _,part in {backing,records,trim} do part.CFrame=toEast*part.CFrame end
		end
	end
	frontage.Parent=hangar
	return positions
end

return Gallery
