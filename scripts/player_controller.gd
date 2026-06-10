extends RefCounted


var size := 42.0
var speed := 185.0
var facing := Vector2.RIGHT
var step := 0.0
var turn_speed := 2.7


func update_position(position: Vector2, delta: float, walls: Array[Rect2]) -> Vector2:
	var dir := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if dir == Vector2.ZERO:
		return position
	facing = dir.normalized()
	var move_speed := speed
	if Input.is_action_pressed("sneak"):
		move_speed *= 0.55
	var target := position + dir * move_speed * delta
	var next := move_with_walls(position, target, walls)
	step += next.distance_to(position) * 0.12
	return next


func update_first_person_position(position: Vector2, delta: float, walls: Array[Rect2]) -> Vector2:
	var turn_input := Input.get_axis("move_left", "move_right")
	if not is_zero_approx(turn_input):
		facing = facing.rotated(turn_input * turn_speed * delta).normalized()
	var forward_input := Input.get_axis("move_down", "move_up")
	if is_zero_approx(forward_input):
		return position
	var move_speed := speed
	if Input.is_action_pressed("sneak"):
		move_speed *= 0.55
	var target := position + facing * forward_input * move_speed * delta
	var next := move_with_walls(position, target, walls)
	step += next.distance_to(position) * 0.12
	return next


func move_with_walls(from: Vector2, target: Vector2, walls: Array[Rect2]) -> Vector2:
	var radius := size * 0.5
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
