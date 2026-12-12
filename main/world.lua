-- Scene lifetime, movement and the timed passage. The caller owns story transitions.
local data = require "main.game_data"
local geometry = require "main.geometry"
local M = {}

local SLICE_RATE = 0.18
local SLICE_CURVE = {
	{phase = 0, radius = 3}, {phase = 0.15, radius = 28},
	{phase = 0.5, radius = 96}, {phase = 0.85, radius = 8}
}

local function lerp(a, b, t)
	return a + (b - a) * t
end

local function passage_threshold(a, b)
	return lerp(a.phase, b.phase, (data.SLICE_OPEN_RADIUS - a.radius) / (b.radius - a.radius))
end
local OPEN_PHASE = passage_threshold(SLICE_CURVE[2], SLICE_CURVE[3])
local CLOSE_PHASE = passage_threshold(SLICE_CURVE[3], SLICE_CURVE[4])

local function approx(a, b)
	return math.abs(a - b) < 0.0001
end

local function length(x, y)
	return math.sqrt(x * x + y * y)
end

local function normalize(x, y)
	local l = length(x, y)
	if l <= 0.0001 then
		return 0, 0
	end
	return x / l, y / l
end

local function rect_equal(a, b)
	return approx(a.x, b.x) and approx(a.y, b.y) and approx(a.w, b.w) and approx(a.h, b.h)
end

local function clone_rect(r)
	return { x = r.x, y = r.y, w = r.w, h = r.h }
end

local function has_evidence(self, id)
	return self.evidence[id] == true
end

local function reset_slice(self)
	self.slice.phase = 0
	self.slice.passage_open = false
end

local function get_slice_radius(self)
	for i = 2, #SLICE_CURVE do
		local a, b = SLICE_CURVE[i - 1], SLICE_CURVE[i]
		if self.slice.phase < b.phase then
			return lerp(a.radius, b.radius, (self.slice.phase - a.phase) / (b.phase - a.phase))
		end
	end
	return 0
end

local function receipt_is_visible(self)
	return get_slice_radius(self) >= 28
end

function M.remove_wall(self, rect)
	for i, wall in ipairs(self.walls) do
		if rect_equal(wall, rect) then
			table.remove(self.walls, i)
			return
		end
	end
end

local function load_scene(self, index)
	local scene = data.scenes[index]
	if not scene then
		return
	end
	self.input = {}
	self.current_scene = index
	self.shapes = nil
	self.scene_started_at = self.pulse
	self.panel_on_right = false
	self.measured_name = ""
	self.measured_text = ""
	self.interaction_hint = ""
	reset_slice(self)
	self.passed_slice = false
	self.player.x = scene.player_pos.x
	self.player.y = scene.player_pos.y
	self.walls = {}
	self.interactables = {}
	for _, wall in ipairs(scene.walls) do
		table.insert(self.walls, clone_rect(wall))
	end
	if index == 1 and self.stage < 2 then
		table.insert(self.walls, clone_rect(data.GATE_WALL))
	elseif index == 3 then
		table.insert(self.walls, clone_rect(data.DYNAMIC_PASSAGE_WALL))
	end
	for _, item in ipairs(scene.interactables) do
		local target = {
			name = item.name,
			kind = item.kind,
			rect = clone_rect(item.rect),
			measure = item.measure,
			hint = item.hint
		}
		self.interactables[#self.interactables + 1] = target
	end
end

local function move_with_walls(self, from_x, from_y, target_x, target_y)
	return geometry.move(self.walls, self.player.size * 0.5, from_x, from_y, target_x, target_y)
end

local function update_player(self, dt)
	local old_x, old_y = self.player.x, self.player.y
	local speed = self.player.speed
	if self.input.sneak then
		speed = speed * 0.55
	end
	if self.first_person_view then
		local turn = (self.input.right and 1 or 0) - (self.input.left and 1 or 0)
		local fx, fy = self.player.facing_x, self.player.facing_y
		if turn ~= 0 then
			local heading = math.atan2(fy, fx)
			local half_turn = turn * self.player.turn_speed * dt * 0.5
			self.player.facing_x, self.player.facing_y = math.cos(heading + 2 * half_turn), math.sin(heading + 2 * half_turn)
			-- The average heading over a turn gives the chord of the actual
			-- walking arc, including its length, for either direction of travel.
			local scale = half_turn == 0 and 1 or math.sin(half_turn) / half_turn
			fx, fy = math.cos(heading + half_turn) * scale, math.sin(heading + half_turn) * scale
		end
		local forward = (self.input.up and 1 or 0) - (self.input.down and 1 or 0)
		if math.abs(forward) <= 0.001 then
			return
		end
		local tx = old_x + fx * forward * speed * dt
		local ty = old_y + fy * forward * speed * dt
		self.player.x, self.player.y = move_with_walls(self, old_x, old_y, tx, ty)
	else
		local dx = (self.input.right and 1 or 0) - (self.input.left and 1 or 0)
		local dy = (self.input.down and 1 or 0) - (self.input.up and 1 or 0)
		dx, dy = normalize(dx, dy)
		if dx == 0 and dy == 0 then
			return
		end
		self.player.facing_x, self.player.facing_y = dx, dy
		local tx = old_x + dx * speed * dt
		local ty = old_y + dy * speed * dt
		self.player.x, self.player.y = move_with_walls(self, old_x, old_y, tx, ty)
	end
end

local function play_sfx(self, name)
	if not self.muted then sound.play("/game#" .. name) end
end

local function update_slice_state(self)
	local wall, radius = data.DYNAMIC_PASSAGE_WALL, self.player.size * 0.5
	local open = self.slice.phase >= OPEN_PHASE and self.slice.phase < CLOSE_PHASE
	if open and not self.slice.passage_open then
		M.remove_wall(self, wall)
		self.slice.passage_open = true
		play_sfx(self, "slice")
	elseif not open and self.slice.passage_open and not geometry.overlaps_square(wall, self.player.x, self.player.y, radius) then
		table.insert(self.walls, clone_rect(wall))
		self.slice.passage_open = false
	end
	if not self.passed_slice and self.player.x >= wall.x + wall.w + radius then
		self.passed_slice = true
		self.measured_name = "临时通道"
		self.measured_text = "你等到切面扩大，穿过了临时通道。\n找找墙外有没有同样的缺角印。"
	end
end

local function active_finale_exit(self)
	if self.cutscene_orbis or not has_evidence(self, data.evidence.ANOMALY) then return end
	for _, item in ipairs(self.interactables) do
		if item.kind == "exit_final" then return item.rect end
	end
end

function M.advance(self, dt, start_finale)
	local anomaly = self.current_scene == 3
	if anomaly then update_slice_state(self) end
	local exit = anomaly and active_finale_exit(self)
	self.pulse = self.pulse + dt
	local input = self.input
	local moving = self.player_can_move and (input.left or input.right or input.up or input.down)
	if not moving and not anomaly then return end
	local remaining = dt
	repeat
		-- Keep curved collision paths short during a hitch. Split exactly at
		-- the gate's transitions so movement uses the wall active at that time.
		local step = moving and math.min(remaining, 1 / 60) or remaining
		local next_phase
		if anomaly then
			local phase = self.slice.phase
			local boundary = phase < OPEN_PHASE and OPEN_PHASE or (phase < CLOSE_PHASE and CLOSE_PHASE or 1)
			next_phase = phase + step * SLICE_RATE
			if next_phase >= boundary then
				step = (boundary - phase) / SLICE_RATE
				next_phase = boundary
			end
		end
		local x, y = self.player.x, self.player.y
		if moving and step > 0 then update_player(self, step) end
		if exit then
			local dx, dy = self.player.x - x, self.player.y - y
			local entry = geometry.ray_rect(x, y, dx, dy, exit, 1)
			if entry <= 1 then
				self.player.x, self.player.y = x + dx * entry, y + dy * entry
				start_finale(self)
				moving = false
				exit = nil
			end
		end
		if anomaly then
			self.slice.phase = next_phase % 1
			update_slice_state(self)
		end
		remaining = remaining - step
	until remaining <= 0
end

M.load_scene = load_scene
M.slice_radius = get_slice_radius
M.receipt_is_visible = receipt_is_visible
M.play_sfx = play_sfx
M.normalize = normalize
M.rect_equal = rect_equal
M.has_evidence = has_evidence

return M
