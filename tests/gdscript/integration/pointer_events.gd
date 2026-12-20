extends RefCounted

## Exercita o caminho normal da GUI, inclusive a captura fora do controle.
## -1 representa o mouse real. Os demais valores identificam o dedo.
static func press(vp: Viewport, point: Vector2, finger: int, down := true,
		canceled := false, emulated := false) -> void:
	if finger >= 0:
		var touch := InputEventScreenTouch.new()
		touch.index = finger
		touch.position = point
		touch.pressed = down
		touch.canceled = canceled
		vp.push_input(touch, true)
	else:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		click.position = point
		click.global_position = point
		click.pressed = down
		click.canceled = canceled
		if emulated:
			click.device = InputEvent.DEVICE_ID_EMULATION
		vp.push_input(click, true)


static func move(vp: Viewport, start: Vector2, point: Vector2, finger: int) -> void:
	if finger >= 0:
		var drag := InputEventScreenDrag.new()
		drag.index = finger
		drag.position = point
		drag.relative = point - start
		drag.screen_relative = drag.relative
		vp.push_input(drag, true)
	else:
		var motion := InputEventMouseMotion.new()
		motion.button_mask = MOUSE_BUTTON_MASK_LEFT
		motion.position = point
		motion.global_position = point
		motion.relative = point - start
		vp.push_input(motion, true)


static func drag(vp: Viewport, start: Vector2, end: Vector2, finger: int,
		canceled := false) -> void:
	press(vp, start, finger)
	var mid := start.lerp(end, 0.5)
	move(vp, start, mid, finger)
	move(vp, mid, end, finger)
	press(vp, end, finger, false, canceled)


static func tap(vp: Viewport, point: Vector2, finger: int) -> void:
	press(vp, point, finger)
	press(vp, point, finger, false)
