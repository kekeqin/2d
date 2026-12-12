-- Boundaries of objects in the same XY plane as the player.
local M = {}

function M.center(rect)
	return rect.x + rect.w * 0.5, rect.y + rect.h * 0.5
end

function M.rectangle(id, kind, rect)
	local x, y = rect.x, rect.y
	local right, bottom = x + rect.w, y + rect.h
	return {id = id, kind = kind, points = {
		{x = x, y = y}, {x = right, y = y},
		{x = right, y = bottom}, {x = x, y = bottom}
	}}
end

-- An exit is a threshold across the long axis of its interaction area.
function M.door(id, kind, rect)
	local x, y = rect.x, rect.y
	local dx, dy = rect.w, rect.h
	if dx >= dy then
		y, dy = y + dy * 0.5, 0
	else
		x, dx = x + dx * 0.5, 0
	end
	return {id = id, kind = kind, points = {{x = x, y = y}, {x = x + dx, y = y + dy}}}
end

function M.vertices(x, y, sides, radius, rotation, points)
	points = points or {}
	for i = 0, sides - 1 do
		local angle = rotation + i * 2 * math.pi / sides
		local p = points[i + 1] or {}
		p.x, p.y = x + math.cos(angle) * radius, y + math.sin(angle) * radius
		points[i + 1] = p
	end
	for i = #points, sides + 1, -1 do points[i] = nil end
	return points
end

function M.regular(id, kind, x, y, sides, radius, rotation)
	return {id = id, kind = kind, points = M.vertices(x, y, sides, radius, rotation)}
end

function M.circle(id, kind, x, y, radius)
	return {id = id, kind = kind, x = x, y = y, radius = radius}
end

return M
