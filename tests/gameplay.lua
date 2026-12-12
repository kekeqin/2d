package.path = './?.lua;' .. package.path
hash = function(v) return v end
vmath = {
	vector3 = function(x, y, z) return {x=x, y=y, z=z} end,
	vector4 = function(x, y, z, w) return {x=x, y=y, z=z, w=w} end,
	quat_rotation_z = function(v) return v end
}
local nodes, peak, allocations = 0, 0, 0
local stack = {}
local function unstack(node)
	for i = #stack, 1, -1 do
		if stack[i] == node then table.remove(stack, i); return end
	end
	error('Unknown GUI node')
end
local function new_node(kind, position, size)
	nodes = nodes + 1
	allocations = allocations + 1
	peak = math.max(peak, nodes)
	assert(nodes <= 4096, 'GUI node budget exceeded')
	local node = {kind = kind, position = position, size = size, rotation = 0, enabled = true}
	stack[#stack+1] = node
	return node
end
local function noop() end
gui = {
	PIVOT_N = 'N', PIVOT_NW = 'NW',
	new_box_node = function(position, size) return new_node('box', position, size) end,
	new_text_node = function(position, text)
		local node = new_node('text', position)
		node.text = text
		return node
	end,
	new_pie_node = function(position, size) return new_node('pie', position, size) end,
	delete_node = function(node) unstack(node); nodes = nodes - 1 end,
	move_above = function(node, ref) assert(ref == nil); unstack(node); stack[#stack+1] = node end,
	set_enabled = function(node, enabled) node.enabled = enabled end,
	set_text = function(node, value) node.text = value end,
	set_position = function(node, position) node.position = position end,
	new_texture = noop, set_texture = noop,
	set_color = function(node, color) node.color = color end,
	set_rotation = function(node, rotation) node.rotation = rotation end,
	set_perimeter_vertices = function(node, sides) node.sides = sides end,
	set_outer_bounds = noop, set_inner_radius = function(node, radius) node.inner_radius = radius end,
	set_fill_angle = function(node, angle) node.angle = angle end,
	set_font = noop, set_pivot = function(node, pivot) node.pivot = pivot end,
	set_scale = function(node, scale) node.scale = scale end,
	set_size = function(node, size) node.size = size end, set_line_break = noop
}
local sounds, messages = {}, {}
sound = {play = function(name) sounds[#sounds+1] = name end}
msg = {post = function(url, name, payload) messages[#messages+1] = {url, name, payload} end}
local window_listener
window = {
	WINDOW_EVENT_FOCUS_LOST = 1, WINDOW_EVENT_FOCUS_GAINED = 2,
	WINDOW_EVENT_ICONIFIED = 3, WINDOW_EVENT_DEICONIFIED = 4,
	set_listener = function(callback) window_listener = callback end
}
dofile('main/main.gui_script')
local data = require 'main.game_data'
local geometry = require 'main.geometry'
local story = require 'main.investigation'
local scene_geometry = require 'main.scene_geometry'
local renderer = require 'main.renderer'
local load_scene = require('main.world').load_scene
local nearest = require('main.interaction').nearest
local host = {}
init(host)
local s = host.game
-- Exercise the real Defold callbacks with a stable GUI instance.
local function dispatch(callback)
	return function(state, ...)
		assert(state == host.game)
		return callback(host, ...)
	end
end
local on_input, update = dispatch(on_input), dispatch(update)
local window_listener = dispatch(window_listener)
local function reset(state)
	story.reset(state)
	renderer.frame(state)
end
local function press(s, name)
	on_input(s, name, {pressed=true})
	if not name:match('^move_') and name ~= 'sneak' then on_input(s, name, {released=true}) end
end
local function finish_dialog(s)
	for _ = 1, 20 do
		if #s.dialog.lines == 0 then return end
		press(s, 'interact')
	end
	error('Dialog did not end')
end
local function at(s, x, y) s.player.x, s.player.y = x, y end
local function record(s, kind, x, y)
	at(s, x, y)
	assert(nearest(s) and nearest(s).kind == kind, 'Wrong target: ' .. kind)
	press(s, 'measure')
	press(s, 'interact')
end
local passed, failed = 0, 0
local function test(name, fn)
	local ok, err = pcall(fn)
	if ok then
		passed = passed + 1
		print('PASS ' .. name)
	else
		failed = failed + 1
		print('FAIL ' .. name .. ': ' .. tostring(err))
	end
end

test('the first-person marker can be changed in the pause menu and survives restarting', function()
	assert(s.player_mark_line == false)
	press(s, 'menu')
	for _ = 1, 3 do press(s, 'move_down') end
	press(s, 'interact')
	assert(s.paused and s.player_mark_line)
	local label_seen = false
	for _, node in ipairs(s.drawing.order) do
		if node.kind == 'text' and node.text == '> 第一人称标记：短线' then label_seen = true end
	end
	assert(label_seen)
	press(s, 'menu'); press(s, 'view_toggle')
	load_scene(s, 1)
	assert(s.first_person_view and s.player_mark_line)
	press(s, 'menu'); press(s, 'move_up'); press(s, 'move_up')
	press(s, 'confirm'); press(s, 'confirm')
	assert(s.current_scene == 0 and not s.first_person_view and s.player_mark_line)
	press(s, 'menu'); press(s, 'move_up'); press(s, 'move_up')
	press(s, 'confirm'); press(s, 'menu')
	assert(not s.player_mark_line and not s.paused)
	reset(s)
end)

test('task blocks office exit', function()
	at(s, 990, 360); press(s, 'interact'); assert(s.current_scene == 0)
	at(s, 180, 360); press(s, 'interact'); finish_dialog(s)
	at(s, 990, 360); press(s, 'interact'); assert(s.current_scene == 1)
end)
test('guard confirmation physically opens gate after dialogue', function()
	local x = geometry.move(s.walls, 21, 740, 338, 850, 338)
	assert(math.abs(x - (data.GATE_WALL.x - 21)) < 1e-7)
	at(s, 505, 360); press(s, 'interact'); assert(s.stage == 1)
	finish_dialog(s); assert(s.stage == 2)
	x = geometry.move(s.walls, 21, 740, 338, 850, 338); assert(math.abs(x - 850) < 0.001)
	at(s, 1070, 360); press(s, 'interact'); assert(s.current_scene == 2)
end)
test('recording requires measurement', function()
	at(s, 400, 260); press(s, 'interact'); assert(not s.evidence.closed_room)
	record(s, 'cell_wall_north', 400, 260); assert(s.evidence.closed_room)
end)
test('trace order is flexible but all three are required', function()
	record(s, 'trace_c', 687, 355); assert(not s.evidence.traces)
	record(s, 'trace_a', 458, 372); assert(not s.evidence.traces)
	record(s, 'trace_b', 568, 397); assert(s.evidence.traces)
end)
test('deduction rejects unsupported answer and opens anomaly on correct answer', function()
	at(s, 775, 377); press(s, 'interact'); assert(s.deduction_open)
	press(s, 'interact'); assert(s.deduction_open and s.current_scene == 2)
	press(s, 'move_down'); press(s, 'move_down'); press(s, 'confirm')
	assert(not s.deduction_open and s.current_scene == 3)
end)
test('closed passage blocks high speed movement', function()
	local x = geometry.move(s.walls, 21, 550, 360, 950, 360)
	assert(math.abs(x - (data.DYNAMIC_PASSAGE_WALL.x - 21)) < 1e-7)
end)
test('passage cannot close on player and closes after clearance', function()
	s.slice.phase = 0.5; update(s, 0); assert(s.slice.passage_open)
	at(s, 625, 360); s.slice.phase = 0.9; update(s, 0)
	assert(s.slice.passage_open and not s.passed_slice)
	local x = geometry.move(s.walls, 21, 625, 360, 670, 360); assert(math.abs(x - 670) < 0.001)
	at(s, x, 360); update(s, 0)
	assert(not s.slice.passage_open and s.passed_slice)
end)
test('checking the receipt before collecting the wall mark cannot unlock the exit', function()
	at(s, 834, 265); s.slice.phase = 0.5; update(s, 0)
	assert(nearest(s) and nearest(s).kind == 'receipt')
	press(s, 'measure')
	assert(s.measured_text == data.feedback.RECEIPT_NEEDS_MARK[2])
	press(s, 'interact')
	assert(not s.evidence.mark and not s.evidence.anomaly)
	at(s, 895, 360); press(s, 'interact')
	assert(s.evidence.mark and not s.evidence.anomaly)
	at(s, 1010, 360); update(s, 0); press(s, 'interact')
	assert(not s.cutscene_orbis and #s.dialog.lines == 0, 'The wall mark alone unlocked the finale')
	assert(s.measured_text == data.feedback.RECEIPT_REQUIRED[2])
	at(s, 834, 265); press(s, 'interact')
	assert(not s.evidence.anomaly, 'A reading taken before finding the mark was accepted')
end)
test('the receipt needs a legible measurement and a separate recording action', function()
	at(s, 834, 265)
	-- A vanished slice, and a growing slice just below radius 28, both leave the receipt blank.
	for _, phase in ipairs({0.9, 0.15 - 0.0001}) do
		s.slice.phase = phase; update(s, 0)
		press(s, 'measure')
		assert(s.measured_text == data.feedback.RECEIPT_WAIT[2], 'A blank receipt exposed the writing')
		press(s, 'interact')
		assert(not s.evidence.anomaly)
	end
	s.slice.phase = 0.15; update(s, 0)
	press(s, 'interact')
	assert(not s.evidence.anomaly, 'A blank measurement was accepted after the writing appeared')
	press(s, 'measure')
	assert(s.measured_text == data.RECEIPT_MEASURE)
	assert(not s.evidence.anomaly, 'Measuring also recorded the receipt')
	s.slice.phase = 0.9; update(s, 0)
	press(s, 'interact')
	assert(s.evidence.mark and s.evidence.anomaly, 'A receipt measured at radius 28 could not be recorded')
	local before = #sounds
	press(s, 'interact')
	assert(s.measured_text == data.feedback.RECEIPT_RECORDED[2])
	assert(#sounds == before + 1 and sounds[#sounds] == '/game#interact', 'Rereading the receipt awarded it again')
end)
test('recording the receipt enables Orbis then Sphere then the title', function()
	at(s, 1010, 360); update(s, 0)
	assert(s.dialog.speaker == '圆审判官 Orbis')
	for _, line in ipairs(data.dialog.lines.orbis) do
		assert(not s.show_title and s.dialog.lines[s.dialog.index] == line)
		press(s, 'interact')
	end
	assert(s.dialog.speaker == '球体访客 Sphere' and not s.show_title)
	for _, line in ipairs(data.dialog.lines.sphere) do
		assert(not s.show_title and s.dialog.lines[s.dialog.index] == line)
		press(s, 'interact')
	end
	assert(s.show_title)
end)
test('the ending finishes its fade and keeps the displayed frame while waiting for replay', function()
	assert(s.show_title)
	local phase, pulse = s.slice.phase, s.pulse
	for _ = 1, 12 do update(s, 0.1) end
	assert(s.title_alpha == 1 and s.slice.phase == phase and s.pulse == pulse)
	local frame = s.drawing.order
	update(s, 0.1)
	assert(s.drawing.order == frame, 'The finished title screen was redrawn without input')
end)

test('restart confirmation resets every gameplay state', function()
	press(s, 'interact'); assert(s.confirm_action == 'restart')
	press(s, 'menu'); assert(s.paused and not s.confirm_action)
	press(s, 'interact'); press(s, 'confirm')
	assert(s.current_scene == 0 and s.stage == 0 and not s.paused)
	assert(not s.evidence.mark and not s.evidence.anomaly and not s.evidence.traces and not s.evidence.closed_room)
	assert(not s.show_title and not s.cutscene_orbis and s.finale_step == 0)
	assert(next(s.measured) == nil and next(s.traces) == nil and #s.dialog.lines == 0)
	assert(not s.first_person_view and not s.guard_pending and s.slice.phase == 0)
end)
test('pause freezes movement cycle and dialogue; resume clears held input', function()
	press(s, 'move_right'); press(s, 'menu')
	local x, phase, pulse = s.player.x, s.slice.phase, s.pulse
	update(s, 1); assert(s.player.x == x and s.slice.phase == phase and s.pulse == pulse)
	press(s, 'menu'); update(s, 0.02); assert(s.player.x == x)
	at(s, 180, 360); press(s, 'interact'); press(s, 'menu')
	local index = s.dialog.index
	press(s, 'interact'); assert(s.dialog.index == index and not s.paused)
	finish_dialog(s)
end)
test('no interaction through walls; wall itself remains measurable', function()
	s.walls = {{x=100,y=0,w=20,h=200}}
	s.interactables = {{kind='hidden',rect={x=125,y=80,w=20,h=20}}}
	at(s, 80, 90); assert(nearest(s) == nil)
	s.interactables[1].rect = {x=100,y=80,w=20,h=20}; assert(nearest(s))
end)
test('first-person target must lie in field of view', function()
	s.walls = {}; s.interactables = {{kind='target',rect={x=130,y=80,w=20,h=20}}}
	at(s, 80, 90); s.first_person_view = true; s.player.facing_x = -1; s.player.facing_y = 0
	assert(nearest(s) == nil)
	s.player.facing_x = 1; assert(nearest(s))
end)
test('mute prevents future sounds', function()
	reset(s); s.muted = true; local count = #sounds
	press(s, 'measure'); assert(#sounds == count)
	s.muted = false
end)
test('all scene/view render paths stay within node budget', function()
	for scene = 0, 3 do
		load_scene(s, scene)
		for _, view in ipairs({false, true}) do
			s.first_person_view = view
			for _ = 1, 3 do update(s, 1 / 60) end
		end
	end
end)
test('view toggle preserves position heading and evidence', function()
	reset(s); s.player.facing_x, s.player.facing_y = 0, 1
	s.evidence.closed_room = true
	local x, y = s.player.x, s.player.y
	press(s, 'view_toggle'); assert(s.first_person_view)
	press(s, 'view_toggle'); assert(not s.first_person_view)
	assert(s.player.x == x and s.player.y == y and s.player.facing_y == 1 and s.evidence.closed_room)
end)
local function first_person_objects(state)
	return scene_geometry.get(state).objects
end

local function by_kind(objects, kind)
	for _, object in ipairs(objects) do
		if object.kind == kind then return object end
	end
end

local function sightline()
	return require('main.plane_view').strokes(s.player, data.FIRST_PERSON_FOV,
		first_person_objects(s), data.FIRST_PERSON_MAX_DISTANCE)
end

test('each scene supplies its walls once with the same planar boundaries as the map', function()
	for scene = 0, 3 do
		reset(s); load_scene(s, scene)
		local objects, ids = first_person_objects(s), {}
		for _, object in ipairs(objects) do
			assert(not ids[object.id])
			ids[object.id] = object
		end
		for i, wall in ipairs(s.walls) do
			local object = ids['wall:'..i]
			if scene == 1 and wall.x == data.GATE_WALL.x and wall.y == data.GATE_WALL.y then
				assert(not object)
				object = by_kind(objects, 'gate')
			end
			assert(object.points[1].x == wall.x and object.points[1].y == wall.y)
			assert(object.points[3].x == wall.x + wall.w and object.points[3].y == wall.y + wall.h)
		end
	end
end)

test('the authorized gate reveals the corridor through its former footprint', function()
	reset(s); load_scene(s, 1); at(s, 735, 338)
	s.player.facing_x, s.player.facing_y = 1, 0
	local function center_kind()
		for _, stroke in ipairs(sightline()) do
			if stroke.x1 <= 640 and 640 < stroke.x2 then return stroke.kind end
		end
	end
	assert(center_kind() == 'gate')
	s.stage = 2
	assert(not by_kind(first_person_objects(s), 'gate') and center_kind() == 'exit_prison')
end)

test('the guard outline matches the three boundaries used by first person', function()
	reset(s); load_scene(s, 1)
	s.pulse = 1.7
	local guard = by_kind(first_person_objects(s), 'guard')
	local draw_scene = renderer.draw_scene
	local before = #s.drawing.order
	draw_scene(s)
	for j, a in ipairs(guard.points) do
		local b = guard.points[j % #guard.points + 1]
		local found = false
		for i = before + 1, #s.drawing.order do
			local node = s.drawing.order[i]
			if node.kind == 'box' and node.color == data.colors.TRIANGLE then
				local dx = math.cos(node.rotation) * node.size.x / 2
				local dy = math.sin(node.rotation) * node.size.x / 2
				local x, y = node.position.x, data.HEIGHT - node.position.y
				if math.abs(x - dx - a.x) < 1e-5 and math.abs(y + dy - a.y) < 1e-5
					and math.abs(x + dx - b.x) < 1e-5 and math.abs(y - dy - b.y) < 1e-5 then
					found = true
				end
			end
		end
		assert(found, 'Missing guard boundary '..j)
	end
end)

test('the corridor guard rotates in place from a corner to a face and back', function()
	reset(s); s.pulse = 11
	load_scene(s, 1)
	local function check_pose(angle)
		local points = by_kind(first_person_objects(s), 'guard').points
		assert(math.abs(points[1].x - (512 + 42 * math.cos(angle))) < 1e-5)
		assert(math.abs(points[1].y - (320 + 42 * math.sin(angle))) < 1e-5)
		assert(math.abs((points[1].x + points[2].x + points[3].x) / 3 - 512) < 1e-5)
		assert(math.abs((points[1].y + points[2].y + points[3].y) / 3 - 320) < 1e-5)
	end
	check_pose(0)
	for _, angle in ipairs({math.pi / 6, math.pi / 3, math.pi / 6, 0}) do
		for _ = 1, 20 do update(s, 0.1) end
		check_pose(angle)
	end
end)

test('top-down world geometry consists only of strokes, hollow rings and points', function()
	local draw_scene = renderer.draw_scene
	local draw_player = renderer.draw_player
	local draw_focus = renderer.draw_focus
	for scene = 0, 3 do
		reset(s); load_scene(s, scene)
		s.slice.phase = 0.5
		s.cutscene_orbis = scene == 3
		local before = #s.drawing.order
		draw_scene(s); draw_player(s); draw_focus(s, nearest(s))
		local marks = 0
		for i = before + 1, #s.drawing.order do
			local node = s.drawing.order[i]
			if node.kind ~= 'text' then
				marks = marks + 1
				if node.kind == 'box' then
					assert(node.size.y <= 2, 'Found a filled surface in the paper world')
				else
					assert(node.kind == 'pie' and (node.size.x <= 4 or node.inner_radius >= node.size.x / 2 - 2),
						'Found a filled world entity instead of a point or ring')
				end
			end
		end
		assert(marks > 0)
	end
end)

test('the circular slice expands, remains visible inside, and vanishes', function()
	reset(s); load_scene(s, 3)
	at(s, 450, 360); s.player.facing_x, s.player.facing_y = 1, 0
	local function slice_width(phase)
		s.slice.phase = phase
		update(s, 0)
		local width = 0
		for _, stroke in ipairs(sightline()) do
			if stroke.kind == 'slice' then width = width + stroke.x2 - stroke.x1 end
		end
		return width
	end
	local small = slice_width(0.15)
	local large = slice_width(0.5)
	assert(small > 0 and large > small)
	at(s, 623, 360)
	assert(slice_width(0.5) == require('main.perspective').WIDTH)
	assert(slice_width(0.9) == 0)
end)

test('first-person finale faces visible Orbis while third-person preserves heading', function()
	for _,first_person in ipairs({true,false}) do
		reset(s); load_scene(s,3)
		s.first_person_view=first_person
		at(s,1003.5,360)
		s.player.facing_x,s.player.facing_y=1,0
		s.evidence.anomaly=true
		s.slice.phase=0.9
		update(s,0)
		assert(s.cutscene_orbis and #s.dialog.lines>0,'Fixture failed to start the finale')
		if first_person then
			local visible=false
			for _,line in ipairs(sightline()) do
				if line.kind=='orbis' then visible=true end
			end
			assert(visible,'The finale locked the player into a view without Orbis')
		else
			assert(s.player.facing_x==1 and s.player.facing_y==0,'Third-person finale changed the player heading')
		end
	end
end)

test('a fixed player mark stays below the projected points and lines in every scene', function()
	local camera = require 'main.perspective'
	local render = renderer.draw_first_person
	for scene = 0, 3 do
		reset(s); load_scene(s, scene)
		for _, as_line in ipairs({false, true}) do
			s.player_mark_line = as_line
			s.player.facing_x, s.player.facing_y = as_line and 0 or 1, as_line and -1 or 0
			local before = #s.drawing.order
			render(s, scene_geometry.image(s))
			local runs, player_marks, last_right = 0, 0, camera.LEFT
			for i = before + 1, #s.drawing.order do
				local node = s.drawing.order[i]
				if node.color == data.colors.PLAYER then
					player_marks = player_marks + 1
					assert(node.position.x == data.WIDTH / 2 and node.position.y == data.HEIGHT - camera.HORIZON - 112)
					if as_line then
						assert(node.kind == 'box' and node.size.x == 36 and node.size.y == 3 and node.rotation == 0)
					else
						assert(node.kind == 'pie' and node.size.x == 8 and node.size.y == 8)
					end
				else
					assert(node.position.y == data.HEIGHT - camera.HORIZON)
					if node.kind == 'pie' then
						assert(node.size.x == 8 and node.size.y == 8)
					else
						assert(node.kind == 'box' and node.size.y == 2 and node.rotation == 0)
						local left = node.position.x - node.size.x / 2
						assert(node.size.x >= 1 and left >= last_right)
						last_right = node.position.x + node.size.x / 2
						assert(last_right <= camera.LEFT + camera.WIDTH)
						runs = runs + 1
					end
				end
			end
			assert(player_marks == 1)
			assert(runs > 0 and runs < 200, 'Expected merged pixel runs for the sightline')
		end
	end
end)

test('in the corridor the visible guard widens on approach and slides left on a right turn', function()
	reset(s); load_scene(s, 1); at(s, 680, 320)
	s.pulse = s.scene_started_at + 4  -- Both movements occur during the face-on hold.
	s.player.facing_x, s.player.facing_y = -1, 0
	press(s, 'view_toggle')
	local function guard_bounds()
		local left, right
		for _, stroke in ipairs(sightline()) do
			if stroke.kind == 'guard' then
				left = left or stroke.x1
				right = stroke.x2
			end
		end
		assert(left and right)
		return left, right
	end
	local left, right = guard_bounds()
	local walls = {}
	for _, stroke in ipairs(sightline()) do
		if stroke.x2 == left or stroke.x1 == right then walls[#walls + 1] = stroke.id end
	end
	assert(#walls == 2 and walls[1] == walls[2], 'The back wall must survive on both sides of the guard')
	press(s, 'move_up'); update(s, 0.08); on_input(s, 'move_up', {released = true})
	local near_left, near_right = guard_bounds()
	assert(near_left < left and near_right > right)
	press(s, 'move_right'); update(s, 0.08)
	local turned_left, turned_right = guard_bounds()
	assert(turned_left < near_left and turned_right < near_right)
end)

test('quit requires explicit confirmation', function()
	reset(s); press(s, 'menu')
	for _ = 1, 4 do press(s, 'move_down') end
	press(s, 'confirm'); assert(s.confirm_action == 'quit')
	assert(messages[#messages][2] ~= 'exit')
	press(s, 'confirm'); assert(messages[#messages][1] == '@system:' and messages[#messages][2] == 'exit')
end)

test('opening deduction draws its menu before the next update', function()
	reset(s); load_scene(s,2); at(s,775,377)
	s.evidence.closed_room, s.evidence.traces = true, true
	press(s,'interact'); assert(s.deduction_open)
	local shown = false
	for _, node in ipairs(s.drawing.order) do
		if node.kind == 'text' and node.text == data.case.question then shown = true end
	end
	assert(shown, 'Deduction freezes update before displaying its menu')
end)

test('dialogues discard movement held before and during conversation', function()
	reset(s)
	local x,y = s.player.x,s.player.y
	press(s,'move_right'); press(s,'interact')
	assert(#s.dialog.lines > 0)
	press(s,'move_up'); finish_dialog(s); update(s,0.1)
	assert(s.player.x == x and s.player.y == y, 'Player drifted after closing dialogue')
	press(s,'move_right'); update(s,0.1)
	assert(s.player.x > x, 'Movement did not resume on a fresh press')
end)

test('changing view discards movement from the previous control scheme', function()
	reset(s); press(s,'move_right'); press(s,'view_toggle')
	local x,y,fx,fy = s.player.x,s.player.y,s.player.facing_x,s.player.facing_y
	update(s,0.1)
	assert(s.player.x == x and s.player.y == y and s.player.facing_x == fx and s.player.facing_y == fy,
		'Old movement became an unintended turn after switching view')
end)

test('Windows gameplay restores the exact input context even when it started empty', function()
	for _, initial in ipairs({false, 'Chinese IME'}) do
		local active_window, context = nil, initial or nil
		local lookups, changes = 0, 0
		local libraries = {
			user32 = {GetActiveWindow = function()
				lookups = lookups + 1
				return active_window
			end},
			imm32 = {ImmAssociateContext = function(window, next_context)
				assert(window == 'game')
				changes = changes + 1
				local previous = context
				context = next_context
				return previous
			end}
		}
		local ffi = {cdef = noop, load = function(name) return assert(libraries[name]) end}
		local load_module = assert(loadfile('main/windows_ime.lua'))
		setfenv(load_module, setmetatable({
			sys = {get_sys_info = function() return {system_name = 'Windows'} end},
			package = {loaded = {}, preload = {ffi = function() return ffi end}}
		}, {__index = _G}))
		local ime = load_module()
		ime.detach()
		assert(changes == 0)
		active_window = 'game'
		ime.detach(); ime.detach()
		assert(lookups == 2 and changes == 1 and context == nil)
		ime.restore(); ime.restore()
		assert(changes == 2 and context == (initial or nil))
	end
end)

test('foreground movement resumes on a fresh key in both views', function()
	for _, first_person in ipairs({false, true}) do
		reset(s)
		if first_person then press(s, 'view_toggle') end
		local move = first_person and 'move_up' or 'move_right'
		local x, pulse = s.player.x, s.pulse
		press(s, move)
		window_listener(s, window.WINDOW_EVENT_FOCUS_LOST, {})
		press(s, 'menu'); update(s, 0.1)
		assert(not s.paused and s.player.x == x and s.pulse == pulse)
		window_listener(s, window.WINDOW_EVENT_FOCUS_GAINED, {})
		update(s, 0.1)
		assert(s.player.x == x, 'Movement held before switching windows leaked into play')
		press(s, move); update(s, 0.1)
		assert(s.player.x > x, 'First movement key after refocus did not move the player')
	end
end)

test('refocusing preserves a manually opened pause menu and confirmation', function()
	reset(s); press(s, 'menu'); press(s, 'move_down'); press(s, 'confirm')
	assert(s.paused and s.confirm_action == 'restart')
	window_listener(s, window.WINDOW_EVENT_FOCUS_LOST, {})
	window_listener(s, window.WINDOW_EVENT_FOCUS_GAINED, {})
	press(s, 'move_up')
	assert(s.paused and s.confirm_action == 'restart' and s.menu_choice == 2)
end)

test('input waits for both focus and restoration after minimizing', function()
	for _, focus_first in ipairs({false, true}) do
		reset(s)
		local x, pulse = s.player.x, s.pulse
		window_listener(s, window.WINDOW_EVENT_ICONIFIED, {})
		window_listener(s, window.WINDOW_EVENT_FOCUS_LOST, {})
		local focus, restore = window.WINDOW_EVENT_FOCUS_GAINED, window.WINDOW_EVENT_DEICONIFIED
		window_listener(s, focus_first and focus or restore, {})
		press(s, 'move_right'); update(s, 0.1)
		assert(s.player.x == x and s.pulse == pulse)
		window_listener(s, focus_first and restore or focus, {})
		update(s, 0.1); assert(s.player.x == x)
		press(s, 'move_right'); update(s, 0.1)
		assert(s.player.x > x)
	end
end)

test('minimizing preserves an open deduction and its selected answer', function()
	reset(s); load_scene(s,2); at(s,775,377)
	s.evidence.closed_room,s.evidence.traces = true,true
	press(s,'interact'); press(s,'move_down')
	assert(type(window_listener) == 'function', 'No minimize handler installed')
	window_listener(s,window.WINDOW_EVENT_ICONIFIED,{})
	window_listener(s,window.WINDOW_EVENT_DEICONIFIED,{})
	assert(s.deduction_open and s.deduction_choice == 2 and not s.paused)
	press(s,'move_down'); press(s,'confirm')
	assert(s.current_scene == 3 and not s.deduction_open)
end)

test('a report stays readable while walking and Enter dismisses it without losing the measurement', function()
	reset(s)
	press(s, 'measure')
	local function panel()
		for _, node in ipairs(s.drawing.order) do
			if node.kind == 'box' and node.color == data.colors.PANEL then return node end
		end
	end
	local function advance_to(x, y)
		at(s, x, y)
		update(s, 0)
		assert(panel() and s.measured.desk)
	end
	advance_to(155, 500)
	assert(panel().position.x - panel().size.x / 2 > s.player.x + s.player.size / 2)
	advance_to(1030, 500)
	assert(panel().position.x + panel().size.x / 2 < s.player.x - s.player.size / 2)
	press(s, 'view_toggle')
	assert(panel().position.x + panel().size.x / 2 < data.WIDTH / 2)
	press(s, 'confirm')
	assert(not panel() and s.measured_text == '' and s.measured.desk and not s.paused)
	press(s, 'measure')
	assert(panel(), 'After closing a report the next measurement must be displayed')
end)

test('an animated room reuses native GUI nodes across frames and repeated menu transitions', function()
	reset(s)
	for _ = 1, 5 do update(s, 1/60) end
	local before = allocations
	for _ = 1, 60 do update(s, 1/60) end
	assert(allocations == before, 'The office recreates its GUI nodes every frame')
	press(s, 'menu'); press(s, 'menu')
	before = allocations
	for _ = 1, 5 do press(s, 'menu'); press(s, 'menu') end
	assert(allocations == before, 'An already-rendered menu keeps allocating nodes')
end)

test('enabled GUI nodes keep their draw order when changing views, overlays and scenes', function()
	local function check_stack()
		local visible = 0
		for _, node in ipairs(stack) do
			if node.enabled then
				visible = visible + 1
				assert(node == s.drawing.order[visible], 'Reused GUI node is on the wrong layer')
			end
		end
		assert(visible == #s.drawing.order, 'Stale GUI nodes are visible')
	end
	reset(s); update(s, 1/60); check_stack()
	for scene = 0, 3 do
		load_scene(s, scene); update(s, 1/60); check_stack()
		for _ = 1, 2 do
			press(s, 'view_toggle'); check_stack()
			press(s, 'menu'); check_stack()
			press(s, 'menu'); check_stack()
			update(s, 1/60); check_stack()
		end
	end
end)

test('a vanished slice leaves no dot in the third-person world', function()
	reset(s); load_scene(s,3); s.slice.phase = 0.9
	local render_slice = renderer.draw_slice
	local before = #s.drawing.order
	render_slice(s)
	assert(#s.drawing.order == before, 'Third person still draws a vanished slice')
end)

test('the anomaly cycle starts fresh and does not run in other scenes', function()
	reset(s); update(s,0.1)
	assert(s.slice.phase == 0, 'Anomaly clock is running in the office')
	load_scene(s,3); update(s,0.1); assert(s.slice.phase > 0)
	load_scene(s,2); load_scene(s,3)
	assert(s.slice.phase == 0, 'Scene entry inherited an unrelated cycle phase')
end)

test('the vanished slice leaves no interaction target, focus mark or measurement', function()
	reset(s); load_scene(s, 3)
	at(s, 564, 360)
	s.player.facing_x, s.player.facing_y = 1, 0
	for _, first_person in ipairs({false, true}) do
		s.first_person_view = first_person
		s.slice.phase = 0.5; update(s, 0)
		assert(nearest(s).kind == 'slice', 'Nearby active slice is missing')
		s.slice.phase = 0.9; update(s, 0)
		assert(nearest(s) == nil, 'Invisible slice still receives interactions')
		assert(s.interaction_hint == '')
		local focus = renderer.draw_focus
		local before = #s.drawing.order
		focus(s, nearest(s))
		assert(#s.drawing.order == before, 'Vanished slice still draws its selection marker')
		press(s, 'measure')
		assert(s.measured_text == data.labels.no_measure)
		s.slice.phase = 0.5; update(s, 0)
		assert(nearest(s).kind == 'slice')
	end
end)

test('slice interaction range follows its circular boundary and the closed passage', function()
	reset(s); load_scene(s, 3)
	local function select_slice(x, y, phase)
		at(s, x, y); s.slice.phase = phase; update(s, 0)
		return nearest(s)
	end
	assert(select_slice(510, 320, 0.15) == nil, 'Small slice can be measured beyond its radius and reach')
	assert(select_slice(510, 320, 0.5).kind == 'slice')
	assert(select_slice(565, 360, 0) == nil, 'A wall still encloses the initial tiny slice')
	assert(select_slice(565, 360, 0.15).kind == 'slice')
	assert(select_slice(490, 242, 0.5) == nil, 'The bounding-box corner is outside the circular reach')
	assert(select_slice(564, 286, 0.102).kind == 'slice', 'The visible circular arc meets the closed wall within reach')
end)

test('the final trace reports completed evidence in any recording order', function()
	for _, order in ipairs({{'a', 'b', 'c'}, {'c', 'a', 'b'}, {'b', 'c', 'a'}}) do
		reset(s); load_scene(s, 2)
		local positions = {a = {458,372}, b = {568,397}, c = {688,360}}
		for i, suffix in ipairs(order) do
			local x, y = unpack(positions[suffix])
			record(s, 'trace_'..suffix, x, y)
			assert(s.evidence.traces == (i == 3))
		end
		assert(s.measured_text == data.feedback.TRACES_COMPLETE[2])
	end
end)

test('measuring the gate reflects the guard authorization', function()
	reset(s); s.stage = 1; load_scene(s, 1)
	at(s, 750, 338); press(s, 'measure')
	assert(s.measured_name == '身份门禁' and s.measured_text:find('等待守卫确认', 1, true))
	at(s, 505, 360); press(s, 'interact'); finish_dialog(s)
	at(s, 750, 338); press(s, 'measure')
	assert(s.measured_name == '身份门禁' and s.measured_text == data.feedback.GATE_PASSED[2])
end)

test('accepted assignments and confirmed permits can be reviewed without replaying the story', function()
	reset(s); at(s, 180, 360)
	press(s, 'interact'); finish_dialog(s); update(s, 0)
	assert(not s.interaction_hint:find('接取', 1, true))
	press(s, 'interact')
	assert(#s.dialog.lines == 0 and s.player_can_move and s.stage == 1)
	assert(s.measured_text == data.feedback.TASK_ACCEPTED[2])
	load_scene(s, 1); at(s, 750, 338); press(s, 'interact')
	assert(s.measured_text == data.feedback.GATE_DENIED[2])
	at(s, 505, 360)
	press(s, 'interact'); finish_dialog(s); update(s, 0)
	assert(s.measured_text == data.feedback.GATE_PASSED[2])
	assert(not s.interaction_hint:find('出示', 1, true))
	local doors = 0
	for _, name in ipairs(sounds) do if name == '/game#door' then doors = doors + 1 end end
	press(s, 'interact')
	assert(#s.dialog.lines == 0 and not s.guard_pending and s.stage == 2)
	at(s, 750, 338); press(s, 'interact')
	for _, name in ipairs(sounds) do if name == '/game#door' then doors = doors - 1 end end
	assert(doors == 0, 'Reviewing authorization played the gate opening again')
end)

test('reviewing evidence does not collect it again and the exit lists only missing records', function()
	reset(s); load_scene(s, 2)
	record(s, 'cell_wall_north', 400, 260); update(s, 0)
	assert(s.interaction_hint:find('查看', 1, true))
	local before = #sounds
	press(s, 'interact')
	assert(#sounds == before + 1 and sounds[#sounds] == '/game#interact')
	record(s, 'trace_c', 688, 360); update(s, 0)
	assert(s.interaction_hint:find('查看', 1, true))
	at(s, 775, 377); press(s, 'interact')
	assert(s.measured_text:find('角度痕迹 A', 1, true) and s.measured_text:find('角度痕迹 B', 1, true))
	assert(not s.measured_text:find('北侧墙体', 1, true) and not s.measured_text:find('中断痕迹', 1, true))
	assert(not s.deduction_open)
	at(s, 458, 372); press(s, 'measure')
	at(s, 775, 377); press(s, 'interact')
	assert(s.measured_text == '角度痕迹 A · E 记录\n角度痕迹 B · Q 测量 / E 记录')
	load_scene(s, 3); at(s, 895, 360); update(s, 0)
	press(s, 'interact'); assert(s.evidence.mark and not s.evidence.anomaly); update(s, 0)
	assert(s.interaction_hint:find('查看', 1, true))
	before = #sounds
	press(s, 'interact'); assert(#sounds == before + 1 and sounds[#sounds] == '/game#interact')
	press(s, 'measure')
	assert(s.measured_text == data.feedback.HIDDEN_EVIDENCE[2] and not s.evidence.anomaly)
end)

test('the slice tells the player when the passage is already open', function()
	reset(s); load_scene(s, 3); at(s, 560, 360)
	s.slice.phase = 0.15; update(s, 0)
	local closed = s.interaction_hint
	s.slice.phase = 0.5; update(s, 0)
	assert(s.slice.passage_open and s.interaction_hint ~= closed)
	assert(not s.interaction_hint:find('等待', 1, true))
	press(s, 'interact')
	assert(s.measured_text:find('通过', 1, true))
end)

test('the objective shows the real passage state in both views outside interaction range', function()
	local function shows_objective(expected)
		for _, node in ipairs(s.drawing.order) do
			if node.kind == 'text' and node.text == expected then return true end
		end
		return false
	end
	for _, first_person in ipairs({false, true}) do
		reset(s); load_scene(s, 3); at(s, 400, 360)
		s.first_person_view = first_person
		s.player.facing_x, s.player.facing_y = 1, 0
		update(s, 0)
		assert(s.interaction_hint == '' and shows_objective('目标: 等切面扩大，通道开放时通过'))
		s.slice.phase = 0.5; update(s, 0)
		assert(s.interaction_hint == '' and shows_objective('目标: 通道已开放，穿过墙体'))
		at(s, 620, 360); s.slice.phase = 0.9; update(s, 0)
		assert(shows_objective('目标: 通道已开放，穿过墙体'), 'The player is still holding the passage open')
		at(s, 580, 360); update(s, 0)
		assert(shows_objective('目标: 等切面扩大，通道开放时通过'))
		at(s, 680, 360); update(s, 0)
		assert(shows_objective('目标: 记录墙外刻痕'))
	end
end)

test('a gap smaller than one pixel still lets the timed wall close', function()
	reset(s); load_scene(s, 3); at(s, 560.5, 360)
	s.slice.phase = 0.5
	press(s, 'move_right')
	for _ = 1, 9 do update(s, 1 / 60) end
	on_input(s, 'move_right', {released = true})
	local clearance = data.DYNAMIC_PASSAGE_WALL.x - (s.player.x + s.player.size / 2)
	assert(clearance > 0 and clearance < 1)
	s.slice.phase = 0.9; update(s, 0)
	assert(not s.slice.passage_open, 'The player is '..clearance..' clear but still holds the gate open')
	press(s, 'move_right'); update(s, 0.1)
	assert(s.player.x <= data.DYNAMIC_PASSAGE_WALL.x - s.player.size / 2)
end)

test('on the tick the player clears either side, the gate and crossing record agree', function()
	for _, east in ipairs({true, false}) do
		reset(s); load_scene(s, 3); at(s, east and 649 or 595, 360)
		s.slice.phase = 0.5; update(s, 0)
		s.slice.phase = 0.9; update(s, 0)
		assert(s.slice.passage_open and not s.passed_slice)
		press(s, east and 'move_right' or 'move_left'); update(s, 0.1)
		assert(not s.slice.passage_open and s.passed_slice == east, 'Gate state lagged behind movement')
		local found = false
		for _, wall in ipairs(s.walls) do
			if wall.x == data.DYNAMIC_PASSAGE_WALL.x and wall.y == data.DYNAMIC_PASSAGE_WALL.y then found = true end
		end
		assert(found)
	end
end)

test('low frame rates and a long active frame preserve simultaneous turning and distance', function()
	for _, frames in ipairs({{60, 0.01}, {6, 0.1}, {3, 0.2}, {1, 0.6}}) do
		reset(s); at(s, 450, 400); press(s, 'view_toggle')
		s.player.facing_x, s.player.facing_y = 1, 0
		press(s, 'move_up'); press(s, 'move_right')
		for _ = 1, frames[1] do update(s, frames[2]) end
		local angle = s.player.turn_speed * 0.6
		local radius = s.player.speed / s.player.turn_speed
		local x = 450 + radius * math.sin(angle)
		local y = 400 + radius * (1 - math.cos(angle))
		assert(math.abs(s.pulse - 0.6) < 1e-7, 'The world clock dropped elapsed time')
		assert(math.abs(s.player.x - x) < 1e-6 and math.abs(s.player.y - y) < 1e-6,
			('Frame dt %.3f produced %.4f, %.4f instead of %.4f, %.4f'):format(frames[2], s.player.x, s.player.y, x, y))
	end
end)

test('the full crossing window is the same at high, low and irregular frame rates', function()
	local function simulate(frames)
		reset(s); load_scene(s, 3); at(s, 565, 360)
		s.slice.phase = 0.39
		press(s, 'move_right')
		for _, dt in ipairs(frames) do update(s, dt) end
		assert(s.passed_slice and not s.slice.passage_open)
		return s.player.x, s.slice.phase
	end
	local high = {}
	for _ = 1, 144 do high[#high + 1] = 1.2 / 144 end
	local reference_x, reference_phase = simulate(high)
	for _, frames in ipairs({{0.2,0.2,0.2,0.2,0.2,0.2}, {0.05,0.8,0.35}, {1.2}}) do
		local x, phase = simulate(frames)
		assert(math.abs(x - reference_x) < 1e-6 and math.abs(phase - reference_phase) < 1e-8)
	end
end)

test('the full-sized player can slide on a touching wall and cannot cut a blocked corner', function()
	local radius = s.player.size / 2
	local wall = data.DYNAMIC_PASSAGE_WALL
	local left, top = wall.x - radius, wall.y - radius
	local x, y = geometry.move({wall}, radius, left, 360, left + 10, 390)
	assert(x == left and y == 390)
	x, y = geometry.move({wall}, radius, left - 20, top - 20, left + 150, top + 150)
	assert(x == left and y == top)
	x, y = geometry.move({wall}, radius, left - 20, top, left + 150, top)
	assert(x == left + 150 and y == top)
end)

test('the finale starts on entering the exit even when one walking step would pass its corner', function()
	for _, dt in ipairs({1 / 60, 0.1}) do
		reset(s); load_scene(s, 3)
		s.evidence.anomaly = true
		at(s, 999, 428.75)
		press(s, 'move_right'); press(s, 'move_down')
		update(s, dt)
		assert(s.cutscene_orbis, 'Crossed the exit and left it between frames')
		assert(math.abs(s.player.x - 1000) < 1e-7 and math.abs(s.player.y - 429.75) < 1e-7)
	end
end)

test('an almost vertical first-person step triggers the finale only if it actually enters', function()
	local tiny = 1 / 32768
	for _, enter in ipairs({false, true}) do
		reset(s); load_scene(s, 3)
		s.evidence.anomaly, s.first_person_view = true, true
		local dx = enter and 2 * tiny or -2 * tiny
		at(s, 1000 - dx / 2, enter and 350 or 299.25)
		s.player.facing_x, s.player.facing_y = dx, math.sqrt(1 - dx * dx)
		press(s, 'move_up'); update(s, 1 / s.player.speed)
		assert(s.cutscene_orbis == enter)
		if enter then
			assert(s.player.x == 1000 and math.abs(s.player.y - 350.5) < 1e-7)
		end
	end
end)

test('the office terminal label leaves the player outline clear at spawn', function()
	reset(s); update(s, 1/60)
	for _, node in ipairs(s.drawing.order) do
		if node.text == '案件终端' then
			local baseline_top = data.HEIGHT - node.position.y
			assert(baseline_top + 25 < s.player.y - s.player.size * 0.5, 'The terminal label overlaps the player')
			return
		end
	end
	error('The terminal label is missing')
end)

test('office spawn clears the desk and keeps it visible and interactable', function()
	reset(s)
	local desk = s.interactables[1].rect
	assert(not geometry.contains(desk,s.player.x,s.player.y,s.player.size/2),
		'Player spawns overlapping the desk')
	press(s,'view_toggle')
	assert(nearest(s) and nearest(s).kind == 'desk', 'Starting task is out of reach')
	local lines = sightline()
	local visible = false
	for _, line in ipairs(lines) do if line.kind == 'desk' then visible = true end end
	assert(visible,'Desk is invisible at first-person spawn')
end)

-- Use actual input and collision updates rather than teleporting between
-- objectives. This also checks that the corridor and timed passage are walkable.
local function release(name) on_input(s,name,{released=true}) end
local function turn_to(dx,dy)
	if not s.first_person_view then return end
	for _ = 1, 100 do
		local cross = s.player.facing_x*dy - s.player.facing_y*dx
		local dot = s.player.facing_x*dx + s.player.facing_y*dy
		local angle = math.acos(math.max(-1,math.min(1,dot)))
		if angle < 0.00001 then return end
		local key = cross >= 0 and 'move_right' or 'move_left'
		press(s,key); update(s,math.min(0.1,angle/s.player.turn_speed)); release(key)
	end
	error('Turning failed')
end
local function walk(x,y)
	for _, axis in ipairs({'x','y'}) do
		local target = axis == 'x' and x or y
		for step = 1, 200 do
			local delta = target-s.player[axis]
			if math.abs(delta) < 0.01 then break end
			local sign = delta > 0 and 1 or -1
			turn_to(axis == 'x' and sign or 0,axis == 'y' and sign or 0)
			local key = s.first_person_view and 'move_up'
				or (axis == 'x' and (sign > 0 and 'move_right' or 'move_left')
					or (sign > 0 and 'move_down' or 'move_up'))
			local previous = s.player[axis]
			press(s,key); update(s,math.min(0.1,math.abs(delta)/s.player.speed)); release(key)
			assert(math.abs(s.player[axis]-previous) > 0.00001,
				'Path blocked at '..s.current_scene..' '..axis..'='..previous)
			assert(step < 200, 'Walking timed out')
		end
	end
end
local function inspect_target(kind,measure)
	for _, item in ipairs(s.interactables) do
		if item.kind == kind then
			local dx,dy = item.rect.x+item.rect.w/2-s.player.x,item.rect.y+item.rect.h/2-s.player.y
			local length = math.sqrt(dx*dx+dy*dy)
			if length > 0.0001 then turn_to(dx/length,dy/length) end
		end
	end
	assert(nearest(s) and nearest(s).kind == kind, 'Wrong walkthrough target: '..kind)
	if measure then press(s,'measure') end
	press(s,'interact')
end
for _, first_person in ipairs({false,true}) do
	test((first_person and 'first' or 'third')..'-person full walkthrough uses movement and timed passage', function()
		reset(s)
		if first_person then press(s,'view_toggle') end
		inspect_target('desk'); finish_dialog(s)
		walk(650,500); walk(995,500); walk(995,360); inspect_target('exit_office')
		assert(s.current_scene == 1)
		walk(410,402); walk(510,402); inspect_target('guard'); finish_dialog(s)
		walk(740,402); walk(740,338); walk(850,338); walk(1070,338); inspect_target('exit_prison')
		assert(s.current_scene == 2)
		walk(first_person and 545 or 400,260); inspect_target('cell_wall_north',true)
		walk(458,372); inspect_target('trace_a',true)
		walk(568,397); inspect_target('trace_b',true)
		walk(688,355); inspect_target('trace_c',true)
		walk(775,377); inspect_target('exit_anomaly')
		press(s,'move_down'); press(s,'move_down'); press(s,'confirm')
		assert(s.current_scene == 3)
		walk(580,360); turn_to(1,0)
		local ticks = 0
		repeat update(s,0.02); ticks=ticks+1 until s.slice.passage_open or ticks > 300
		assert(s.slice.passage_open,'Passage never opened')
		walk(680,360); walk(895,360); inspect_target('hidden_evidence')
		assert(s.passed_slice and s.evidence.mark and not s.evidence.anomaly)
		walk(834,265); turn_to(0,-1)
		-- Wait in the room at the reader. Rotation in first person also advances the slice cycle.
		for _ = 1, 300 do
			if s.slice.phase >= 0.15 and s.slice.phase <= 0.5 then break end
			update(s, 0.02)
		end
		inspect_target('receipt',true)
		assert(s.evidence.anomaly, 'The receipt could not be measured and recorded from the aisle')
		walk(985,360); turn_to(1,0)
		local key = first_person and 'move_up' or 'move_right'
		press(s,key); update(s,0.1); release(key); finish_dialog(s)
		assert(s.show_title and s.finale_step == 3,'Walkthrough failed to reach ending')
	end)
end
test('first-person measurement reaches the visible part of a long wall', function()
	reset(s); load_scene(s, 2); at(s, 715, 261)
	s.first_person_view = true
	s.player.facing_x, s.player.facing_y = 0, -1
	press(s, 'measure'); press(s, 'interact')
	assert(s.evidence.closed_room, 'Facing the east end of the north wall should allow recording it')
end)

test('range applies to the part of a target inside the view cone', function()
	reset(s); at(s, 0, 0)
	s.first_person_view = true
	s.player.facing_x, s.player.facing_y = 1, 0
	s.walls = {}
	local target = {kind = 'sample', rect = {x = 20, y = 40, w = 80, h = 100}}
	s.interactables = {target}
	assert(nearest(s) == target, 'A reachable corner of the target is inside the right edge of the view')
	target.rect.y = 65
	assert(not nearest(s), 'Only the out-of-view part is within interaction range')
end)

test('the finale waits until the player reaches the actual exit', function()
	reset(s); load_scene(s, 3)
	s.evidence.anomaly = true
	at(s, 1010, 205); update(s, 0)
	assert(not s.cutscene_orbis, 'The northern end of the room is outside the exit')
	at(s, 1005, 360); update(s, 0)
	assert(s.cutscene_orbis and s.dialog.speaker == '圆审判官 Orbis')
end)

test('interaction chooses the nearer exposed part of a partly hidden target', function()
	reset(s); at(s, 0, 0)
	s.first_person_view = true
	s.player.facing_x, s.player.facing_y = 1, 0
	local near = {kind = 'sample', rect = {x = 60, y = 0, w = 5, h = 35}}
	local far = {kind = 'other', rect = {x = 69, y = -15, w = 5, h = 4}}
	s.interactables = {far, near}
	s.walls = {{x = 30, y = -4, w = 10, h = 8}}
	assert(nearest(s) == near, 'A nearer visible region was skipped behind the corner')
	s.walls = {{x = 30, y = -25, w = 10, h = 50}}
	assert(not nearest(s), 'A fully hidden target should be unavailable')
end)

test('a first-person guard or trace must actually be in view', function()
	reset(s); load_scene(s, 1); at(s, 548, 264)
	s.first_person_view = true
	for _, time in ipairs({0, 2, 4}) do
		s.pulse = s.scene_started_at + time
		s.player.facing_x, s.player.facing_y = 0, -1
		assert(not nearest(s), 'The guard is entirely behind the player')
		s.player.facing_x, s.player.facing_y = 0, 1
		assert(nearest(s).kind == 'guard', 'The guard is visible ahead')
	end
	at(s, 620, 320); s.player.facing_x, s.player.facing_y = -1, 0
	s.pulse = s.scene_started_at
	assert(nearest(s).kind == 'guard', 'The eastern corner is within reach')
	s.pulse = s.scene_started_at + 4
	assert(not nearest(s), 'The eastern face has turned outside reach')
	load_scene(s, 2); at(s, 431, 346)
	s.player.facing_x, s.player.facing_y = 0, -1
	assert(not nearest(s), 'The trace is entirely behind the player')
	s.player.facing_x, s.player.facing_y = 0, 1
	assert(nearest(s).kind == 'trace_a', 'The trace is visible ahead')
end)

test('overlapping E and Enter cannot confirm a destructive action twice', function()
	for _, keys in ipairs({{'interact', 'confirm'}, {'confirm', 'interact'}}) do
		reset(s); press(s, 'menu'); press(s, 'move_up')
		local before = #messages
		on_input(s, keys[1], {pressed=true})
		on_input(s, keys[2], {pressed=true})
		assert(s.confirm_action == 'quit' and #messages == before, 'A chord skipped the quit confirmation')
		on_input(s, keys[1], {released=true})
		on_input(s, keys[1], {pressed=true})
		assert(#messages == before, 'The second key was still down')
		on_input(s, keys[1], {released=true}); on_input(s, keys[2], {released=true})
		press(s, keys[2])
		assert(messages[#messages][2] == 'exit' and #messages == before + 1)
	end
end)

test('overlapping E and Enter advance one dialogue line and resume only once', function()
	reset(s); at(s, 180, 360)
	on_input(s, 'interact', {pressed=true}); on_input(s, 'confirm', {pressed=true})
	assert(s.dialog.index == 1, 'Opening the conversation skipped the first line')
	on_input(s, 'interact', {released=true}); on_input(s, 'confirm', {released=true})
	on_input(s, 'confirm', {pressed=true}); on_input(s, 'interact', {pressed=true})
	assert(s.dialog.index == 2, 'Two physical aliases advanced two lines')
	on_input(s, 'interact', {released=true}); on_input(s, 'confirm', {released=true})
	finish_dialog(s); press(s, 'menu')
	on_input(s, 'confirm', {pressed=true}); on_input(s, 'interact', {pressed=true})
	assert(not s.paused and #s.dialog.lines == 0, 'Resuming also interacted with the desk')
	on_input(s, 'interact', {released=true}); on_input(s, 'confirm', {released=true})
	press(s, 'measure'); assert(s.measured_text ~= '')
	on_input(s, 'confirm', {pressed=true}); on_input(s, 'interact', {pressed=true})
	assert(s.measured_text == '' and #s.dialog.lines == 0, 'Closing feedback also interacted with the desk')
	on_input(s, 'interact', {released=true}); on_input(s, 'confirm', {released=true})
end)

test('first-person furniture hides the office exit and the cell wall from Q and E', function()
	reset(s); s.stage = 1; s.first_person_view = true
	at(s, 945, 360); s.player.facing_x, s.player.facing_y = 1, 0
	update(s, 0)
	assert(s.interaction_hint == '')
	press(s, 'measure'); assert(s.measured_text == data.labels.no_measure)
	press(s, 'interact'); assert(s.current_scene == 0 and not s.measured.exit_office)
	load_scene(s, 2); at(s, 420, 295)
	s.player.facing_x, s.player.facing_y = 0, -1
	update(s, 0); assert(s.interaction_hint == '')
	press(s, 'measure'); press(s, 'interact')
	assert(not s.measured.cell_wall_north and not s.evidence.closed_room)
	at(s, 545, 260); press(s, 'measure'); press(s, 'interact')
	assert(s.evidence.closed_room, 'An exposed section of the north wall must remain recordable')
end)

test('the actual first-person threshold competes with visible traces and allows direct contact', function()
	reset(s); s.stage = 2; s.first_person_view = true
	load_scene(s, 1); at(s, 1070, 365)
	s.player.facing_x, s.player.facing_y = -1, 0
	update(s, 0); assert(s.interaction_hint == '')
	press(s, 'interact'); assert(s.current_scene == 1, 'The exit is behind the player')
	at(s, 1080, 365); press(s, 'interact')
	assert(s.current_scene == 2, 'The actual threshold remains usable at zero projection depth')
	at(s, 742, 363); update(s, 0)
	assert(s.interaction_hint:find('中断痕迹', 1, true))
	press(s, 'measure'); press(s, 'interact'); assert(s.traces.trace_c and not s.deduction_open)
end)

test('first-person players can query an open gate and trigger the finale facing away', function()
	reset(s); s.stage = 2; load_scene(s, 1); s.first_person_view = true
	at(s, 745, 338); s.player.facing_x, s.player.facing_y = 1, 0
	press(s, 'measure'); assert(s.measured_text == data.feedback.GATE_PASSED[2])
	press(s, 'interact'); assert(s.measured_text == data.feedback.GATE_PASSED[2])
	load_scene(s, 3); s.evidence.anomaly = true
	at(s, 1005, 360); s.player.facing_x, s.player.facing_y = -1, 0
	update(s, 0); assert(s.cutscene_orbis and s.dialog.speaker == '圆审判官 Orbis')
end)

test('a first-person frame, measurement and interaction share one projection until geometry changes', function()
	reset(s); s.first_person_view = true
	local plane = require 'main.plane_view'
	local original, calls = plane.strokes, 0
	plane.strokes = function(...)
		calls = calls + 1
		return original(...)
	end
	local ok, message = pcall(function()
		update(s, 1/60); assert(calls == 1)
		press(s, 'measure'); assert(calls == 1 and s.measured.desk)
		press(s, 'interact'); assert(calls == 1 and #s.dialog.lines > 0)
		update(s, 1/60); assert(calls == 2, 'Actor movement must refresh the view')
		finish_dialog(s)
		load_scene(s, 2); update(s, 1/60); assert(calls == 3)
		update(s, 1/60); assert(calls == 3, 'A stationary view of the empty cell was reprojected')
		press(s, 'move_right'); update(s, 1/60); assert(calls == 4)
		on_input(s, 'move_right', {released=true})
		s.player.y = s.player.y + 0.01
		press(s, 'measure'); assert(calls == 5, 'Moving before measurement must invalidate the projection')
	end)
	plane.strokes = original
	assert(ok, message)
end)

test('a doorway discards movement, turning and other presses from its input sample', function()
	for _, first_person in ipairs({false, true}) do
		reset(s); s.stage = 1; s.first_person_view = first_person
		at(s, 1005, 360)
		s.player.facing_x, s.player.facing_y = 1, 0
		press(s, 'move_right'); press(s, 'sneak')
		on_input(s, 'interact', {pressed=true})
		assert(s.current_scene == 1)
		on_input(s, 'sneak', {released=true})
		on_input(s, 'measure', {pressed=true})
		on_input(s, 'move_up', {pressed=true})
		local x, y, fx = s.player.x, s.player.y, s.player.facing_x
		update(s, .08)
		assert(s.measured_text == '', 'An old-scene Q measured at the new spawn')
		assert(s.player.x == x and s.player.y == y and s.player.facing_x == fx and not s.input.sneak,
			'The new scene inherited movement or turning')
		on_input(s, 'measure', {released=true}); press(s, 'measure')
		assert(s.measured_text ~= '', 'A later Q must work even while E is still held')
		on_input(s, 'interact', {released=true})
		on_input(s, 'move_up', {released=true})
		press(s, 'move_up'); update(s, .08)
		assert(s.player.x ~= x or s.player.y ~= y, 'Fresh movement was suppressed')
	end
end)

test('one keyboard sample cannot act through a change of view or an unpaused menu', function()
	reset(s); at(s, 180, 360)
	on_input(s, 'view_toggle', {pressed=true})
	on_input(s, 'move_right', {pressed=true})
	on_input(s, 'interact', {pressed=true})
	assert(s.first_person_view and #s.dialog.lines == 0 and s.measured_text == '',
		'The same sample interacted with the scene in the new view')
	local fx, fy = s.player.facing_x, s.player.facing_y
	update(s, .08)
	assert(s.player.facing_x == fx and s.player.facing_y == fy, 'A map direction started turning in the new view')
	on_input(s, 'interact', {released=true}); on_input(s, 'view_toggle', {released=true})
	press(s, 'menu')
	on_input(s, 'menu', {pressed=true})
	on_input(s, 'measure', {pressed=true})
	assert(not s.paused and s.measured_text == '', 'Menu input leaked into a gameplay measurement')
	on_input(s, 'menu', {released=true})
	press(s, 'measure'); assert(s.measured_text ~= '')
end)

test('closing a dialogue or cancelling its pause confirmation consumes the old input sample', function()
	reset(s); at(s, 180, 360); press(s, 'interact')
	while s.dialog.index < #s.dialog.lines do press(s, 'interact') end
	on_input(s, 'interact', {pressed=true})
	on_input(s, 'measure', {pressed=true})
	assert(#s.dialog.lines == 0 and s.measured_text == '', 'A dialogue key also measured the desk')
	on_input(s, 'interact', {released=true})
	press(s, 'menu'); press(s, 'move_up'); press(s, 'confirm')
	assert(s.confirm_action == 'quit')
	local before = #messages
	on_input(s, 'menu', {pressed=true})
	on_input(s, 'confirm', {pressed=true})
	assert(not s.confirm_action and s.paused and #messages == before, 'Escape reopened the discarded question')
	on_input(s, 'menu', {released=true}); on_input(s, 'confirm', {released=true})
	window_listener(s, window.WINDOW_EVENT_FOCUS_LOST, {})
	window_listener(s, window.WINDOW_EVENT_FOCUS_GAINED, {})
	press(s, 'menu')
	assert(not s.paused)
end)

test('simultaneous Q and E first measure evidence in either dispatch order', function()
	for _, keys in ipairs({{'measure', 'interact'}, {'interact', 'measure'}}) do
		reset(s); load_scene(s, 2); at(s, 458, 372)
		on_input(s, keys[1], {pressed=true}); on_input(s, keys[2], {pressed=true})
		assert(s.measured.trace_a and not s.traces.trace_a, 'Two simultaneous keys recorded new evidence')
		on_input(s, 'move_up', {pressed=true})
		local y = s.player.y
		update(s, .02)
		assert(s.player.y < y, 'Measuring must leave movement responsive')
		on_input(s, 'move_up', {released=true}); on_input(s, 'interact', {released=true})
		press(s, 'interact')
		assert(s.traces.trace_a, 'A later E should record even with Q still held')
		on_input(s, 'measure', {released=true})
	end
end)

test('all three trace records remain individually readable after out-of-order collection', function()
	reset(s)
	load_scene(s, 2)
	local clues = {
		{kind='trace_a', x=458, y=372},
		{kind='trace_b', x=568, y=397},
		{kind='trace_c', x=687, y=355}
	}
	for _, i in ipairs({2, 3, 1}) do
		local clue = clues[i]
		record(s, clue.kind, clue.x, clue.y)
	end
	assert(s.evidence.traces)
	local shown = {}
	for _, clue in ipairs(clues) do
		at(s, clue.x, clue.y)
		local item = nearest(s)
		assert(item.kind == clue.kind)
		local before = #sounds
		press(s, 'interact')
		assert(#sounds == before + 1 and sounds[#sounds] == '/game#interact',
			'Reviewing a trace awarded it a second time')
		assert(s.measured_name:find(item.name, 1, true) and s.measured_text == item.measure and not shown[s.measured_text],
			'Revisiting ' .. clue.kind .. ' should show its individual observation')
		shown[s.measured_text] = true
	end
end)

test('simultaneous Q and E cannot file the receipt, and restarting clears its pending reading', function()
	for _, keys in ipairs({{'measure', 'interact'}, {'interact', 'measure'}}) do
		reset(s); load_scene(s, 3)
		at(s, 895, 360); update(s, 0); press(s, 'interact')
		assert(s.evidence.mark)
		at(s, 834, 265); s.slice.phase = 0.5; update(s, 0)
		on_input(s, keys[1], {pressed=true}); on_input(s, keys[2], {pressed=true})
		assert(s.measured.receipt and not s.evidence.anomaly)
		on_input(s, keys[1], {released=true}); on_input(s, keys[2], {released=true})

		press(s, 'menu'); press(s, 'move_down'); press(s, 'confirm')
		assert(s.confirm_action == 'restart')
		press(s, 'confirm')
		assert(s.current_scene == 0 and not s.measured.receipt and not s.evidence.mark and not s.evidence.anomaly)
	end
end)

test('a rejected deduction lets the investigator revisit individual clues and retry', function()
	reset(s)
	load_scene(s, 2)
	record(s, 'trace_b', 568, 397)
	record(s, 'trace_c', 687, 355)
	record(s, 'trace_a', 458, 372)
	record(s, 'cell_wall_north', 400, 260)

	at(s, 775, 377)
	press(s, 'interact')
	local previous_feedback = s.deduction_feedback
	for choice = 1, 2 do
		assert(s.deduction_choice == choice)
		press(s, 'confirm')
		assert(s.current_scene == 2 and s.deduction_open)
		assert(s.deduction_feedback == data.case.choices[choice].rejection
			and s.deduction_feedback ~= '' and s.deduction_feedback ~= previous_feedback,
			'Each rejected explanation needs a distinct clue')
		local visible = false
		for _, node in ipairs(s.drawing.order) do
			if node.kind == 'text' and node.text == s.deduction_feedback then visible = true end
		end
		assert(visible, 'The reason for rejecting this explanation was not displayed')
		previous_feedback = s.deduction_feedback
		if choice == 1 then
			press(s, 'move_down')
			assert(not s.deduction_feedback, 'The previous answer still rejects the new choice')
			for _, node in ipairs(s.drawing.order) do
				assert(node.text ~= previous_feedback)
			end
		end
	end

	press(s, 'menu')
	assert(not s.deduction_open and not s.paused)
	at(s, 687, 355)
	local clue = nearest(s)
	assert(clue and clue.kind == 'trace_c')
	press(s, 'measure')
	assert(s.measured_text == clue.measure, 'Q must reopen the original observation')
	assert(s.evidence.closed_room and s.evidence.traces and not s.evidence.anomaly)
	at(s, 775, 377)
	press(s, 'interact')
	assert(s.deduction_open and s.deduction_choice == 1)
	press(s, 'move_down'); press(s, 'move_down'); press(s, 'interact')
	assert(s.current_scene == 3 and not s.deduction_open)
end)

test('restarting after a rejected deduction drops the old answer and explanation', function()
	reset(s); load_scene(s, 2); at(s, 775, 377)
	s.evidence.closed_room, s.evidence.traces = true, true
	press(s, 'interact'); press(s, 'move_down'); press(s, 'confirm')
	assert(s.deduction_choice == 2 and s.deduction_feedback)
	press(s, 'menu'); press(s, 'menu'); press(s, 'move_down')
	press(s, 'confirm'); press(s, 'confirm')
	assert(s.current_scene == 0 and not s.deduction_feedback and s.deduction_choice == 1)
end)

test('retained GUI groups match a fresh render through geometry, color and overlay changes', function()
	local function snapshot()
		local output = {}
		for i, node in ipairs(s.drawing.order) do
			local p, c, size = node.position, node.color, node.size or {}
			assert(node.enabled)
			output[i] = table.concat({
				node.kind, p.x, p.y, p.z, size.x or '-', size.y or '-', node.rotation,
				c.x, c.y, c.z, c.w, node.sides or '-', node.inner_radius or '-',
				node.text or '', node.pivot or '-', node.scale and node.scale.x or '-'
			}, '|')
		end
		return table.concat(output, '\n')
	end
	local function compare()
		local retained = snapshot()
		s.drawing.groups, s.shapes = {}, nil
		renderer.frame(s)
		assert(snapshot() == retained, 'Rebuilding the same frame changed visible GUI nodes')
	end
	for room = 0, 3 do
		reset(s); load_scene(s, room)
		for _, first in ipairs({false, true}) do
			s.first_person_view = first
			for i, phase in ipairs({0.1, 0.5, 0.9, 0.15}) do
				s.slice.phase = phase
				update(s, 0); update(s, 0); compare()
				s.player_mark_line = not s.player_mark_line
				s.evidence.traces = i % 2 == 0
				s.measured.receipt = i > 1
				update(s, 0); compare()
				press(s, 'menu'); compare(); press(s, 'menu'); compare()
				update(s, 0.07); compare()
			end
		end
	end
end)

test('camera buffers are isolated across instances and reset visibility after a scene change', function()
	local other = {}
	reset(s); story.reset(other)
	load_scene(s, 1); at(s, 735, 338)
	local a = scene_geometry.image(s)
	local gate = a.targets[s.shapes.by_kind.gate]
	assert(a.distances[gate])
	local b = scene_geometry.image(other)
	assert(a ~= b and a.workspace ~= b.workspace and a.strokes ~= b.strokes)
	assert(b.distances[gate] == nil and a.distances[gate])
	load_scene(s, 2)
	assert(scene_geometry.image(s).distances[gate] == nil)
end)

test('an off-screen slice can light a visible receipt without recalculating the view', function()
	reset(s); load_scene(s, 3); at(s, 834, 265)
	s.first_person_view, s.evidence.mark = true, true
	s.player.facing_x, s.player.facing_y = 0, -1
	local function check_receipt(color)
		local horizon = data.HEIGHT - require('main.perspective').HORIZON
		for _, node in ipairs(s.drawing.order) do
			if node.kind == 'box' and node.position.y == horizon
					and math.abs(node.position.x - data.WIDTH / 2) <= node.size.x / 2 then
				local c = node.color
				assert(c.x == color.x and c.y == color.y and c.z == color.z, 'Stale receipt color')
				return
			end
		end
		error('No receipt at the center of the view')
	end
	s.slice.phase = 0.14; update(s, 0); check_receipt(data.colors.MUTED)
	local revision = s.projection.revision
	s.slice.phase = 0.16; update(s, 0); check_receipt(data.colors.HYPER)
	press(s, 'measure'); check_receipt(data.colors.GOLD)
	assert(s.projection.revision == revision)
	s.player.facing_x, s.player.facing_y = -1, 0
	update(s, 0); update(s, 0.1)
	assert(s.projection.revision == revision + 2, 'A visible slice stopped animating')
end)

test('a long idle update crosses the same passage transitions as short steps', function()
	local function simulate(steps)
		reset(s); load_scene(s, 3)
		local before = #sounds
		for i = 1, steps do update(s, 12.5 / steps) end
		assert(math.abs(s.slice.phase - 0.25) < 1e-8 and not s.slice.passage_open)
		assert(#sounds - before == 2)
	end
	simulate(1); simulate(125)
end)

test('replacing an exit refreshes the map, projected target and finale trigger', function()
	local arrow_x = {[0] = 1030, 1100, 775, 1065}
	local function check_arrow(room, shift)
		for _, node in ipairs(s.drawing.order) do
			if node.kind == 'box' and node.color == data.colors.ACCENT and node.size.x == 56 then
				assert(node.position.x == arrow_x[room] + shift)
				assert(node.position.y == data.HEIGHT - (room == 2 and 377 or 360))
				return
			end
		end
		error('Missing exit arrow')
	end
	for room = 0, 3 do
		reset(s); load_scene(s, room); update(s, 0)
		check_arrow(room, 0)
		local index = #s.interactables
		local old = s.interactables[index]
		local replacement = {}
		for key, value in pairs(old) do replacement[key] = value end
		local r = old.rect
		replacement.rect = data.rect(r.x - 50, r.y, r.w, r.h)
		s.interactables[index] = replacement
		update(s, 0)
		check_arrow(room, -50)
		local targets = scene_geometry.image(s).targets
		assert(not targets[old] and targets[replacement].points[1].x == r.x - 50 + r.w / 2)
		assert(s.shapes.by_kind[old.kind] == replacement)
	end
	s.evidence.anomaly = true
	at(s, 955, 360); update(s, 0)
	assert(s.cutscene_orbis, 'The old exit still controls the finale')
end)

test('moving a prop invalidates its map and projected boundaries at a fixed camera', function()
	reset(s)
	local rect = data.scenes[0].view_objects[2].rect
	local old_x = rect.x
	local revision = scene_geometry.image(s).revision
	rect.x = old_x + 5
	local image = scene_geometry.image(s)
	local archive = s.shapes.props.archive
	rect.x = old_x
	assert(image.revision == revision + 1)
	assert(archive.points[1].x == old_x + 5 and archive.rect.x == old_x + 5)
	update(s, 0)
	assert(s.shapes.props.archive.points[1].x == old_x)
end)

test('moving the slice keeps its map ring, projected circle and interaction in sync', function()
	reset(s); load_scene(s, 3)
	local item = s.interactables[1]
	item.rect.x, item.rect.y = 500, 350
	s.slice.phase = 0.5
	at(s, 350, 350); update(s, 0)
	assert(nearest(s) == item)
	local circle = scene_geometry.image(s).targets[item]
	assert(circle.x == 500 and circle.y == 350 and circle.radius == 96)
	for _, node in ipairs(s.drawing.order) do
		if node.kind == 'pie' and node.size.x == 192 then
			assert(node.position.x == circle.x and node.position.y == data.HEIGHT - circle.y)
			return
		end
	end
	error('The map ring is missing')
end)

test('a blinking slice keeps static geometry and drops both projected and map targets', function()
	reset(s); load_scene(s, 3); at(s, 560, 365)
	local item = s.interactables[1]
	s.slice.phase = 0.2; update(s, 0)
	local shapes = s.shapes
	local slice = shapes.slice
	assert(nearest(s) == item and scene_geometry.image(s).distances[slice])
	s.slice.phase = 0.9; update(s, 0)
	local dark = scene_geometry.image(s)
	assert(s.shapes == shapes and not dark.targets[item] and not dark.distances[slice])
	assert(not nearest(s))
	s.slice.phase = 0.2; update(s, 0)
	local lit = scene_geometry.image(s)
	assert(s.shapes == shapes and lit.targets[item] == slice and lit.distances[slice])
end)

final(host)
assert(not host.game, 'Game instance retained after final()')
assert(nodes == 0, 'Leaked GUI nodes')
print(string.format('%d tests passed; peak live GUI nodes: %d (stub renderer)', passed, peak))
assert(failed == 0,string.format('%d tests failed',failed))
