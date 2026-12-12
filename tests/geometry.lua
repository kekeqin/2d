local geometry = require 'main.geometry'
local inf = math.huge

-- A frame's motion is a segment with t in [0, 1]. The horizontal component
-- can be much smaller than a pixel during a nearly vertical approach.
local exit = {x = 1000, y = 300, w = 90, h = 130}
local tiny = 1 / 32768
assert(geometry.ray_rect(1000 - tiny, 350, 2 * tiny, 1, exit, 1) == 0.5)
assert(geometry.ray_rect(1000 + tiny, 299.25, -2 * tiny, 1, exit, 1) == inf)
assert(geometry.ray_rect(1090, 430, 0, 0, exit, 0) == 0)
assert(geometry.ray_rect(1090 + tiny, 430, 0, 0, exit, 1) == inf)
assert(geometry.ray_rect(1000, 299, 0, 1, exit, 1) == 1)
assert(geometry.ray_rect(1000, 299, 0, 1, exit, 1 - tiny) == inf)

-- Reference: intersect the segment with each of the four edges separately.
local function edge_hit(x, y, dx, dy, r, limit)
	if geometry.contains(r, x, y) then return 0 end
	local first = inf
	for _, edge in ipairs({r.x, r.x + r.w}) do
		if dx ~= 0 then
			local t = (edge - x) / dx
			local at = y + t * dy
			if t >= 0 and t <= limit and at >= r.y and at <= r.y + r.h then first = math.min(first, t) end
		end
	end
	for _, edge in ipairs({r.y, r.y + r.h}) do
		if dy ~= 0 then
			local t = (edge - y) / dy
			local at = x + t * dx
			if t >= 0 and t <= limit and at >= r.x and at <= r.x + r.w then first = math.min(first, t) end
		end
	end
	return first
end

local r = {x = -1, y = -2, w = 3, h = 4}
for x = -4, 4 do
	for y = -4, 4 do
		for dx = -2, 2 do
			for dy = -2, 2 do
				for _, limit in ipairs({0.5, 1, 4}) do
					local t = geometry.ray_rect(x, y, dx, dy, r, limit)
					assert(t == edge_hit(x, y, dx, dy, r, limit))
				end
			end
		end
	end
end

-- A grazing line must still be blocked. The final half-unit remains
-- measurable, so the wall itself is reachable from either side.
local strip = {{x = 40, y = 0, w = 10, h = 1}}
assert(not geometry.visible(0, -0.001, 70, 0.002, strip))
assert(geometry.visible(0, 0.001, 70, -0.002, strip))
assert(geometry.visible(0, 0, 40.5, 0, strip))
assert(not geometry.visible(0, 0, 40.5 + tiny, 0, strip))
assert(geometry.visible(70, 1, 49.5, 1, strip))

-- Contact is open for movement. Slide to a second wall or stop on both
-- axes simultaneously, regardless of iteration order.
local vertical = {x = 10, y = -10, w = 2, h = 40}
local horizontal = {x = -10, y = 20, w = 20, h = 2}
for _, walls in ipairs({{vertical, horizontal}, {horizontal, vertical}}) do
	local x, y = geometry.move(walls, 1, 0, 0, 100, 100)
	assert(x == 9 and y == 19)
	x, y = geometry.move(walls, 1, 0, 0, 18, 38)
	assert(x == 9 and y == 19)
	x, y = geometry.move(walls, 1, 9, 19, 9, -50)
	assert(x == 9 and y == -50)
	x, y = geometry.move(walls, 1, 9, 19, 9, 19)
	assert(x == 9 and y == 19)
	x, y = geometry.move(walls, 1, 9 - tiny, 1, 9 + tiny, 2)
	assert(x == 9 and y == 2)
	x, y = geometry.move(walls, 1, 100, 5, -100, 5)
	assert(x == 13 and y == 5)
end
print('PASS geometry: 6075 ray comparisons, tiny movements, visibility, sliding and corner contacts')
