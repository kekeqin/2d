local camera = require 'main.perspective'
local M = {}
local EPSILON = 1e-7
local ROUND_OFF = 1e-12
local floor = math.floor

-- Each camera can keep one workspace. The returned lists and their entries
-- are valid until the next projection into that same workspace.
function M.new_workspace()
	return {
		hit = {}, depth = {}, distance = {}, light = {}, surfaces = {},
		strokes = {}, points = {}, stroke_pool = {}, point_pool = {}
	}
end

-- A shared record per projected edge or circle, not per covered column.
local function new_surface(row, object, edge_index)
	local index = row.count + 1
	row.count = index
	local surface = row.surfaces[index]
	if not surface then
		surface = {}
		row.surfaces[index] = surface
	end
	surface.owner, surface.edge = object, edge_index
	surface.point, surface.left, surface.radius = nil, nil, nil
	return surface
end

-- A ray in camera coordinates is (forward, right) = (t, t * slope).
-- At each pixel retain the nearest boundary, including exit edges seen from inside.
local function hit_dot(row, column, surface, depth, light, is_point, distance)
	if depth < EPSILON or distance > row.limit then return end
	local previous = row.hit[column]
	if previous and (row.depth[column] < depth
		or (row.depth[column] == depth and previous.owner.id <= surface.owner.id)) then return end
	surface.point = is_point
	row.hit[column], row.depth[column] = surface, depth
	row.distance[column], row.light[column] = distance, light
end

-- Light comes from ahead of the viewer's left shoulder, in the plane.
local function lighting(normal_forward, normal_right)
	return 0.82 + 0.18 * (-0.8 * normal_forward - 0.6 * normal_right)
end

-- A point or an edge seen end-on occupies the nearest pixel on the same
-- sightline as every other boundary and takes part in the same depth test.
local function point(row, surface, forward, right, light)
	if forward < EPSILON then return end
	local x = row.lens.center + row.lens.focal * right / forward
	if x < 0.5 - EPSILON or x > camera.WIDTH + 0.5 + EPSILON then return end
	local column = math.max(1, math.min(camera.WIDTH, math.floor(x + 0.5)))
	hit_dot(row, column, surface, forward, light, true, math.sqrt(forward * forward + right * right))
end

-- Retain parameters t in [lo,hi] where a + t*(b-a) >= 0.
local function clip(lo, hi, a, b)
	if a < 0 then
		if b < 0 then return 1, 0 end
		lo = math.max(lo, a / (a - b))
	elseif b < 0 then
		hi = math.min(hi, a / (a - b))
	end
	return lo, hi
end

local function edge(row, object, edge_index, af, ar, bf, br)
	if af < EPSILON and bf < EPSILON then return end
	local df, dr = bf - af, br - ar
	local length_squared = df * df + dr * dr
	if length_squared == 0 then
		point(row, new_surface(row, object), af, ar, 1)
		return
	end
	local cross = af * dr - ar * df
	local side_limit = row.side_limit
	local lo, hi = clip(0, 1, af - EPSILON, bf - EPSILON)
	lo, hi = clip(lo, hi, af * side_limit + ar, bf * side_limit + br)
	lo, hi = clip(lo, hi, af * side_limit - ar, bf * side_limit - br)
	if lo > hi then return end

	local closest = -(af * df + ar * dr) / length_squared
	if af * af + ar * ar > row.range_squared or bf * bf + br * br > row.range_squared then
		-- Intersect the line with the radial range cap before pixel rounding.
		local remaining = row.range_squared - cross * cross / length_squared
		if remaining < -ROUND_OFF * row.range_squared then return end
		local spread = math.sqrt(math.max(0, remaining) / length_squared)
		lo, hi = math.max(lo, closest - spread), math.min(hi, closest + spread)
		if lo > hi then return end
	end
	local lens = row.lens
	local a = lens.center + lens.focal * (ar + lo * dr) / math.max(EPSILON, af + lo * df)
	local b = lens.center + lens.focal * (ar + hi * dr) / math.max(EPSILON, af + hi * df)
	local first = math.max(1, math.ceil(math.min(a, b)))
	local last = math.min(camera.WIDTH, math.floor(math.max(a, b)))
	local length = math.sqrt(length_squared)
	local sign = cross > 0 and -1 or 1
	local light = lighting(sign * dr / length, -sign * df / length)
	local t = math.max(lo, math.min(closest, hi))
	local near_f, near_r = math.max(EPSILON, af + t * df), ar + t * dr
	if first >= last then
		if first == last then
			hit_dot(row, first, new_surface(row, object, edge_index), near_f, light, math.abs(b - a) <= 1,
				math.sqrt(near_f * near_f + near_r * near_r))
		else
			point(row, new_surface(row, object), near_f, near_r, light)
		end
		return
	end
	local surface = new_surface(row, object, edge_index)
	if row.measure then
		surface.left = (math.min(a, b) - lens.center) / lens.focal
		surface.right = (math.max(a, b) - lens.center) / lens.focal
		surface.closest, surface.cross, surface.df, surface.dr = near_r / near_f, cross, df, dr
	end
	local slopes, lengths, limit = lens.slopes, lens.lengths, row.limit
	local hits, depths, distances, lights = row.hit, row.depth, row.distance, row.light
	for column = first, last do
		local depth = cross / (dr - slopes[column] * df)
		local previous = hits[column]
		if depth >= EPSILON and (not previous or depth < depths[column]
				or (depth == depths[column] and object.id < previous.owner.id)) then
			local distance = depth * lengths[column]
			if distance <= limit then
				hits[column], depths[column], distances[column], lights[column] = surface, depth, distance, light
			end
		end
	end
end

local function circle_intersection(forward, right, radius, slope)
	local a = 1 + slope * slope
	local separation = right - slope * forward
	local discriminant = a * radius * radius - separation * separation
	if discriminant < -ROUND_OFF * a * radius * radius then return end
	local middle = forward + slope * right
	local root = math.sqrt(math.max(0, discriminant))
	local depth = (middle - root) / a
	if depth >= EPSILON then return depth, 1 / radius end
	depth = (middle + root) / a
	if depth >= EPSILON then return depth, -1 / radius end
end

local function circle(row, object, forward, right)
	local radius = object.radius
	if forward + radius < EPSILON or radius <= 0 then return end
	local distance = math.sqrt(forward * forward + right * right)
	if math.abs(distance - radius) > row.limit then return end
	local lens = row.lens
	local half_view = lens.fov / 2
	local bearing = math.atan2(right, forward)
	local first, last = 1, camera.WIDTH
	local left, right_angle = -half_view, half_view
	if distance >= radius then
		local half_angle = math.asin(radius / distance)
		left, right_angle = math.max(-half_view, bearing - half_angle), math.min(half_view, bearing + half_angle)
		if left > right_angle + ROUND_OFF then return end
	else
		-- From inside, the closest visible boundary is away from the centre.
		bearing = math.atan2(-right, -forward)
	end
	local closest = math.tan(math.max(-half_view, math.min(half_view, bearing)))
	local left_slope, right_slope = math.tan(left), math.tan(right_angle)
	if distance >= radius then
		first = math.max(first, math.ceil(lens.center + lens.focal * left_slope))
		last = math.min(last, math.floor(lens.center + lens.focal * right_slope))
	end
	local surface = new_surface(row, object)
	if first == last then
		local depth, normal_scale = circle_intersection(forward, right, radius, closest)
		if depth then
			local light = lighting((depth - forward) * normal_scale, (depth * closest - right) * normal_scale)
			hit_dot(row, first, surface, depth, light, true, depth * math.sqrt(1 + closest * closest))
		end
		return
	end
	if row.measure then
		surface.left, surface.right, surface.closest = left_slope, right_slope, closest
		surface.forward, surface.side, surface.radius = forward, right, radius
	end
	local slopes, lengths, limit = lens.slopes, lens.lengths, row.limit
	local hits, depths, distances, lights = row.hit, row.depth, row.distance, row.light
	local first_sample, last_sample
	for column = first, last do
		local slope = slopes[column]
		local depth, normal_scale = circle_intersection(forward, right, radius, slope)
		local radial = depth and depth * lengths[column]
		if radial and radial <= limit then
			first_sample = first_sample or column
			last_sample = column
			local previous = hits[column]
			if not previous or depth < depths[column] or (depth == depths[column] and object.id < previous.owner.id) then
				hits[column], depths[column], distances[column] = surface, depth, radial
				lights[column] = lighting((depth - forward) * normal_scale, (depth * slope - right) * normal_scale)
			end
		end
	end
	if first_sample and first_sample == last_sample then
		surface.point = true
	elseif not first_sample then
		local depth = circle_intersection(forward, right, radius, closest)
		if depth then point(row, surface, depth, closest * depth, 1) end
	end
end

local function surface_depth(surface, slope)
	if slope < surface.left - ROUND_OFF or slope > surface.right + ROUND_OFF then return end
	if surface.radius then
		return circle_intersection(surface.forward, surface.side, surface.radius, slope)
	end
	return surface.cross / (surface.dr - slope * surface.df)
end

local function covered(surface, neighbor, slope)
	local front = surface_depth(neighbor, slope)
	if not front then return false end
	local depth = surface_depth(surface, slope)
	return not depth or front < depth - ROUND_OFF
end

-- A run ends either at its own silhouette or where the neighboring surface
-- overtakes it between two pixel centers. Find that bearing using the same
-- intersections as the renderer. Subpixel dots already carry their own depth.
local function visible_limit(row, surface, column, neighbor_column, outer)
	local inner = row.lens.slopes[column]
	outer = math.max(surface.left, math.min(surface.right, outer))
	local neighbor = row.hit[neighbor_column]
	if not neighbor then return outer end
	if not neighbor.left then return inner end
	if not covered(surface, neighbor, outer) then return outer end
	local silhouette = outer < inner and neighbor.right or neighbor.left
	if silhouette > math.min(inner, outer) and silhouette < math.max(inner, outer)
			and covered(surface, neighbor, silhouette) then
		return silhouette
	end
	for _ = 1, 26 do
		local mid = (inner + outer) * 0.5
		if covered(surface, neighbor, mid) then outer = mid else inner = mid end
	end
	return inner
end

local function consider(surface, slope, distances)
	local depth = surface_depth(surface, slope)
	if depth then
		local radial = depth * math.sqrt(1 + slope * slope)
		if radial < distances[surface.owner] then distances[surface.owner] = radial end
	end
end

local function refine_visible_distance(row, distances, first, last)
	local surface = row.hit[first]
	if not surface.left then return end
	local slopes = row.lens.slopes
	-- A single fallback dot may be located between samples; its distance was
	-- already taken at that exact bearing.
	if first == last and not surface_depth(surface, slopes[first]) then return end
	local left = visible_limit(row, surface, first, first - 1, slopes[first - 1] or -row.side_limit)
	local right = visible_limit(row, surface, last, last + 1, slopes[last + 1] or row.side_limit)
	consider(surface, left, distances)
	consider(surface, right, distances)
	if left < surface.closest and surface.closest < right then consider(surface, surface.closest, distances) end
end

-- A dot lies at a shared polygon vertex only when distinct incident edges
-- are actually frontmost on the two sides of its projected bearing.
local function visible_corner(player, row, column)
	local object = row.hit[column].owner
	local left, right = row.hit[column - 1].edge, row.hit[column].edge
	if not left or not right or left == right then return end
	local vertices = object.points
	local n = #vertices
	local index
	if left % n + 1 == right then index = left
	elseif right % n + 1 == left then index = right
	else return end
	local vertex = vertices[index]
	local a, b = vertices[(index - 2) % n + 1], vertices[index % n + 1]
	local ax, ay, bx, by = a.x - vertex.x, a.y - vertex.y, b.x - vertex.x, b.y - vertex.y
	local turn = ax * by - ay * bx
	if turn * turn <= ROUND_OFF * ROUND_OFF * (ax * ax + ay * ay) * (bx * bx + by * by) then return end
	local forward, side = camera.coordinates(player, vertex.x, vertex.y)
	if forward <= EPSILON or forward * forward + side * side > row.range_squared then return end
	local projected = row.lens.center + row.lens.focal * side / forward
	if projected >= column - 1 - EPSILON and projected <= column + EPSILON then
		return camera.LEFT + projected - 0.5
	end
end

local function output(list, pool, index)
	local entry = pool[index]
	if not entry then
		entry = {}
		pool[index] = entry
	end
	list[index] = entry
	return entry
end

-- Shade only the final frontmost samples. A colour run can span adjacent
-- faces of one object, but corners and distance refinement use face boundaries.
local function resolve(player, row, distances)
	local strokes, points = row.strokes, row.points
	local hits, radial, lights = row.hit, row.distance, row.light
	local stroke_count, point_count = 0, 0
	local first, surface_first = 1, 1
	local owner, tone, surface
	local nearest = math.huge
	for column = 1, camera.WIDTH + 1 do
		local next_surface = hits[column]
		local next_owner, next_tone
		if next_surface then
			next_owner = next_surface.owner
			local fog = 0.4 + 0.6 / (1 + radial[column] / 320)
			next_tone = floor(96 * lights[column] * fog + 0.5)
		end
		if owner ~= next_owner or tone ~= next_tone then
			if owner then
				stroke_count = stroke_count + 1
				local stroke = output(strokes, row.stroke_pool, stroke_count)
				stroke.id, stroke.kind, stroke.shade = owner.id, owner.kind, tone / 96
				stroke.x1, stroke.x2 = camera.LEFT + first - 1, camera.LEFT + column - 1
			end
			first, tone = column, next_tone
		end
		if surface ~= next_surface then
			if surface then
				if distances then
					if not distances[owner] or nearest < distances[owner] then distances[owner] = nearest end
					refine_visible_distance(row, distances, surface_first, column - 1)
				end
				local x
				if owner == next_owner then
					x = visible_corner(player, row, column)
				elseif surface.point and (not hits[column - 2] or owner ~= hits[column - 2].owner) then
					x = camera.LEFT + column - 1.5
				end
				if x then
					point_count = point_count + 1
					local dot = output(points, row.point_pool, point_count)
					dot.x, dot.id, dot.kind = x, owner.id, owner.kind
				end
			end
			surface_first, surface, owner = column, next_surface, next_owner
			nearest = math.huge
		end
		if surface and radial[column] < nearest then nearest = radial[column] end
	end
	for i = #strokes, stroke_count + 1, -1 do strokes[i] = nil end
	for i = #points, point_count + 1, -1 do points[i] = nil end
	-- Empty hits invalidate all associated samples. Release object references
	-- even when the next frame uses fewer surfaces or a different scene.
	for i = 1, camera.WIDTH do hits[i] = nil end
	for i = 1, row.count do row.surfaces[i].owner = nil end
	return strokes, points
end

-- If supplied, distances receives the shortest radial hit for each visible
-- object. Clear it before each new frame. Omit workspace for independent lists.
function M.strokes(player, fov, objects, range, distances, workspace)
	local row = workspace or M.new_workspace()
	if not row.lens or row.lens.fov ~= fov then
		row.lens = camera.lens(fov)
		row.side_limit = math.tan(fov / 2) * (1 + ROUND_OFF)
	end
	row.count, row.measure = 0, distances ~= nil
	row.limit, row.range_squared = range + EPSILON, range * range
	for _, object in ipairs(objects) do
		if object.radius then
			circle(row, object, camera.coordinates(player, object.x, object.y))
		else
			local points = object.points
			local first = #points == 2 and 2 or 1
			local previous = first == 2 and points[1] or points[#points]
			local af, ar = camera.coordinates(player, previous.x, previous.y)
			for i = first, #points do
				local bf, br = camera.coordinates(player, points[i].x, points[i].y)
				edge(row, object, i, af, ar, bf, br)
				af, ar = bf, br
			end
		end
	end

	return resolve(player, row, distances)
end

return M
