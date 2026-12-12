local M = {}

function M.contains(r, x, y, margin)
	margin = margin or 0
	return x >= r.x - margin and x <= r.x + r.w + margin
		and y >= r.y - margin and y <= r.y + r.h + margin
end

-- Identify the actual rectangle boundary at a ray hit, retaining its endpoints
-- and orientation rather than reducing the surface to a billboard.
function M.rect_edge(r, x, y)
	local side, nearest = 'left', math.abs(x-r.x)
	local d = math.abs(x-r.x-r.w)
	if d < nearest then side,nearest = 'right',d end
	d = math.abs(y-r.y)
	if d < nearest then side,nearest = 'top',d end
	d = math.abs(y-r.y-r.h)
	if d < nearest then side = 'bottom' end
	if side == 'left' or side == 'right' then
		local edge_x = side == 'left' and r.x or r.x+r.w
		return {id=side,ax=edge_x,ay=r.y,bx=edge_x,by=r.y+r.h}
	end
	local edge_y = side == 'top' and r.y or r.y+r.h
	return {id=side,ax=r.x,ay=edge_y,bx=r.x+r.w,by=edge_y}
end

-- Times at which one coordinate enters and leaves an interval. A tiny
-- nonzero delta can still cross an edge. Parallel sightlines include the
-- boundary, while movement along a touching wall must be free to slide.
local function axis_interval(origin, delta, low, high, closed)
	if delta > 0 then return (low - origin) / delta, (high - origin) / delta end
	if delta < 0 then return (high - origin) / delta, (low - origin) / delta end
	if (origin > low and origin < high) or (closed and (origin == low or origin == high)) then
		return -math.huge, math.huge
	end
	return math.huge, -math.huge
end

function M.ray_rect(ox, oy, dx, dy, r, limit)
	local enter_x, leave_x = axis_interval(ox, dx, r.x, r.x + r.w, true)
	if leave_x < 0 or enter_x > limit then return math.huge end
	local enter_y, leave_y = axis_interval(oy, dy, r.y, r.y + r.h, true)
	local near = math.max(0, enter_x, enter_y)
	return near <= math.min(limit, leave_x, leave_y) and near or math.huge
end

function M.visible(px, py, tx, ty, walls)
	local dx, dy = tx - px, ty - py
	local distance = math.sqrt(dx * dx + dy * dy)
	if distance <= 0.5 then return true end
	dx, dy = dx / distance, dy / distance
	local min_x, max_x = math.min(px, tx), math.max(px, tx)
	local min_y, max_y = math.min(py, ty), math.max(py, ty)
	for _, wall in ipairs(walls) do
		if max_x >= wall.x and min_x <= wall.x + wall.w and max_y >= wall.y and min_y <= wall.y + wall.h
				and M.ray_rect(px, py, dx, dy, wall, distance) < distance - 0.5 then
			return false
		end
	end
	return true
end

function M.overlaps_square(wall, x, y, radius)
	return x > wall.x - radius and x < wall.x + wall.w + radius
		and y > wall.y - radius and y < wall.y + wall.h + radius
end

function M.move(walls, radius, x, y, tx, ty)
	-- Each contact removes at least one velocity component, so at most two
	-- sweeps resolve both the first hit and any collision while sliding.
	for _ = 1, 2 do
		local dx, dy = tx - x, ty - y
		if dx == 0 and dy == 0 then break end
		local min_x, max_x = math.min(x, tx), math.max(x, tx)
		local min_y, max_y = math.min(y, ty), math.max(y, ty)
		local first, stop_x, stop_y = 1, nil, nil
		for _, wall in ipairs(walls) do
			local left, right = wall.x - radius, wall.x + wall.w + radius
			local top, bottom = wall.y - radius, wall.y + wall.h + radius
			-- Reject distant walls before solving for an exact contact time.
			if max_x > left and min_x < right and max_y > top and min_y < bottom then
				local enter_x, leave_x = axis_interval(x, dx, left, right, false)
				local enter_y, leave_y = axis_interval(y, dy, top, bottom, false)
				local t = math.max(enter_x, enter_y)
				if t >= 0 and t <= first and t < math.min(leave_x, leave_y) then
					if t < first then stop_x, stop_y = nil, nil end
					first = t
					if enter_x == t then stop_x = dx > 0 and left or right end
					if enter_y == t then stop_y = dy > 0 and top or bottom end
				end
			end
		end
		if not stop_x and not stop_y then return tx, ty end
		x, y = stop_x or x + dx * first, stop_y or y + dy * first
		tx, ty = stop_x or tx, stop_y or ty
	end
	return x, y
end

return M
