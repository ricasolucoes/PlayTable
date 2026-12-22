extends Control

## O monte de pares de uma pessoa. A conta fica na barra ou na legenda do assento.

const TableStyle := preload("res://shared/table/TableStyle.gd")
const BACK := preload("res://shared/assets/cards/verso_cassino.png")
const CARD := Vector2(50, 66)

## Ao lado de um assento o lugar vazio fica marcado. Na faixa da placa o monte só
## aparece com o primeiro par: a moldura vazia parecia um botão solto.
var niche := false

var pairs := 0:
	set(value):
		pairs = value
		queue_redraw()


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	size = Vector2(100, 92)


## Centro da carta de cima, em coordenadas globais: é onde o par pousa.
func top_point() -> Vector2:
	return get_global_transform() * (_corner(mini(pairs, 8)) + CARD * 0.5)


func _corner(level: int) -> Vector2:
	return Vector2(4, size.y - CARD.y - 6 - level * 2.5)


func _draw() -> void:
	if pairs == 0 and niche:
		draw_style_box(TableStyle.plate(Color(0, 0, 0, 0.18), Color(TableStyle.BRASS, 0.55), 7), Rect2(_corner(0), CARD))
	for i in mini(pairs, 8):
		var card := TableStyle.plate(Color("f7efdc"), Color("b9a888"), 7)
		card.set_border_width_all(1)
		if i > 0:
			card.shadow_size = 0
		draw_style_box(card, Rect2(_corner(i), CARD))
	if pairs > 0:
		draw_texture_rect_region(BACK, Rect2(_corner(mini(pairs, 8) - 1), CARD).grow(-4), Rect2(40, 60, 220, 304))
