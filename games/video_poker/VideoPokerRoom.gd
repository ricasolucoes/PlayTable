extends Control

## O cenário fica atrás dos nós 3D. O recorte central preserva as proporções da
## crupiê em telas largas. Em telefones altos, só o feltro ganha altura.
const PORTRAIT := preload("res://shared/assets/poker/sala.png")
const WIDE := preload("res://shared/assets/poker/sala_ampla.png")

var _texture: Texture2D
var _area: Rect2


func arrange(area: Rect2) -> float:
	_area = area
	var wide := area.size.x > area.size.y * 0.88
	_texture = WIDE if wide else PORTRAIT
	queue_redraw()
	# Fim da bandeja nas duas ilustrações.
	if wide:
		return area.position.y + area.size.y * 0.39
	return area.position.y + minf(area.size.y, area.size.x * 1.5) * 0.45


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("120d10"))
	if not _texture or not _area.has_area():
		return
	var src := _texture.get_size()
	var dst := _area.size
	draw_set_transform(_area.position)
	var ratio := minf(dst.x / src.x, dst.y / src.y)
	if _texture == WIDE and dst.x < src.x * dst.y / src.y:
		# Tablet quase quadrado. Corta a sala pelas laterais, sem cortar o rosto.
		var width := dst.x * src.y / dst.y
		draw_texture_rect_region(_texture, Rect2(Vector2.ZERO, dst),
			Rect2((src.x - width) * 0.5, 0, width, src.y))
	elif dst.y / src.y > dst.x / src.x:
		var top := src.y * 0.46
		var bottom := src.y * 0.24
		draw_texture_rect_region(_texture, Rect2(0, 0, dst.x, top * ratio), Rect2(0, 0, src.x, top))
		draw_texture_rect_region(_texture, Rect2(0, top * ratio, dst.x, dst.y - (top + bottom) * ratio),
			Rect2(0, top, src.x, src.y - top - bottom))
		draw_texture_rect_region(_texture, Rect2(0, dst.y - bottom * ratio, dst.x, bottom * ratio),
			Rect2(0, src.y - bottom, src.x, bottom))
	else:
		var edge := src.x * (0.32 if _texture == WIDE else 0.23)
		var center := src.x - 2 * edge
		var side := (dst.x - center * ratio) * 0.5
		draw_texture_rect_region(_texture, Rect2(0, 0, side, dst.y), Rect2(0, 0, edge, src.y))
		draw_texture_rect_region(_texture, Rect2(side, 0, center * ratio, dst.y), Rect2(edge, 0, center, src.y))
		draw_texture_rect_region(_texture, Rect2(dst.x - side, 0, side, dst.y),
			Rect2(src.x - edge, 0, edge, src.y))
