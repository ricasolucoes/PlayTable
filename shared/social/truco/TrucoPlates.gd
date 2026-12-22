extends RefCounted

## As placas da mesa de truco: placar da partida, valor da mão com as vazas e o
## balão de quem fala.


class Ink:
	static func line(ci: Control, text: String, center: Vector2, width: float, px: float, color: Color) -> void:
		var font := ci.get_theme_default_font()
		var height := roundi(px)
		var needed := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, height).x
		if needed > width:
			height = floori(height * width / needed)
		ci.draw_string(font, center + Vector2(-width * 0.5, (font.get_ascent(height) - font.get_descent(height)) * 0.5),
			text, HORIZONTAL_ALIGNMENT_CENTER, width, height, color)


class Plate extends Control:
	var _pulse: Tween

	func _init() -> void:
		mouse_filter = MOUSE_FILTER_IGNORE

	func fit(rect: Rect2) -> void:
		position = rect.position
		size = rect.size
		pivot_offset = size * 0.5
		queue_redraw()

	func pulse() -> void:
		if Quality3D.reduced_motion() or not is_inside_tree():
			return
		if _pulse:
			_pulse.kill()
		scale = Vector2.ONE * 1.14
		_pulse = create_tween()
		_pulse.tween_property(self, "scale", Vector2.ONE, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	func column(x: float, title: String, number: String, ink: Color) -> void:
		var width := size.x * 0.46
		Ink.line(self, title, Vector2(size.x * x, size.y * 0.28), width, maxf(22, size.y * 0.23), TableStyle.MUTED)
		Ink.line(self, number, Vector2(size.x * x, size.y * 0.67), width, size.y * 0.42, ink)


class Score extends Plate:
	var titles: Array[String] = ["", ""]
	var points: Array[int] = [0, 0]

	func show_points(next: Array[int]) -> void:
		var changed := next != points
		points = next.duplicate()
		queue_redraw()
		if changed:
			pulse()

	func _draw() -> void:
		draw_style_box(TableStyle.plate(), Rect2(Vector2.ZERO, size))
		column(0.27, titles[0], str(points[0]), TableStyle.GOLD)
		column(0.73, titles[1], str(points[1]), TableStyle.CREAM)
		Ink.line(self, "×", size * Vector2(0.5, 0.67), size.x * 0.1, size.y * 0.26, TableStyle.MUTED)


class Stake extends Plate:
	var title := ""
	var tricks_title := ""
	var worth := 0
	var tricks: Array[int] = []

	func show_worth(next: int) -> void:
		var changed := next != worth and worth > 0
		worth = next
		queue_redraw()
		if changed:
			pulse()

	func show_tricks(next: Array[int]) -> void:
		tricks = next.duplicate()
		queue_redraw()

	func _draw() -> void:
		draw_style_box(TableStyle.plate(), Rect2(Vector2.ZERO, size))
		column(0.27, title, str(worth), TableStyle.GOLD)
		column(0.73, tricks_title, "", TableStyle.CREAM)
		var radius := size.y * 0.105
		for i in 3:
			var at := size * Vector2(0.73, 0.67) + Vector2((i - 1) * radius * 2.75, 0)
			draw_circle(at, radius, Color("00000070"))
			draw_circle(at, radius, TableStyle.BRASS, false, 2.0, true)
			if i < tricks.size():
				_mark(at, radius, tricks[i])

	## Cada resultado tem a sua forma, para não depender só da cor.
	func _mark(at: Vector2, radius: float, team: int) -> void:
		if team == 0:
			draw_circle(at, radius * 0.82, TableStyle.GOLD, true, -1, true)
		elif team == 1:
			var arm := Vector2.ONE * radius * 0.52
			draw_line(at - arm, at + arm, TableStyle.RED, radius * 0.36, true)
			draw_line(at + arm * Vector2(1, -1), at + arm * Vector2(-1, 1), TableStyle.RED, radius * 0.36, true)
		else:
			draw_line(at - Vector2(radius * 0.6, 0), at + Vector2(radius * 0.6, 0), TableStyle.CREAM, radius * 0.36, true)


class Balloon extends Control:
	const PX := 38
	var _text := ""
	var _tip := Vector2.ZERO
	var _pop: Tween

	func _init() -> void:
		mouse_filter = MOUSE_FILTER_IGNORE
		hide()

	## `mouth` é de onde vem a fala; `center` onde o balão cabe.
	func say(text: String, mouth: Vector2, center: Vector2, bounds: Rect2, animated: bool) -> void:
		var font := get_theme_default_font()
		size = Vector2(font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, PX).x + 44, 66)
		var room := bounds.grow(-8)
		position = (center - size * 0.5).clamp(room.position, room.end - size)
		_text = text
		accessibility_name = text
		_tip = mouth - position
		pivot_offset = _tip.clamp(Vector2.ZERO, size)
		scale = Vector2.ONE
		show()
		queue_redraw()
		if _pop:
			_pop.kill()
		if animated and not Quality3D.reduced_motion():
			scale = Vector2.ONE * 0.3
			_pop = create_tween()
			_pop.tween_property(self, "scale", Vector2.ONE, 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	func _draw() -> void:
		var middle := size * 0.5
		var toward := (_tip - middle).normalized()
		var side := toward.orthogonal() * 13.0
		var root := middle + toward * minf(size.y * 0.5, middle.distance_to(_tip))
		root = root.clamp(Vector2(24, 12), size - Vector2(24, 12))
		var tail := PackedVector2Array([root - side, _tip, root + side])
		var box := TableStyle.plate(TableStyle.CREAM, TableStyle.DARK, 22)
		draw_style_box(box, Rect2(Vector2.ZERO, size))
		draw_colored_polygon(tail, TableStyle.CREAM)
		draw_polyline(tail, TableStyle.DARK, 2.0, true)
		draw_rect(Rect2(root - Vector2(14, 14), Vector2(28, 28)).intersection(Rect2(Vector2(6, 6), size - Vector2(12, 12))), TableStyle.CREAM)
		Ink.line(self, _text, middle, size.x - 20, PX, TableStyle.DARK)
