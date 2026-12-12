-- One set of boundaries for the map, interaction tests and the first-person image.
-- All mutable shapes and projection buffers belong to one game instance.
local data = require "main.game_data"
local world = require "main.world"
local plane_view = require "main.plane_view"
local line_geometry = require "main.line_geometry"
local rect_center = line_geometry.center
local M = {}

local function clamp(v, lo, hi)
	return math.max(lo, math.min(hi, v))
end

local function lerp(a, b, t)
	return a + (b - a) * t
end

local function guard_rotation(self)
	-- Hold the corner and the opposite edge towards the eastern corridor,
	-- giving a stationary observer time to recognize each pose.
	local time = (self.pulse - self.scene_started_at) % 8
	local half_cycle = math.min(time, 8 - time)
	local t = clamp((half_cycle - 0.5) / 3, 0, 1)
	return math.pi / 3 * t * t * (3 - 2 * t)
end

local trace_radii = { trace_a = 24, trace_b = 16, trace_c = 6, hidden_evidence = 24 }

local function trace_geometry(id, kind, rect)
	local x, y = rect_center(rect)
	local top, right, left = unpack(line_geometry.vertices(x, y, 3, trace_radii[kind], -math.pi * 0.5))
	local cut = 0.28
	return { id = id, kind = kind, points = {
		top,
		{ x = lerp(right.x, top.x, cut), y = lerp(right.y, top.y, cut) },
		{ x = lerp(right.x, left.x, cut), y = right.y },
		left
	} }
end

local actors = {
	archivist = {sides = 6, radius = 24, phase = 1.2},
	escort = {sides = 4, radius = 22, phase = 1.7},
	recorder = {sides = 5, radius = 24, phase = 2.3}
}

local function remember(source, rect)
	return {source = source, kind = source.kind, id = source.id, x = rect.x, y = rect.y, w = rect.w, h = rect.h}
end

local function matches(saved, source, rect)
	return saved.source == source and saved.kind == source.kind and saved.id == source.id and saved.x == rect.x
		and saved.y == rect.y and saved.w == rect.w and saved.h == rect.h
end

-- A door changes the wall list. Also handle replaced or edited rectangles,
-- including changes made by the editor without loading a different room.
local function valid(cache, self)
	if not cache or cache.index ~= self.current_scene or cache.orbis ~= self.cutscene_orbis
			or cache.gated ~= (self.current_scene == 1 and self.stage < 2) then return false end
	local walls, items, props = self.walls, self.interactables, data.scenes[cache.index].view_objects
	if #walls ~= #cache.walls or #items ~= #cache.items or #props ~= #cache.decor then return false end
	for i, wall in ipairs(walls) do
		if not matches(cache.walls[i], wall, wall) then return false end
	end
	for i, item in ipairs(items) do
		if not matches(cache.items[i], item, item.rect) then return false end
	end
	for i, prop in ipairs(props) do
		if not matches(cache.decor[i], prop, prop.rect) then return false end
	end
	return true
end

local function build(self, radius)
	local cache = {
		index = self.current_scene, orbis = self.cutscene_orbis,
		gated = self.current_scene == 1 and self.stage < 2,
		objects = {}, targets = {}, by_kind = {}, props = {},
		walls = {}, items = {}, decor = {}, actors = {}
	}
	local function add(object)
		cache.objects[#cache.objects + 1] = object
		return object
	end
	local north
	for i, wall in ipairs(self.walls) do
		cache.walls[i] = remember(wall, wall)
		-- The gate has one footprint even though it is also interactable.
		if not (cache.index == 1 and world.rect_equal(wall, data.GATE_WALL)) then
			local is_north = cache.index == 2 and world.rect_equal(wall, data.scenes[2].walls[5])
			local shape = add(line_geometry.rectangle("wall:" .. i, is_north and "cell_wall_north" or "wall", wall))
			if is_north then north = shape end
		end
	end
	for i, item in ipairs(self.interactables) do
		cache.items[i] = remember(item, item.rect)
		local id, kind = "item:" .. i, item.kind
		local shape
		if kind == "gate" then
			if cache.gated then shape = add(line_geometry.rectangle(id, kind, data.GATE_WALL)) end
		elseif kind:sub(1, 5) == "exit_" then
			shape = add(line_geometry.door(id, kind, item.rect))
		elseif kind == "guard" then
			shape = add({id = id, kind = kind, points = {}})
			cache.guard = shape
		elseif trace_radii[kind] then
			shape = add(trace_geometry(id, kind, item.rect))
		elseif kind == "cell_wall_north" then
			shape = north
		elseif kind == "slice" then
			-- A zero-radius circle is skipped by optics. Keep its slot so
			-- blinking never rebuilds the walls, props or the other targets.
			local x, y = rect_center(item.rect)
			cache.slice = add(line_geometry.circle("slice", kind, x, y, radius))
			if radius > 0 then shape = cache.slice end
		else
			shape = add(line_geometry.rectangle(id, kind, item.rect))
		end
		-- Map drawing and projection must index the very same item instance.
		cache.by_kind[kind] = item
		cache.targets[item] = shape
	end
	for i, item in ipairs(data.scenes[cache.index].view_objects) do
		cache.decor[i] = remember(item, item.rect)
		local id, kind = "scene:" .. item.id, item.kind
		local x, y = rect_center(item.rect)
		local actor = actors[kind]
		local shape
		if actor then
			shape = {id = id, kind = kind, points = {}, x = x, base_y = y, actor = actor}
			cache.actors[#cache.actors + 1] = shape
		elseif kind == "missing_shape" then
			shape = line_geometry.regular(id, kind, x, y, 3, 34, -math.pi * 0.5)
		else
			shape = line_geometry.rectangle(id, kind, item.rect)
		end
		shape.rect = cache.decor[i]
		cache.props[kind] = add(shape)
	end
	if self.cutscene_orbis then
		add(line_geometry.circle("orbis", "orbis", data.ORBIS.x, data.ORBIS.y, data.ORBIS.radius))
	end
	self.shapes = cache
	return cache
end

-- The entire swept footprint must lie outside the old image before we may
-- keep it. Test the two half-planes of the view cone, including tangencies.
local sin_half = math.sin(data.FIRST_PERSON_FOV * 0.5)
local cos_half = math.cos(data.FIRST_PERSON_FOV * 0.5)
local function invalidate_visible(cache, x, y, radius)
	local image = cache.image
	if not image then return end
	local dx, dy = x - image.x, y - image.y
	local forward = dx * image.fx + dy * image.fy
	local side = math.abs(dy * image.fx - dx * image.fy)
	if side * cos_half - forward * sin_half <= radius + 1e-6 then cache.image = nil end
end

function M.get(self)
	local radius = self.current_scene == 3 and world.slice_radius(self) or 0
	local cache = self.shapes
	if not valid(cache, self) then cache = build(self, radius) end
	if cache.slice and cache.slice.radius ~= radius then
		local slice = cache.slice
		invalidate_visible(cache, slice.x, slice.y, math.max(slice.radius, radius))
		slice.radius = radius
		cache.targets[cache.by_kind.slice] = radius > 0 and slice or nil
	end
	if cache.pulse ~= self.pulse or cache.start ~= self.scene_started_at then
		cache.pulse, cache.start = self.pulse, self.scene_started_at
		if cache.guard then
			local g, rotation = data.GUARD, guard_rotation(self)
			if cache.rotation ~= rotation then
				line_geometry.vertices(g.x, g.y, 3, g.radius, rotation, cache.guard.points)
				cache.rotation = rotation
				invalidate_visible(cache, g.x, g.y, g.radius)
			end
		end
		for _, shape in ipairs(cache.actors) do
			local a = shape.actor
			shape.y = shape.base_y + math.sin(cache.pulse * 2.2 + a.phase) * 2
			local rotation = -math.pi * 0.5 + 0.08 * math.sin(cache.pulse + a.phase)
			line_geometry.vertices(shape.x, shape.y, a.sides, a.radius, rotation, shape.points)
			invalidate_visible(cache, shape.x, shape.base_y, a.radius + 2)
		end
	end
	return cache
end

-- The image is borrowed until the next projection. Menu and evidence changes
-- affect ink and text only, so Q, E and drawing can use the same visibility.
function M.image(self)
	local cache = M.get(self)
	local p, image = self.player, cache.image
	if image and image.x == p.x and image.y == p.y and image.fx == p.facing_x and image.fy == p.facing_y then
		return image
	end
	local view = self.projection
	if not view then
		view = {workspace = plane_view.new_workspace(), distances = {}, revision = 0}
		self.projection = view
	end
	local distances = view.distances
	for object in pairs(distances) do distances[object] = nil end
	view.strokes, view.points = plane_view.strokes(p, data.FIRST_PERSON_FOV, cache.objects,
		data.FIRST_PERSON_MAX_DISTANCE, distances, view.workspace)
	view.targets = cache.targets
	view.revision = view.revision + 1
	view.x, view.y, view.fx, view.fy = p.x, p.y, p.facing_x, p.facing_y
	cache.image = view
	return view
end

return M
