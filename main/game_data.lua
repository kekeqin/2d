local M = {}

M.WIDTH = 1280
M.HEIGHT = 720
M.INTERACTION_RANGE = 75
M.FIRST_PERSON_FOV = math.pi * 0.5
M.FIRST_PERSON_MAX_DISTANCE = 1600
M.SLICE_OPEN_RADIUS = 82
M.GUARD = {x = 512, y = 320, radius = 42}
M.ORBIS = {x = 1010, y = 205, radius = 42}

local function color(r, g, b, a)
	return vmath.vector4(r, g, b, a or 1)
end

local function hex(value, alpha)
	local h = value:gsub("#", "")
	return color(
		tonumber(h:sub(1, 2), 16) / 255,
		tonumber(h:sub(3, 4), 16) / 255,
		tonumber(h:sub(5, 6), 16) / 255,
		alpha or 1
	)
end

M.colors = {
	WORLD_BG = hex("#eee8dc"),
	INK = hex("#232323"),
	MUTED = hex("#5f6770"),
	PANEL = hex("#f7f1e6"),
	ACCENT = hex("#2f7f8f"),
	WARNING = hex("#b6782f"),
	HYPER = hex("#8d4ff2"),
	GOLD = hex("#d3a13b"),
	PLAYER = hex("#2f4858"),
	TRIANGLE = hex("#9a5d36"),
	ORBIS = hex("#414b5f"),
	CIVILIAN = hex("#677f6a")
}

function M.color(r, g, b, a)
	return color(r, g, b, a)
end

function M.hex(value, alpha)
	return hex(value, alpha)
end

function M.rect(x, y, w, h)
	return { x = x, y = y, w = w, h = h }
end

function M.point(x, y)
	return { x = x, y = y }
end

local function target(name, kind, rect, measure, hint)
	return {
		name = name,
		kind = kind,
		rect = rect,
		measure = measure,
		hint = hint
	}
end

M.GATE_WALL = M.rect(780, 310, 20, 55)

M.DYNAMIC_PASSAGE_WALL = M.rect(610, 300, 28, 120)
M.SLICE_CENTER = M.point(623, 360)
M.RECEIPT_RECT = M.rect(790, 188, 88, 54)
M.RECEIPT_MEASURE = "签发：23:40，圆审判官印。\n收件：00:01，三角十七的缺角印。\n返还栏：空白。"

M.scenes = {
	[0] = {
		player_pos = M.point(155, 380),
		walls = {
			M.rect(70, 115, 1010, 22), M.rect(70, 575, 1010, 22),
			M.rect(70, 115, 22, 482), M.rect(1058, 115, 22, 482),
			M.rect(735, 125, 18, 330)
		},
		interactables = {
			target("测量台", "desk", M.rect(150, 260, 170, 95), "边数: 4\n角度: 90 / 90 / 90 / 90\n闭合性: 完整\n备注: 测量工具已校准。", "E 接取封闭囚室调查任务"),
			target("边界样本", "wall_sample", M.rect(420, 235, 180, 80), "边长: 标准\n闭合性: 完整\n异常波动: 无\n用途: 教学用墙体样本。", "E 查看样本"),
			target("前往监牢走廊", "exit_office", M.rect(965, 300, 80, 120), "权限等级: 普通通行\n目标区域: 监牢走廊", "E 前往监牢走廊")
		}
	},
	[1] = {
		player_pos = M.point(120, 350),
		walls = {
			M.rect(50, 165, 1110, 22), M.rect(50, 520, 1110, 22),
			M.rect(50, 165, 22, 377), M.rect(1138, 165, 22, 377),
			M.rect(445, 165, 20, 210), M.rect(445, 430, 20, 112),
			M.rect(780, 165, 20, 145), M.rect(780, 365, 20, 177)
		},
		interactables = {
			target("三角形守卫", "guard", M.rect(470, 260, 85, 95), "边数: 3\n权限: 巡逻区\n状态: 固定巡逻\n备注: 会检查进入囚室的测量许可。", "E 出示测量许可"),
			target("身份门禁", "gate", M.rect(760, 310, 70, 55), "门禁要求: 测量员许可\n玩家身份: 正方形测量员\n状态: 等待守卫确认", "E 检查门禁"),
			target("进入封闭囚室", "exit_prison", M.rect(1035, 300, 90, 130), "目标区域: 封闭囚室\n案件: 三角形囚犯消失", "E 进入封闭囚室")
		}
	},
	[2] = {
		player_pos = M.point(390, 360),
		walls = {
			M.rect(70, 110, 1045, 22), M.rect(70, 590, 1045, 22),
			M.rect(70, 110, 22, 502), M.rect(1093, 110, 22, 502),
			M.rect(310, 210, 520, 22), M.rect(310, 470, 520, 22),
			M.rect(310, 210, 22, 282), M.rect(808, 210, 22, 282)
		},
		interactables = {
			target("北侧墙体", "cell_wall_north", M.rect(330, 205, 470, 35), "边界：连续闭合\n破口：无\n修补接缝：无", "E 记录墙体闭合证据"),
			target("角度痕迹 A", "trace_a", M.rect(430, 345, 55, 55), "三角压痕，右角有缺口\n宽度：12 格\n尖角朝向北墙", "E 记录痕迹"),
			target("角度痕迹 B", "trace_b", M.rect(540, 370, 55, 55), "三角压痕，右角有缺口\n宽度：8 格\n尖角朝向北墙", "E 记录痕迹"),
			target("中断痕迹", "trace_c", M.rect(655, 330, 65, 65), "三角压痕，右角有缺口\n宽度：3 格，末端收为一点\n终点到墙之间没有压痕", "E 记录痕迹"),
			target("前往异象房间", "exit_anomaly", M.rect(735, 325, 72, 105), "目标区域：异象房间\n需要记录北侧墙体与三处压痕", "E 前往异象房间")
		}
	},
	[3] = {
		player_pos = M.point(140, 350),
		walls = {
			M.rect(70, 115, 1040, 22), M.rect(70, 575, 1040, 22),
			M.rect(70, 115, 22, 482), M.rect(1088, 115, 22, 482),
			M.rect(610, 115, 28, 185), M.rect(610, 420, 28, 177)
		},
		interactables = {
			target("高维切面", "slice", M.rect(M.SLICE_CENTER.x, M.SLICE_CENTER.y, 0, 0), "轮廓从点扩大成圆，又缩回一点。\n这与囚室压痕的末段变化吻合。", "Q 测量切面"),
			target("墙外刻痕", "hidden_evidence", M.rect(850, 315, 90, 90), "右角缺口与囚室压痕吻合。\n旁边有三道短刻，朝向北侧的回执台。", "E 记录墙外刻痕"),
			target("北侧回执台", "receipt", M.RECEIPT_RECT, M.RECEIPT_MEASURE, "E 记录回执"),
			target("现场出口", "exit_final", M.rect(1000, 300, 90, 130), "状态：等待审判官抵达\n完成条件：核对墙外刻痕，记录回执", "E 等待审判官")
		}
	}
}

-- Decorative residents and props share their third-person XY footprints.
-- The first-person renderer derives their lines from these rectangles.
M.scenes[0].view_objects = {
	{id='office_archivist',kind='archivist',rect=M.rect(611,386,48,48)},
	{id='office_archive',kind='archive',rect=M.rect(805,180,170,350)}
}
M.scenes[1].view_objects = {
	{id='corridor_escort',kind='escort',rect=M.rect(233,343,44,44)},
	{id='corridor_recorder',kind='recorder',rect=M.rect(641,421,48,48)}
}
M.scenes[2].view_objects = {
	{id='cell_bunk',kind='bunk',rect=M.rect(345,245,165,68)},
	{id='cell_missing_shape',kind='missing_shape',rect=M.rect(581,284,68,68)}
}
M.scenes[3].view_objects = {}

M.dialog = {
	speakers = {
		dispatcher = "测量局调度员",
		wall_sample = "系统",
		guard = "三角形守卫",
		orbis = "圆审判官 Orbis",
		sphere = "球体访客 Sphere"
	},
	lines = {
		dispatcher = {
			"方格 47，昨夜零点换岗，囚犯三角十七不见了。门上的封签还在。",
			"原报告底下压着一张封存单。签的是圆审判官，时间是二十三点四十。",
			"案由一栏空着。可那时候，谁也还没报失踪。",
			"带上测量工具。你查到的东西，记进自己的卷宗。"
		},
		wall_sample = {
			"测量工具会读取边数、角度、闭合性和异常波动。",
			"靠近目标按 Q，即可打开几何分析面板。"
		},
		guard = {
			"我守着门。点名前后，封签一笔没断，没人从我面前经过。",
			"二十三点四十，墙里敲了三下。我写进报告了，交班时那行却被划掉了。",
			"三角十七的右角缺了一块。他留下的压痕很好认。",
			"后来异象房间也响了三下。隔着两道墙，间隔一模一样。"
		},
		orbis = {
			"把回执给我，方格 47。你看见返还栏了？",
			"封存单是我提前签的。听到墙里的敲击后，我就知道那晚会有开口。",
			"我让三角十七去另一侧取一份记录。他按印时，我以为他还会回来。",
			"我等了一整夜。最后一个字也没等到。"
		},
		sphere = {
			"三角十七还活着。墙里那三声是他敲给我的，墙外那三声是我在回答。",
			"他按完印，问我能不能带他再往外走一步。剩下的路，是他自己选的。",
			"你们把墙称为尽头，只是因为你们从未见过上方。"
		}
	}
}

M.case = {
	evidence_summary = "封签未断，守卫没有看到人出门。\n北墙连续闭合，没有破口或修补接缝。\n同一缺角的压痕由 12 格缩到 8 格、3 格，最后收为一点。",
	question = "哪一种解释符合这些记录？",
	choices = {
		{ label = "从门离开，守卫没有看见", rejection = "门上的封签完整。这条路线解释不了门为什么没有开启。" },
		{ label = "撞破北墙，从缺口逃离", rejection = "北墙没有破口或修补接缝。压痕在碰到墙之前就收成了一点。" },
		{ label = "在囚室内逐渐消失，去找相同的异常" }
	}
}

M.feedback = {
	TASK_MISSING = { "任务缺失", "先在测量台接取调查任务。" },
	TASK_ACCEPTED = { "调查任务", "零点点名：三角十七失踪。\n23:40 封存单已签，案由空白。\n去走廊向守卫核对当晚的情况。" },
	GATE_DENIED = { "门禁拒绝", "守卫尚未确认你的测量许可。" },
	GATE_PASSED = { "通行许可", "通行状态：已开放\n证词：封签未断，无人经过门口。\n23:40 墙里敲了三下，原报告被划掉。\n三角十七的右角有一处缺口。" },
	PRISON_BLOCKED = { "无法进入", "需要先与守卫完成身份检查。" },
	CLOSED_ROOM_EVIDENCE = { "北墙调查记录", "已记录：北墙连续闭合。\n未发现破口或修补接缝。" },
	TRACES_COMPLETE = { "三处痕迹已记录", "同一缺角：12 格、8 格、3 格。\n压痕最后收为一点。\n取齐墙体证据后，到囚室出口推断。" },
	HIDDEN_EVIDENCE_BLOCKED = { "无法接近", "证据位于墙体另一侧。\n观察切面扩大时的临时通道。" },
	HIDDEN_EVIDENCE = { "墙外刻痕", "已收集：与囚室吻合的三角缺角印。\n三道短刻指向北侧的回执台。\n每次切面扩大，那边就亮起来。" },
	RECEIPT_NEEDS_MARK = { "回执待核对", "先记录墙外刻痕，再回来比对回执上的缺角印。" },
	RECEIPT_WAIT = { "回执台", "只有台面亮起时，纸上才会显字。\n等台面亮起，再按 Q 测量。" },
	RECEIPT_READY = { "回执已显字", "现在按 Q 测量。读数保存后，再按 E 记录。" },
	RECEIPT_RECORDED = { "回执已记录", M.RECEIPT_MEASURE .. "\n签发比失踪早了二十分钟。" },
	RECEIPT_REQUIRED = { "回执尚未记录", "先去北侧回执台。\n亮起时按 Q 测量，再按 E 记录。" },
	SLICE_PASSAGE = { "临时通道", "观察切面扩大和缩小。\n墙体边界断开时可以通过。" },
	FINAL_INCOMPLETE = { "现场未完成", "需要先穿过临时通道，\n再记录墙外刻痕。" }
}

M.labels = {
	third_person_controls = "WASD/方向键 移动   Shift 潜行   Q 测量   E 互动   Tab 第一人称   Esc 菜单",
	first_person_controls = "W/S 前进后退   A/D 左右转向   Shift 潜行   Q 测量   E 互动   Tab 第三人称   Esc 菜单",
	no_measure = "当前没有可测量目标。\n靠近测量台、守卫或证据。\n看到目标名称后按 Q。",
	no_interact = "附近没有可互动目标。",
	menu = "W/S 选择 · E 确认 · Esc 继续",
	title = "切面之外",
	subtitle = "你看到的不是世界，只是世界的切面。",
	objectives = {
		[0] = "目标: 接取调查任务",
		[1] = "目标: 通过身份检查",
		[2] = "目标: 证明囚室没有二维出口"
	},
	scene = {
		[0] = "测量局办公室",
		[1] = "监牢走廊",
		[2] = "封闭囚室",
		[3] = "异象房间"
	},
	door = {
		corridor = "监牢走廊",
		cell = "封闭囚室",
		anomaly = "异象现场",
		final = "现场出口"
	},
	actor = {
		player = "方格 47",
		archivist = "档案员",
		guard = "三角形守卫",
		escort = "押送员",
		recorder = "记录员",
		orbis = "Orbis"
	},
	prop = {
		branch = "低维边界测量分局",
		archive = "封存档案",
		patrol_area = "巡逻区",
		bunk = "囚犯铺位",
		missing_shape = "缺失轮廓",
		hidden_evidence = "墙外刻痕",
		receipt = "回执台",
		boundary_open = "边界短暂断开",
		watch_slice = "观察切面扩大规律",
		continue = "E 继续"
	}
}

M.evidence = {
	CLOSED_ROOM = "closed_room",
	TRACES = "traces",
	MARK = "mark",
	ANOMALY = "anomaly"
}

return M
