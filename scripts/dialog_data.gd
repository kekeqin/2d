extends RefCounted


const DISPATCHER := "dispatcher"
const WALL_SAMPLE := "wall_sample"
const GUARD := "guard"
const ORBIS := "orbis"
const SPHERE := "sphere"

const SPEAKERS := {
	"dispatcher": "测量局调度员",
	"wall_sample": "系统",
	"guard": "三角形守卫",
	"orbis": "圆审判官 Orbis",
	"sphere": "球体访客 Sphere"
}

const LINES := {
	"dispatcher": [
		"方格 47，监牢报告了一起不可能案件。",
		"一名三角形囚犯从完全封闭的囚室中消失。",
		"带上测量工具。先确认墙体是否真的闭合。"
	],
	"wall_sample": [
		"测量工具会读取边数、角度、闭合性和异常波动。",
		"靠近目标按 Q，即可打开几何分析面板。"
	],
	"guard": [
		"测量员？圆审判官要求所有记录都要上交。",
		"囚室没有门被打开，墙也没有破损。",
		"如果你发现不符合平面几何的东西，最好别声张。"
	],
	"orbis": [
		"到此为止，方格 47。",
		"你的记录会被归档，现场会被重新绘制。",
		"平面国不需要无法测量的真相。"
	],
	"sphere": [
		"你们把墙称为尽头，只是因为你们从未见过上方。"
	]
}


static func get_speaker(dialog_id: String) -> String:
	return String(SPEAKERS.get(dialog_id, ""))


static func get_lines(dialog_id: String) -> Array[String]:
	var raw_lines: Array = LINES.get(dialog_id, [])
	var typed_lines: Array[String] = []
	for line in raw_lines:
		typed_lines.append(String(line))
	return typed_lines
