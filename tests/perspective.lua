-- Numerical checks for the actual single-row renderer, independent of Defold.
local camera = require 'main.perspective'
local view = require 'main.plane_view'
local shapes = require 'main.line_geometry'
local fov, range = math.pi / 2, 1600
local player = {x = 0, y = 0, facing_x = 1, facing_y = 0}
local center = camera.LEFT + camera.WIDTH / 2
local function render(objects)
	return view.strokes(player, fov, objects, range)
end

local function pixel(strokes, x)
	for _, stroke in ipairs(strokes) do
		if stroke.x1 <= x and x < stroke.x2 then return stroke end
	end
end

local function extent(strokes, id)
	local first, last
	for _, stroke in ipairs(strokes) do
		if stroke.id == id then
			first = first or stroke.x1
			last = stroke.x2
		end
	end
	return first, last
end

local function close(actual, expected)
	assert(math.abs(actual - expected) <= 0.50001, tostring(actual)..' differs from '..expected)
end

-- The tip of this triangle points towards the observer. The two visible
-- faces meet at the center pixel. Both sides of the back wall must survive.
local wall = shapes.rectangle('wall', 'wall', {x = 400, y = -600, w = 8, h = 1200})
local guard = shapes.regular('guard', 'guard', 200, 0, 3, 40, math.pi)
local scene = {guard, wall}
local strokes, points = render(scene)
assert(#points == 1 and points[1].id == 'guard', 'Only the exposed apex should be marked')
close(points[1].x, center)
local left, right = extent(strokes, 'guard')
assert(pixel(strokes, left - 1).id == 'wall' and pixel(strokes, right).id == 'wall')
assert(pixel(strokes, center - 1).shade ~= pixel(strokes, center).shade)
local half_width = camera.WIDTH / 2 * 40 * math.sin(math.pi/3) / 220
close(left, center - half_width)
close(right, center + half_width)
assert(strokes[1].x1 == camera.LEFT and strokes[#strokes].x2 == camera.LEFT + camera.WIDTH)
for i = 2, #strokes do assert(strokes[i-1].x2 == strokes[i].x1) end

player.x = 60
local nearer = render(scene)
local near_left, near_right = extent(nearer, 'guard')
assert(near_left < left and near_right > right)
assert(pixel(nearer, center).shade > pixel(strokes, center).shade)
player.x = 0
player.facing_x, player.facing_y = math.cos(0.2), math.sin(0.2)
local turned_left, turned_right = extent(render(scene), 'guard')
assert(turned_left < left and turned_right < right)
player.facing_x, player.facing_y = -1, 0
assert(#render(scene) == 0)
player.facing_x = 1

-- Turn the actual triangle on the paper. Its forward vertex moves across
-- the line until a single side faces the observer and there is no corner.
local rotated = shapes.regular('turned', 'guard', 200, 0, 3, 40, math.pi + 0.2)
local _, rotated_points = render({wall, rotated})
assert(#rotated_points == 1 and rotated_points[1].id == 'turned')
local apex = rotated.points[1]
assert(math.abs(rotated_points[1].x - (center + camera.WIDTH / 2 * apex.y / apex.x)) < 1e-6)
assert(rotated_points[1].x < center)
local face_on = shapes.regular('face', 'guard', 200, 0, 3, 40, 0)
local _, flat_points = render({wall, face_on})
assert(#flat_points == 0, 'A flat side and its two silhouette ends should draw just a line')
local cover = shapes.rectangle('cover', 'desk', {x = 100, y = -3, w = 8, h = 6})
local covered, covered_points = render({wall, guard, cover})
assert(pixel(covered, center - 40).id == 'guard' and pixel(covered, center + 40).id == 'guard')
assert(#covered_points == 0, 'A hidden apex should not show through its occluder')
local subdivided = {id = 'split', kind = 'wall', points = {
	{x = 200, y = -20}, {x = 200, y = 0}, {x = 200, y = 20}, {x = 205, y = 20}, {x = 205, y = -20}
}}
local _, split_points = render({subdivided})
assert(#split_points == 0, 'Collinear subdivisions do not make visible corners')

-- From a walkable circle's interior the first forward hit is its exit.
local circle = shapes.circle('circle', 'slice', 200, 0, 40)
local _, circle_points = render({wall, circle})
assert(#circle_points == 0, 'A resolved circle has neither side junctions nor marked silhouette ends')
local circle_left, circle_right = extent(render({circle}), 'circle')
local tangent = 40 / math.sqrt(200^2 - 40^2)
close(circle_left, center - camera.WIDTH * tangent / 2)
close(circle_right, center + camera.WIDTH * tangent / 2)
player.x = 200
local inside = render({circle})
assert(inside[1].x1 == camera.LEFT and inside[#inside].x2 == camera.LEFT + camera.WIDTH)
player.x = 240
assert(#render({circle}) == 0)
player.x = 0

-- Crossing segments exchange depth inside their shared angular footprint.
local a = {id = 'a', kind = 'door', points = {{x = 100,y = -50},{x = 300,y = 50}}}
local b = {id = 'b', kind = 'door', points = {{x = 300,y = -50},{x = 100,y = 50}}}
for _, objects in ipairs({{a, b}, {b, a}}) do
	local crossing = render(objects)
	assert(pixel(crossing, center - 30).id == 'a' and pixel(crossing, center + 30).id == 'b')
end

-- A foreground prop hides every covered direction. The outermost samples
-- still see a wall whose center is outside the field of view.
local desk = shapes.rectangle('desk', 'desk', {x = 90, y = -50, w = 25, h = 100})
assert(not extent(render({guard, desk}), 'guard'))
local partial = shapes.rectangle('long', 'wall', {x = 100, y = 75, w = 2, h = 900})
assert(pixel(render({partial}), camera.LEFT + camera.WIDTH - 1).id == 'long')
local beyond = shapes.circle('far', 'slice', range + 100, 0, 50)
assert(#render({beyond}) == 0)
local across_eye = {id = 'edge', kind = 'wall', points = {{x = -50, y = -30}, {x = 110, y = 10}}}
local clipped = render({across_eye})
assert(pixel(clipped, camera.LEFT) and pixel(clipped, center))
assert(not pixel(clipped, camera.LEFT + camera.WIDTH - 1))
local end_on = {id = 'door', kind = 'door', points = {{x = 110, y = 0}, {x = 120, y = 0}}}
local function one_pixel(object)
	local runs, dots = render({wall, object})
	local left, right = extent(runs, object.id)
	assert(right - left == 1 and #dots == 1 and dots[1].id == object.id)
	close(dots[1].x, (left + right) / 2)
	for _, objects in ipairs({{object, desk}, {desk, object}}) do
		local hidden, hidden_points = render(objects)
		assert(not extent(hidden, object.id) and #hidden_points == 0)
	end
end
one_pixel(end_on)
one_pixel({id = 'tip', kind = 'trace_a', points = {{x = 120, y = 0}}})
one_pixel(shapes.circle('tiny', 'slice', 120, 0, 0.01))
local slope = camera.lens(fov).slopes[600]
one_pixel(shapes.circle('single-ray', 'slice', 120, 120 * slope, 0.01))
assert(#render({{id = 'behind', kind = 'door', points = {{x = -100, y = 0}, {x = -10, y = 0}}}}) == 0)

local function segment(x1, y1, x2, y2)
	return {id = 'edge', kind = 'door', points = {{x = x1, y = y1}, {x = x2, y = y2}}}
end

-- The last half pixel inside either view boundary is still visible during a
-- turn. Both shapes have centres outside the camera in these fixtures.
for _, side in ipairs({-1, 1}) do
	local threshold = segment(200, side * 199.95, 200, side * 390)
	local slice = shapes.circle('sliver', 'slice', 200, side * (200 + 3 * math.sqrt(2) - 0.02), 3)
	for _, object in ipairs({threshold, slice}) do
		local runs, dots = render({object})
		local left, right = extent(runs, object.id)
		local border = side < 0 and camera.LEFT or camera.LEFT + camera.WIDTH - 1
		assert(left == border and right == border + 1 and #dots == 1)
	end
	local boundary = segment(200, side * 200, 500, side * 500)
	assert(#render({boundary}) == 1, 'An end-on line exactly on the view boundary must remain a point')
	assert(#render({shapes.circle('tangent', 'slice', 200, side * (200 + 3 * math.sqrt(2)), 3)}) == 1)
	assert(#render({segment(200, side * 200.01, 200, side * 390)}) == 0)
	assert(#render({shapes.circle('out', 'slice', 200, side * (200 + 3 * math.sqrt(2) + 0.02), 3)}) == 0)
end

-- The nearest visible part of a nearly end-on edge is in front of a wall
-- even if its midpoint and far endpoint are behind it.
local shallow = segment(100, 0, 1200, 0.05)
local barrier = shapes.rectangle('barrier', 'wall', {x = 200, y = -100, w = 1, h = 200})
for _, objects in ipairs({{shallow, barrier}, {barrier, shallow}}) do
	local runs, dots = render(objects)
	assert(extent(runs, shallow.id) and #dots == 1 and dots[1].id == shallow.id)
end
local tiny_near = render({segment(1e-5, -1e-5, 1e-5, 1e-5)})
assert(tiny_near[1].x1 == camera.LEFT and tiny_near[#tiny_near].x2 == camera.LEFT + camera.WIDTH)
local tiny_corner = shapes.regular('small', 'guard', 2e-5, 0, 3, 4e-6, math.pi)
local _, near_points = render({tiny_corner})
assert(#near_points == 1 and math.abs(near_points[1].x - center) < 1e-6)

-- Range is measured at the continuous bearing, even for a point between
-- sampled rays. Clipping also retains tiny portions across the range cap.
local direction = 0.7
local depth = range / math.sqrt(1 + direction * direction)
local at_range = segment(depth, direction * depth, depth, direction * depth)
assert(#render({at_range}) == 1)
assert(#view.strokes(player, fov, {at_range}, range - 0.01) == 0)
assert(#view.strokes(player, fov, {segment(199, 0, 401, 0.04)}, 200) == 1)
local tangent_circle = shapes.circle('cap', 'slice', 400, 0, 10)
assert(#view.strokes(player, fov, {tangent_circle}, 390) == 1)
assert(#view.strokes(player, fov, {tangent_circle}, 389.99) == 0)

-- At the patrol's corner-facing pose its east vertex is exactly 75 units
-- from this walkable corridor position, between the two center rays.
local patrol = shapes.regular('guard', 'guard', 512, 320, 3, 42, 0)
local observer = {x = 629, y = 320, facing_x = -1, facing_y = 0}
local distances = {}
view.strokes(observer, fov, {patrol}, range, distances)
assert(math.abs(distances[patrol] - 75) < 1e-6, 'The exposed physical corner sets the guard interaction distance')

-- Looking nearly along the actual office threshold, a single pixel samples
-- the middle of the threshold at 80.08 units. Its exposed near end is at 40.
local doorway = shapes.door('exit', 'exit_office', {x=965,y=300,w=80,h=120})
observer = {x = 1005.065, y = 260, facing_x = 0, facing_y = 1}
local near_door = math.sqrt(40^2 + 0.065^2)
local divider = shapes.rectangle('divider', 'wall', {x=990,y=325,w=30,h=2})
for _, objects in ipairs({{doorway}, {doorway, divider}, {divider, doorway}}) do
	distances = {}
	local picture = view.strokes(observer, fov, objects, range, distances)
	assert(extent(picture, 'exit') and math.abs(distances[doorway] - near_door) < 1e-6,
		'The near end of a single-pixel door must survive in front of a divider')
end

-- The closest portion of a wall is hidden behind a horizontal band. The
-- nearest exposed point on x=80 is at the occluder's silhouette slope 7/40.
local back = segment(80, -60, 80, 60)
local front = shapes.rectangle('front', 'prop', {x=40,y=-7,w=1,h=14})
for _, objects in ipairs({{back, front}, {front, back}}) do
	distances = {}
	view.strokes(player, fov, objects, range, distances)
	local expected = 80 * math.sqrt(1 + (7/40)^2)
	assert(math.abs(distances[back] - expected) < 1e-6, 'The sampled span must end at the actual occluding corner')
end

-- A tiny circle with a sampled center ray competes at its near boundary,
-- just like the narrow threshold. The divider cuts through its interior.
local speck = shapes.circle('speck', 'slice', 100, 90/616, 0.075)
local veil = shapes.rectangle('veil', 'wall', {x=99.945,y=-1,w=0.001,h=2})
for _, objects in ipairs({{speck,veil}, {veil,speck}}) do
	distances = {}
	view.strokes(player, fov, objects, range, distances)
	local expected = math.sqrt(speck.x^2 + speck.y^2) - speck.radius
	assert(distances[speck] and math.abs(distances[speck] - expected) < 1e-7)
end

-- Independent world-coordinate reference: sample unit directions and choose
-- the first positive intersection with any finite edge or circle.
local function reference_hit(object, ox, oy, ux, uy)
	if object.radius then
		local x, y = object.x - ox, object.y - oy
		local along = x * ux + y * uy
		local square = object.radius^2 - (x * uy - y * ux)^2
		if square >= 0 then
			local root = math.sqrt(square)
			if along - root > 1e-7 then return along - root end
			if along + root > 1e-7 then return along + root end
		end
	else
		local best = math.huge
		local vertices = object.points
		for i = 1, (#vertices == 2 and 1 or #vertices) do
			local a, b = vertices[i], vertices[i % #vertices + 1]
			local ax, ay, ex, ey = a.x - ox, a.y - oy, b.x - a.x, b.y - a.y
			local cross = ux * ey - uy * ex
			if math.abs(cross) > 1e-12 then
				local t, part = (ax * ey - ay * ex) / cross, (ax * uy - ay * ux) / cross
				if t > 1e-7 and part >= 0 and part <= 1 and t < best then best = t end
			end
		end
		return best
	end
	return math.huge
end
local comparison = {wall, guard, cover, shapes.circle('arc', 'slice', 150, 40, 19)}
for i, angle in ipairs({0, 0.35, -0.6, 0.82}) do
	observer = {x=i*9, y=-3*i, facing_x=math.cos(angle), facing_y=math.sin(angle)}
	distances = {}
	view.strokes(observer, fov, comparison, range, distances)
	local sampled = {}
	for n = 0, 16384 do
		local direction = angle + fov * (n / 16384 - 0.5)
		local ux, uy = math.cos(direction), math.sin(direction)
		local owner, nearest = nil, range
		for _, object in ipairs(comparison) do
			local d = reference_hit(object, observer.x, observer.y, ux, uy)
			if d < nearest then nearest, owner = d, object end
		end
		if owner and nearest < (sampled[owner] or math.huge) then sampled[owner] = nearest end
	end
	for _, object in ipairs(comparison) do
		local observed, expected = distances[object], sampled[object]
		assert((not observed) == (not expected), 'Continuous and rendered visibility disagree for '..object.id)
		if observed then assert(math.abs(observed - expected) < 0.06, 'Radial distance mismatch for '..object.id) end
	end
end
-- The same camera alternates between wide and empty frames, surfaces of
-- different types and projections with/without distance measurements.
local workspace = view.new_workspace()
local function compare_frames(expected, actual)
	assert(#actual == #expected, 'Stale or missing output after reusing a camera workspace')
	for i, sample in ipairs(expected) do
		for field, value in pairs(sample) do
			assert(actual[i][field] == value, 'Reused output differs at '..i..' field '..field)
		end
	end
end
local function reuse(eye, angle, objects, limit, measure)
	local expected, actual = {}, {}
	local runs, dots = view.strokes(eye, angle, objects, limit, measure and expected or nil)
	local reused, markers = view.strokes(eye, angle, objects, limit, measure and actual or nil, workspace)
	compare_frames(runs, reused)
	compare_frames(dots, markers)
	for _, object in ipairs(objects) do
		assert(actual[object] == expected[object], 'Reused distance differs for '..object.id)
	end
	return reused, markers
end
local pooled, markers = reuse(player, fov, scene, range, true)
local first_run, first_marker = pooled[1], markers[1]
local other = view.new_workspace()
local independent, independent_points = view.strokes(player, fov, scene, range, {}, other)
assert(independent ~= pooled and independent_points ~= markers)
assert(independent[1] ~= first_run and independent_points[1] ~= first_marker)
reuse(player, fov, {}, range, true)
assert(#pooled == 0 and #markers == 0)
reuse(player, fov, {speck, veil}, range, false)
reuse(observer, fov / 2, comparison, range, true)
reuse(player, fov, {wall, guard, desk}, range, true)
reuse({x = 200, y = 0, facing_x = 0, facing_y = 1}, fov, {circle}, range, true)
reuse(player, fov, {tangent_circle}, 390, true)
reuse(player, fov, {tangent_circle}, 389.99, true)
local again, again_points = reuse(player, fov, scene, range, true)
assert(again == pooled and again_points == markers and again[1] == first_run and again_points[1] == first_marker)
compare_frames(strokes, independent)
compare_frames(points, independent_points)

-- Equal-depth surfaces use their stable IDs even if their order changes.
local duplicate = shapes.rectangle('a-wall', 'wall', {x = 400, y = -600, w = 8, h = 1200})
for _, objects in ipairs({{wall, duplicate}, {duplicate, wall}}) do
	local visible = {}
	local image = view.strokes(player, fov, objects, range, visible, workspace)
	assert(pixel(image, center).id == duplicate.id and visible[duplicate] and not visible[wall])
end
print('PASS planar optics: visible corners, subpixel occlusion, clipped boundaries, radial range, circular tangencies and camera reuse')
