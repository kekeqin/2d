-- Map interactions use visible XY boundaries. First person uses the exact projected image.
local data = require "main.game_data"
local geometry = require "main.geometry"
local line_geometry = require "main.line_geometry"
local scene = require "main.scene_geometry"
local world = require "main.world"
local normalize, get_slice_radius = world.normalize, world.slice_radius
local rect_center = line_geometry.center
local INF = math.huge
local COS_HALF = math.cos(data.FIRST_PERSON_FOV * 0.5)
local SIN_HALF = math.sin(data.FIRST_PERSON_FOV * 0.5)
local M = {}

local function clamp(v, lo, hi)
	return math.max(lo, math.min(hi, v))
end

local function approx(a, b)
	return math.abs(a - b) < 0.0001
end

local function length(x, y)
	return math.sqrt(x * x + y * y)
end

local function distance(ax, ay, bx, by)
	return length(ax - bx, ay - by)
end

local function distance_to_rect(px, py, r)
	return distance(px, py, clamp(px, r.x, r.x + r.w), clamp(py, r.y, r.y + r.h))
end

-- Find the nearest visible part of a boundary. The nearest unconstrained
-- point, field of view edges and wall shadow edges bound the search.
local function visible_boundary_distance(self, cos_half_fov, sin_half_fov, nx, ny, closest, intersect)
	if closest > data.INTERACTION_RANGE then return INF end
	if closest <= 0 then return 0 end
	local p = self.player
	local fx, fy = p.facing_x, p.facing_y
	local function in_view(ux, uy)
		return not self.first_person_view or ux * fx + uy * fy >= cos_half_fov - 1e-7
	end
	if in_view(nx, ny) and geometry.visible(p.x, p.y, p.x + nx * closest, p.y + ny * closest, self.walls) then
		return closest
	end
	local best = INF
	local function try_ray(ux, uy)
		if not in_view(ux, uy) then return end
		local hit = intersect(p.x, p.y, ux, uy)
		if hit >= 0 and hit <= data.INTERACTION_RANGE and hit < best
				and geometry.visible(p.x, p.y, p.x + ux * hit, p.y + uy * hit, self.walls) then best = hit end
	end
	if self.first_person_view then
		try_ray(fx * cos_half_fov - fy * sin_half_fov, fy * cos_half_fov + fx * sin_half_fov)
		try_ray(fx * cos_half_fov + fy * sin_half_fov, fy * cos_half_fov - fx * sin_half_fov)
	end
	local function check_side(ax, ay, bx, by)
		local ux, uy = normalize(ax - p.x, ay - p.y)
		local epsilon = 1e-6
		try_ray(ux - epsilon * uy, uy + epsilon * ux)
		try_ray(ux + epsilon * uy, uy - epsilon * ux)
		-- Boundaries can also cross a wall between its two corners.
		local ex, ey = normalize(bx - ax, by - ay)
		local side_length = length(bx - ax, by - ay)
		local first, last = intersect(ax, ay, ex, ey)
		local function check_crossing(along)
			if along >= 0 and along <= side_length then
				try_ray(normalize(ax + along * ex - p.x, ay + along * ey - p.y))
			end
		end
		check_crossing(first)
		if last then check_crossing(last) end
	end
	for _, wall in ipairs(self.walls) do
		if distance_to_rect(p.x, p.y, wall) <= data.INTERACTION_RANGE then
			local x, y, right, bottom = wall.x, wall.y, wall.x + wall.w, wall.y + wall.h
			check_side(x, y, right, y)
			check_side(right, y, right, bottom)
			check_side(right, bottom, x, bottom)
			check_side(x, bottom, x, y)
		end
	end
	return best
end

local function slice_interaction_distance(self, item, cos_half_fov, sin_half_fov)
	local radius = get_slice_radius(self)
	if radius <= 0 then return INF end
	local cx, cy = rect_center(item.rect)
	local dx, dy = cx - self.player.x, cy - self.player.y
	local center_dist = length(dx, dy)
	if center_dist <= radius then return 0 end
	local function intersect(ox, oy, ux, uy)
		local x, y = cx - ox, cy - oy
		local forward, side = x * ux + y * uy, y * ux - x * uy
		if math.abs(side) > radius then return INF end
		local half = math.sqrt(math.max(0, radius * radius - side * side))
		return forward - half, forward + half
	end
	return visible_boundary_distance(self, cos_half_fov, sin_half_fov,
		dx / center_dist, dy / center_dist, center_dist - radius, intersect)
end

local function edge_interaction_distance(self, a, b, cos_half_fov, sin_half_fov)
	local p = self.player
	local ex, ey = b.x - a.x, b.y - a.y
	local t = clamp(((p.x - a.x) * ex + (p.y - a.y) * ey) / (ex * ex + ey * ey), 0, 1)
	local dx, dy = a.x + t * ex - p.x, a.y + t * ey - p.y
	local closest = length(dx, dy)
	if closest > data.INTERACTION_RANGE then return INF end
	if closest <= 1e-7 then return 0 end
	local function intersect(ox, oy, ux, uy)
		local ax, ay = a.x - ox, a.y - oy
		local denominator = ux * ey - uy * ex
		if math.abs(denominator) < 1e-9 then
			if math.abs(ax * uy - ay * ux) > 1e-7 then return INF end
			local first, last = ax * ux + ay * uy, (b.x - ox) * ux + (b.y - oy) * uy
			return math.min(first, last), math.max(first, last)
		end
		local along = (ax * uy - ay * ux) / denominator
		if along < -1e-9 or along > 1 + 1e-9 then return INF end
		return (ax * ey - ay * ex) / denominator
	end
	return visible_boundary_distance(self, cos_half_fov, sin_half_fov, dx / closest, dy / closest, closest, intersect)
end

local function polygon_interaction_distance(self, points, cos_half_fov, sin_half_fov)
	local p, inside, best = self.player, true, INF
	for i, a in ipairs(points) do
		local b = points[i % #points + 1]
		-- All the game's convex boundaries list their vertices in the same order.
		if (b.x - a.x) * (p.y - a.y) - (b.y - a.y) * (p.x - a.x) < -1e-7 then
			inside = false
		end
		best = math.min(best, edge_interaction_distance(self, a, b, cos_half_fov, sin_half_fov))
	end
	return inside and 0 or best
end

local function interaction_distance(self, item, cos_half_fov, sin_half_fov)
	if item.kind == "slice" then return slice_interaction_distance(self, item, cos_half_fov, sin_half_fov) end
	if item.kind == "guard" then
		local g = data.GUARD
		if distance(self.player.x, self.player.y, g.x, g.y) > g.radius + data.INTERACTION_RANGE + 1e-7 then return INF end
		return polygon_interaction_distance(self, scene.get(self).targets[item].points, cos_half_fov, sin_half_fov)
	end
	local p, r = self.player, item.rect
	if distance_to_rect(p.x, p.y, r) > data.INTERACTION_RANGE then return INF end
	if item.kind:match("^trace_") then
		return polygon_interaction_distance(self, scene.get(self).targets[item].points, cos_half_fov, sin_half_fov)
	end
	-- Doorways and the other rectangular triggers keep their full map areas.
	local tx, ty = clamp(p.x, r.x, r.x + r.w), clamp(p.y, r.y, r.y + r.h)
	local dx, dy = tx - p.x, ty - p.y
	local closest = length(dx, dy)
	local forward = p.facing_x * dx + p.facing_y * dy
	if (not self.first_person_view or forward >= closest * cos_half_fov)
			and geometry.visible(p.x, p.y, tx, ty, self.walls) then
		return closest
	end
	return polygon_interaction_distance(self, line_geometry.rectangle(nil, item.kind, r).points, cos_half_fov, sin_half_fov)
end

local function projected_interaction_distance(self, view, shape)
	if not shape then return INF end
	local p = self.player
	-- A threshold can pass through the eye, where the projection has zero depth.
	if shape.points and #shape.points == 2 then
		local a, b = shape.points[1], shape.points[2]
		if p.x >= a.x - 1e-7 and p.x <= b.x + 1e-7 and p.y >= a.y - 1e-7 and p.y <= b.y + 1e-7 then return 0 end
	end
	local visible = view.distances[shape]
	if visible and shape.radius and distance(p.x, p.y, shape.x, shape.y) <= shape.radius then return 0 end
	return visible or INF
end

function M.nearest(self, view)
	if self.first_person_view then view = view or scene.image(self) end
	local best, best_dist, best_center_dist = nil, INF, INF
	local cos_half_fov, sin_half_fov = COS_HALF, SIN_HALF
	for _, item in ipairs(self.interactables) do
		local dist
		if view and not (item.kind == "gate" and self.stage >= 2) then
			dist = projected_interaction_distance(self, view, view.targets[item])
		else
			dist = interaction_distance(self, item, cos_half_fov, sin_half_fov)
		end
		if dist <= data.INTERACTION_RANGE + 0.0001 then
			local cx, cy = rect_center(item.rect)
			local center_dist = distance(self.player.x, self.player.y, cx, cy)
			if dist < best_dist or (approx(dist, best_dist) and center_dist < best_center_dist) then
				best, best_dist, best_center_dist = item, dist, center_dist
			end
		end
	end
	return best
end

return M
