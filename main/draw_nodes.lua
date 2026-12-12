-- Reuse native GUI nodes while preserving the order of this frame's draw calls.
local M = {}
local WHITE_TEXTURE = "white_pixel"

function M.new()
	gui.new_texture(WHITE_TEXTURE, 1, 1, "rgba", string.char(255, 255, 255, 255))
	return {pools = {box = {}, pie = {}, label = {}, paragraph = {}},
		order = {}, previous = {}, count = 0, frame = 0, groups = {}}
end

function M.begin_frame(drawing)
	drawing.frame = drawing.frame + 1
	drawing.previous, drawing.order = drawing.order, drawing.previous
	drawing.count, drawing.first_changed = 0, nil
	for _, pool in pairs(drawing.pools) do
		pool.previous_count, pool.count = pool.count or 0, 0
	end
end

-- Reuse only a consecutive, unchanged group in exactly the same pool slots.
-- An identical prefix implies identical starting indices for every node type.
-- Otherwise replay the normal drawing calls, including enabling and ordering.
function M.group(self, paint, key, revision, style)
	local drawing = self.drawing
	local group = drawing.groups[paint]
	if not group then
		group = {}
		drawing.groups[paint] = group
	end
	if not drawing.first_changed and group.frame == drawing.frame - 1 and group.start == drawing.count
			and group.key == key and group.revision == revision and group.style == style then
		for i = group.start + 1, group.last do drawing.order[i] = drawing.previous[i] end
		for kind, pool in pairs(drawing.pools) do pool.count = group[kind] end
		drawing.count = group.last
	else
		group.start = drawing.count
		group.key, group.revision, group.style = key, revision, style
		paint(self, key)
		group.last = drawing.count
		for kind, pool in pairs(drawing.pools) do group[kind] = pool.count end
	end
	group.frame = drawing.frame
end

local function acquire(drawing, kind, x, y, z, color, text)
	local pool = drawing.pools[kind]
	local index = pool.count + 1
	pool.count = index
	local entry = pool[index]
	if not entry then
		local position = vmath.vector3(x, y, z)
		local node
		if kind == "box" or kind == "pie" then
			if kind == "box" then
				node = gui.new_box_node(position, vmath.vector3(0, 0, 0))
			else
				node = gui.new_pie_node(position, vmath.vector3(0, 0, 0))
				gui.set_outer_bounds(node, gui.PIEBOUNDS_ELLIPSE)
				gui.set_fill_angle(node, 360)
			end
			gui.set_texture(node, WHITE_TEXTURE)
		else
			node = gui.new_text_node(position, text)
			gui.set_font(node, "default")
			if kind == "paragraph" then gui.set_line_break(node, true) end
		end
		entry = {node = node, x = x, y = y, z = z, angle = 0, text = text}
		pool[index] = entry
	elseif index > pool.previous_count then
		gui.set_enabled(entry.node, true)
	end
	if entry.x ~= x or entry.y ~= y or entry.z ~= z then
		gui.set_position(entry.node, vmath.vector3(x, y, z))
		entry.x, entry.y, entry.z = x, y, z
	end
	-- The renderer treats palette colors as immutable. Avoid reading four
	-- vector components through the native API for each unchanged stroke.
	if not rawequal(entry.color, color) then
		local r, g, b, a = color.x, color.y, color.z, color.w
		if entry.r ~= r or entry.g ~= g or entry.b ~= b or entry.a ~= a then
			gui.set_color(entry.node, color)
			entry.r, entry.g, entry.b, entry.a = r, g, b, a
		end
		entry.color = color
	end
	local slot = drawing.count + 1
	drawing.count = slot
	drawing.order[slot] = entry.node
	if not drawing.first_changed and drawing.previous[slot] ~= entry.node then drawing.first_changed = slot end
	return entry
end

local function resize(entry, width, height)
	if entry.width ~= width or entry.height ~= height then
		gui.set_size(entry.node, vmath.vector3(width, height, 0))
		entry.width, entry.height = width, height
	end
end

function M.box(drawing, x, y, z, width, height, angle, color)
	local entry = acquire(drawing, "box", x, y, z, color)
	resize(entry, width, height)
	if entry.angle ~= angle then
		gui.set_rotation(entry.node, vmath.quat_rotation_z(angle))
		entry.angle = angle
	end
	return entry.node
end

function M.pie(drawing, x, y, z, radius, sides, inner, color)
	local entry = acquire(drawing, "pie", x, y, z, color)
	resize(entry, radius * 2, radius * 2)
	if entry.sides ~= sides then
		gui.set_perimeter_vertices(entry.node, sides)
		entry.sides = sides
	end
	if entry.inner ~= inner then
		gui.set_inner_radius(entry.node, inner)
		entry.inner = inner
	end
	return entry.node
end

function M.text(drawing, x, y, z, text, scale, color, pivot, width, height)
	local entry = acquire(drawing, width and "paragraph" or "label", x, y, z, color, text)
	if entry.text ~= text then
		gui.set_text(entry.node, text)
		entry.text = text
	end
	if entry.scale ~= scale then
		gui.set_scale(entry.node, vmath.vector3(scale, scale, 1))
		entry.scale = scale
	end
	if entry.pivot ~= pivot then
		gui.set_pivot(entry.node, pivot)
		entry.pivot = pivot
	end
	if width then resize(entry, width / scale, height / scale) end
	return entry.node
end

function M.finish_frame(drawing)
	for _, pool in pairs(drawing.pools) do
		for i = pool.count + 1, pool.previous_count do gui.set_enabled(pool[i].node, false) end
	end
	for i = #drawing.order, drawing.count + 1, -1 do drawing.order[i] = nil end
	-- The prefix is already stacked correctly. Raise only the changed suffix.
	if drawing.first_changed then
		for i = drawing.first_changed, drawing.count do gui.move_above(drawing.order[i], nil) end
	end
end

function M.release(drawing)
	for _, pool in pairs(drawing.pools) do
		for _, entry in ipairs(pool) do gui.delete_node(entry.node) end
	end
end

return M
