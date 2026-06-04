extends Node2D

const WORLD_BG := Color("#eee8dc")
const INK := Color("#232323")
const MUTED := Color("#5f6770")
const PANEL := Color("#f7f1e6")
const ACCENT := Color("#2f7f8f")
const WARNING := Color("#b6782f")
const HYPER := Color("#8d4ff2")
const GOLD := Color("#d3a13b")
const PLAYER := Color("#2f4858")
const TRIANGLE := Color("#9a5d36")
const ORBIS := Color("#414b5f")
const FLOOR := Color("#e8dcc8")
const FLOOR_LINE := Color(0.18, 0.16, 0.13, 0.08)
const SHADOW := Color(0.05, 0.04, 0.03, 0.16)
const CIVILIAN := Color("#677f6a")
const GRID_STEP := 40
const INTERACTION_RANGE := 75.0
const DYNAMIC_PASSAGE_WALL := Rect2(610, 300, 28, 120)

var player_pos := Vector2(170, 350)
var player_size := 42.0
var player_speed := 185.0
var player_can_move := true
var player_facing := Vector2.RIGHT
var player_step := 0.0

var stage := 0
var current_scene := 0
var measured_name := ""
var measured_text := ""
var interaction_hint := ""
var dialog_lines: Array[String] = []
var dialog_speaker := ""
var dialog_index := 0
var show_title := false
var title_alpha := 0.0
var evidence_closed_room := false
var evidence_traces := false
var evidence_anomaly := false
var cutscene_orbis := false
var finale_step := 0
var slice_phase := 0.0
var was_passage_open := false
var passage_open := false
var passed_slice := false
var pulse := 0.0
var ui_font: SystemFont
var sfx_player: AudioStreamPlayer
var sfx := {}

var walls: Array[Rect2] = []
var interactables: Array[Dictionary] = []

func _ready() -> void:
	ui_font = SystemFont.new()
	ui_font.font_names = PackedStringArray(["Microsoft YaHei", "SimHei", "Arial"])
	setup_audio()
	ensure_input_actions()
	set_process(true)
	load_scene(0)


func setup_audio() -> void:
	sfx_player = AudioStreamPlayer.new()
	add_child(sfx_player)
	sfx["measure"] = make_tone(520.0, 0.08, 0.16)
	sfx["interact"] = make_tone(360.0, 0.06, 0.13)
	sfx["door"] = make_tone(220.0, 0.14, 0.14)
	sfx["slice"] = make_tone(760.0, 0.18, 0.12)
	sfx["evidence"] = make_tone(620.0, 0.12, 0.15)
	sfx["warning"] = make_tone(150.0, 0.2, 0.18)


func make_tone(freq: float, duration: float, volume: float) -> AudioStreamWAV:
	var sample_rate := 22050
	var sample_count := int(sample_rate * duration)
	var data := PackedByteArray()
	data.resize(sample_count * 2)
	for i in range(sample_count):
		var envelope := 1.0 - float(i) / float(sample_count)
		var raw := sin(TAU * freq * float(i) / float(sample_rate)) * envelope * volume
		var sample := int(clamp(raw, -1.0, 1.0) * 32767.0)
		if sample < 0:
			sample += 65536
		data[i * 2] = sample & 0xff
		data[i * 2 + 1] = (sample >> 8) & 0xff
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = sample_rate
	stream.stereo = false
	stream.data = data
	return stream


func play_sfx(name: String) -> void:
	if not sfx.has(name):
		return
	sfx_player.stop()
	sfx_player.stream = sfx[name]
	sfx_player.play()


func ensure_input_actions() -> void:
	add_key_action("move_up", [KEY_W, KEY_UP])
	add_key_action("move_down", [KEY_S, KEY_DOWN])
	add_key_action("move_left", [KEY_A, KEY_LEFT])
	add_key_action("move_right", [KEY_D, KEY_RIGHT])
	add_key_action("interact", [KEY_E])
	add_key_action("measure", [KEY_Q])
	add_key_action("sneak", [KEY_SHIFT])
	add_key_action("menu", [KEY_ESCAPE])


func add_key_action(action_name: String, keys: Array) -> void:
	if not InputMap.has_action(action_name):
		InputMap.add_action(action_name)
	for key in keys:
		var exists := false
		for event in InputMap.action_get_events(action_name):
			if event is InputEventKey and event.keycode == key:
				exists = true
				break
		if not exists:
			var input_event := InputEventKey.new()
			input_event.keycode = key
			InputMap.action_add_event(action_name, input_event)


func _process(delta: float) -> void:
	pulse += delta
	slice_phase = fmod(slice_phase + delta * 0.18, 1.0)
	update_slice_state()
	if player_can_move and dialog_lines.is_empty() and not show_title:
		update_player(delta)
	update_scene_progress()
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("interact"):
		if not dialog_lines.is_empty():
			advance_dialog()
		elif show_title:
			pass
		else:
			handle_interact()
	elif event.is_action_pressed("measure") and dialog_lines.is_empty() and not show_title:
		handle_measure()
	elif event.is_action_pressed("menu"):
		measured_text = "菜单暂未开放\n当前 Demo 聚焦调查流程。"
		measured_name = "系统"


func update_player(delta: float) -> void:
	var dir := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if dir == Vector2.ZERO:
		return
	player_facing = dir.normalized()
	var speed := player_speed
	if Input.is_action_pressed("sneak"):
		speed *= 0.55
	var from := player_pos
	var target := from + dir * speed * delta
	player_pos = move_with_walls(from, target)
	player_step += player_pos.distance_to(from) * 0.12


func move_with_walls(from: Vector2, target: Vector2) -> Vector2:
	var radius := player_size * 0.5
	var next := target
	for wall in walls:
		var expanded := wall.grow(radius)
		if expanded.has_point(next):
			var x_only := Vector2(target.x, from.y)
			var y_only := Vector2(from.x, target.y)
			if not expanded.has_point(x_only):
				next = x_only
			elif not expanded.has_point(y_only):
				next = y_only
			else:
				next = from
	return next


func load_scene(index: int) -> void:
	current_scene = index
	walls.clear()
	interactables.clear()
	measured_name = ""
	measured_text = ""
	interaction_hint = ""
	passage_open = false
	was_passage_open = false
	passed_slice = false
	match index:
		0:
			player_pos = Vector2(155, 355)
			walls = [
				Rect2(70, 115, 1010, 22), Rect2(70, 575, 1010, 22),
				Rect2(70, 115, 22, 482), Rect2(1058, 115, 22, 482),
				Rect2(735, 125, 18, 330)
			]
			add_target("测量台", "desk", Rect2(150, 260, 170, 95), "边数: 4\n角度: 90 / 90 / 90 / 90\n闭合性: 完整\n备注: 测量工具已校准。", "E 接取封闭囚室调查任务")
			add_target("边界样本", "wall_sample", Rect2(420, 235, 180, 80), "边长: 标准\n闭合性: 完整\n异常波动: 无\n用途: 教学用墙体样本。", "E 查看样本")
			add_target("前往监牢走廊", "exit_office", Rect2(965, 300, 80, 120), "权限等级: 普通通行\n目标区域: 监牢走廊", "E 前往监牢走廊")
		1:
			player_pos = Vector2(120, 350)
			walls = [
				Rect2(50, 165, 1110, 22), Rect2(50, 520, 1110, 22),
				Rect2(50, 165, 22, 377), Rect2(1138, 165, 22, 377),
				Rect2(445, 165, 20, 210), Rect2(445, 430, 20, 112),
				Rect2(780, 165, 20, 145), Rect2(780, 365, 20, 177)
			]
			add_target("三角形守卫", "guard", Rect2(470, 260, 85, 95), "边数: 3\n权限: 巡逻区\n状态: 固定巡逻\n备注: 会检查进入囚室的测量许可。", "E 出示测量许可")
			add_target("身份门禁", "gate", Rect2(760, 310, 70, 55), "门禁要求: 测量员许可\n玩家身份: 正方形测量员\n状态: 等待守卫确认", "E 检查门禁")
			add_target("进入封闭囚室", "exit_prison", Rect2(1035, 300, 90, 130), "目标区域: 封闭囚室\n案件: 三角形囚犯消失", "E 进入封闭囚室")
		2:
			player_pos = Vector2(390, 360)
			walls = [
				Rect2(70, 110, 1045, 22), Rect2(70, 590, 1045, 22),
				Rect2(70, 110, 22, 502), Rect2(1093, 110, 22, 502),
				Rect2(310, 210, 520, 22), Rect2(310, 470, 520, 22),
				Rect2(310, 210, 22, 282), Rect2(808, 210, 22, 282)
			]
			add_target("北侧墙体", "cell_wall_north", Rect2(330, 205, 470, 35), "闭合性: 完整\n二维出口: 未检测到\n异常波动: 低", "E 记录墙体闭合证据")
			add_target("角度痕迹 A", "trace_a", Rect2(430, 345, 55, 55), "形状: 三角形压痕\n角度: 60 / 60 / 60\n时间顺序: 1", "E 记录痕迹")
			add_target("角度痕迹 B", "trace_b", Rect2(540, 370, 55, 55), "形状: 三角形压痕\n角度: 60 / 60 / 60\n时间顺序: 2", "E 记录痕迹")
			add_target("中断痕迹", "trace_c", Rect2(655, 330, 65, 65), "形状: 三角形压痕\n状态: 突然中断\n异常波动: 检测到上方干涉", "E 记录异常痕迹")
			add_target("前往异象房间", "exit_anomaly", Rect2(735, 325, 72, 105), "目标区域: 异象现场\n需要证据: 墙体闭合 + 角度中断", "E 前往异象房间")
		3:
			player_pos = Vector2(140, 350)
			walls = [
				Rect2(70, 115, 1040, 22), Rect2(70, 575, 1040, 22),
				Rect2(70, 115, 22, 482), Rect2(1088, 115, 22, 482),
				Rect2(610, 115, 28, 185), Rect2(610, 420, 28, 177)
			]
			add_target("高维切面", "slice", Rect2(500, 260, 260, 200), "边数: 无法稳定识别\n角度: 持续漂移\n闭合性: 周期性断续\n异常波动: 检测到上方干涉", "等待切面扩大到最大，穿过临时通道")
			add_target("隐藏证据", "hidden_evidence", Rect2(850, 315, 90, 90), "证据类型: 异常切面记录\n状态: 可收集\n用途: 证明囚室并非二维逃脱", "E 收集异常切面证据")
			add_target("现场出口", "exit_final", Rect2(1000, 300, 90, 130), "状态: 等待审判官抵达\n完成条件: 收集异常证据", "E 等待审判官")


func add_target(name: String, kind: String, rect: Rect2, measure: String, hint: String) -> void:
	interactables.append({
		"name": name,
		"kind": kind,
		"rect": rect,
		"measure": measure,
		"hint": hint
	})


func update_slice_state() -> void:
	if current_scene != 3:
		passage_open = false
		was_passage_open = false
		return
	var radius := get_slice_radius()
	was_passage_open = passage_open
	passage_open = radius > 82.0
	if passage_open and not was_passage_open:
		play_sfx("slice")
	var wall_index := walls.find(DYNAMIC_PASSAGE_WALL)
	if passage_open:
		if wall_index != -1:
			walls.remove_at(wall_index)
	elif wall_index == -1:
		walls.append(DYNAMIC_PASSAGE_WALL)
	if not passed_slice and player_pos.x > 650:
		passed_slice = true
		measured_name = "临时通道"
		measured_text = "你穿过了二维墙体短暂断开的边界。\n记录: 墙并不是尽头。"


func get_slice_radius() -> float:
	var t := slice_phase
	if t < 0.15:
		return lerpf(3.0, 28.0, t / 0.15)
	if t < 0.5:
		return lerpf(28.0, 96.0, (t - 0.15) / 0.35)
	if t < 0.85:
		return lerpf(96.0, 8.0, (t - 0.5) / 0.35)
	return 0.0


func update_scene_progress() -> void:
	var nearby := get_nearest_interactable()
	interaction_hint = ""
	if not nearby.is_empty():
		interaction_hint = nearby["hint"]
	if current_scene == 3 and evidence_anomaly and not cutscene_orbis and player_pos.x > 990:
		start_finale()


func get_nearest_interactable() -> Dictionary:
	var best := {}
	var best_dist := INF
	var best_center_dist := INF
	for item in interactables:
		var rect: Rect2 = item["rect"]
		var center := rect.get_center()
		var dist := distance_to_rect(player_pos, rect)
		var center_dist := player_pos.distance_to(center)
		var closer_to_edge := dist < best_dist
		var tied_but_closer_to_center := is_equal_approx(dist, best_dist) and center_dist < best_center_dist
		if dist <= INTERACTION_RANGE and (closer_to_edge or tied_but_closer_to_center):
			best = item
			best_dist = dist
			best_center_dist = center_dist
	return best


func distance_to_rect(point: Vector2, rect: Rect2) -> float:
	var closest := Vector2(
		clampf(point.x, rect.position.x, rect.position.x + rect.size.x),
		clampf(point.y, rect.position.y, rect.position.y + rect.size.y)
	)
	return point.distance_to(closest)


func handle_measure() -> void:
	play_sfx("measure")
	var item := get_nearest_interactable()
	if item.is_empty():
		measured_name = "测量结果"
		measured_text = "附近没有可测量目标。\n靠近墙体、NPC、门禁或异常切面后按 Q。"
		return
	measured_name = item["name"]
	measured_text = item["measure"]


func handle_interact() -> void:
	play_sfx("interact")
	var item := get_nearest_interactable()
	if item.is_empty():
		measured_name = "互动"
		measured_text = "附近没有可互动目标。"
		return
	match String(item["kind"]):
		"desk":
			stage = max(stage, 1)
			start_dialog("测量局调度员", [
				"方格 47，监牢报告了一起不可能案件。",
				"一名三角形囚犯从完全封闭的囚室中消失。",
				"带上测量工具。先确认墙体是否真的闭合。"
			])
		"wall_sample":
			start_dialog("系统", ["测量工具会读取边数、角度、闭合性和异常波动。", "靠近目标按 Q，即可打开几何分析面板。"])
		"exit_office":
			if stage < 1:
				measured_name = "任务缺失"
				measured_text = "先在测量台接取调查任务。"
			else:
				play_sfx("door")
				load_scene(1)
		"guard":
			stage = max(stage, 2)
			start_dialog("三角形守卫", [
				"测量员？圆审判官要求所有记录都要上交。",
				"囚室没有门被打开，墙也没有破损。",
				"如果你发现不符合平面几何的东西，最好别声张。"
			])
		"gate":
			if stage < 2:
				measured_name = "门禁拒绝"
				measured_text = "守卫尚未确认你的测量许可。"
			else:
				measured_name = "门禁通过"
				measured_text = "身份: 正方形测量员\n权限: 临时调查许可\n通行状态: 已开放"
				play_sfx("door")
		"exit_prison":
			if stage < 2:
				measured_name = "无法进入"
				measured_text = "需要先与守卫完成身份检查。"
			else:
				play_sfx("door")
				load_scene(2)
		"cell_wall_north":
			evidence_closed_room = true
			stage = max(stage, 3)
			play_sfx("evidence")
			measured_name = "证据记录"
			measured_text = "已记录: 囚室墙体二维闭合。\n结论: 没有常规出口。"
		"trace_a", "trace_b":
			measured_name = "角度痕迹"
			measured_text = "已记录一处三角形移动痕迹。\n继续寻找最后中断的位置。"
		"trace_c":
			evidence_traces = true
			stage = max(stage, 4)
			play_sfx("evidence")
			measured_name = "异常痕迹"
			measured_text = "已记录: 三角形痕迹突然中断。\n结论: 消失点不符合二维移动规律。"
		"exit_anomaly":
			if not evidence_closed_room or not evidence_traces:
				measured_name = "证据不足"
				measured_text = "需要先记录墙体闭合证据和中断痕迹。"
			else:
				play_sfx("door")
				load_scene(3)
		"hidden_evidence":
			if not passed_slice:
				measured_name = "无法接近"
				measured_text = "证据位于墙体另一侧。\n观察切面扩大时的临时通道。"
			else:
				evidence_anomaly = true
				stage = max(stage, 5)
				play_sfx("evidence")
				measured_name = "异常切面记录"
				measured_text = "已收集: 点-圆-消失的周期记录。\n结论: 有物体从上方穿过平面。"
		"exit_final":
			if evidence_anomaly:
				start_finale()
			else:
				measured_name = "现场未完成"
				measured_text = "需要先穿过临时通道并收集异常切面证据。"


func start_dialog(speaker: String, lines: Array[String]) -> void:
	dialog_speaker = speaker
	dialog_lines = lines
	dialog_index = 0
	player_can_move = false


func advance_dialog() -> void:
	dialog_index += 1
	if dialog_index >= dialog_lines.size():
		dialog_lines.clear()
		dialog_speaker = ""
		if cutscene_orbis and finale_step == 1:
			finale_step = 2
			start_dialog("球体访客 Sphere", [
				"你们把墙称为尽头，只是因为你们从未见过上方。"
			])
		elif cutscene_orbis and finale_step == 2:
			finale_step = 3
			show_title = true
			player_can_move = false
		elif not show_title:
			player_can_move = true


func start_finale() -> void:
	cutscene_orbis = true
	finale_step = 1
	player_can_move = false
	play_sfx("warning")
	start_dialog("圆审判官 Orbis", [
		"到此为止，方格 47。",
		"你的记录会被归档，现场会被重新绘制。",
		"平面国不需要无法测量的真相。"
	])


func _draw() -> void:
	var viewport_size := get_viewport_rect().size
	draw_rect(Rect2(Vector2.ZERO, viewport_size), WORLD_BG)
	draw_grid(viewport_size)
	draw_scene()
	draw_interaction_focus()
	draw_player()
	draw_ui()
	if show_title:
		title_alpha = min(1.0, title_alpha + 0.02)
		draw_rect(Rect2(Vector2.ZERO, get_viewport_rect().size), Color(0, 0, 0, 0.75 * title_alpha))
		draw_string(ui_font, Vector2(480, 315), "切面之外", HORIZONTAL_ALIGNMENT_LEFT, -1, 58, Color(0.95, 0.9, 0.82, title_alpha))
		draw_string(ui_font, Vector2(457, 370), "你看到的不是世界，只是世界的切面。", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(0.95, 0.9, 0.82, title_alpha))


func draw_grid(viewport_size: Vector2) -> void:
	for x in range(0, int(viewport_size.x) + GRID_STEP, GRID_STEP):
		draw_line(Vector2(x, 0), Vector2(x, viewport_size.y), Color(0.2, 0.2, 0.2, 0.045), 1)
	for y in range(0, int(viewport_size.y) + GRID_STEP, GRID_STEP):
		draw_line(Vector2(0, y), Vector2(viewport_size.x, y), Color(0.2, 0.2, 0.2, 0.045), 1)


func draw_floor_zone(rect: Rect2, fill: Color) -> void:
	draw_rect(rect, fill, true)
	draw_rect(rect, Color(0.18, 0.15, 0.11, 0.12), false, 1)
	for x in range(int(rect.position.x), int(rect.position.x + rect.size.x) + GRID_STEP, GRID_STEP):
		draw_line(Vector2(x, rect.position.y), Vector2(x, rect.position.y + rect.size.y), FLOOR_LINE, 1)
	for y in range(int(rect.position.y), int(rect.position.y + rect.size.y) + GRID_STEP, GRID_STEP):
		draw_line(Vector2(rect.position.x, y), Vector2(rect.position.x + rect.size.x, y), FLOOR_LINE, 1)


func draw_scene_ground() -> void:
	match current_scene:
		0:
			draw_floor_zone(Rect2(70, 115, 1010, 482), FLOOR)
			draw_floor_zone(Rect2(755, 137, 303, 438), Color("#ded3bf"))
		1:
			draw_floor_zone(Rect2(50, 165, 1110, 377), Color("#e1d5c2"))
			draw_floor_zone(Rect2(465, 187, 315, 333), Color("#d7cab6"))
			draw_floor_zone(Rect2(800, 187, 338, 333), Color("#dbc9b5"))
		2:
			draw_floor_zone(Rect2(70, 110, 1045, 502), Color("#ded2bd"))
			draw_floor_zone(Rect2(310, 210, 520, 282), Color("#cfc0a9"))
		3:
			draw_floor_zone(Rect2(70, 115, 1040, 482), Color("#e2d7c6"))
			draw_floor_zone(Rect2(638, 137, 450, 438), Color("#d5c7b9"))


func draw_shadow(center: Vector2, size: Vector2) -> void:
	draw_rect(Rect2(center - size * 0.5, size), SHADOW, true)


func draw_terminal(rect: Rect2, title: String) -> void:
	draw_shadow(rect.get_center() + Vector2(4, 8), rect.size + Vector2(10, 8))
	draw_rect(rect, Color("#d8ceb8"), true)
	draw_rect(rect, INK, false, 2)
	draw_rect(Rect2(rect.position + Vector2(14, 12), Vector2(rect.size.x - 28, 20)), Color("#f3ead6"), true)
	draw_line(rect.position + Vector2(18, rect.size.y - 18), rect.position + Vector2(rect.size.x - 18, rect.size.y - 18), ACCENT, 2)
	draw_string(ui_font, rect.position + Vector2(16, rect.size.y + 24), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, INK)


func draw_door_frame(rect: Rect2, color: Color, label: String) -> void:
	draw_rect(rect, Color(color.r, color.g, color.b, 0.18), true)
	draw_rect(rect, color, false, 3)
	draw_line(rect.position + Vector2(rect.size.x * 0.5, 8), rect.position + Vector2(rect.size.x * 0.5, rect.size.y - 8), color, 2)
	draw_string(ui_font, rect.position + Vector2(-10, -10), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, color)


func make_regular_polygon(center: Vector2, sides: int, radius: float, rotation: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in range(sides):
		var angle := rotation + TAU * float(i) / float(sides)
		points.append(center + Vector2(cos(angle), sin(angle)) * radius)
	return points


func draw_regular_polygon(center: Vector2, sides: int, radius: float, fill: Color, outline: Color, rotation: float = -PI * 0.5) -> void:
	var points := make_regular_polygon(center, sides, radius, rotation)
	draw_colored_polygon(points, fill)
	var outline_points := PackedVector2Array()
	for point in points:
		outline_points.append(point)
	outline_points.append(points[0])
	draw_polyline(outline_points, outline, 2)


func draw_polygon_actor(center: Vector2, sides: int, radius: float, color: Color, label: String, phase: float = 0.0) -> void:
	var bob := sin(pulse * 2.2 + phase) * 2.0
	var actor_center := center + Vector2(0, bob)
	draw_shadow(actor_center + Vector2(0, radius + 9), Vector2(radius * 1.7, 8))
	draw_regular_polygon(actor_center, sides, radius, color, INK, -PI * 0.5 + 0.08 * sin(pulse + phase))
	if label != "":
		draw_string(ui_font, actor_center + Vector2(-radius - 12, radius + 26), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, INK)


func draw_air_motes(area: Rect2, count: int, color: Color, speed: float) -> void:
	for i in range(count):
		var offset := float(i)
		var x := area.position.x + fmod(offset * 79.0 + pulse * speed, area.size.x)
		var y := area.position.y + fmod(offset * 53.0 + sin(pulse * 0.7 + offset) * 12.0 + area.size.y, area.size.y)
		var radius := 1.4 + 0.5 * sin(pulse * 1.8 + offset)
		draw_circle(Vector2(x, y), radius, color)


func draw_interaction_focus() -> void:
	if not dialog_lines.is_empty() or show_title:
		return
	var item := get_nearest_interactable()
	if item.is_empty():
		return
	var rect: Rect2 = item["rect"]
	var item_color := HYPER if String(item["kind"]) == "slice" else ACCENT
	var grow := 3.0 + 1.8 * sin(pulse * 5.0)
	draw_rect(rect.grow(grow), Color(item_color.r, item_color.g, item_color.b, 0.38), false, 2)
	draw_line(player_pos, rect.get_center(), Color(item_color.r, item_color.g, item_color.b, 0.24), 1)
	draw_circle(rect.get_center(), 5.0 + sin(pulse * 6.0), Color(item_color.r, item_color.g, item_color.b, 0.65))


func draw_scene() -> void:
	draw_scene_ground()
	match current_scene:
		0:
			draw_label(Vector2(90, 88), "测量局办公室")
			draw_rect(Rect2(95, 150, 295, 34), Color("#f4ead7"), true)
			draw_rect(Rect2(95, 150, 295, 34), MUTED, false, 1)
			draw_string(ui_font, Vector2(114, 174), "低维边界测量分局", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, MUTED)
			draw_terminal(Rect2(150, 260, 170, 95), "案件终端")
			draw_terminal(Rect2(420, 235, 180, 80), "边界样本")
			draw_rect(Rect2(805, 180, 170, 350), Color("#cfc3ad"), true)
			draw_rect(Rect2(805, 180, 170, 350), INK, false, 2)
			for y in range(220, 520, 44):
				draw_line(Vector2(820, y), Vector2(958, y), Color(0.15, 0.13, 0.1, 0.28), 2)
			draw_string(ui_font, Vector2(825, 164), "封存档案", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, INK)
			draw_polygon_actor(Vector2(635, 410), 6, 24, CIVILIAN, "档案员", 1.2)
			draw_air_motes(Rect2(90, 137, 965, 455), 14, Color(0.55, 0.48, 0.36, 0.16), 7.0)
			draw_door_frame(Rect2(965, 300, 80, 120), ACCENT, "监牢走廊")
			draw_arrow_exit(Vector2(1030, 360))
		1:
			draw_label(Vector2(75, 140), "监牢走廊")
			draw_string(ui_font, Vector2(72, 198), "巡逻区", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, MUTED)
			draw_polygon_actor(Vector2(512, 320), 3, 42, TRIANGLE, "三角形守卫", 0.4)
			draw_polygon_actor(Vector2(255, 365), 4, 22, Color("#516b73"), "押送员", 1.7)
			draw_polygon_actor(Vector2(665, 445), 5, 24, CIVILIAN, "记录员", 2.3)
			draw_door_frame(Rect2(760, 310, 70, 55), WARNING, "身份门禁")
			var scan_x := 795.0 + sin(pulse * 1.8) * 28.0
			draw_line(Vector2(scan_x, 190), Vector2(scan_x, 515), Color(WARNING.r, WARNING.g, WARNING.b, 0.42), 3)
			draw_line(Vector2(scan_x + 9, 190), Vector2(scan_x + 9, 515), Color(1.0, 0.93, 0.72, 0.26), 1)
			for x in range(470, 745, 48):
				draw_line(Vector2(x, 186), Vector2(x + 34, 520), Color(0.18, 0.15, 0.12, 0.12), 1)
			draw_door_frame(Rect2(1035, 300, 90, 130), ACCENT, "封闭囚室")
			draw_air_motes(Rect2(70, 185, 1060, 325), 10, Color(0.26, 0.22, 0.18, 0.12), 4.0)
			draw_arrow_exit(Vector2(1100, 360))
		2:
			draw_label(Vector2(93, 85), "封闭囚室")
			draw_rect(Rect2(310, 210, 520, 282), Color(0.94, 0.89, 0.80, 0.18), true)
			draw_rect(Rect2(345, 245, 165, 68), Color("#b9ab94"), true)
			draw_rect(Rect2(345, 245, 165, 68), INK, false, 2)
			draw_string(ui_font, Vector2(365, 236), "囚犯铺位", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, MUTED)
			draw_regular_polygon(Vector2(615, 318), 3, 34, Color(TRIANGLE.r, TRIANGLE.g, TRIANGLE.b, 0.08), TRIANGLE, -PI * 0.5)
			draw_string(ui_font, Vector2(584, 300), "缺失轮廓", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, TRIANGLE)
			draw_line(Vector2(338, 214), Vector2(808, 486), Color(WARNING.r, WARNING.g, WARNING.b, 0.36), 3)
			draw_line(Vector2(808, 214), Vector2(338, 486), Color(WARNING.r, WARNING.g, WARNING.b, 0.36), 3)
			draw_door_frame(Rect2(735, 325, 72, 105), ACCENT, "异象现场")
			draw_air_motes(Rect2(330, 230, 480, 250), 12, Color(0.2, 0.18, 0.14, 0.16), 3.2)
			draw_trace(Vector2(458, 372), 1)
			draw_trace(Vector2(568, 397), 2)
			draw_trace(Vector2(688, 360), 3)
			draw_arrow_exit(Vector2(775, 377))
		3:
			draw_label(Vector2(90, 88), "异象房间")
			draw_line(Vector2(625, 135), Vector2(590, 230), Color(HYPER.r, HYPER.g, HYPER.b, 0.35), 2)
			draw_line(Vector2(625, 135), Vector2(660, 258), Color(HYPER.r, HYPER.g, HYPER.b, 0.28), 2)
			draw_line(Vector2(625, 575), Vector2(570, 468), Color(HYPER.r, HYPER.g, HYPER.b, 0.28), 2)
			draw_line(Vector2(625, 575), Vector2(680, 452), Color(HYPER.r, HYPER.g, HYPER.b, 0.35), 2)
			draw_air_motes(Rect2(120, 150, 970, 430), 28, Color(HYPER.r, HYPER.g, HYPER.b, 0.20), 16.0)
			draw_slice()
			draw_shadow(Vector2(895, 368), Vector2(110, 28))
			draw_rect(Rect2(850, 315, 90, 90), Color("#f2e8cc"), true)
			draw_regular_polygon(Vector2(895, 360), 8, 26, Color(GOLD.r, GOLD.g, GOLD.b, 0.22), GOLD if passed_slice else MUTED, 0.0)
			draw_rect(Rect2(850, 315, 90, 90), GOLD if passed_slice else MUTED, false, 2)
			draw_string(ui_font, Vector2(835, 300), "隐藏证据", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, INK)
			draw_door_frame(Rect2(1000, 300, 90, 130), ACCENT, "现场出口")
			draw_arrow_exit(Vector2(1065, 360))
	if cutscene_orbis:
		draw_circle(Vector2(1010, 205), 42, Color(ORBIS.r, ORBIS.g, ORBIS.b, 0.95))
		draw_arc(Vector2(1010, 205), 58 + 6 * sin(pulse * 5.0), 0, TAU, 96, Color(0.95, 0.85, 0.55, 0.72), 3)
		draw_string(ui_font, Vector2(940, 270), "Orbis", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, ORBIS)
	for wall in walls:
		draw_rect(wall, Color("#2d3033"), true)
		draw_rect(wall, Color("#101112"), false, 1)


func draw_player() -> void:
	var p := player_pos
	var s := player_size
	var wobble := sin(pulse * 8.0) * 1.2
	var render_pos := p + player_facing * sin(player_step) * 1.2
	var rect := Rect2(render_pos - Vector2(s * 0.5, s * 0.5), Vector2(s, s))
	var side := Vector2(-player_facing.y, player_facing.x)
	var face_center := render_pos + player_facing * (s * 0.34)
	draw_shadow(render_pos + Vector2(0, s * 0.63), Vector2(s * 1.18, 9))
	draw_rect(rect, PLAYER, true)
	draw_rect(rect.grow(wobble), ACCENT if Input.is_action_pressed("sneak") else INK, false, 2)
	draw_line(face_center - side * 9.0, face_center + side * 9.0, Color("#f0eadf"), 3)
	draw_line(render_pos, render_pos + player_facing * (s * 0.56), Color(0.95, 0.92, 0.82, 0.45), 2)
	draw_rect(Rect2(render_pos - side * 19.0 - player_facing * 5.0, Vector2(10, 10)), ACCENT, true)
	draw_string(ui_font, render_pos + Vector2(-33, 42), "方格 47", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, INK)


func draw_evidence_chip(pos: Vector2, label: String, active: bool) -> void:
	var chip_color := GOLD if active else Color(0.18, 0.17, 0.15, 0.58)
	draw_rect(Rect2(pos, Vector2(88, 28)), Color(0.08, 0.08, 0.08, 0.58), true)
	draw_rect(Rect2(pos, Vector2(88, 28)), chip_color, false, 2)
	draw_circle(pos + Vector2(15, 14), 5, chip_color)
	draw_string(ui_font, pos + Vector2(28, 20), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color("#f4ead9"))


func draw_evidence_tracker(viewport_size: Vector2) -> void:
	var origin := Vector2(max(22.0, viewport_size.x - 304.0), 70)
	draw_evidence_chip(origin, "墙体", evidence_closed_room)
	draw_evidence_chip(origin + Vector2(94, 0), "痕迹", evidence_traces)
	draw_evidence_chip(origin + Vector2(188, 0), "切面", evidence_anomaly)


func draw_ui() -> void:
	var viewport_size := get_viewport_rect().size
	draw_rect(Rect2(0, 0, viewport_size.x, 58), Color(0.1, 0.1, 0.1, 0.72), true)
	draw_string(ui_font, Vector2(22, 36), "WASD/方向键 移动   Shift 潜行   Q 测量   E 互动   Esc 菜单", HORIZONTAL_ALIGNMENT_LEFT, -1, 19, Color("#f4ead9"))
	var objective := get_objective()
	draw_string(ui_font, Vector2(780, 36), objective, HORIZONTAL_ALIGNMENT_LEFT, -1, 19, Color("#f4ead9"))
	draw_evidence_tracker(viewport_size)
	if interaction_hint != "":
		draw_rect(Rect2(360, 625, 560, 44), Color(0.08, 0.08, 0.08, 0.72), true)
		draw_string(ui_font, Vector2(386, 654), interaction_hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 19, Color("#fff4dc"))
	if measured_text != "":
		draw_panel(Rect2(28, 430, 360, 230), measured_name, measured_text)
	if not dialog_lines.is_empty():
		draw_dialog()


func draw_panel(rect: Rect2, title: String, body: String) -> void:
	draw_rect(rect, PANEL, true)
	draw_rect(rect, INK, false, 2)
	draw_string(ui_font, rect.position + Vector2(18, 32), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, INK)
	var y := rect.position.y + 66
	for line in body.split("\n"):
		draw_string(ui_font, Vector2(rect.position.x + 18, y), line, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, MUTED)
		y += 28


func draw_dialog() -> void:
	var rect := Rect2(170, 505, 940, 145)
	draw_rect(rect, Color("#f4edde"), true)
	draw_rect(rect, INK, false, 2)
	draw_string(ui_font, rect.position + Vector2(24, 34), dialog_speaker, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, INK)
	draw_string(ui_font, rect.position + Vector2(24, 78), dialog_lines[dialog_index], HORIZONTAL_ALIGNMENT_LEFT, -1, 23, Color("#343434"))
	draw_string(ui_font, rect.position + Vector2(760, 118), "E 继续", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, MUTED)


func draw_label(pos: Vector2, text: String) -> void:
	draw_string(ui_font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 26, INK)


func draw_arrow_exit(pos: Vector2) -> void:
	draw_line(pos + Vector2(-28, 0), pos + Vector2(28, 0), ACCENT, 4)
	draw_line(pos + Vector2(28, 0), pos + Vector2(12, -16), ACCENT, 4)
	draw_line(pos + Vector2(28, 0), pos + Vector2(12, 16), ACCENT, 4)


func draw_triangle(center: Vector2, radius: float, color: Color, filled: bool) -> void:
	var pts := PackedVector2Array([
		center + Vector2(0, -radius),
		center + Vector2(radius * 0.88, radius * 0.52),
		center + Vector2(-radius * 0.88, radius * 0.52)
	])
	if filled:
		draw_colored_polygon(pts, color)
	else:
		draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[0]]), color, 2)


func draw_trace(center: Vector2, index: int) -> void:
	var color := WARNING if index < 3 else HYPER
	draw_triangle(center, 24, Color(color.r, color.g, color.b, 0.18), true)
	draw_triangle(center, 24, color, false)
	draw_string(ui_font, center + Vector2(-5, 7), str(index), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, color)


func draw_slice() -> void:
	var center := Vector2(623, 360)
	var radius := get_slice_radius()
	if radius <= 0.0:
		draw_circle(center, 4, HYPER)
		return
	draw_circle(center, radius, Color(HYPER.r, HYPER.g, HYPER.b, 0.16))
	draw_arc(center, radius, 0, TAU, 80, HYPER, 3)
	draw_arc(center, radius + 14.0 * sin(pulse * 4.0), 0, TAU, 80, Color(0.2, 0.9, 1.0, 0.35), 2)
	if passage_open:
		draw_string(ui_font, Vector2(488, 510), "边界短暂断开", HORIZONTAL_ALIGNMENT_LEFT, -1, 21, HYPER)
	else:
		draw_string(ui_font, Vector2(470, 510), "观察切面扩大规律", HORIZONTAL_ALIGNMENT_LEFT, -1, 21, MUTED)


func get_objective() -> String:
	match current_scene:
		0:
			return "目标: 接取调查任务"
		1:
			return "目标: 通过身份检查"
		2:
			return "目标: 证明囚室没有二维出口"
		3:
			if not passed_slice:
				return "目标: 利用切面打开临时通道"
			if not evidence_anomaly:
				return "目标: 收集异常切面证据"
			return "目标: 等待审判官抵达"
	return ""
