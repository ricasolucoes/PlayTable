extends Control

## A mesma arte de convés na ficha de preparação e na lista de alvos.
const ATLAS := preload("res://shared/assets/batalha_naval/frota.png")
## Folha RGBA original. As margens isolam as peças sem ler pixels na CPU.
const REGIONS := {
	"SHIP_CARRIER": Rect2(20, 0, 1210, 348),
	"SHIP_BATTLESHIP": Rect2(65, 374, 1123, 232),
	"SHIP_CRUISER": Rect2(132, 621, 987, 193),
	"SHIP_SUBMARINE": Rect2(157, 826, 938, 228),
	"SHIP_DESTROYER": Rect2(289, 1058, 671, 177),
}

var ship: Dictionary
var ink := UIKit.TEXTO_FRACO
var sunk := false
var horizontal := false


func _init(definition: Dictionary, in_battle := false) -> void:
	ship = definition
	horizontal = in_battle
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


static func region(ship_name: String) -> Rect2:
	return REGIONS[ship_name]


func paint(color: Color, destroyed := false) -> void:
	ink = color
	sunk = destroyed
	queue_redraw()


func _draw() -> void:
	var count := int(ship["size"])
	var pos := size * Vector2(0.28, 0.5) if horizontal else size * Vector2(0.5, 0.39)
	var rect := region(ship["name"])
	var width := minf(size.x * (0.51 if horizontal else 0.88), size.y * 2.6)
	width *= 0.58 + 0.084 * count
	var box := Vector2(width, minf(size.y * 0.58, width * rect.size.y / rect.size.x * 1.2))
	draw_texture_rect_region(ATLAS, Rect2(pos - box * 0.5, box), rect,
		Color(1.12, 1.1, 1.06, 0.42 if sunk else 1.0))

	var center := size * Vector2(0.78, 0.5) if horizontal else size * Vector2(0.5, 0.79)
	var unit := minf(size.x * (0.075 if horizontal else 0.14), 18.0)
	var block := Vector2(unit - 3, unit * 0.59)
	for i in count:
		var p := center + Vector2.RIGHT * unit * (i - (count - 1) * 0.5)
		draw_rect(Rect2(p - block * 0.5, block), ink)
	if sunk:
		draw_line(Vector2(6, pos.y), Vector2(size.x - 6, pos.y), Color("ff9873"), 3.0, true)
