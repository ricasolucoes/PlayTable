extends Control

## A prancha: papel marfim encaixado numa moldura de nogueira. As casas são
## botões por cima; aqui ficam o papel, a moldura e as linhas.

const PAPER := preload("res://shared/assets/sudoku/papel_fundo.png")
const IVORY := Color("f6eedb")
const LINE := Color("2b201a")
const THIN := Color(0.36, 0.27, 0.19, 0.55)

var cell := 64.0
var gap := 5.0
var frame := 14.0
var _wood: Texture2D


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	texture_repeat = TEXTURE_REPEAT_ENABLED
	_wood = MaterialFactory3D.get_wood_walnut().albedo_texture


## `sheet` é o retângulo das 81 casas, nas coordenadas do pai.
func arrange(sheet: Rect2, cell_side: float, block_gap: float, frame_width: float) -> void:
	cell = cell_side
	gap = block_gap
	frame = frame_width
	position = sheet.position - Vector2.ONE * (frame + gap)
	size = sheet.size + Vector2.ONE * (frame + gap) * 2.0
	queue_redraw()


func _draw() -> void:
	var outer := Rect2(Vector2.ZERO, size)
	var inner := outer.grow(-frame)
	var shadow := StyleBoxFlat.new()
	shadow.bg_color = LINE
	shadow.set_corner_radius_all(5)
	shadow.shadow_color = Color(0, 0, 0, 0.50)
	shadow.shadow_size = 12
	shadow.shadow_offset = Vector2(0, 7)
	draw_style_box(shadow, outer)
	_draw_frame(outer, inner)
	draw_rect(inner, IVORY)
	draw_texture_rect(PAPER, inner, false, Color(1, 1, 1, 0.34))
	var sheet := inner.grow(-gap)
	var block := cell * 3.0 + gap
	for i in 9:
		if i % 2 == 1:
			draw_rect(Rect2(sheet.position + Vector2(i % 3, floori(i / 3.0)) * block, Vector2.ONE * cell * 3.0),
				Color(0.55, 0.38, 0.18, 0.05))
	for i in range(1, 9):
		var at := roundf(cell * i + floorf(i / 3.0) * gap)
		if i % 3 == 0:
			at -= gap
			draw_rect(Rect2(sheet.position + Vector2(at, 0), Vector2(gap, sheet.size.y)), LINE)
			draw_rect(Rect2(sheet.position + Vector2(0, at), Vector2(sheet.size.x, gap)), LINE)
		else:
			draw_rect(Rect2(sheet.position + Vector2(at - 1, 0), Vector2(2, sheet.size.y)), THIN)
			draw_rect(Rect2(sheet.position + Vector2(0, at - 1), Vector2(sheet.size.x, 2)), THIN)
	draw_rect(sheet.grow(gap * 0.5), LINE, false, gap)
	# A moldura fica mais alta que o papel: a sombra dela cai para dentro.
	draw_rect(Rect2(sheet.position, Vector2(sheet.size.x, 5)), Color(0, 0, 0, 0.13))
	draw_rect(Rect2(sheet.position, Vector2(4, sheet.size.y)), Color(0, 0, 0, 0.09))


## Quatro ripas com meia-esquadria, cada uma com o veio no próprio sentido.
func _draw_frame(outer: Rect2, inner: Rect2) -> void:
	var o := [outer.position, Vector2(outer.end.x, 0), outer.end, Vector2(0, outer.end.y)]
	var i := [inner.position, Vector2(inner.end.x, inner.position.y), inner.end, Vector2(inner.position.x, inner.end.y)]
	var light := [Color(2.7, 2.4, 2.1), Color(1.9, 1.7, 1.5), Color(1.6, 1.42, 1.25), Color(2.3, 2.05, 1.8)]
	for side in 4:
		var next := (side + 1) % 4
		var points := PackedVector2Array([o[side], o[next], i[next], i[side]])
		var uvs := PackedVector2Array()
		for p: Vector2 in points:
			uvs.append((p if side % 2 == 1 else Vector2(p.y, p.x)) / 260.0 + Vector2(side * 0.23, 0.0))
		draw_colored_polygon(points, light[side], uvs, _wood)
		draw_line(o[side], i[side], Color(0, 0, 0, 0.35), 1.5, true)
	draw_rect(outer.grow(-1), Color(1, 0.86, 0.66, 0.22), false, 2.0)
	draw_rect(inner.grow(1), Color(0, 0, 0, 0.45), false, 2.0)
