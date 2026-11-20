--!strict
-- Exercise the production layout at portrait, landscape and desktop sizes.
return function(source: string): any
	local first = assert(source:find("local function compactScreen(", 1, true))
	local last = assert(source:find("-- Helpers", first, true))
	local factory = assert(loadstring("local WindowUtil={IsMobile=function() return false end}\n"
		.. source:sub(first, last - 1) .. "\nreturn layoutToasts,bannerLayout"))
	local layoutToasts, bannerLayout = factory()
	local toasts, banner = Instance.new("Frame"), Instance.new("Frame")
	local checks = 0
	local function check(ok: boolean, message: string) checks += 1; assert(ok, message) end
	for _, size in {Vector2.new(320,568), Vector2.new(390,844), Vector2.new(667,375), Vector2.new(844,390)} do
		local screen = {AbsoluteSize=size}
		layoutToasts(screen,toasts)
		local scale = bannerLayout(screen,banner,1.3)
		check(banner.Size.X.Offset*scale*1.15<size.X*0.95, "Banner leaves phone screen")
		check(banner.Size.Y.Offset==64 and scale<=1, "Oversized phone banner")
		check(-toasts.Position.Y.Offset<=48, "Phone toasts are too high")
		check(toasts.Size.X.Offset<=size.X-32, "Phone toasts leave screen")
		layoutToasts(screen,toasts,100)
		check(-toasts.Position.Y.Offset>=100, "Lobby toast covers PLAY")
	end
	local screen = {AbsoluteSize=Vector2.new(1280,720)}
	layoutToasts(screen,toasts)
	check(toasts.Position.Y.Offset==-150, "Desktop toast position changed")
	check(bannerLayout(screen,banner,1.3)==1.3 and banner.Size.X.Offset==560, "Desktop banner changed")
	toasts:Destroy(); banner:Destroy()
	return {Checks=checks, Status="PASS"}
end
