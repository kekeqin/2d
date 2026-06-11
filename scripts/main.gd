extends Node2D

const SceneData = preload("res://scripts/scene_data.gd")
const SfxController = preload("res://scripts/sfx_controller.gd")
const DialogState = preload("res://scripts/dialog_state.gd")
const SliceSystem = preload("res://scripts/slice_system.gd")
const PlayerController = preload("res://scripts/player_controller.gd")
const EvidenceState = preload("res://scripts/evidence_state.gd")
const DialogData = preload("res://scripts/dialog_data.gd")
const FeedbackCopy = preload("res://scripts/feedback_copy.gd")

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
const FIRST_PERSON_RAY_COUNT := 192
const FIRST_PERSON_FOV := PI * 0.42
const FIRST_PERSON_MAX_DISTANCE := 760.0
const FIRST_PERSON_WALL_SCALE := 265.0
const THIRD_PERSON_CONTROLS_TEXT := "WASD/方向键 移动   Shift 潜行   Q 测量   E 互动   Tab 视角   Esc 菜单"
const FIRST_PERSON_CONTROLS_TEXT := "W/S 前进后退   A/D 左右转向   Shift 潜行   Q 测量   E 互动   Tab 第三人称"
const NO_MEASURE_TEXT := "附近没有可测量目标。\n靠近墙体、NPC、门禁或异常切面后按 Q。"
const NO_INTERACT_TEXT := "附近没有可互动目标。"
const MENU_TEXT := "菜单暂未开放\n当前 Demo 聚焦调查流程。"
const OBJECTIVES := {
	0: "目标: 接取调查任务",
	1: "目标: 通过身份检查",
	2: "目标: 证明囚室没有二维出口"
}
const SCENE_LABELS := {
	0: "测量局办公室",
	1: "监牢走廊",
	2: "封闭囚室",
	3: "异象房间"
}
const DOOR_LABELS := {
	"corridor": "监牢走廊",
	"cell": "封闭囚室",
	"anomaly": "异象现场",
	"final": "现场出口"
}
const ACTOR_LABELS := {
	"player": "方格 47",
	"archivist": "档案员",
	"guard": "三角形守卫",
	"escort": "押送员",
	"recorder": "记录员",
	"orbis": "Orbis"
}
const PROP_LABELS := {
	"branch": "低维边界测量分局",
	"archive": "封存档案",
	"patrol_area": "巡逻区",
	"bunk": "囚犯铺位",
	"missing_shape": "缺失轮廓",
	"hidden_evidence": "隐藏证据",
	"boundary_open": "边界短暂断开",
	"watch_slice": "观察切面扩大规律",
	"continue": "E 继续"
}
const TITLE_TEXT := "切面之外"
const TITLE_SUBTITLE := "你看到的不是世界，只是世界的切面。"
const BUNDLED_CJK_FONT_PATH := "res://assets/fonts/NotoSansCJKsc-Regular.otf"
const CJK_FONT_NAMES := [
	"Microsoft YaHei",
	"Microsoft YaHei UI",
	"SimHei",
	"SimSun",
	"Noto Sans CJK SC",
	"Noto Sans SC",
	"Source Han Sans SC",
	"PingFang SC",
	"Hiragino Sans GB",
	"WenQuanYi Micro Hei",
	"Arial Unicode MS",
	"Arial"
]

# Player state
var player_pos := Vector2(170, 350)
var player_can_move := true
var player_controller := PlayerController.new()

# Progress state
var stage := 0
var current_scene := 0
var evidence_state := EvidenceState.new()
var cutscene_orbis := false
var finale_step := 0
var passed_slice := false

# UI state
var measured_name := ""
var measured_text := ""
var interaction_hint := ""
var show_title := false
var title_alpha := 0.0
var pulse := 0.0
var ui_font: Font
var dialog_state := DialogState.new()

# View state
var first_person_view := false

# Runtime systems
var sfx_controller
var slice_system := SliceSystem.new()

# Scene runtime data
var walls: Array[Rect2] = []
var interactables: Array[Dictionary] = []

# Lifecycle
func _ready() -> void:
	ui_font = create_cjk_font()
	setup_audio()
	ensure_input_actions()
	set_process(true)
	load_scene(0)


# Runtime setup
func create_cjk_font() -> Font:
	if ResourceLoader.exists(BUNDLED_CJK_FONT_PATH):
		var bundled_font := load(BUNDLED_CJK_FONT_PATH)
		if bundled_font is Font:
			return bundled_font

	var system_font := SystemFont.new()
	system_font.font_names = PackedStringArray(CJK_FONT_NAMES)
	return system_font


func setup_audio() -> void:
	sfx_controller = SfxController.new()
	add_child(sfx_controller)
	sfx_controller.setup()


func play_sfx(name: String) -> void:
	if sfx_controller == null:
		return
	sfx_controller.play_sfx(name)


func ensure_input_actions() -> void:
	add_key_action("move_up", [KEY_W, KEY_UP])
	add_key_action("move_down", [KEY_S, KEY_DOWN])
	add_key_action("move_left", [KEY_A, KEY_LEFT])
	add_key_action("move_right", [KEY_D, KEY_RIGHT])
	add_key_action("interact", [KEY_E])
	add_key_action("measure", [KEY_Q])
	add_key_action("sneak", [KEY_SHIFT])
	add_key_action("view_toggle", [KEY_TAB])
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
	if show_title:
		title_alpha = min(1.0, title_alpha + delta * 1.2)
	slice_system.advance(delta, current_scene == 3)
	update_slice_state()
	if player_can_move and not dialog_state.is_active() and not show_title:
		update_player(delta)
	update_scene_progress()
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("interact"):
		if dialog_state.is_active():
			advance_dialog()
		elif show_title:
			pass
		else:
			handle_interact()
	elif event.is_action_pressed("measure") and not dialog_state.is_active() and not show_title:
		handle_measure()
	elif event.is_action_pressed("view_toggle") and not dialog_state.is_active() and not show_title:
		toggle_view()
	elif event.is_action_pressed("menu"):
		measured_text = MENU_TEXT
		measured_name = "系统"


func toggle_view() -> void:
	first_person_view = not first_person_view


# Player and scene state
func update_player(delta: float) -> void:
	if first_person_view:
		player_pos = player_controller.update_first_person_position(player_pos, delta, walls)
	else:
		player_pos = player_controller.update_position(player_pos, delta, walls)


func load_scene(index: int) -> void:
	current_scene = index
	walls.clear()
	interactables.clear()
	measured_name = ""
	measured_text = ""
	interaction_hint = ""
	slice_system.reset()
	passed_slice = false
	var scene_data := SceneData.get_scene_data(index)
	if scene_data.is_empty():
		return
	player_pos = scene_data["player_pos"]
	walls.assign(scene_data["walls"])
	interactables.assign(scene_data["interactables"])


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
		return
	if slice_system.did_open_this_frame():
		play_sfx("slice")
	var wall_index := walls.find(DYNAMIC_PASSAGE_WALL)
	if slice_system.passage_open:
		if wall_index != -1:
			walls.remove_at(wall_index)
	elif wall_index == -1:
		walls.append(DYNAMIC_PASSAGE_WALL)
	if not passed_slice and player_pos.x > 650:
		passed_slice = true
		measured_name = "临时通道"
		measured_text = "你穿过了二维墙体短暂断开的边界。\n记录: 墙并不是尽头。"


func get_slice_radius() -> float:
	return slice_system.get_radius()


func update_scene_progress() -> void:
	var nearby := get_nearest_interactable()
	interaction_hint = ""
	if not nearby.is_empty():
		interaction_hint = nearby["hint"]
	if current_scene == 3 and evidence_state.has(EvidenceState.ANOMALY) and not cutscene_orbis and player_pos.x > 990:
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


# Interaction and measurement
func show_feedback(title: String, body: String) -> void:
	measured_name = title
	measured_text = body


func handle_measure() -> void:
	play_sfx("measure")
	var item := get_nearest_interactable()
	if item.is_empty():
		measured_name = "测量结果"
		measured_text = NO_MEASURE_TEXT
		return
	measured_name = item["name"]
	measured_text = item["measure"]


func handle_interact() -> void:
	play_sfx("interact")
	var item := get_nearest_interactable()
	if item.is_empty():
		measured_name = "互动"
		measured_text = NO_INTERACT_TEXT
		return
	var kind := String(item["kind"])
	match current_scene:
		0:
			handle_office_interaction(kind)
		1:
			handle_corridor_interaction(kind)
		2:
			handle_cell_interaction(kind)
		3:
			handle_anomaly_interaction(kind)


func handle_office_interaction(kind: String) -> void:
	match kind:
		"desk":
			stage = max(stage, 1)
			start_dialog_by_id(DialogData.DISPATCHER)
		"wall_sample":
			start_dialog_by_id(DialogData.WALL_SAMPLE)
		"exit_office":
			if stage < 1:
				show_feedback(FeedbackCopy.TASK_MISSING_TITLE, FeedbackCopy.TASK_MISSING_BODY)
			else:
				play_sfx("door")
				load_scene(1)


func handle_corridor_interaction(kind: String) -> void:
	match kind:
		"guard":
			stage = max(stage, 2)
			start_dialog_by_id(DialogData.GUARD)
		"gate":
			if stage < 2:
				show_feedback(FeedbackCopy.GATE_DENIED_TITLE, FeedbackCopy.GATE_DENIED_BODY)
			else:
				show_feedback(FeedbackCopy.GATE_PASSED_TITLE, FeedbackCopy.GATE_PASSED_BODY)
				play_sfx("door")
		"exit_prison":
			if stage < 2:
				show_feedback(FeedbackCopy.PRISON_BLOCKED_TITLE, FeedbackCopy.PRISON_BLOCKED_BODY)
			else:
				play_sfx("door")
				load_scene(2)


func handle_cell_interaction(kind: String) -> void:
	match kind:
		"cell_wall_north":
			evidence_state.collect(EvidenceState.CLOSED_ROOM)
			stage = max(stage, 3)
			play_sfx("evidence")
			show_feedback(FeedbackCopy.CLOSED_ROOM_EVIDENCE_TITLE, FeedbackCopy.CLOSED_ROOM_EVIDENCE_BODY)
		"trace_a", "trace_b":
			show_feedback(FeedbackCopy.TRACE_TITLE, FeedbackCopy.TRACE_BODY)
		"trace_c":
			evidence_state.collect(EvidenceState.TRACES)
			stage = max(stage, 4)
			play_sfx("evidence")
			show_feedback(FeedbackCopy.ANOMALY_TRACE_TITLE, FeedbackCopy.ANOMALY_TRACE_BODY)
		"exit_anomaly":
			if not evidence_state.has_cell_evidence():
				show_feedback(FeedbackCopy.EVIDENCE_MISSING_TITLE, FeedbackCopy.EVIDENCE_MISSING_BODY)
			else:
				play_sfx("door")
				load_scene(3)


func handle_anomaly_interaction(kind: String) -> void:
	match kind:
		"hidden_evidence":
			if not passed_slice:
				show_feedback(FeedbackCopy.HIDDEN_EVIDENCE_BLOCKED_TITLE, FeedbackCopy.HIDDEN_EVIDENCE_BLOCKED_BODY)
			else:
				evidence_state.collect(EvidenceState.ANOMALY)
				stage = max(stage, 5)
				play_sfx("evidence")
				show_feedback(FeedbackCopy.HIDDEN_EVIDENCE_TITLE, FeedbackCopy.HIDDEN_EVIDENCE_BODY)
		"exit_final":
			if evidence_state.has(EvidenceState.ANOMALY):
				start_finale()
			else:
				show_feedback(FeedbackCopy.FINAL_INCOMPLETE_TITLE, FeedbackCopy.FINAL_INCOMPLETE_BODY)


# Dialog and finale flow
func start_dialog(speaker: String, lines: Array[String]) -> void:
	dialog_state.start(speaker, lines)
	player_can_move = false


func start_dialog_by_id(dialog_id: String) -> void:
	start_dialog(DialogData.get_speaker(dialog_id), DialogData.get_lines(dialog_id))


func advance_dialog() -> void:
	if dialog_state.advance():
		dialog_state.clear()
		if cutscene_orbis and finale_step == 1:
			finale_step = 2
			start_dialog_by_id(DialogData.SPHERE)
		elif cutscene_orbis and finale_step == 2:
			finale_step = 3
			show_title = true
			player_can_move = false
		elif not show_title:
			player_can_move = true


func start_finale() -> void:
	if cutscene_orbis:
		return
	cutscene_orbis = true
	finale_step = 1
	player_can_move = false
	play_sfx("warning")
	start_dialog_by_id(DialogData.ORBIS)


# Drawing
func begin_world_draw(_viewport_size: Vector2) -> void:
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func end_world_draw() -> void:
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw() -> void:
	var viewport_size := get_viewport_rect().size
	draw_rect(Rect2(Vector2.ZERO, viewport_size), WORLD_BG)
	if first_person_view:
		draw_first_person_view(viewport_size)
	else:
		begin_world_draw(viewport_size)
		draw_grid(viewport_size)
		draw_scene()
		draw_interaction_focus()
		draw_player()
		end_world_draw()
	draw_ui()
	if show_title:
		draw_rect(Rect2(Vector2.ZERO, viewport_size), Color(0, 0, 0, 0.75 * title_alpha))
		draw_string(ui_font, Vector2(480, 315), TITLE_TEXT, HORIZONTAL_ALIGNMENT_LEFT, -1, 58, Color(0.95, 0.9, 0.82, title_alpha))
		draw_string(ui_font, Vector2(457, 370), TITLE_SUBTITLE, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(0.95, 0.9, 0.82, title_alpha))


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
	if dialog_state.is_active() or show_title:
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


func draw_first_person_view(viewport_size: Vector2) -> void:
	draw_first_person_backdrop(viewport_size)
	draw_first_person_visible_segments(viewport_size)
	draw_first_person_crosshair(viewport_size)


func draw_first_person_backdrop(viewport_size: Vector2) -> void:
	var sky_rect := Rect2(Vector2.ZERO, Vector2(viewport_size.x, viewport_size.y * 0.52))
	var floor_rect := Rect2(Vector2(0, viewport_size.y * 0.52), Vector2(viewport_size.x, viewport_size.y * 0.48))
	draw_rect(sky_rect, Color("#d9d1c0"), true)
	draw_rect(floor_rect, Color("#8f8371"), true)
	for y in range(int(viewport_size.y * 0.56), int(viewport_size.y), 38):
		var alpha := clampf(float(y) / viewport_size.y * 0.18, 0.04, 0.18)
		draw_line(Vector2(0, y), Vector2(viewport_size.x, y), Color(0.15, 0.13, 0.10, alpha), 1)
	for i in range(-8, 9):
		var x := viewport_size.x * 0.5 + float(i) * 92.0
		draw_line(Vector2(x, viewport_size.y * 0.52), Vector2(x + float(i) * 34.0, viewport_size.y), Color(0.12, 0.10, 0.08, 0.08), 1)


func draw_first_person_crosshair(viewport_size: Vector2) -> void:
	var center := viewport_size * 0.5
	var color := Color(ACCENT.r, ACCENT.g, ACCENT.b, 0.7)
	draw_line(center + Vector2(-12, 0), center + Vector2(-4, 0), color, 2)
	draw_line(center + Vector2(4, 0), center + Vector2(12, 0), color, 2)
	draw_line(center + Vector2(0, -12), center + Vector2(0, -4), color, 2)
	draw_line(center + Vector2(0, 4), center + Vector2(0, 12), color, 2)


func draw_first_person_visible_segments(viewport_size: Vector2) -> void:
	var half_fov := FIRST_PERSON_FOV * 0.5
	var strip_width := ceil(viewport_size.x / float(FIRST_PERSON_RAY_COUNT)) + 1.0
	for i in range(FIRST_PERSON_RAY_COUNT):
		var t := float(i) / float(FIRST_PERSON_RAY_COUNT - 1)
		var relative_angle := lerpf(-half_fov, half_fov, t)
		var angle := player_controller.facing.angle() + relative_angle
		var ray_dir := Vector2(cos(angle), sin(angle))
		var hit := get_first_person_ray_hit(ray_dir)
		if hit.is_empty():
			continue
		var corrected_distance := maxf(18.0, float(hit["distance"]) * cos(relative_angle))
		draw_first_person_strip(viewport_size, i, strip_width, String(hit["kind"]), corrected_distance)


func draw_first_person_strip(viewport_size: Vector2, ray_index: int, strip_width: float, kind: String, distance: float) -> void:
	var proximity := clampf(1.0 - distance / FIRST_PERSON_MAX_DISTANCE, 0.0, 1.0)
	var wall_height := clampf(FIRST_PERSON_WALL_SCALE * viewport_size.y / distance, 24.0, viewport_size.y * 0.92)
	var x := float(ray_index) * viewport_size.x / float(FIRST_PERSON_RAY_COUNT)
	var y := viewport_size.y * 0.52 - wall_height * 0.5
	var base_color := get_first_person_kind_color(kind)
	var shade := lerpf(0.42, 1.08, proximity)
	var alpha := lerpf(0.54, 0.96, proximity)
	var color := Color(base_color.r * shade, base_color.g * shade, base_color.b * shade, alpha)
	draw_rect(Rect2(Vector2(x, y), Vector2(strip_width, wall_height)), color, true)
	if ray_index % 9 == 0:
		draw_line(Vector2(x, y), Vector2(x, y + wall_height), Color(0.05, 0.04, 0.03, 0.14), 1)
	if kind == "slice":
		var glow := Color(HYPER.r, HYPER.g, HYPER.b, 0.22 + proximity * 0.26)
		draw_line(Vector2(x, y), Vector2(x, y + wall_height), glow, maxf(2.0, strip_width * 0.7))
	elif kind == "hidden_evidence" or kind == "orbis":
		draw_circle(Vector2(x + strip_width * 0.5, y + wall_height * 0.5), 3.0 + proximity * 8.0, Color(GOLD.r, GOLD.g, GOLD.b, 0.32 + proximity * 0.34))


func get_first_person_ray_hit(ray_dir: Vector2) -> Dictionary:
	var best := {}
	var best_distance := FIRST_PERSON_MAX_DISTANCE
	for wall_index in range(walls.size()):
		var wall := walls[wall_index]
		var distance := ray_rect_hit(player_pos, ray_dir, wall, FIRST_PERSON_MAX_DISTANCE)
		if distance < best_distance:
			best_distance = distance
			best = make_first_person_hit(distance, "wall", Color("#3a3834"), "wall:" + str(wall_index), player_pos + ray_dir * distance)
	for item_index in range(interactables.size()):
		var item: Dictionary = interactables[item_index]
		var item_rect: Rect2 = item["rect"]
		var kind := String(item["kind"])
		var distance := ray_rect_hit(player_pos, ray_dir, item_rect.grow(5.0), FIRST_PERSON_MAX_DISTANCE)
		if distance < best_distance:
			best_distance = distance
			best = make_first_person_hit(distance, kind, get_first_person_kind_color(kind), "item:" + str(item_index), player_pos + ray_dir * distance)
	if current_scene == 3:
		var slice_distance := ray_circle_hit(player_pos, ray_dir, Vector2(623, 360), maxf(6.0, get_slice_radius()), FIRST_PERSON_MAX_DISTANCE)
		if slice_distance < best_distance:
			best_distance = slice_distance
			best = make_first_person_hit(slice_distance, "slice", HYPER, "slice", player_pos + ray_dir * slice_distance)
	if cutscene_orbis:
		var orbis_distance := ray_circle_hit(player_pos, ray_dir, Vector2(1010, 205), 42.0, FIRST_PERSON_MAX_DISTANCE)
		if orbis_distance < best_distance:
			best_distance = orbis_distance
			best = make_first_person_hit(orbis_distance, "orbis", ORBIS, "orbis", player_pos + ray_dir * orbis_distance)
	return best


func make_first_person_hit(distance: float, kind: String, color: Color, hit_id: String, point: Vector2) -> Dictionary:
	return {
		"distance": distance,
		"kind": kind,
		"color": color,
		"id": hit_id,
		"point": point
	}


func get_first_person_kind_color(kind: String) -> Color:
	match kind:
		"wall":
			return Color("#3a3834")
		"guard":
			return TRIANGLE
		"gate", "trace_a", "trace_b", "trace_c", "cell_wall_north":
			return WARNING
		"slice":
			return HYPER
		"hidden_evidence":
			return GOLD if passed_slice else MUTED
		"desk", "wall_sample":
			return CIVILIAN
		"exit_office", "exit_prison", "exit_anomaly", "exit_final":
			return ACCENT
		"orbis":
			return ORBIS
	return ACCENT


func ray_rect_hit(origin: Vector2, dir: Vector2, rect: Rect2, max_distance: float) -> float:
	var min_t := 0.0
	var max_t := max_distance
	var rect_min := rect.position
	var rect_max := rect.position + rect.size
	if absf(dir.x) < 0.0001:
		if origin.x < rect_min.x or origin.x > rect_max.x:
			return INF
	else:
		var tx1 := (rect_min.x - origin.x) / dir.x
		var tx2 := (rect_max.x - origin.x) / dir.x
		min_t = maxf(min_t, minf(tx1, tx2))
		max_t = minf(max_t, maxf(tx1, tx2))
	if absf(dir.y) < 0.0001:
		if origin.y < rect_min.y or origin.y > rect_max.y:
			return INF
	else:
		var ty1 := (rect_min.y - origin.y) / dir.y
		var ty2 := (rect_max.y - origin.y) / dir.y
		min_t = maxf(min_t, minf(ty1, ty2))
		max_t = minf(max_t, maxf(ty1, ty2))
	if max_t >= maxf(min_t, 0.0):
		return maxf(min_t, 0.0)
	return INF


func ray_circle_hit(origin: Vector2, dir: Vector2, center: Vector2, radius: float, max_distance: float) -> float:
	var offset := origin - center
	var b := 2.0 * offset.dot(dir)
	var c := offset.dot(offset) - radius * radius
	var discriminant := b * b - 4.0 * c
	if discriminant < 0.0:
		return INF
	var root := sqrt(discriminant)
	var near_t := (-b - root) * 0.5
	var far_t := (-b + root) * 0.5
	if near_t >= 0.0 and near_t <= max_distance:
		return near_t
	if far_t >= 0.0 and far_t <= max_distance:
		return far_t
	return INF


func draw_scene() -> void:
	draw_scene_ground()
	match current_scene:
		0:
			draw_label(Vector2(90, 88), SCENE_LABELS[0])
			draw_rect(Rect2(95, 150, 295, 34), Color("#f4ead7"), true)
			draw_rect(Rect2(95, 150, 295, 34), MUTED, false, 1)
			draw_string(ui_font, Vector2(114, 174), PROP_LABELS["branch"], HORIZONTAL_ALIGNMENT_LEFT, -1, 18, MUTED)
			draw_terminal(Rect2(150, 260, 170, 95), "案件终端")
			draw_terminal(Rect2(420, 235, 180, 80), "边界样本")
			draw_rect(Rect2(805, 180, 170, 350), Color("#cfc3ad"), true)
			draw_rect(Rect2(805, 180, 170, 350), INK, false, 2)
			for y in range(220, 520, 44):
				draw_line(Vector2(820, y), Vector2(958, y), Color(0.15, 0.13, 0.1, 0.28), 2)
			draw_string(ui_font, Vector2(825, 164), PROP_LABELS["archive"], HORIZONTAL_ALIGNMENT_LEFT, -1, 17, INK)
			draw_polygon_actor(Vector2(635, 410), 6, 24, CIVILIAN, ACTOR_LABELS["archivist"], 1.2)
			draw_air_motes(Rect2(90, 137, 965, 455), 14, Color(0.55, 0.48, 0.36, 0.16), 7.0)
			draw_door_frame(Rect2(965, 300, 80, 120), ACCENT, DOOR_LABELS["corridor"])
			draw_arrow_exit(Vector2(1030, 360))
		1:
			draw_label(Vector2(75, 140), SCENE_LABELS[1])
			draw_string(ui_font, Vector2(72, 198), PROP_LABELS["patrol_area"], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, MUTED)
			draw_polygon_actor(Vector2(512, 320), 3, 42, TRIANGLE, ACTOR_LABELS["guard"], 0.4)
			draw_polygon_actor(Vector2(255, 365), 4, 22, Color("#516b73"), ACTOR_LABELS["escort"], 1.7)
			draw_polygon_actor(Vector2(665, 445), 5, 24, CIVILIAN, ACTOR_LABELS["recorder"], 2.3)
			draw_door_frame(Rect2(760, 310, 70, 55), WARNING, "身份门禁")
			var scan_x := 795.0 + sin(pulse * 1.8) * 28.0
			draw_line(Vector2(scan_x, 190), Vector2(scan_x, 515), Color(WARNING.r, WARNING.g, WARNING.b, 0.42), 3)
			draw_line(Vector2(scan_x + 9, 190), Vector2(scan_x + 9, 515), Color(1.0, 0.93, 0.72, 0.26), 1)
			for x in range(470, 745, 48):
				draw_line(Vector2(x, 186), Vector2(x + 34, 520), Color(0.18, 0.15, 0.12, 0.12), 1)
			draw_door_frame(Rect2(1035, 300, 90, 130), ACCENT, DOOR_LABELS["cell"])
			draw_air_motes(Rect2(70, 185, 1060, 325), 10, Color(0.26, 0.22, 0.18, 0.12), 4.0)
			draw_arrow_exit(Vector2(1100, 360))
		2:
			draw_label(Vector2(93, 85), SCENE_LABELS[2])
			draw_rect(Rect2(310, 210, 520, 282), Color(0.94, 0.89, 0.80, 0.18), true)
			draw_rect(Rect2(345, 245, 165, 68), Color("#b9ab94"), true)
			draw_rect(Rect2(345, 245, 165, 68), INK, false, 2)
			draw_string(ui_font, Vector2(365, 236), PROP_LABELS["bunk"], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, MUTED)
			draw_regular_polygon(Vector2(615, 318), 3, 34, Color(TRIANGLE.r, TRIANGLE.g, TRIANGLE.b, 0.08), TRIANGLE, -PI * 0.5)
			draw_string(ui_font, Vector2(584, 300), PROP_LABELS["missing_shape"], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, TRIANGLE)
			draw_line(Vector2(338, 214), Vector2(808, 486), Color(WARNING.r, WARNING.g, WARNING.b, 0.36), 3)
			draw_line(Vector2(808, 214), Vector2(338, 486), Color(WARNING.r, WARNING.g, WARNING.b, 0.36), 3)
			draw_door_frame(Rect2(735, 325, 72, 105), ACCENT, DOOR_LABELS["anomaly"])
			draw_air_motes(Rect2(330, 230, 480, 250), 12, Color(0.2, 0.18, 0.14, 0.16), 3.2)
			draw_trace(Vector2(458, 372), 1)
			draw_trace(Vector2(568, 397), 2)
			draw_trace(Vector2(688, 360), 3)
			draw_arrow_exit(Vector2(775, 377))
		3:
			draw_label(Vector2(90, 88), SCENE_LABELS[3])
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
			draw_string(ui_font, Vector2(835, 300), PROP_LABELS["hidden_evidence"], HORIZONTAL_ALIGNMENT_LEFT, -1, 17, INK)
			draw_door_frame(Rect2(1000, 300, 90, 130), ACCENT, DOOR_LABELS["final"])
			draw_arrow_exit(Vector2(1065, 360))
	if cutscene_orbis:
		draw_circle(Vector2(1010, 205), 42, Color(ORBIS.r, ORBIS.g, ORBIS.b, 0.95))
		draw_arc(Vector2(1010, 205), 58 + 6 * sin(pulse * 5.0), 0, TAU, 96, Color(0.95, 0.85, 0.55, 0.72), 3)
		draw_string(ui_font, Vector2(940, 270), ACTOR_LABELS["orbis"], HORIZONTAL_ALIGNMENT_LEFT, -1, 18, ORBIS)
	for wall in walls:
		draw_rect(wall, Color("#2d3033"), true)
		draw_rect(wall, Color("#101112"), false, 1)


func draw_player() -> void:
	var p := player_pos
	var s := player_controller.size
	var facing := player_controller.facing
	var wobble := sin(pulse * 8.0) * 1.2
	var render_pos := p + facing * sin(player_controller.step) * 1.2
	var rect := Rect2(render_pos - Vector2(s * 0.5, s * 0.5), Vector2(s, s))
	var side := Vector2(-facing.y, facing.x)
	var face_center := render_pos + facing * (s * 0.34)
	draw_shadow(render_pos + Vector2(0, s * 0.63), Vector2(s * 1.18, 9))
	draw_rect(rect, PLAYER, true)
	draw_rect(rect.grow(wobble), ACCENT if Input.is_action_pressed("sneak") else INK, false, 2)
	draw_line(face_center - side * 9.0, face_center + side * 9.0, Color("#f0eadf"), 3)
	draw_line(render_pos, render_pos + facing * (s * 0.56), Color(0.95, 0.92, 0.82, 0.45), 2)
	draw_rect(Rect2(render_pos - side * 19.0 - facing * 5.0, Vector2(10, 10)), ACCENT, true)
	draw_string(ui_font, render_pos + Vector2(-33, 42), ACTOR_LABELS["player"], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, INK)


func draw_evidence_chip(pos: Vector2, label: String, active: bool) -> void:
	var chip_color := GOLD if active else Color(0.18, 0.17, 0.15, 0.58)
	draw_rect(Rect2(pos, Vector2(88, 28)), Color(0.08, 0.08, 0.08, 0.58), true)
	draw_rect(Rect2(pos, Vector2(88, 28)), chip_color, false, 2)
	draw_circle(pos + Vector2(15, 14), 5, chip_color)
	draw_string(ui_font, pos + Vector2(28, 20), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color("#f4ead9"))


func draw_evidence_tracker(viewport_size: Vector2) -> void:
	var origin := Vector2(max(22.0, viewport_size.x - 304.0), 70)
	draw_evidence_chip(origin, "墙体", evidence_state.has(EvidenceState.CLOSED_ROOM))
	draw_evidence_chip(origin + Vector2(94, 0), "痕迹", evidence_state.has(EvidenceState.TRACES))
	draw_evidence_chip(origin + Vector2(188, 0), "切面", evidence_state.has(EvidenceState.ANOMALY))


func draw_ui() -> void:
	var viewport_size := get_viewport_rect().size
	draw_rect(Rect2(0, 0, viewport_size.x, 58), Color(0.1, 0.1, 0.1, 0.72), true)
	var controls_text := FIRST_PERSON_CONTROLS_TEXT if first_person_view else THIRD_PERSON_CONTROLS_TEXT
	draw_string(ui_font, Vector2(22, 36), controls_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 19, Color("#f4ead9"))
	var objective := get_objective()
	draw_string(ui_font, Vector2(780, 36), objective, HORIZONTAL_ALIGNMENT_LEFT, -1, 19, Color("#f4ead9"))
	draw_evidence_tracker(viewport_size)
	if interaction_hint != "":
		draw_rect(Rect2(360, 625, 560, 44), Color(0.08, 0.08, 0.08, 0.72), true)
		draw_string(ui_font, Vector2(386, 654), interaction_hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 19, Color("#fff4dc"))
	if measured_text != "":
		draw_panel(Rect2(28, 430, 360, 230), measured_name, measured_text)
	if dialog_state.is_active():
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
	draw_string(ui_font, rect.position + Vector2(24, 34), dialog_state.speaker, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, INK)
	draw_string(ui_font, rect.position + Vector2(24, 78), dialog_state.current_line(), HORIZONTAL_ALIGNMENT_LEFT, -1, 23, Color("#343434"))
	draw_string(ui_font, rect.position + Vector2(760, 118), PROP_LABELS["continue"], HORIZONTAL_ALIGNMENT_LEFT, -1, 17, MUTED)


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
	if slice_system.passage_open:
		draw_string(ui_font, Vector2(488, 510), PROP_LABELS["boundary_open"], HORIZONTAL_ALIGNMENT_LEFT, -1, 21, HYPER)
	else:
		draw_string(ui_font, Vector2(470, 510), PROP_LABELS["watch_slice"], HORIZONTAL_ALIGNMENT_LEFT, -1, 21, MUTED)


func get_objective() -> String:
	if OBJECTIVES.has(current_scene):
		return OBJECTIVES[current_scene]
	if current_scene == 3:
		if not passed_slice:
			return "目标: 利用切面打开临时通道"
		if not evidence_state.has(EvidenceState.ANOMALY):
			return "目标: 收集异常切面证据"
		return "目标: 等待审判官抵达"
	return ""
