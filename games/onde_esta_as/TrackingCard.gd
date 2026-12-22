extends JogosTapButton

## Uma das três cartas da crupiê: papel com espessura, sombra que acompanha a
## altura e giro em perspectiva. A face é fotografada uma vez numa textura e o shader
## só a projeta; a sombra continua no tampo.

## Pixels da textura por pixel de tela, para o índice não borrar.
const DETAIL := 2.0
## Quanto do dobro da largura a perspectiva enxerga; igual ao do shader.
const DEPTH := 2.2
const TURN := preload("res://games/onde_esta_as/card_turn.gdshader")

var face: int:
	set(value):
		face = value
		_photograph()
var up := true:
	set(value):
		up = value
		_photograph()
var marked := false:
	set(value):
		marked = value
		_repaint()
## O ás que a pessoa deixou passar.
var missed := false:
	set(value):
		missed = value
		_repaint()
## Giro em torno do eixo vertical, em radianos. A face troca em 90 graus.
var turn := 0.0:
	set(value):
		turn = value
		_paint.set_shader_parameter("turn", turn)
		queue_redraw()
## 0 encostada no feltro, 1 no alto da troca.
var lift := 0.0:
	set(value):
		lift = value
		queue_redraw()

var _sheet := TextureRect.new()
var _studio := SubViewport.new()
var _print := Control.new()
var _badge := Control.new()
var _paint := ShaderMaterial.new()
var _box := StyleBoxFlat.new()


func _init() -> void:
	flat = true
	focus_mode = FOCUS_ALL
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())
	_paint.shader = TURN
	_sheet.material = _paint
	_sheet.texture = _studio.get_texture()
	_sheet.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_studio.transparent_bg = true
	_studio.disable_3d = true
	_studio.render_target_update_mode = SubViewport.UPDATE_ONCE
	_print.draw.connect(_draw_print)
	_studio.add_child(_print)
	add_child(_studio)
	_badge.draw.connect(_draw_badge)
	for layer: Control in [_sheet, _badge]:
		layer.mouse_filter = MOUSE_FILTER_IGNORE
		layer.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		add_child(layer)
	resized.connect(_photograph)
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)


func _photograph() -> void:
	_paint.set_shader_parameter("extent", size)
	_studio.size = Vector2i((size * DETAIL).ceil()).max(Vector2i(2, 2))
	_print.size = size * DETAIL
	_print.queue_redraw()
	_studio.render_target_update_mode = SubViewport.UPDATE_ONCE


## Um canto da carta girada, na mesma projeção do shader.
func _corner(x: float, y: float) -> Vector2:
	var depth := 1.0 + x * sin(turn) / (size.x * DEPTH)
	return size * 0.5 + Vector2(x * cos(turn), y) / depth


func _repaint() -> void:
	queue_redraw()
	_badge.queue_redraw()


func _draw() -> void:
	var radius := int(size.x * 0.07)
	var thick := size.x * 0.035
	var wide := maxf(size.x * absf(cos(turn)), thick)
	var area := Rect2((size.x - wide) * 0.5, 0, wide, size.y)
	_box.set_corner_radius_all(mini(radius, int(wide * 0.5)))
	_box.border_color = Color.TRANSPARENT
	_box.set_border_width_all(0)
	_box.bg_color = Color(0, 0, 0, 0.36 - 0.12 * lift)
	_box.shadow_color = Color(0, 0, 0, 0.30 - 0.10 * lift)
	_box.shadow_size = int(size.x * (0.05 + 0.07 * lift))
	var drop := Vector2(0.03 + 0.10 * lift, 0.06 + 0.22 * lift) * size.x
	draw_style_box(_box, Rect2(area.position + drop, area.size))
	if turn != 0.0:
		var half := size * 0.5
		var side := PackedVector2Array([_corner(-half.x, -half.y), _corner(half.x, -half.y),
			_corner(half.x, half.y), _corner(-half.x, half.y)])
		for i in 4:
			side[i] += Vector2(thick * 0.6 * signf(turn), thick * 0.4)
		if absf(cos(turn)) > 0.02:
			draw_colored_polygon(side, Color("9c8f78"))
		return
	_box.shadow_size = 0
	_box.bg_color = Color("9c8f78")
	draw_style_box(_box, Rect2(area.position + Vector2(0, thick), area.size))
	_box.bg_color = Color("d9cdb4")
	draw_style_box(_box, Rect2(area.position + Vector2(0, thick * 0.5), area.size))
	var rim := Color.TRANSPARENT
	if marked:
		rim = TableStyle.GREEN if face == 0 else TableStyle.RED
	elif missed or (has_focus() and not disabled):
		rim = TableStyle.GOLD
	if rim.a > 0.0:
		_box.set_corner_radius_all(radius + 6)
		_box.bg_color = rim
		draw_style_box(_box, area.grow(7))


func _draw_print() -> void:
	var area := Rect2(Vector2.ZERO, _print.size)
	if up:
		CardArt2D.draw_face(_print, area, ["A", "7", "K"][face], ["S", "H", "D"][face])
	else:
		CardArt2D.draw_back(_print, area)


## Certo e errado mudam de forma além da cor.
func _draw_badge() -> void:
	if not marked:
		return
	var r := size.x * 0.19
	var at := Vector2(size.x * 0.5, -r * 0.35)
	draw_mark(_badge, at, r, face == 0)


static func draw_mark(ci: CanvasItem, at: Vector2, r: float, hit: bool) -> void:
	var tone := TableStyle.GREEN if hit else TableStyle.RED
	if hit:
		ci.draw_circle(at, r, TableStyle.DARK, true, -1, true)
		ci.draw_circle(at, r * 0.86, tone, true, -1, true)
		ci.draw_polyline(PackedVector2Array([at + Vector2(-0.42, 0.02) * r,
			at + Vector2(-0.10, 0.36) * r, at + Vector2(0.46, -0.32) * r]), TableStyle.DARK, r * 0.2, true)
		return
	for ring: Array in [[r * 1.12, TableStyle.DARK], [r * 0.95, tone]]:
		var side: float = ring[0]
		ci.draw_colored_polygon(PackedVector2Array([at + Vector2(0, -side), at + Vector2(side, 0),
			at + Vector2(0, side), at + Vector2(-side, 0)]), ring[1])
	for dir: Vector2 in [Vector2(1, 1), Vector2(1, -1)]:
		ci.draw_line(at - dir * r * 0.27, at + dir * r * 0.27, TableStyle.DARK, r * 0.2, true)
