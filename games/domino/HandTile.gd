extends Control

## A pedra da mão, em pé na borda da mesa. A que encaixa fica um pouco mais alta;
## a escolhida sobe mais e ganha friso de latão.

const RAISE := 16.0
const PICKED := 30.0
const EDGE := 9.0

@export var value_a := 0
@export var value_b := 0
@export var lift := 0.0:
	set(value):
		lift = value
		queue_redraw()
@export var selected := false:
	set(value):
		if value != selected:
			selected = value
			_settle()
			queue_redraw()
@export var playable := false

var _rise: Tween


func setup(a: int, b: int) -> void:
	value_a = a
	value_b = b
	accessibility_name = "%d–%d" % [a, b]


## Vai para a altura do estado atual; `from` diz de onde a pedra parte.
func _settle(from := lift) -> void:
	var goal := PICKED if selected else (RAISE if playable else 0.0)
	if _rise != null:
		_rise.kill()
	lift = from
	if not is_inside_tree() or Quality3D.reduced_motion():
		lift = goal
		return
	_rise = create_tween()
	_rise.tween_property(self, "lift", goal, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func show_state(can_play: bool, picked: bool, was: float) -> void:
	playable = can_play
	selected = picked
	_settle(was)


func _draw() -> void:
	var body := Rect2(1, PICKED - lift, size.x - 2, size.y - PICKED - EDGE)
	var radius := roundi(size.x * 0.13)
	var wood := _box(Color("54301d"), radius)
	wood.shadow_color = Color(0, 0, 0, 0.45)
	wood.shadow_size = 7
	wood.shadow_offset = Vector2(0, 5)
	draw_style_box(wood, Rect2(body.position, body.size + Vector2(0, EDGE)))
	draw_style_box(_box(Color("b9a47c"), radius), Rect2(body.position, body.size + Vector2(0, EDGE * 0.45)))
	var face := _box(Color("f1e6cd"), radius)
	face.border_color = TableStyle.GOLD if selected else Color("fffaf0")
	face.set_border_width_all(4 if selected else 2)
	draw_style_box(face, body)
	var middle := body.get_center()
	var reach := body.size.x * 0.36
	draw_line(middle - Vector2(reach, 0), middle + Vector2(reach, 0), Color("8f7b5c"), 3.0)
	draw_line(middle + Vector2(-reach, 2), middle + Vector2(reach, 2), Color("fffaf0"), 1.5)
	draw_circle(middle, 6.5, Color("7a5426"), true, -1, true)
	draw_circle(middle - Vector2(0, 0.8), 5.2, Color("d9a94e"), true, -1, true)
	draw_circle(middle - Vector2(1.4, 2.2), 1.8, Color("fff0bd"), true, -1, true)
	for half in [[value_a, -0.25], [value_b, 0.25]]:
		var center := middle + Vector2(0, body.size.y * half[1])
		for slot: Vector2 in DominoTile2D.LAYOUT[clampi(half[0], 0, 6)]:
			_hole(center + slot * Vector2(body.size.x * 0.27, body.size.y * 0.145), size.x * 0.088)


func _hole(at: Vector2, radius: float) -> void:
	draw_circle(at + Vector2(0, 1.6), radius, Color("fffdf4"), true, -1, true)
	draw_circle(at, radius, Color("17100e"), true, -1, true)
	draw_circle(at + Vector2(0, radius * 0.22), radius * 0.66, Color("3b2a22"), true, -1, true)


func _box(color: Color, radius: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(radius)
	return box
