-- World and HUD rendering. The world model owns geometry and investigation state.
local data = require "main.game_data"
local draw_nodes = require "main.draw_nodes"
local geometry = require "main.geometry"
local line_geometry = require "main.line_geometry"
local camera = require "main.perspective"
local world = require "main.world"
local scene = require "main.scene_geometry"
local interaction = require "main.interaction"
local story = require "main.investigation"

local C, E = data.colors, data.evidence
local rect_center, rect_equal = line_geometry.center, world.rect_equal
local has_evidence, get_slice_radius = world.has_evidence, world.slice_radius
local receipt_is_visible, dialog_active = world.receipt_is_visible, story.dialog_active
local INACTIVE_CHIP = data.color(0.18, 0.17, 0.15, 0.58)
local CHIP_BG = data.color(0.08, 0.08, 0.08, 0.58)
local HEADER_BG = data.color(0.1, 0.1, 0.1, 0.92)
local HINT_BG = data.color(0.08, 0.08, 0.08, 0.72)
local SHELF = data.color(0.15, 0.13, 0.1, 0.28)
local HEADER_TEXT = data.hex("#f4ead9")
local HINT_TEXT = data.hex("#fff4dc")
local ESCORT = data.hex("#516b73")
local DIALOG_BG, DIALOG_TEXT = data.hex("#f4edde"), data.hex("#343434")
local shades = {}

local function color_alpha(c, a)
	return vmath.vector4(c.x, c.y, c.z, a)
end

local STRONG_CRACK = color_alpha(C.HYPER, 0.35)
local FAINT_CRACK = color_alpha(C.HYPER, 0.28)
local FOCUS_INK = {[C.ACCENT] = color_alpha(C.ACCENT, 0.38), [C.HYPER] = color_alpha(C.HYPER, 0.38)}
local FOCUS_LINE = {[C.ACCENT] = color_alpha(C.ACCENT, 0.24), [C.HYPER] = color_alpha(C.HYPER, 0.24)}

-- The rasterizer quantizes brightness to 97 values for each fixed base ink.
local function shaded_ink(base, shade)
	local palette = shades[base]
	if not palette then
		palette = {}
		shades[base] = palette
	end
	local color = palette[shade]
	if not color then
		color = color_alpha(base, 0.25 + 0.75 * shade)
		palette[shade] = color
	end
	return color
end

local function rect_grow(r, amount)
	return { x = r.x - amount, y = r.y - amount, w = r.w + amount * 2, h = r.h + amount * 2 }
end

local function draw_box(self, x, y, w, h, color, z)
	return draw_nodes.box(self.drawing, x + w * 0.5, data.HEIGHT - y - h * 0.5, z or 0, w, h, 0, color)
end

local function draw_line(self, x1, y1, x2, y2, color, thickness, z)
	local ax, ay = x1, data.HEIGHT - y1
	local bx, by = x2, data.HEIGHT - y2
	local dx, dy = bx - ax, by - ay
	local len = math.sqrt(dx * dx + dy * dy)
	if len <= 0.001 then
		return nil
	end
	return draw_nodes.box(self.drawing, ax + dx * 0.5, ay + dy * 0.5, z or 0, len, thickness or 1, math.atan2(dy, dx), color)
end

local function draw_rect_outline(self, r, color, thickness, z)
	thickness = thickness or 1
	draw_line(self, r.x, r.y, r.x + r.w, r.y, color, thickness, z)
	draw_line(self, r.x + r.w, r.y, r.x + r.w, r.y + r.h, color, thickness, z)
	draw_line(self, r.x + r.w, r.y + r.h, r.x, r.y + r.h, color, thickness, z)
	draw_line(self, r.x, r.y + r.h, r.x, r.y, color, thickness, z)
end

local function draw_rect(self, r, fill, outline, thickness, z)
	if fill then
		draw_box(self, r.x, r.y, r.w, r.h, fill, z)
	end
	if outline then
		draw_rect_outline(self, r, outline, thickness or 1, z)
	end
end

local function draw_pie(self, x, y, radius, color, sides, inner_radius, z)
	return draw_nodes.pie(self.drawing, x, data.HEIGHT - y, z or 0, radius, sides or 64, inner_radius or 0, color)
end

local function draw_circle(self, x, y, radius, color, sides, z)
	draw_pie(self, x, y, radius, color, sides or 64, 0, z)
end

local function draw_circle_outline(self, x, y, radius, color, thickness, sides, z)
	local inner = math.max(0, radius - (thickness or 2))
	draw_pie(self, x, y, radius, color, sides or 64, inner, z)
end

local function draw_polygon_edges(self, points, color)
	for i, a in ipairs(points) do
		local b = points[i % #points + 1]
		draw_line(self, a.x, a.y, b.x, b.y, color, 2)
	end
end

local function draw_text(self, x, y, text, size, color, z, width, height, pivot)
	local scale = (size or 16) / 32
	return draw_nodes.text(self.drawing, x, data.HEIGHT - y, z or 0, text or "", scale, color, pivot or gui.PIVOT_NW, width, height or 80)
end

local function receipt_color(self)
	if self.measured.receipt then return C.GOLD end
	return receipt_is_visible(self) and C.HYPER or C.MUTED
end

local function draw_terminal(self, r, title)
	draw_rect_outline(self, r, C.INK, 2)
	draw_line(self, r.x + 16, r.y + r.h - 16, r.x + r.w - 16, r.y + r.h - 16, C.ACCENT, 2)
	draw_text(self, r.x + 16, r.y + 12, title, 16, C.INK)
end

local function draw_door_threshold(self, item, shapes, label)
	local r = item.rect
	local points = shapes.targets[item].points
	local a, b = points[1], points[2]
	draw_line(self, a.x, a.y, b.x, b.y, C.ACCENT, 2)
	draw_circle(self, a.x, a.y, 2, C.ACCENT, 12)
	draw_circle(self, b.x, b.y, 2, C.ACCENT, 12)
	draw_text(self, r.x - 10, r.y - 26, label, 16, C.ACCENT)
end

local function draw_arrow_exit(self, item, offset_x, offset_y)
	local r = item.rect
	local x, y = r.x + offset_x, r.y + offset_y
	draw_line(self, x - 28, y, x + 28, y, C.ACCENT, 2)
	draw_line(self, x + 28, y, x + 12, y - 16, C.ACCENT, 2)
	draw_line(self, x + 28, y, x + 12, y + 16, C.ACCENT, 2)
end

local function draw_actor(self, shape, color, label)
	draw_polygon_edges(self, shape.points, color)
	local r = shape.actor.radius
	draw_text(self, shape.x - r - 12, shape.y + r + 8, label, 15, C.INK)
end

local function draw_trace(self, item, index, shape)
	local x, y = rect_center(item.rect)
	local color = index < 3 and C.WARNING or C.HYPER
	draw_polygon_edges(self, shape.points, color)
	draw_text(self, x - 5, y - 42, string.char(64 + index), 14, color)
end

local function draw_slice(self, shapes)
	local slice = (shapes or scene.get(self)).slice
	if not slice or slice.radius <= 0 then return end
	draw_circle_outline(self, slice.x, slice.y, slice.radius, C.HYPER, 2)
	if self.slice.passage_open then
		draw_text(self, 488, 492, data.labels.prop.boundary_open, 21, C.HYPER)
	else
		draw_text(self, 470, 492, data.labels.prop.watch_slice, 21, C.MUTED)
	end
end

local function draw_cell(self, shapes)
	local props, items = shapes.props, shapes.by_kind
	draw_rect_outline(self, props.bunk.rect, C.INK, 2)
	draw_text(self, props.bunk.rect.x + 20, props.bunk.rect.y + 13, data.labels.prop.bunk, 15, C.MUTED)
	draw_polygon_edges(self, props.missing_shape.points, C.TRIANGLE)
	local missing = props.missing_shape.rect
	draw_text(self, missing.x + 3, missing.y - 26, data.labels.prop.missing_shape, 15, C.TRIANGLE)
	draw_door_threshold(self, items.exit_anomaly, shapes, data.labels.door.anomaly)
	local trace_index = 0
	for _, item in ipairs(self.interactables) do
		if item.kind:find("trace_", 1, true) == 1 then
			trace_index = trace_index + 1
			draw_trace(self, item, trace_index, shapes.targets[item])
		end
	end
	draw_arrow_exit(self, items.exit_anomaly, 40, 52)
end

local function draw_walls(self)
	for _, wall in ipairs(self.walls) do
		local color = self.current_scene == 1 and rect_equal(wall, data.GATE_WALL) and C.WARNING or C.INK
		draw_rect_outline(self, wall, color, 2)
	end
end

local function draw_scene(self)
	local shapes = scene.get(self)
	local props, items = shapes.props, shapes.by_kind
	if self.current_scene == 0 then
		draw_text(self, 114, 156, data.labels.prop.branch, 18, C.MUTED)
		draw_terminal(self, items.desk.rect, "案件终端")
		draw_terminal(self, items.wall_sample.rect, "边界样本")
		local archive = props.archive.rect
		draw_rect_outline(self, archive, C.INK, 2)
		for y = archive.y + 40, archive.y + archive.h - 10, 44 do
			draw_line(self, archive.x + 15, y, archive.x + archive.w - 17, y, SHELF, 2)
		end
		draw_text(self, archive.x + 20, archive.y - 34, data.labels.prop.archive, 17, C.INK)
		draw_actor(self, props.archivist, C.CIVILIAN, data.labels.actor.archivist)
		draw_door_threshold(self, items.exit_office, shapes, data.labels.door.corridor)
		draw_arrow_exit(self, items.exit_office, 65, 60)
	elseif self.current_scene == 1 then
		draw_text(self, 82, 196, data.labels.prop.patrol_area, 16, C.MUTED)
		draw_polygon_edges(self, shapes.guard.points, C.TRIANGLE)
		draw_text(self, 458, 370, data.labels.actor.guard, 15, C.INK)
		draw_actor(self, props.escort, ESCORT, data.labels.actor.escort)
		draw_actor(self, props.recorder, C.CIVILIAN, data.labels.actor.recorder)
		draw_text(self, 810, 284, self.stage >= 2 and "许可已确认" or "身份门禁：未授权", 16, self.stage >= 2 and C.ACCENT or C.WARNING)
		draw_door_threshold(self, items.exit_prison, shapes, data.labels.door.cell)
		draw_arrow_exit(self, items.exit_prison, 65, 60)
	elseif self.current_scene == 2 then
		draw_nodes.group(self, draw_cell, shapes)
	elseif self.current_scene == 3 then
		draw_line(self, 625, 135, 590, 230, STRONG_CRACK, 2)
		draw_line(self, 625, 135, 660, 258, FAINT_CRACK, 2)
		draw_line(self, 625, 575, 570, 468, FAINT_CRACK, 2)
		draw_line(self, 625, 575, 680, 452, STRONG_CRACK, 2)
		draw_slice(self, shapes)
		local evidence_rect = items.hidden_evidence.rect
		local evidence_color = self.passed_slice and C.GOLD or C.MUTED
		draw_polygon_edges(self, shapes.targets[items.hidden_evidence].points, evidence_color)
		draw_rect_outline(self, evidence_rect, evidence_color, 2)
		for x = evidence_rect.x + 11, evidence_rect.x + 25, 7 do
			draw_line(self, x, evidence_rect.y + 14, x, evidence_rect.y + 23, evidence_color, 2)
		end
		draw_text(self, evidence_rect.x - 15, evidence_rect.y - 33, data.labels.prop.hidden_evidence, 17, C.INK)
		local receipt = items.receipt.rect
		local ink = receipt_color(self)
		draw_rect_outline(self, receipt, ink, 2)
		draw_text(self, receipt.x, receipt.y - 26, data.labels.prop.receipt, 17, C.INK)
		if self.measured.receipt or receipt_is_visible(self) then
			for offset = 13, 37, 12 do
				local y = receipt.y + offset
				draw_line(self, receipt.x + 16, y, receipt.x + receipt.w - 18, y, ink, 2)
			end
		end
		draw_door_threshold(self, items.exit_final, shapes, data.labels.door.final)
		draw_arrow_exit(self, items.exit_final, 65, 60)
	end
	if self.cutscene_orbis then
		draw_circle_outline(self, data.ORBIS.x, data.ORBIS.y, data.ORBIS.radius, C.ORBIS, 2)
		draw_text(self, 940, 252, data.labels.actor.orbis, 18, C.ORBIS)
	end
	draw_nodes.group(self, draw_walls, shapes)
end

local function draw_interaction_focus(self, item)
	if dialog_active(self) or self.show_title or not item then
		return
	end
	local item_color = item.kind == "slice" and C.HYPER or C.ACCENT
	local grow = 3 + 1.8 * math.sin(self.pulse * 5)
	local cx, cy = rect_center(item.rect)
	if item.kind == "slice" then
		draw_circle_outline(self, cx, cy, get_slice_radius(self) + grow, FOCUS_INK[item_color], 2)
	else
		draw_rect_outline(self, rect_grow(item.rect, grow), FOCUS_INK[item_color], 2)
	end
	draw_line(self, self.player.x, self.player.y, cx, cy, FOCUS_LINE[item_color], 1)
	draw_circle(self, cx, cy, 2, item_color, 12)
end

local function draw_player(self)
	local p = self.player
	local s = p.size
	local color = self.input.sneak and C.ACCENT or C.PLAYER
	draw_rect_outline(self, data.rect(p.x - s * 0.5, p.y - s * 0.5, s, s), color, 2)
	draw_circle(self, p.x, p.y, 2, color, 12)
	draw_line(self, p.x, p.y, p.x + p.facing_x * s * 0.72, p.y + p.facing_y * s * 0.72, color, 2)
	draw_text(self, p.x - 33, p.y + 24, data.labels.actor.player, 15, C.INK)
end

local function first_person_kind_color(self, kind)
	if kind == "wall" then
		return C.INK
	elseif kind == "guard" then
		return C.TRIANGLE
	elseif kind == "gate" then
		return self.stage >= 2 and C.ACCENT or C.WARNING
	elseif kind == "trace_a" or kind == "trace_b" or kind == "cell_wall_north" or kind == "missing_shape" then
		return C.WARNING
	elseif kind == "slice" or kind == "trace_c" then
		return C.HYPER
	elseif kind == "hidden_evidence" then
		return self.passed_slice and C.GOLD or C.MUTED
	elseif kind == "receipt" then
		return receipt_color(self)
	elseif kind == "desk" or kind == "wall_sample" or kind == "archivist" or kind == "escort" or kind == "recorder" or kind == "archive" or kind == "bunk" then
		return C.CIVILIAN
	elseif kind == "exit_office" or kind == "exit_prison" or kind == "exit_anomaly" or kind == "exit_final" then
		return C.ACCENT
	elseif kind == "orbis" then
		return C.ORBIS
	end
	return C.ACCENT
end

local function draw_first_person_view(self, view)
	for _, stroke in ipairs(view.strokes) do
		local color = shaded_ink(first_person_kind_color(self, stroke.kind), stroke.shade)
		draw_box(self, stroke.x1, camera.HORIZON - 1, stroke.x2 - stroke.x1, 2, color)
	end
	for _, point in ipairs(view.points) do
		draw_circle(self, point.x, camera.HORIZON, 4, first_person_kind_color(self, point.kind), 24)
	end

	local self_x, self_y = data.WIDTH * 0.5, camera.HORIZON + 112
	if self.player_mark_line then
		draw_line(self, self_x - 18, self_y, self_x + 18, self_y, C.PLAYER, 3)
	else
		draw_circle(self, self_x, self_y, 4, C.PLAYER, 24)
	end
end

local function draw_evidence_chip(self, x, y, label, active)
	local chip_color = active and C.GOLD or INACTIVE_CHIP
	draw_rect(self, data.rect(x, y, 88, 28), CHIP_BG, chip_color, 2)
	draw_circle(self, x + 15, y + 14, 5, chip_color, 18)
	draw_text(self, x + 28, y + 5, label, 15, HEADER_TEXT)
end

local function draw_evidence_tracker(self)
	local x = math.max(22, data.WIDTH - 304)
	draw_evidence_chip(self, x, 70, "墙体", has_evidence(self, E.CLOSED_ROOM))
	draw_evidence_chip(self, x + 94, 70, "痕迹", has_evidence(self, E.TRACES))
	draw_evidence_chip(self, x + 188, 70, "切面", has_evidence(self, E.ANOMALY))
end

local function draw_feedback_panel(self)
	local left, width = 28, 360
	local right = data.WIDTH - left - width
	local r = data.rect(self.panel_on_right and right or left, 414, width, 226)
	if self.first_person_view then
		r.x = left
	elseif geometry.contains(r, self.player.x, self.player.y, self.player.size * 0.5 + 24) then
		self.panel_on_right = not self.panel_on_right
		r.x = self.panel_on_right and right or left
	end
	draw_rect(self, r, C.PANEL, C.INK, 2)
	draw_text(self, r.x + 18, r.y + 12, self.measured_name, 22, C.INK)
	draw_text(self, r.x + r.w - 94, r.y + 17, "Enter 关闭", 15, C.MUTED)
	draw_text(self, r.x + 18, r.y + 48, self.measured_text, 18, C.MUTED, nil, r.w - 36, r.h - 60)
end

local function draw_dialog(self)
	local r = data.rect(170, 505, 940, 145)
	draw_rect(self, r, DIALOG_BG, C.INK, 2)
	draw_text(self, r.x + 24, r.y + 14, self.dialog.speaker, 22, C.INK)
	draw_text(self, r.x + 24, r.y + 55, story.dialog_line(self), 23, DIALOG_TEXT, nil, r.w - 48, 64)
	draw_text(self, r.x + 760, r.y + 98, data.labels.prop.continue, 17, C.MUTED)
end

local function draw_header(self, objective)
	draw_box(self, 0, 0, data.WIDTH, 104, HEADER_BG)
	draw_text(self, 22, 16, self.first_person_view and data.labels.first_person_controls or data.labels.third_person_controls, 19, HEADER_TEXT)
	draw_text(self, 22, 70, data.labels.scene[self.current_scene], 20, C.GOLD)
	draw_text(self, 270, 70, objective, 18, HEADER_TEXT)
	draw_evidence_tracker(self)
end

local function draw_ui(self)
	-- The four bits encode the controls label and the three evidence lamps.
	local flags = (self.first_person_view and 1 or 0) + (has_evidence(self, E.CLOSED_ROOM) and 2 or 0)
		+ (has_evidence(self, E.TRACES) and 4 or 0) + (has_evidence(self, E.ANOMALY) and 8 or 0)
	draw_nodes.group(self, draw_header, story.objective(self), self.current_scene, flags)
	if self.interaction_hint ~= "" and not dialog_active(self) then
		draw_box(self, 280, 655, 900, 44, HINT_BG)
		draw_text(self, 296, 665, self.interaction_hint, 17, HINT_TEXT)
	end
	if self.measured_text ~= "" and not dialog_active(self) then
		draw_feedback_panel(self)
	end
	if dialog_active(self) then
		draw_dialog(self)
	end
end

local function window_active(self)
	return self.focused and not self.iconified
end

local pause_options = {"继续调查", "重新开始", "声音", "第一人称标记", "退出游戏"}

local function draw_title_line(self, y, text, size, color)
	draw_text(self, data.WIDTH * 0.5, y, text, size, color, nil, nil, nil, gui.PIVOT_N)
end

local function draw_frame(self)
	local view = self.first_person_view and scene.image(self)
	local nearby
	if not self.show_title then
		nearby = interaction.nearest(self, view)
		story.update_hint(self, nearby)
	end
	draw_nodes.begin_frame(self.drawing)
	draw_box(self, 0, 0, data.WIDTH, data.HEIGHT, C.WORLD_BG)
	if self.first_person_view then
		local style = (self.player_mark_line and 1 or 0) + (self.passed_slice and 2 or 0)
			+ (self.measured.receipt and 4 or 0) + (self.current_scene == 3 and receipt_is_visible(self) and 8 or 0)
		draw_nodes.group(self, draw_first_person_view, view, view.revision, style)
	else
		draw_scene(self)
		draw_interaction_focus(self, nearby)
		draw_player(self)
	end
	if self.show_title then
		draw_rect(self, data.rect(0, 0, data.WIDTH, data.HEIGHT), data.color(0, 0, 0, 0.75 * self.title_alpha))
		local ink = data.color(0.95, 0.9, 0.82, self.title_alpha)
		draw_title_line(self, 250, data.labels.title, 58, ink)
		draw_title_line(self, 352, data.labels.subtitle, 22, ink)
		draw_title_line(self, 428, "E 再玩一次 · Esc 菜单", 20, color_alpha(C.GOLD, self.title_alpha))
	else
		draw_ui(self)
	end
	if self.paused or self.deduction_open then
		draw_rect(self, data.rect(0, 0, data.WIDTH, data.HEIGHT), data.color(0, 0, 0, 0.75))
		draw_rect(self, data.rect(300, 180, 680, 370), C.PANEL, C.INK, 2)
		if self.paused then
			draw_text(self, 340, 210, "暂停", 30, C.INK)
			if self.confirm_action then
				draw_text(self, 340, 285, self.confirm_action == "restart" and "重新开始？当前调查进度将清空。" or "退出游戏？当前调查进度不会保存。", 22, C.INK)
				draw_text(self, 340, 430, "E / Enter 确认 · Esc 返回", 20, C.MUTED)
			else
				for i, label in ipairs(pause_options) do
					if i == 3 then label = label .. (self.muted and "：关" or "：开")
					elseif i == 4 then label = label .. (self.player_mark_line and "：短线" or "：圆点") end
					draw_text(self, 350, 265 + (i - 1) * 42, (i == self.menu_choice and "> " or "  ") .. label, 24, i == self.menu_choice and C.ACCENT or C.INK)
				end
				draw_text(self, 340, 490, "W/S 或 ↑/↓ 选择 · E 确认 · Esc 继续", 18, C.MUTED)
			end
		else
			draw_text(self, 340, 207, "封闭囚室消失案", 28, C.INK)
			draw_text(self, 340, 252, data.case.evidence_summary, 18, C.MUTED)
			draw_text(self, 340, 339, self.deduction_feedback or data.case.question, 18, self.deduction_feedback and C.TRIANGLE or C.INK, nil, 600, 46)
			for i, choice in ipairs(data.case.choices) do
				local selected = i == self.deduction_choice
				draw_text(self, 350, 391 + (i - 1) * 36, (selected and "> " or "  ") .. choice.label, 21, selected and C.ACCENT or C.INK)
			end
			draw_text(self, 340, 507, "W/S 选择 · E 确认 · Esc 返回调查", 18, C.MUTED)
		end
	end
	if not window_active(self) then
		draw_rect(self, data.rect(458, 110, 364, 44), C.PANEL, C.INK, 2)
		draw_text(self, 550, 118, "切回游戏即可继续", 21, C.INK)
	end
	draw_nodes.finish_frame(self.drawing)
end

return {
	frame = draw_frame,
	draw_scene = draw_scene,
	draw_player = draw_player,
	draw_focus = draw_interaction_focus,
	draw_slice = draw_slice,
	draw_first_person = draw_first_person_view,
	pause_options = pause_options,
	window_active = window_active
}
