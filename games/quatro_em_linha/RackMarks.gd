extends Control

## O que vai por cima da frente do painel: o placar gravado na travessa, com a
## ficha de cada lado, e o aro que pulsa nos furos da linha vencedora.

const Disc := preload("res://games/quatro_em_linha/Disc.gd")
const PLAQUE := Vector2(112, 30)
const PULSE := 0.95

var _scores := [0, 0]
var _turn := 0
var _cells: Array[Vector2i] = []
var _time := 0.0


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	set_process(false)
	for side in [1, 2]:
		var chip := Disc.new(side, 11.5)
		chip.position = _plaque(side).position + Vector2(22, PLAQUE.y * 0.5)
		add_child(chip)


func set_scores(first: int, second: int) -> void:
	_scores = [first, second]
	accessibility_name = "%d x %d" % _scores
	queue_redraw()


## 1 ou 2 acende a placa de quem joga; 0 apaga as duas.
func set_turn(side: int) -> void:
	_turn = side
	queue_redraw()


func show_line(cells: Array[Vector2i], animated: bool) -> void:
	_cells = cells
	_time = 0.0 if animated else INF
	set_process(animated)
	queue_redraw()


func clear_line() -> void:
	_cells = []
	set_process(false)
	queue_redraw()


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


func _plaque(side: int) -> Rect2:
	var rail := ConnectFourLayout.RAIL
	var offset := (-1 if side == 1 else 1) * (PLAQUE.x * 0.5 + 10.0)
	return Rect2(rail.get_center() + Vector2(offset, 0) - PLAQUE * 0.5, PLAQUE)


func _draw() -> void:
	var font := get_theme_default_font()
	for side in [1, 2]:
		var box := _plaque(side)
		var lit: bool = _turn == side
		draw_style_box(TableStyle.plate(Color("603025") if lit else TableStyle.NIGHT,
			TableStyle.GOLD if lit else TableStyle.BRASS, 9), box)
		var px := 26
		draw_string(font, Vector2(box.position.x + 40, box.get_center().y + (font.get_ascent(px) - font.get_descent(px)) * 0.5),
			str(_scores[side - 1]), HORIZONTAL_ALIGNMENT_CENTER, box.size.x - 48, px,
			TableStyle.GOLD if lit else TableStyle.CREAM)
	for i in _cells.size():
		_draw_ring(_cells[i], i)


## Os aros fecham em sequência ao longo da linha e depois respiram juntos.
func _draw_ring(cell: Vector2i, order: int) -> void:
	var closed := clampf((_time - order * 0.08) / 0.24, 0.0, 1.0)
	if closed <= 0.0:
		return
	var swell := 0.0 if is_inf(_time) else 0.5 - 0.5 * cos(maxf(_time - 0.6, 0.0) * TAU / PULSE)
	var center := ConnectFourLayout.cell_center(cell.x, cell.y)
	var radius := ConnectFourLayout.HOLE_RADIUS + 3.0
	var from := -PI * 0.5
	draw_arc(center, radius, from, from + TAU * closed, 56, Color(TableStyle.DARK, 0.85), 8.5 + 2.0 * swell, true)
	draw_arc(center, radius, from, from + TAU * closed, 56, TableStyle.GOLD.lerp(TableStyle.CREAM, swell), 4.5 + 2.0 * swell, true)
