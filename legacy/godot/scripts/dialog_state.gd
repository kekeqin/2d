extends RefCounted


var speaker := ""
var lines: Array[String] = []
var index := 0


func start(next_speaker: String, next_lines: Array[String]) -> void:
	speaker = next_speaker
	lines = next_lines
	index = 0


func advance() -> bool:
	index += 1
	return index >= lines.size()


func clear() -> void:
	speaker = ""
	lines.clear()
	index = 0


func is_active() -> bool:
	return not lines.is_empty()


func current_line() -> String:
	if lines.is_empty() or index < 0 or index >= lines.size():
		return ""
	return lines[index]
