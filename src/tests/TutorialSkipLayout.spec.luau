--!strict
-- The skip button must avoid both the top HUD and the bottom touch controls.
return function(layout: any): any
	local checks = 0
	local function check(ok: boolean, message: string) checks += 1; assert(ok, message) end
	local button = Vector2.new(136,32)
	for _,size in {Vector2.new(320,568),Vector2.new(390,844),Vector2.new(667,375),Vector2.new(750,323),Vector2.new(844,390)} do
		local controls = {
			{position=Vector2.new(size.X-100,size.Y-100),size=Vector2.new(70,70)},
			{position=Vector2.new(size.X-185,size.Y-100),size=Vector2.new(52,52)},
			{position=Vector2.new(size.X-165,size.Y-172),size=Vector2.new(52,52)},
			{position=Vector2.new(size.X-95,size.Y-190),size=Vector2.new(52,52)},
			{position=Vector2.new(size.X-210,6),size=Vector2.new(198,70)},
		}
		local p = layout.Find(size,button,controls)
		check(p.X>=0 and p.Y>=0 and p.X+button.X<=size.X and p.Y+button.Y<=size.Y,"Skip leaves screen")
		for _,other in controls do
			local q,s=other.position,other.size
			check(not (p.X<q.X+s.X and p.X+button.X>q.X and p.Y<q.Y+s.Y and p.Y+button.Y>q.Y),"Skip overlaps phone control")
		end
	end
	local p=layout.Find(Vector2.new(750,323),button,{})
	check(p.X==602 and p.Y==283,"Free bottom-right corner was not used")
	return {Checks=checks,Status="PASS"}
end
