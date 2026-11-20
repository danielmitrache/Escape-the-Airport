--!strict
local Layout = {}
export type Rect = { position: Vector2, size: Vector2 }

-- Start in the bottom-right corner, then rise only as far as nearby controls require.
function Layout.Find(size: Vector2, button: Vector2, obstacles: { Rect }): Vector2
	local gap = 8
	local x, y = math.max(gap, size.X - button.X - 12), math.max(gap, size.Y - button.Y - gap)
	for _ = 1, #obstacles + 1 do
		local moved = false
		for _, other in obstacles do
			local p, s = other.position, other.size
			if x < p.X + s.X + gap and x + button.X + gap > p.X and y < p.Y + s.Y + gap and y + button.Y + gap > p.Y then
				local nextY = math.max(gap, p.Y - button.Y - gap)
				if nextY < y then y, moved = nextY, true end
			end
		end
		if not moved then break end
	end
	return Vector2.new(x, y)
end

return Layout
