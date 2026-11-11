--!strict
-- Native architectural details and faceted crystal inlays; no uploaded textures are needed.
local Art = {}
Art.Ink = Color3.fromRGB(12, 17, 28)
Art.Stone = Color3.fromRGB(32, 30, 49)
Art.Gold = Color3.fromRGB(220, 170, 75)
Art.White = Color3.fromRGB(230, 239, 255)

function Art.Part(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?, class: string?): BasePart
	local p = Instance.new(class or "Part") :: BasePart
	p.Name, p.Size, p.CFrame, p.Color = name, size, cf, color
	p.Anchored, p.CanCollide, p.CanTouch, p.CanQuery = true, false, false, false
	p.Material, p.CastShadow = material or Enum.Material.Metal, false
	p.Parent = parent
	return p
end

function Art.Link(parent: Instance, name: string, a: Vector3, b: Vector3, width: number, depth: number, color: Color3, neon: boolean?): BasePart
	local cf = CFrame.lookAt((a+b)/2, b) * CFrame.Angles(math.pi/2,0,0)
	return Art.Part(parent,name,Vector3.new(width,(a-b).Magnitude,depth),cf,color,if neon then Enum.Material.Neon else Enum.Material.Metal)
end

function Art.Ring(parent: Instance, name: string, cf: CFrame, rx: number, ry: number, width: number, color: Color3, segments: number, first: number?, last: number?, neon: boolean?): Model
	local m = Instance.new("Model")
	m.Name = name
	local low,high = first or 0,last or math.pi*2
	for i=1,segments do
		local a,b = low+(high-low)*(i-1)/segments,low+(high-low)*i/segments
		local p=cf:PointToWorldSpace(Vector3.new(math.cos(a)*rx,math.sin(a)*ry,0))
		local q=cf:PointToWorldSpace(Vector3.new(math.cos(b)*rx,math.sin(b)*ry,0))
		Art.Link(m,"Arc",p,q,width,width,color,neon)
	end
	m.WorldPivot = cf
	m.Parent = parent
	return m
end

function Art.Text(p: BasePart, text: string, color: Color3, name: string, face: Enum.NormalId?): TextLabel
	local gui=Instance.new("SurfaceGui")
	gui.Name,gui.Face=name.."Gui",face or Enum.NormalId.Back
	gui.SizingMode,gui.CanvasSize=Enum.SurfaceGuiSizingMode.FixedSize,Vector2.new(p.Size.X*55,p.Size.Y*55)
	gui.LightInfluence,gui.MaxDistance=0,180
	gui.Parent=p
	local label=Instance.new("TextLabel")
	label.Name,label.BackgroundTransparency,label.Size=name,1,UDim2.fromScale(1,1)
	label.Font,label.TextScaled,label.TextColor3=Enum.Font.GothamBold,true,color
	label.Text,label.Parent=text,gui
	local pad=Instance.new("UIPadding")
	pad.PaddingLeft,pad.PaddingRight=UDim.new(0.04,0),UDim.new(0.04,0)
	pad.PaddingTop,pad.PaddingBottom=UDim.new(0.12,0),UDim.new(0.12,0)
	pad.Parent=label
	return label
end

function Art.Crystal(parent: Instance, name: string, cf: CFrame, radius: number, height: number, color: Color3, floating: boolean?): Model
	local m=Instance.new("Model")
	m.Name=name
	-- Octagonal facets, tapered shards, and an emissive vein inside the glass.
	for j=0,3 do
		local rot=CFrame.Angles(0,j*math.pi/4,0)
		local body=Art.Part(m,"CrystalFacet",Vector3.new(radius*1.5,height*0.6,radius*0.65),cf*rot,color:Lerp(Art.White,j*0.07),Enum.Material.Glass)
		body.Transparency=0.12
	end
	for _,side in {-1,1} do
		for j=0,3 do
			local quarter=radius*0.78
			local rot=CFrame.Angles(if side<0 then math.pi else 0,0,0)*CFrame.Angles(0,j*math.pi/2,0)
			-- CornerWedge's high corner is +X/-Z; four quarters meet at one sharp apex.
			local tip=Art.Part(m,"CrystalTip",Vector3.new(quarter,height*0.2,quarter),cf*rot*CFrame.new(-quarter/2,height*0.4,quarter/2),color:Lerp(Art.White,j*0.075),Enum.Material.Glass,"CornerWedgePart")
			tip.Transparency=0.08
		end
	end
	local vein=Art.Part(m,"LuminousVein",Vector3.new(radius*0.24,height*0.8,radius*0.24),cf,color,Enum.Material.Neon)
	vein.Transparency=0.1
	m.WorldPivot=cf
	if floating then m:SetAttribute("TerminalBob",height) end
	m.Parent=parent
	return m
end

return Art
