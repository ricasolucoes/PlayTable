extends "res://shared/social/truco/TrucoCard.gd"

## Carta dos jogos de compra e descarte. Na fileira só aparece a ponta de cada
## uma, então o índice fica grande no canto e o naipe ocupa o resto.

## Largura a partir da qual a face desenhada da casa ainda é legível.
const FULL := 150.0

var tone := Color.WHITE:
	set(next):
		tone = next
		self_modulate = next


func _draw() -> void:
	face_on(self, Rect2(Vector2.ZERO, size), value, marked)


static func face_on(ci: CanvasItem, rect: Rect2, face: String, mark := false) -> void:
	var w := rect.size.x
	if face == "?" or w >= FULL:
		paint(ci, rect, face, mark)
		return
	var paper := StyleBoxFlat.new()
	paper.bg_color = CardArt2D.FACE_BG
	paper.set_corner_radius_all(roundi(w * 0.09))
	paper.shadow_color = Color(0, 0, 0, 0.42)
	paper.shadow_size = maxi(2, roundi(w * 0.05))
	paper.shadow_offset = Vector2(-1, w * 0.03)
	paper.border_color = TableStyle.GOLD if mark else CardArt2D.FACE_EDGE
	paper.set_border_width_all(maxi(3, roundi(w * 0.045)) if mark else maxi(1, roundi(w * 0.014)))
	if mark:
		paper.set_expand_margin_all(paper.border_width_top)
	ci.draw_style_box(paper, rect)
	var rank := face.left(-1)
	var suit := CardArt2D.suit_code(face.right(1))
	var ink := CardArt2D.ink_for(suit)
	var font := ThemeDB.fallback_font
	var px := maxi(8, roundi(w * (0.38 if rank.length() > 1 else 0.46)))
	var line := rect.position + Vector2(w * 0.02, w * 0.46)
	ci.draw_string_outline(font, line, rank, HORIZONTAL_ALIGNMENT_CENTER, w * 0.46, px, maxi(1, roundi(w * 0.02)), ink)
	ci.draw_string(font, line, rank, HORIZONTAL_ALIGNMENT_CENTER, w * 0.46, px, ink)
	CardArt2D.draw_suit(ci, Rect2(rect.position + Vector2(0.11, 0.54) * w, Vector2.ONE * w * 0.28), suit, ink)
	CardArt2D.draw_suit(ci, Rect2(rect.position + Vector2(0.40, 0.76) * w, Vector2.ONE * w * 0.52), suit, ink)
