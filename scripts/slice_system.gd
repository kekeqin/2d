extends RefCounted


const OPEN_RADIUS := 82.0

var phase := 0.0
var passage_open := false
var was_passage_open := false


func reset() -> void:
	passage_open = false
	was_passage_open = false


func advance(delta: float, active: bool) -> void:
	phase = fmod(phase + delta * 0.18, 1.0)
	if not active:
		reset()
		return
	was_passage_open = passage_open
	passage_open = get_radius() > OPEN_RADIUS


func get_radius() -> float:
	var t := phase
	if t < 0.15:
		return lerpf(3.0, 28.0, t / 0.15)
	if t < 0.5:
		return lerpf(28.0, 96.0, (t - 0.15) / 0.35)
	if t < 0.85:
		return lerpf(96.0, 8.0, (t - 0.5) / 0.35)
	return 0.0


func did_open_this_frame() -> bool:
	return passage_open and not was_passage_open
