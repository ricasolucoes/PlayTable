extends Button

## Tecla do Sudoku: número com quantos ainda faltam, borracha ou lápis.

enum Kind { NUMBER, ERASER, PENCIL }

var kind := Kind.NUMBER
var number := 0
var missing := 9
var notes := false


func setup(role: Kind, digit := 0) -> void:
	kind = role
	number = digit
	if digit:
		accessibility_name = str(digit)
	TableStyle.style_button(self)


func refresh(left: int, notes_on: bool) -> void:
	missing = left
	notes = notes_on
	queue_redraw()


func _draw() -> void:
	var color := get_theme_color("font_disabled_color" if disabled else "font_color")
	match kind:
		Kind.NUMBER: _draw_number(color)
		Kind.ERASER: _draw_eraser(color)
		Kind.PENCIL: _draw_pencil(TableStyle.DARK if button_pressed else TableStyle.CREAM)


func _draw_number(color: Color) -> void:
	var font := get_theme_font("font")
	var done := missing <= 0
	var body := int(minf(size.y * 0.50, 56.0))
	if done:
		color.a = 0.45
	var digit: Font = SudokuCell.written_font() if notes and SudokuCell.written_font() else font
	if notes:
		body = int(body * 0.68)
	draw_string(digit, Vector2(0, size.y * 0.37 + body * 0.36), str(number), HORIZONTAL_ALIGNMENT_CENTER, size.x, body, color)
	var base := size.y * 0.77
	if done:
		var c := Vector2(size.x * 0.5, base)
		draw_polyline(PackedVector2Array([c + Vector2(-9, 0), c + Vector2(-2, 7), c + Vector2(11, -8)]), TableStyle.GREEN, 3.5, true)
	else:
		draw_string(font, Vector2(0, base + 9.0), str(missing), HORIZONTAL_ALIGNMENT_CENTER, size.x, 26,
			Color(TableStyle.GOLD, 0.65 if disabled else 1.0))


func _draw_eraser(color: Color) -> void:
	var u := minf(minf(size.x, size.y) * 0.46, 50.0) / 24.0
	var o := size * 0.5 - Vector2.ONE * 12.0 * u
	draw_polyline(_path(o, u, [Vector2(8, 5), Vector2(23, 5), Vector2(23, 19), Vector2(8, 19), Vector2(1, 12), Vector2(8, 5)]), color, 2.3 * u, true)
	draw_line(o + Vector2(11.5, 8.5) * u, o + Vector2(18.5, 15.5) * u, color, 2.3 * u, true)
	draw_line(o + Vector2(18.5, 8.5) * u, o + Vector2(11.5, 15.5) * u, color, 2.3 * u, true)


func _draw_pencil(color: Color) -> void:
	var u := minf(minf(size.x, size.y) * 0.50, 58.0) / 24.0
	var o := size * 0.5 - Vector2.ONE * 12.0 * u
	draw_polyline(_path(o, u, [Vector2(2.5, 21.5), Vector2(4, 15), Vector2(16.5, 2.5), Vector2(21.5, 7.5), Vector2(9, 20), Vector2(2.5, 21.5)]), color, 2.3 * u, true)
	draw_line(o + Vector2(13, 6) * u, o + Vector2(18, 11) * u, color, 2.3 * u, true)


func _path(origin: Vector2, unit: float, points: Array) -> PackedVector2Array:
	var path := PackedVector2Array()
	for p: Vector2 in points:
		path.append(origin + p * unit)
	return path
