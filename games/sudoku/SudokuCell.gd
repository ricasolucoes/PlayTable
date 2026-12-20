class_name SudokuCell
extends Button

signal cell_clicked(row: int, col: int)

var row: int
var col: int
var is_fixed: bool = false
var value: int = 0
var notes: Array = []

var conflict := false
var active := false

func _ready() -> void:
	pressed.connect(_on_pressed)

func setup(r: int, c: int) -> void:
	row = r
	col = c

func set_fixed_value(v: int) -> void:
	is_fixed = true
	value = v
	text = str(v)
	highlight(false)

func set_user_value(v: int) -> void:
	if is_fixed:
		return
	disabled = false
	value = v
	text = str(v) if v else ""
	queue_redraw()

func toggle_note(n: int) -> void:
	if is_fixed or value != 0:
		return
	if notes.has(n):
		notes.erase(n)
	else:
		notes.append(n)
	notes.sort()
	queue_redraw()

func highlight(selected: bool, is_error: bool = false) -> void:
	active = selected
	conflict = is_error
	var color := Color.WHITE if is_fixed else Color(1, 0.85, 0.25)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		add_theme_color_override(state, Color("ff8585") if conflict else color)
	queue_redraw()

func _draw() -> void:
	if active:
		draw_rect(Rect2(Vector2.ZERO, size).grow(-2), Color("ffcd58"), false, 3)
	if conflict:
		var point := Vector2(size.x - 9, 10)
		draw_line(point - Vector2(0, 4), point + Vector2(0, 2), Color.SALMON, 3)
		draw_circle(point + Vector2(0, 6), 1.7, Color.SALMON)
	if value == 0 and not notes.is_empty():
		var font := get_theme_font("font")
		var step := size / 3
		var body := int(step.y * 0.83)
		for n: int in notes:
			var center := (Vector2((n - 1) % 3, (n - 1) / 3) + Vector2.ONE * 0.5) * step
			draw_string(font, center + Vector2(-step.x / 2, body * 0.35), str(n),
					HORIZONTAL_ALIGNMENT_CENTER, step.x, body, Color.LIGHT_SKY_BLUE)

func _on_pressed() -> void:
	cell_clicked.emit(row, col)
