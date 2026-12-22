extends RefCounted

## O material do Stop: prancheta com folha pautada, ficha da letra, relógio e
## marcas de caneta. Só desenho; a partida continua em Game.gd.

const PAPER := Color("f8f1df")
const RULE := Color("a9c1d6")
const MARGIN := Color("cf5a4e")
const INK := Color("20345e")
const PENCIL := Color("675844")
const PASS_INK := Color("1f6b45")
const FAIL_INK := Color("b3322a")
const WOOD := Color("8a5a34")


## Prancheta. O conteúdo entra em `page`, já dentro das margens do papel.
class Sheet extends MarginContainer:
	const EDGE := 14.0
	const CLIP := 30.0
	const LINE := 38.0
	var page := VBoxContainer.new()

	func _init() -> void:
		mouse_filter = MOUSE_FILTER_PASS
		size_flags_horizontal = SIZE_EXPAND_FILL
		add_theme_constant_override("margin_left", 40)
		add_theme_constant_override("margin_right", 30)
		add_theme_constant_override("margin_top", 62)
		add_theme_constant_override("margin_bottom", 34)
		page.add_theme_constant_override("separation", 12)
		page.mouse_filter = MOUSE_FILTER_PASS
		add_child(page)
		resized.connect(queue_redraw)

	func _draw() -> void:
		var board := StyleBoxFlat.new()
		board.bg_color = WOOD
		board.border_color = WOOD.darkened(0.35)
		board.border_width_bottom = 6
		board.set_corner_radius_all(18)
		board.shadow_color = Color(0, 0, 0, 0.42)
		board.shadow_size = 12
		board.shadow_offset = Vector2(5, 10)
		draw_style_box(board, Rect2(Vector2(0, 12), size - Vector2(0, 12)))
		var area := Rect2(EDGE, CLIP, size.x - EDGE * 2, size.y - CLIP - EDGE - 4)
		# Folhas de baixo do bloco.
		draw_rect(Rect2(area.position + Vector2(4, 4), area.size), PAPER.darkened(0.28))
		draw_rect(Rect2(area.position + Vector2(2, 2), area.size), PAPER.darkened(0.12))
		draw_rect(area, PAPER)
		var y := area.position.y + LINE * 1.6
		while y < area.end.y - 6:
			draw_line(Vector2(area.position.x, y), Vector2(area.end.x, y), Color(RULE, 0.5), 1.5)
			y += LINE
		var x := area.position.x + 15
		draw_line(Vector2(x, area.position.y), Vector2(x, area.end.y), Color(MARGIN, 0.6), 2)
		var clip := StyleBoxFlat.new()
		clip.bg_color = Color("b9b4aa")
		clip.border_color = Color("6e6a63")
		clip.border_width_bottom = 4
		clip.set_corner_radius_all(9)
		clip.shadow_color = Color(0, 0, 0, 0.35)
		clip.shadow_size = 4
		clip.shadow_offset = Vector2(0, 4)
		draw_style_box(clip, Rect2(size.x * 0.5 - 34, 0, 68, 30))
		draw_style_box(clip, Rect2(size.x * 0.5 - 92, 16, 184, 28))
		draw_circle(Vector2(size.x * 0.5, 15), 7, Color("6e6a63"), true, -1, true)


## Ficha da letra. Gira trocando de letra e para na sorteada.
class LetterChip extends Control:
	const ALPHABET := "ABCDEFGILMNOPRSTV"
	var letter := "?"
	var tone: Color = TableStyle.CHIPS[0]
	## Meias voltas dadas; a parte fracionária é o giro no ar.
	var spin := 0.0:
		set(value):
			spin = value
			queue_redraw()

	func _init(px := 128.0) -> void:
		custom_minimum_size = Vector2(px, px * 1.06)
		mouse_filter = MOUSE_FILTER_IGNORE

	func roll(to: String, seconds: float) -> void:
		letter = to
		spin = 0.0
		accessibility_name = to
		create_tween().tween_property(self, "spin", 9.0, seconds).set_trans(
			Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

	func _draw() -> void:
		var r := minf(size.x, size.y / 1.06) * 0.47
		var squash := maxf(absf(cos(spin * PI)), 0.08)
		var hop := absf(sin(spin * PI)) * r * 0.10
		var at := Vector2(size.x * 0.5, size.y * 0.48 - hop)
		var flat := Vector2(1, squash)
		draw_set_transform(Vector2(at.x + r * 0.05, size.y * 0.54), 0, flat)
		draw_circle(Vector2.ZERO, r * 1.03, Color(0, 0, 0, 0.3), true, -1, true)
		draw_set_transform(at + Vector2(0, r * 0.09), 0, flat)
		draw_circle(Vector2.ZERO, r, tone.darkened(0.5), true, -1, true)
		draw_set_transform(at, 0, flat)
		draw_circle(Vector2.ZERO, r, tone, true, -1, true)
		for i in 8:
			var dir := Vector2.UP.rotated(i * TAU / 8.0)
			draw_line(dir * r * 0.82, dir * r * 0.985, PAPER, r * 0.24, true)
		draw_circle(Vector2.ZERO, r * 0.73, PAPER, true, -1, true)
		draw_circle(Vector2.ZERO, r * 0.73, TableStyle.BRASS, false, maxf(2, r * 0.04), true)
		var step := roundi(spin)
		var shown := letter
		if spin < 8.5 and spin > 0.0:
			shown = ALPHABET[(step * 5 + letter.unicode_at(0)) % ALPHABET.length()]
		var font := ThemeDB.fallback_font
		var px := maxi(8, int(r * 1.05))
		var base := (font.get_ascent(px) - font.get_descent(px)) * 0.5
		draw_string_outline(font, Vector2(-r, base), shown, HORIZONTAL_ALIGNMENT_CENTER, r * 2, px, maxi(1, int(r * 0.05)), INK)
		draw_string(font, Vector2(-r, base), shown, HORIZONTAL_ALIGNMENT_CENTER, r * 2, px, INK)
		draw_set_transform(Vector2.ZERO)


## O anel se fecha com o tempo. No fim engrossa além de mudar de cor.
class Clock extends Control:
	var share := 1.0
	var seconds := 0

	func _init(px := 104.0) -> void:
		custom_minimum_size = Vector2(px, px)
		size_flags_vertical = SIZE_SHRINK_CENTER
		mouse_filter = MOUSE_FILTER_IGNORE

	func show_time(left: int, fraction: float) -> void:
		seconds = left
		share = clampf(fraction, 0.0, 1.0)
		queue_redraw()

	func _draw() -> void:
		var r := minf(size.x, size.y) * 0.42
		var at := size * 0.5
		var hurry := seconds <= 5
		var tone := FAIL_INK if hurry else INK
		draw_arc(at, r, 0, TAU, 64, Color(RULE, 0.8), 6, true)
		if share > 0.0:
			draw_arc(at, r, -PI * 0.5, -PI * 0.5 + TAU * share, 64, tone, 11 if hurry else 7, true)
		var font := ThemeDB.fallback_font
		var px := int(r * 0.85)
		var base := (font.get_ascent(px) - font.get_descent(px)) * 0.5
		draw_string(font, at + Vector2(-r, base), str(seconds), HORIZONTAL_ALIGNMENT_CENTER, r * 2, px, tone)


## Certo, errado ou vazio, a caneta: cada um com sua forma.
class PenMark extends Control:
	var kind := 0:
		set(value):
			kind = value
			queue_redraw()

	func _init(px := 50.0) -> void:
		custom_minimum_size = Vector2(px, px)
		size_flags_vertical = SIZE_SHRINK_CENTER
		mouse_filter = MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.42
		match kind:
			1:
				draw_circle(c, r, PASS_INK, false, 3, true)
				draw_polyline(PackedVector2Array([c + Vector2(-0.45, 0.02) * r, c + Vector2(-0.1, 0.4) * r,
					c + Vector2(0.55, -0.45) * r]), PASS_INK, 5, true)
			2:
				for dir: Vector2 in [Vector2(0.65, 0.65), Vector2(0.65, -0.65)]:
					draw_line(c - dir * r, c + dir * r, FAIL_INK, 5, true)
			_:
				draw_line(c - Vector2(r * 0.6, 0), c + Vector2(r * 0.6, 0), PENCIL, 4, true)


## Uma pessoa na fila do aparelho: entregou, é a vez ou ainda espera.
class Turn extends Control:
	var number := 1
	var stage := 0

	func _init(n: int, now: int) -> void:
		number = n
		stage = now
		custom_minimum_size = Vector2(76, 76)
		mouse_filter = MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size * 0.5
		var r := 34.0 if stage == 1 else 26.0
		draw_circle(c, r, [PASS_INK, TableStyle.AMBER, PAPER.darkened(0.08)][stage], true, -1, true)
		draw_circle(c, r, INK if stage == 1 else PENCIL, false, 4 if stage == 1 else 2, true)
		if stage == 0:
			draw_polyline(PackedVector2Array([c + Vector2(-11, 1), c + Vector2(-3, 10), c + Vector2(13, -9)]), PAPER, 5, true)
			return
		var font := ThemeDB.fallback_font
		var px := 34 if stage == 1 else 26
		draw_string(font, c + Vector2(-r, px * 0.36), str(number), HORIZONTAL_ALIGNMENT_CENTER, r * 2, px, INK)


## Lápis largado sobre a mesa ou a folha.
static func draw_pencil(ci: CanvasItem, tip: Vector2, tail: Vector2, thick: float) -> void:
	var along := (tail - tip).normalized()
	var side := along.orthogonal() * thick * 0.5
	var neck := tip + along * thick * 1.7
	var end := tail - along * thick * 1.5
	var drop := Vector2(thick * 0.25, thick * 0.45)
	ci.draw_colored_polygon(PackedVector2Array([tip + drop, neck + side + drop, tail + side + drop, tail - side + drop, neck - side + drop]), Color(0, 0, 0, 0.28))
	ci.draw_colored_polygon(PackedVector2Array([tip, neck + side, neck - side]), Color("e6c08c"))
	ci.draw_colored_polygon(PackedVector2Array([tip, tip.lerp(neck + side, 0.35), tip.lerp(neck - side, 0.35)]), Color("2b2a2c"))
	ci.draw_colored_polygon(PackedVector2Array([neck + side, end + side, end - side, neck - side]), Color("d99a26"))
	ci.draw_colored_polygon(PackedVector2Array([neck + side * 0.35, end + side * 0.35, end - side * 0.35, neck - side * 0.35]), Color("f0b945"))
	ci.draw_colored_polygon(PackedVector2Array([end + side, end + along * thick * 0.6 + side, end + along * thick * 0.6 - side, end - side]), Color("b9b4aa"))
	ci.draw_colored_polygon(PackedVector2Array([end + along * thick * 0.6 + side, tail + side, tail - side, end + along * thick * 0.6 - side]), Color("cf6f73"))
