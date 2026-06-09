extends RefCounted


static func get_scene_data(index: int) -> Dictionary:
	match index:
		0:
			return {
				"player_pos": Vector2(155, 355),
				"walls": [
					Rect2(70, 115, 1010, 22), Rect2(70, 575, 1010, 22),
					Rect2(70, 115, 22, 482), Rect2(1058, 115, 22, 482),
					Rect2(735, 125, 18, 330)
				],
				"interactables": [
					make_target("测量台", "desk", Rect2(150, 260, 170, 95), "边数: 4\n角度: 90 / 90 / 90 / 90\n闭合性: 完整\n备注: 测量工具已校准。", "E 接取封闭囚室调查任务"),
					make_target("边界样本", "wall_sample", Rect2(420, 235, 180, 80), "边长: 标准\n闭合性: 完整\n异常波动: 无\n用途: 教学用墙体样本。", "E 查看样本"),
					make_target("前往监牢走廊", "exit_office", Rect2(965, 300, 80, 120), "权限等级: 普通通行\n目标区域: 监牢走廊", "E 前往监牢走廊")
				]
			}
		1:
			return {
				"player_pos": Vector2(120, 350),
				"walls": [
					Rect2(50, 165, 1110, 22), Rect2(50, 520, 1110, 22),
					Rect2(50, 165, 22, 377), Rect2(1138, 165, 22, 377),
					Rect2(445, 165, 20, 210), Rect2(445, 430, 20, 112),
					Rect2(780, 165, 20, 145), Rect2(780, 365, 20, 177)
				],
				"interactables": [
					make_target("三角形守卫", "guard", Rect2(470, 260, 85, 95), "边数: 3\n权限: 巡逻区\n状态: 固定巡逻\n备注: 会检查进入囚室的测量许可。", "E 出示测量许可"),
					make_target("身份门禁", "gate", Rect2(760, 310, 70, 55), "门禁要求: 测量员许可\n玩家身份: 正方形测量员\n状态: 等待守卫确认", "E 检查门禁"),
					make_target("进入封闭囚室", "exit_prison", Rect2(1035, 300, 90, 130), "目标区域: 封闭囚室\n案件: 三角形囚犯消失", "E 进入封闭囚室")
				]
			}
		2:
			return {
				"player_pos": Vector2(390, 360),
				"walls": [
					Rect2(70, 110, 1045, 22), Rect2(70, 590, 1045, 22),
					Rect2(70, 110, 22, 502), Rect2(1093, 110, 22, 502),
					Rect2(310, 210, 520, 22), Rect2(310, 470, 520, 22),
					Rect2(310, 210, 22, 282), Rect2(808, 210, 22, 282)
				],
				"interactables": [
					make_target("北侧墙体", "cell_wall_north", Rect2(330, 205, 470, 35), "闭合性: 完整\n二维出口: 未检测到\n异常波动: 低", "E 记录墙体闭合证据"),
					make_target("角度痕迹 A", "trace_a", Rect2(430, 345, 55, 55), "形状: 三角形压痕\n角度: 60 / 60 / 60\n时间顺序: 1", "E 记录痕迹"),
					make_target("角度痕迹 B", "trace_b", Rect2(540, 370, 55, 55), "形状: 三角形压痕\n角度: 60 / 60 / 60\n时间顺序: 2", "E 记录痕迹"),
					make_target("中断痕迹", "trace_c", Rect2(655, 330, 65, 65), "形状: 三角形压痕\n状态: 突然中断\n异常波动: 检测到上方干涉", "E 记录异常痕迹"),
					make_target("前往异象房间", "exit_anomaly", Rect2(735, 325, 72, 105), "目标区域: 异象现场\n需要证据: 墙体闭合 + 角度中断", "E 前往异象房间")
				]
			}
		3:
			return {
				"player_pos": Vector2(140, 350),
				"walls": [
					Rect2(70, 115, 1040, 22), Rect2(70, 575, 1040, 22),
					Rect2(70, 115, 22, 482), Rect2(1088, 115, 22, 482),
					Rect2(610, 115, 28, 185), Rect2(610, 420, 28, 177)
				],
				"interactables": [
					make_target("高维切面", "slice", Rect2(500, 260, 260, 200), "边数: 无法稳定识别\n角度: 持续漂移\n闭合性: 周期性断续\n异常波动: 检测到上方干涉", "等待切面扩大到最大，穿过临时通道"),
					make_target("隐藏证据", "hidden_evidence", Rect2(850, 315, 90, 90), "证据类型: 异常切面记录\n状态: 可收集\n用途: 证明囚室并非二维逃脱", "E 收集异常切面证据"),
					make_target("现场出口", "exit_final", Rect2(1000, 300, 90, 130), "状态: 等待审判官抵达\n完成条件: 收集异常证据", "E 等待审判官")
				]
			}
	return {}


static func make_target(name: String, kind: String, rect: Rect2, measure: String, hint: String) -> Dictionary:
	return {
		"name": name,
		"kind": kind,
		"rect": rect,
		"measure": measure,
		"hint": hint
	}
