extends "res://shared/social/truco/TrucoCard.gd"

## Uma carta colorida sobre a mesa. O valor é "tipo|cor", ou "?" de costas. Voo e
## pose vêm da carta do truco.
##
## Cada cor tem um símbolo nos dois cantos livres da face: vermelho, triângulo;
## azul, círculo; verde, quadrado; amarelo, losango. É o mesmo do marcador da
## mesa e da escolha do curinga, para a cor não depender só da cor.

const RAIO_DO_SIMBOLO := 0.085


static func valor_de(carta: Card) -> String:
	return "%s|%s" % [UnoCardArt2D.kind_key(carta), UnoCardArt2D.color_key(carta.color_type)]


static func pintar(ci: CanvasItem, rect: Rect2, face: String, destaque := false) -> void:
	var w := rect.size.x
	var papel := StyleBoxFlat.new()
	papel.bg_color = UnoCardArt2D.PAPER
	papel.set_corner_radius_all(roundi(w * 0.10))
	papel.shadow_color = Color(0, 0, 0, 0.38)
	papel.shadow_size = maxi(2, roundi(w * 0.05))
	papel.shadow_offset = Vector2(0, w * 0.035)
	if destaque:
		papel.border_color = TableStyle.GOLD
		papel.set_border_width_all(maxi(3, roundi(w * 0.03)))
		papel.set_expand_margin_all(papel.border_width_top)
	ci.draw_style_box(papel, rect)
	if face == "?":
		UnoCardArt2D.draw_back(ci, rect)
		return
	var cor := face.get_slice("|", 1)
	UnoCardArt2D.draw_face(ci, rect, face.get_slice("|", 0), cor)
	var canto := Vector2(rect.size.x * 0.80, rect.size.y * 0.13)
	simbolo(ci, rect.position + canto, w * RAIO_DO_SIMBOLO, cor, UnoCardArt2D.PAPER)
	simbolo(ci, rect.end - canto, w * RAIO_DO_SIMBOLO, cor, UnoCardArt2D.PAPER)


static func simbolo(ci: CanvasItem, centro: Vector2, raio: float, cor: String, tinta: Color) -> void:
	var pontos := PackedVector2Array()
	match cor:
		UnoCardArt2D.RED:
			pontos = [Vector2(0, -1.05), Vector2(1.05, 0.80), Vector2(-1.05, 0.80)]
		UnoCardArt2D.BLUE:
			ci.draw_circle(centro, raio, tinta, true, -1.0, true)
			return
		UnoCardArt2D.GREEN:
			pontos = [Vector2(-0.88, -0.88), Vector2(0.88, -0.88), Vector2(0.88, 0.88), Vector2(-0.88, 0.88)]
		UnoCardArt2D.YELLOW:
			pontos = [Vector2(0, -1.3), Vector2(0.82, 0), Vector2(0, 1.3), Vector2(-0.82, 0)]
		_:
			return
	for i in pontos.size():
		pontos[i] = centro + pontos[i] * raio
	ci.draw_colored_polygon(pontos, tinta)
	pontos.append(pontos[0])
	ci.draw_polyline(pontos, tinta, 1.0, true)


func _draw() -> void:
	pintar(self, Rect2(Vector2.ZERO, size), value, marked)
