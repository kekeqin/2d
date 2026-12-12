-- Investigation rules and dialogue state. Drawing and key bindings live outside this module.
local data = require "main.game_data"
local world = require "main.world"
local interaction = require "main.interaction"
local E = data.evidence
local has_evidence, load_scene = world.has_evidence, world.load_scene
local play_sfx, receipt_is_visible = world.play_sfx, world.receipt_is_visible

local function collect_evidence(self, id)
	self.evidence[id] = true
end

local function has_cell_evidence(self)
	return has_evidence(self, E.CLOSED_ROOM) and has_evidence(self, E.TRACES)
end

local function show_feedback(self, pair)
	self.measured_name = pair[1]
	self.measured_text = pair[2]
end

local function existing_record(self, kind)
	if kind == "desk" and self.stage >= 1 then
		return data.feedback.TASK_ACCEPTED, "E 查看调查任务"
	elseif kind == "guard" and self.stage >= 2 then
		return data.feedback.GATE_PASSED, "E 查看通行许可"
	elseif kind == "cell_wall_north" and has_evidence(self, E.CLOSED_ROOM) then
		return data.feedback.CLOSED_ROOM_EVIDENCE, "E 查看记录"
	elseif self.traces[kind] then
		return self.traces[kind], "E 查看记录"
	elseif kind == "hidden_evidence" and has_evidence(self, E.MARK) then
		return data.feedback.HIDDEN_EVIDENCE, "E 查看记录"
	elseif kind == "receipt" and has_evidence(self, E.ANOMALY) then
		return data.feedback.RECEIPT_RECORDED, "E 查看回执"
	end
end

local function start_dialog(self, speaker, lines)
	self.measured_name = ""
	self.measured_text = ""
	self.dialog.speaker = speaker or ""
	self.dialog.lines = lines or {}
	self.dialog.index = 1
	self.player_can_move = false
	self.input = {}
end

local function start_dialog_by_id(self, dialog_id)
	start_dialog(self, data.dialog.speakers[dialog_id], data.dialog.lines[dialog_id])
end

local function dialog_active(self)
	return #self.dialog.lines > 0
end

local function current_dialog_line(self)
	return self.dialog.lines[self.dialog.index] or ""
end

local function advance_dialog(self)
	self.dialog.index = self.dialog.index + 1
	if self.dialog.index <= #self.dialog.lines then
		return
	end
	self.dialog.speaker = ""
	self.dialog.lines = {}
	self.dialog.index = 1
	self.input = {}
	if self.cutscene_orbis and self.finale_step == 1 then
		self.finale_step = 2
		start_dialog_by_id(self, "sphere")
	elseif self.cutscene_orbis and self.finale_step == 2 then
		self.finale_step = 3
		self.show_title = true
		self.player_can_move = false
	elseif not self.show_title then
		if self.guard_pending then
			self.guard_pending = false
			self.stage = math.max(self.stage, 2)
			world.remove_wall(self, data.GATE_WALL)
			play_sfx(self, "door")
			show_feedback(self, data.feedback.GATE_PASSED)
		end
		self.player_can_move = true
	end
end

local function start_finale(self)
	if self.cutscene_orbis then
		return
	end
	self.cutscene_orbis = true
	self.finale_step = 1
	self.player_can_move = false
	if self.first_person_view then
		self.player.facing_x, self.player.facing_y = world.normalize(data.ORBIS.x - self.player.x, data.ORBIS.y - self.player.y)
	end
	play_sfx(self, "warning")
	start_dialog_by_id(self, "orbis")
end

local function handle_office_interaction(self, kind)
	if kind == "desk" then
		self.stage = 1
		start_dialog_by_id(self, "dispatcher")
	elseif kind == "wall_sample" then
		start_dialog_by_id(self, "wall_sample")
	elseif kind == "exit_office" then
		if self.stage < 1 then
			show_feedback(self, data.feedback.TASK_MISSING)
		else
			play_sfx(self, "door")
			load_scene(self, 1)
		end
	end
end

local function handle_corridor_interaction(self, kind)
	if kind == "guard" then
		self.guard_pending = true
		start_dialog_by_id(self, "guard")
	elseif kind == "gate" then
		if self.stage < 2 then
			show_feedback(self, data.feedback.GATE_DENIED)
		else
			show_feedback(self, data.feedback.GATE_PASSED)
		end
	elseif kind == "exit_prison" then
		if self.stage < 2 then
			show_feedback(self, data.feedback.PRISON_BLOCKED)
		else
			play_sfx(self, "door")
			load_scene(self, 2)
		end
	end
end

local function handle_cell_interaction(self, item)
	local kind = item.kind
	if (kind == "cell_wall_north" or kind:match("^trace_")) and not self.measured[kind] then
		show_feedback(self, {"尚未测量", "先按 Q 检查结构，再按 E 记录发现。"})
		return
	end
	if kind == "cell_wall_north" then
		collect_evidence(self, E.CLOSED_ROOM)
		self.stage = math.max(self.stage, 3)
		play_sfx(self, "evidence")
		show_feedback(self, data.feedback.CLOSED_ROOM_EVIDENCE)
	elseif kind:match("^trace_") then
		self.traces[kind] = { item.name, item.measure }
		if self.traces.trace_a and self.traces.trace_b and self.traces.trace_c then
			collect_evidence(self, E.TRACES)
			self.stage = math.max(self.stage, 4)
			play_sfx(self, "evidence")
			show_feedback(self, data.feedback.TRACES_COMPLETE)
		else
			show_feedback(self, { item.name .. " · 已记录", item.measure })
		end
	elseif kind == "exit_anomaly" then
		if not has_cell_evidence(self) then
			local missing = {}
			for _, item in ipairs(self.interactables) do
				if (item.kind == "cell_wall_north" or item.kind:match("^trace_")) and not existing_record(self, item.kind) then
					local action = self.measured[item.kind] and "E 记录" or "Q 测量 / E 记录"
					missing[#missing + 1] = item.name .. " · " .. action
				end
			end
			show_feedback(self, {"证据不足", table.concat(missing, "\n")})
		else
			play_sfx(self, "door")
			self.deduction_open = true
			self.deduction_choice = 1
			self.deduction_feedback = nil
			self.input = {}
		end
	end
end

local function handle_anomaly_interaction(self, kind)
	if kind == "slice" then
		show_feedback(self, data.feedback.SLICE_PASSAGE)
	elseif kind == "hidden_evidence" then
		if not self.passed_slice then
			show_feedback(self, data.feedback.HIDDEN_EVIDENCE_BLOCKED)
		else
			collect_evidence(self, E.MARK)
			play_sfx(self, "evidence")
			show_feedback(self, data.feedback.HIDDEN_EVIDENCE)
		end
	elseif kind == "receipt" then
		if not has_evidence(self, E.MARK) then
			show_feedback(self, data.feedback.RECEIPT_NEEDS_MARK)
		elseif not self.measured.receipt then
			show_feedback(self, receipt_is_visible(self) and data.feedback.RECEIPT_READY or data.feedback.RECEIPT_WAIT)
		else
			collect_evidence(self, E.ANOMALY)
			self.stage = math.max(self.stage, 5)
			play_sfx(self, "evidence")
			show_feedback(self, data.feedback.RECEIPT_RECORDED)
		end
	elseif kind == "exit_final" then
		if has_evidence(self, E.ANOMALY) then
			start_finale(self)
		elseif has_evidence(self, E.MARK) then
			show_feedback(self, data.feedback.RECEIPT_REQUIRED)
		else
			show_feedback(self, data.feedback.FINAL_INCOMPLETE)
		end
	end
end

local function handle_measure(self)
	play_sfx(self, "measure")
	local item = interaction.nearest(self)
	if not item then
		self.measured_name = "测量结果"
		self.measured_text = data.labels.no_measure
		return
	end
	if item.kind == "receipt" then
		if not has_evidence(self, E.MARK) then
			show_feedback(self, data.feedback.RECEIPT_NEEDS_MARK)
			return
		elseif not self.measured.receipt and not receipt_is_visible(self) then
			show_feedback(self, data.feedback.RECEIPT_WAIT)
			return
		end
	end
	local unlocks_record = not self.measured[item.kind]
		and (item.kind == "receipt" or item.kind == "cell_wall_north" or item.kind:match("^trace_"))
	self.measured[item.kind] = true
	self.measured_name = item.name
	self.measured_text = item.measure
	if item.kind == "gate" and self.stage >= 2 then
		self.measured_text = data.feedback.GATE_PASSED[2]
	elseif item.kind == "guard" and self.stage >= 2 then
		self.measured_text = "边数: 3\n权限: 巡逻区\n状态: 已确认你的测量许可。"
	elseif item.kind == "hidden_evidence" and has_evidence(self, E.MARK) then
		self.measured_text = data.feedback.HIDDEN_EVIDENCE[2]
	elseif item.kind == "receipt" and has_evidence(self, E.ANOMALY) then
		self.measured_text = data.feedback.RECEIPT_RECORDED[2]
	elseif item.kind == "slice" then
		self.measured_text = item.measure .. "\n" .. data.feedback.SLICE_PASSAGE[2]
	end
	return unlocks_record
end

local function handle_interact(self)
	play_sfx(self, "interact")
	local item = interaction.nearest(self)
	if not item then
		self.measured_name = "互动"
		self.measured_text = data.labels.no_interact
		return
	end
	local record = existing_record(self, item.kind)
	if record then
		show_feedback(self, record)
	elseif self.current_scene == 0 then
		handle_office_interaction(self, item.kind)
	elseif self.current_scene == 1 then
		handle_corridor_interaction(self, item.kind)
	elseif self.current_scene == 2 then
		handle_cell_interaction(self, item)
	elseif self.current_scene == 3 then
		handle_anomaly_interaction(self, item.kind)
	end
end

local function update_interaction_hint(self, nearby)
	self.interaction_hint = ""
	if nearby then
		local _, review = existing_record(self, nearby.kind)
		local hint = review or nearby.hint
		if nearby.kind == "slice" then
			hint = self.slice.passage_open and "通道已开放 · Q 测量切面" or "等待边界断开 · Q 测量切面"
		elseif nearby.kind == "receipt" and not review then
			if not has_evidence(self, E.MARK) then
				hint = "先记录墙外刻痕"
			elseif not self.measured.receipt then
				hint = receipt_is_visible(self) and "已显字 · Q 测量" or "等待台面亮起"
			end
		elseif nearby.kind == "exit_anomaly" then
			hint = has_cell_evidence(self) and "E 调查推断" or "E 查看所需证据"
		elseif nearby.kind == "exit_final" and not has_evidence(self, E.ANOMALY) then
			hint = "E 查看所需证据"
		elseif not review and (nearby.kind == "cell_wall_north" or nearby.kind:match("^trace_")) and not self.measured[nearby.kind] then
			hint = "Q 测量结构"
		end
		self.interaction_hint = nearby.name .. " · " .. hint
	end
end

local function get_objective(self)
	if self.current_scene == 0 then
		return self.stage == 0 and "目标: 接取调查任务" or "目标: 前往监牢走廊"
	elseif self.current_scene == 1 then
		return self.stage < 2 and "目标: 找守卫确认许可" or "目标: 进入封闭囚室"
	elseif self.current_scene == 2 then
		if not has_evidence(self, E.CLOSED_ROOM) then return "目标: 测量并记录北侧墙体" end
		if not has_evidence(self, E.TRACES) then return "目标: 调查三处痕迹" end
		return "目标: 到囚室出口完成推断"
	end
	if self.current_scene == 3 then
		if not self.passed_slice then
			if self.slice.passage_open then return "目标: 通道已开放，穿过墙体" end
			return "目标: 等切面扩大，通道开放时通过"
		elseif not has_evidence(self, E.MARK) then
			return "目标: 记录墙外刻痕"
		elseif not has_evidence(self, E.ANOMALY) then
			return self.measured.receipt and "目标: 按 E 记录回执" or "目标: 去北侧回执台，在显字时按 Q"
		end
		if self.cutscene_orbis then return "" end
		return "目标: 前往现场出口"
	end
	return ""
end

local function reset_game(self)
	self.paused = false
	self.menu_choice = 1
	self.confirm_action = nil
	self.deduction_open = false
	self.deduction_choice = 1
	self.deduction_feedback = nil
	self.guard_pending = false
	self.measured = {}
	self.traces = {}
	self.player = {
		x = 170,
		y = 350,
		size = 42,
		speed = 185,
		facing_x = 1,
		facing_y = 0,
		turn_speed = 2.7
	}
	self.stage = 0
	self.current_scene = 0
	self.evidence = {
		[E.CLOSED_ROOM] = false,
		[E.TRACES] = false,
		[E.MARK] = false,
		[E.ANOMALY] = false
	}
	self.cutscene_orbis = false
	self.finale_step = 0
	self.passed_slice = false
	self.player_can_move = true
	self.measured_name = ""
	self.measured_text = ""
	self.interaction_hint = ""
	self.show_title = false
	self.title_alpha = 0
	self.pulse = 0
	self.first_person_view = false
	self.slice = {
		phase = 0,
		passage_open = false
	}
	self.dialog = {
		speaker = "",
		lines = {},
		index = 1
	}
	load_scene(self, 0)
end

return {
	reset = reset_game,
	measure = handle_measure,
	interact = handle_interact,
	dialog_active = dialog_active,
	dialog_line = current_dialog_line,
	advance_dialog = advance_dialog,
	start_finale = start_finale,
	update_hint = update_interaction_hint,
	objective = get_objective
}
