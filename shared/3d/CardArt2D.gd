class_name CardArt2D
extends RefCounted

## CardArt2D: Desenho vetorial de uma face de carta.
##
## Fica separado de quem usa: o atlas 3D chama estas funcoes dentro de um
## SubViewport, e qualquer HUD 2D pode chamar as mesmas para desenhar a mesma
## carta. Uma unica definicao do que e um "3 de copas" no aplicativo inteiro.
##
## Os naipes sao poligonos, nao glifos de fonte: assim a carta fica identica em
## qualquer sistema e nao depende de uma fonte ter o caractere.

const SUIT_SPADE := "S"
const SUIT_HEART := "H"
const SUIT_DIAMOND := "D"
const SUIT_CLUB := "C"

const RANKS: PackedStringArray = ["A", "2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K"]
const SUITS: PackedStringArray = [SUIT_SPADE, SUIT_HEART, SUIT_DIAMOND, SUIT_CLUB]
const SUIT_CODES := {"♠": SUIT_SPADE, "♥": SUIT_HEART, "♦": SUIT_DIAMOND, "♣": SUIT_CLUB}

## Fracao da carta que o indice de canto ocupa (largura, altura).
const INDEX_W := 0.34
const INDEX_H := 0.30

const INK_BLACK := Color(0.11, 0.12, 0.16)
const INK_RED := Color(0.74, 0.12, 0.15)
const FACE_BG := Color(0.975, 0.968, 0.945)
const FACE_EDGE := Color(0.80, 0.78, 0.73)

## Posicoes dos naipes no miolo, em coordenadas normalizadas (0..1).
## `y` negativo na tabela indica naipe invertido, como em um baralho de verdade.
const PIP_LAYOUT := {
	"A": [Vector2(0.5, 0.5)],
	"2": [Vector2(0.5, 0.20), Vector2(0.5, -0.80)],
	"3": [Vector2(0.5, 0.20), Vector2(0.5, 0.50), Vector2(0.5, -0.80)],
	"4": [Vector2(0.30, 0.20), Vector2(0.70, 0.20), Vector2(0.30, -0.80), Vector2(0.70, -0.80)],
	"5": [Vector2(0.30, 0.20), Vector2(0.70, 0.20), Vector2(0.5, 0.50),
		Vector2(0.30, -0.80), Vector2(0.70, -0.80)],
	"6": [Vector2(0.30, 0.20), Vector2(0.70, 0.20), Vector2(0.30, 0.50), Vector2(0.70, 0.50),
		Vector2(0.30, -0.80), Vector2(0.70, -0.80)],
	"7": [Vector2(0.30, 0.20), Vector2(0.70, 0.20), Vector2(0.5, 0.35), Vector2(0.30, 0.50),
		Vector2(0.70, 0.50), Vector2(0.30, -0.80), Vector2(0.70, -0.80)],
	"8": [Vector2(0.30, 0.20), Vector2(0.70, 0.20), Vector2(0.5, 0.35), Vector2(0.30, 0.50),
		Vector2(0.70, 0.50), Vector2(0.5, -0.65), Vector2(0.30, -0.80), Vector2(0.70, -0.80)],
	"9": [Vector2(0.30, 0.18), Vector2(0.70, 0.18), Vector2(0.30, 0.39), Vector2(0.70, 0.39),
		Vector2(0.5, 0.50), Vector2(0.30, -0.61), Vector2(0.70, -0.61),
		Vector2(0.30, -0.82), Vector2(0.70, -0.82)],
	"10": [Vector2(0.30, 0.18), Vector2(0.70, 0.18), Vector2(0.5, 0.285), Vector2(0.30, 0.39),
		Vector2(0.70, 0.39), Vector2(0.30, -0.61), Vector2(0.70, -0.61),
		Vector2(0.5, -0.715), Vector2(0.30, -0.82), Vector2(0.70, -0.82)],
}

## A HUD usa símbolos e o atlas usa letras. Nunca converta um ♥ no índice 0 (♠).
static func suit_code(suit: String) -> String:
	return SUIT_CODES.get(suit, suit)

static func is_red(suit: String) -> bool:
	suit = suit_code(suit)
	return suit == SUIT_HEART or suit == SUIT_DIAMOND

static func ink_for(suit: String) -> Color:
	return INK_RED if is_red(suit) else INK_BLACK

## Simbolo unicode do naipe, para HUD em texto.
static func suit_symbol(suit: String) -> String:
	match suit_code(suit):
		SUIT_HEART: return "♥"
		SUIT_DIAMOND: return "♦"
		SUIT_CLUB: return "♣"
		_: return "♠"

# ---------------------------------------------------------------------------
# Face
# ---------------------------------------------------------------------------

## Índice horizontal para cascatas. A carta seguinte pode cobrir o miolo
## inteiro sem esconder o naipe. O 10 usa a mesma altura dos outros números.
static func draw_table_face(ci: CanvasItem, rect: Rect2, rank: String, suit: String) -> void:
	if rect.size.x < 4.0 or rect.size.y < 4.0:
		return
	var ink := ink_for(suit)
	ci.draw_rect(rect, FACE_BG)
	var w := rect.size.x
	var h := rect.size.y
	var font := ThemeDB.fallback_font
	var px := roundi(w * 0.46)
	var start := rect.position + Vector2(w * 0.035, w * 0.394)
	var weight := maxi(1, roundi(w * 0.012))
	ci.draw_string_outline(font, start, rank, HORIZONTAL_ALIGNMENT_CENTER, w * 0.55, px, weight, ink)
	ci.draw_string(font, start, rank, HORIZONTAL_ALIGNMENT_CENTER, w * 0.55, px, ink)
	draw_suit(ci, Rect2(rect.position + Vector2(w * 0.60, w * 0.06), Vector2.ONE * w * 0.34), suit, ink)
	draw_suit(ci, Rect2(rect.position + Vector2(w * 0.18, h * 0.425), Vector2.ONE * w * 0.64), suit, ink)


## Desenha a face completa de uma carta dentro de `rect`.
static func draw_face(ci: CanvasItem, rect: Rect2, rank: String, suit: String) -> void:
	if rect.size.x < 150.0:
		draw_table_face(ci, rect, rank, suit)
		return
	var ink := ink_for(suit)
	_draw_card_base(ci, rect)

	# O indice do canto e o que se le no telefone: a carta na mesa tem ~100 px
	# de largura a meio metro do rosto, e o indice de 11% da altura saia com
	# ~12 px -- "nao da pra ver quase". Agora ele ocupa um quarto da altura, com
	# o naipe embaixo, e o miolo de naipes cede a faixa lateral para ele.
	var pad: float = rect.size.x * 0.055
	var corner_w: float = rect.size.x * INDEX_W
	var corner_h: float = rect.size.y * INDEX_H

	# Indice nos dois cantos opostos, como em um baralho real: a carta continua
	# legivel em leque, segura de qualquer lado.
	_draw_index(ci, Rect2(rect.position + Vector2(pad, pad),
		Vector2(corner_w, corner_h)), rank, suit, ink, false)
	_draw_index(ci, Rect2(rect.position + rect.size - Vector2(pad + corner_w, pad + corner_h),
		Vector2(corner_w, corner_h)), rank, suit, ink, true)

	var inner := Rect2(
		rect.position + Vector2(rect.size.x * 0.32, rect.size.y * 0.14),
		Vector2(rect.size.x * 0.36, rect.size.y * 0.72))

	if PIP_LAYOUT.has(rank):
		_draw_pips(ci, inner, rank, suit, ink)
	else:
		_draw_court(ci, inner, rank, suit, ink)

static func _draw_card_base(ci: CanvasItem, rect: Rect2) -> void:
	var radius: float = rect.size.x * 0.075
	ci.draw_rect(rect, FACE_BG, true)
	# Moldura interna fina: e o que faz a carta parecer impressa e nao um
	# retangulo branco.
	var inset: float = rect.size.x * 0.045
	ci.draw_rect(Rect2(rect.position + Vector2(inset, inset), rect.size - Vector2(inset, inset) * 2.0),
		FACE_EDGE, false, maxf(1.0, rect.size.x * 0.008))
	# Cantos arredondados desenhados como recortes do fundo.
	_round_corners(ci, rect, radius)

static func _round_corners(ci: CanvasItem, rect: Rect2, radius: float) -> void:
	var bg := Color(0, 0, 0, 0)
	var steps := 8
	for corner in 4:
		var cx: float = rect.position.x + (radius if corner % 2 == 0 else rect.size.x - radius)
		var cy: float = rect.position.y + (radius if corner < 2 else rect.size.y - radius)
		var centre := Vector2(cx, cy)
		var pts := PackedVector2Array()
		var ox: float = rect.position.x if corner % 2 == 0 else rect.position.x + rect.size.x
		var oy: float = rect.position.y if corner < 2 else rect.position.y + rect.size.y
		pts.append(Vector2(ox, oy))
		for i in range(steps + 1):
			var ang: float = PI * 0.5 * float(i) / float(steps)
			var dx: float = -cos(ang) if corner % 2 == 0 else cos(ang)
			var dy: float = -sin(ang) if corner < 2 else sin(ang)
			pts.append(centre + Vector2(dx, dy) * radius)
		ci.draw_colored_polygon(pts, bg)

## Indice de canto: valor grande e o naipe logo abaixo.
##
## O algarismo leva 64% da altura do canto e ganha um contorno da propria cor
## para engrossar o traco -- a fonte de sistema e fina demais para uma carta que
## aparece pequena. "10" e o unico valor de dois caracteres e encolhe para caber
## na mesma largura.
static func _draw_index(ci: CanvasItem, rect: Rect2, rank: String, suit: String,
		ink: Color, upside_down: bool) -> void:
	var font := ThemeDB.fallback_font
	var font_size: int = int(rect.size.y * 0.70)
	var label := rank
	var text_w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	if text_w > rect.size.x:
		font_size = int(float(font_size) * rect.size.x / text_w)
		text_w = font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var grossura: int = maxi(1, int(rect.size.y * 0.035))
	var linha_base := Vector2((rect.size.x - text_w) * 0.5, float(font_size) * 0.92)
	var naipe := Rect2(Vector2(rect.size.x * 0.22, rect.size.y * 0.68),
		Vector2(rect.size.x * 0.56, rect.size.y * 0.30))

	if upside_down:
		# Gira o proprio canvas para o indice de baixo, em vez de manter um
		# segundo conjunto de desenhos espelhados.
		var centre := rect.position + rect.size * 0.5
		ci.draw_set_transform(centre, PI, Vector2.ONE)
		var local := Rect2(-rect.size * 0.5, rect.size)
		ci.draw_string_outline(font, local.position + linha_base, label,
			HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, grossura, ink)
		ci.draw_string(font, local.position + linha_base, label,
			HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, ink)
		draw_suit(ci, Rect2(local.position + naipe.position, naipe.size), suit, ink)
		ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	else:
		ci.draw_string_outline(font, rect.position + linha_base, label,
			HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, grossura, ink)
		ci.draw_string(font, rect.position + linha_base, label,
			HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, ink)
		draw_suit(ci, Rect2(rect.position + naipe.position, naipe.size), suit, ink)

static func _draw_pips(ci: CanvasItem, inner: Rect2, rank: String, suit: String, ink: Color) -> void:
	var layout: Array = PIP_LAYOUT[rank]
	var pip_size := Vector2.ONE * inner.size.x * 0.32
	if rank == "A":
		pip_size = Vector2(inner.size.x * 0.85, inner.size.y * 0.34)

	for entry in layout:
		var p: Vector2 = entry
		var flipped: bool = p.y < 0.0
		var ny: float = absf(p.y)
		var centre := inner.position + Vector2(inner.size.x * p.x, inner.size.y * ny)
		var r := Rect2(centre - pip_size * 0.5, pip_size)
		if flipped:
			ci.draw_set_transform(centre, PI, Vector2.ONE)
			draw_suit(ci, Rect2(-pip_size * 0.5, pip_size), suit, ink)
			ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		else:
			draw_suit(ci, r, suit, ink)

## Figuras (J, Q, K): um brasao com a inicial, em vez de uma ilustracao
## detalhada que ficaria ilegivel no tamanho em que a carta aparece.
static func _draw_court(ci: CanvasItem, inner: Rect2, rank: String, suit: String, ink: Color) -> void:
	var centre := inner.position + inner.size * 0.5
	var w: float = inner.size.x
	var h: float = inner.size.y
	var gold := Color(0.78, 0.62, 0.26)

	var shield := PackedVector2Array([
		centre + Vector2(-w * 0.34, -h * 0.30),
		centre + Vector2(w * 0.34, -h * 0.30),
		centre + Vector2(w * 0.34, h * 0.10),
		centre + Vector2(0.0, h * 0.36),
		centre + Vector2(-w * 0.34, h * 0.10),
	])
	ci.draw_colored_polygon(shield, Color(0.955, 0.94, 0.90))
	ci.draw_polyline(shield + PackedVector2Array([shield[0]]), gold, maxf(1.0, w * 0.014), true)

	match rank:
		"K":
			_draw_crown(ci, centre + Vector2(0.0, -h * 0.34), w * 0.30, gold)
		"Q":
			_draw_crown(ci, centre + Vector2(0.0, -h * 0.34), w * 0.24, gold)
		_:
			ci.draw_circle(centre + Vector2(0.0, -h * 0.34), w * 0.07, gold)

	var font := ThemeDB.fallback_font
	var fs: int = int(h * 0.30)
	var tw := font.get_string_size(rank, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	ci.draw_string(font, centre + Vector2(-tw * 0.5, -h * 0.02), rank,
		HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ink)
	draw_suit(ci, Rect2(centre + Vector2(-w * 0.13, h * 0.06), Vector2(w * 0.26, h * 0.22)), suit, ink)

static func _draw_crown(ci: CanvasItem, c: Vector2, r: float, col: Color) -> void:
	var pts := PackedVector2Array([
		c + Vector2(-r, r * 0.55),
		c + Vector2(-r, -r * 0.35),
		c + Vector2(-r * 0.5, r * 0.05),
		c + Vector2(0.0, -r * 0.60),
		c + Vector2(r * 0.5, r * 0.05),
		c + Vector2(r, -r * 0.35),
		c + Vector2(r, r * 0.55),
	])
	ci.draw_colored_polygon(pts, col)

# ---------------------------------------------------------------------------
# Naipes
# ---------------------------------------------------------------------------

## Desenha um naipe preenchendo `rect`.
static func draw_suit(ci: CanvasItem, rect: Rect2, suit: String, col: Color) -> void:
	match suit_code(suit):
		SUIT_HEART:
			_draw_heart(ci, rect, col)
		SUIT_DIAMOND:
			_draw_diamond(ci, rect, col)
		SUIT_CLUB:
			_draw_club(ci, rect, col)
		_:
			_draw_spade(ci, rect, col)

static func _draw_heart(ci: CanvasItem, rect: Rect2, col: Color) -> void:
	var c := rect.position + rect.size * 0.5
	var w: float = rect.size.x * 0.5
	var h: float = rect.size.y * 0.5
	var pts := PackedVector2Array()
	var steps := 28
	for i in range(steps + 1):
		var t: float = TAU * float(i) / float(steps)
		# Curva de coracao classica, normalizada para o retangulo.
		var x: float = pow(sin(t), 3.0)
		var y: float = -(0.8125 * cos(t) - 0.3125 * cos(2.0 * t) - 0.125 * cos(3.0 * t) - 0.0625 * cos(4.0 * t))
		pts.append(c + Vector2(x * w, y * h))
	ci.draw_colored_polygon(pts, col)

static func _draw_diamond(ci: CanvasItem, rect: Rect2, col: Color) -> void:
	var c := rect.position + rect.size * 0.5
	ci.draw_colored_polygon(PackedVector2Array([
		c + Vector2(0.0, -rect.size.y * 0.5),
		c + Vector2(rect.size.x * 0.42, 0.0),
		c + Vector2(0.0, rect.size.y * 0.5),
		c + Vector2(-rect.size.x * 0.42, 0.0),
	]), col)

static func _draw_spade(ci: CanvasItem, rect: Rect2, col: Color) -> void:
	var c := rect.position + rect.size * 0.5
	var w: float = rect.size.x * 0.5
	var h: float = rect.size.y * 0.5
	var pts := PackedVector2Array()
	var steps := 28
	for i in range(steps + 1):
		var t: float = TAU * float(i) / float(steps)
		var x: float = pow(sin(t), 3.0)
		var y: float = 0.8125 * cos(t) - 0.3125 * cos(2.0 * t) - 0.125 * cos(3.0 * t) - 0.0625 * cos(4.0 * t)
		pts.append(c + Vector2(x * w, y * h * 0.92 - h * 0.10))
	ci.draw_colored_polygon(pts, col)
	# Pe do espadilha.
	ci.draw_colored_polygon(PackedVector2Array([
		c + Vector2(-w * 0.30, h * 0.98),
		c + Vector2(w * 0.30, h * 0.98),
		c + Vector2(w * 0.10, h * 0.12),
		c + Vector2(-w * 0.10, h * 0.12),
	]), col)

static func _draw_club(ci: CanvasItem, rect: Rect2, col: Color) -> void:
	var c := rect.position + rect.size * 0.5
	var w: float = rect.size.x * 0.5
	var h: float = rect.size.y * 0.5
	var r: float = minf(w, h) * 0.46
	ci.draw_circle(c + Vector2(0.0, -h * 0.36), r, col)
	ci.draw_circle(c + Vector2(-w * 0.50, h * 0.10), r, col)
	ci.draw_circle(c + Vector2(w * 0.50, h * 0.10), r, col)
	ci.draw_colored_polygon(PackedVector2Array([
		c + Vector2(-w * 0.30, h * 0.98),
		c + Vector2(w * 0.30, h * 0.98),
		c + Vector2(w * 0.16, -h * 0.10),
		c + Vector2(-w * 0.16, -h * 0.10),
	]), col)

# ---------------------------------------------------------------------------
# Verso
# ---------------------------------------------------------------------------

## Verso do baralho da casa: azul-marinho com trama e filete dourado.
## Cor de cada verso da coleção. O clássico é o azul de sempre.
const BACKS := {
	"back_classic": Color(0.09, 0.16, 0.36),
	"back_ornate": Color(0.36, 0.07, 0.13),
	"back_geometry": Color(0.04, 0.27, 0.25),
	"back_gilded": Color(0.11, 0.085, 0.07),
}

## O verso em uso. Fica guardado aqui porque as mesas desenham dezenas de cartas
## por quadro; quem troca é o `CollectionSystem`.
static var _back: Color = BACKS["back_classic"]

static func back_tint(item_id: String) -> Color:
	return BACKS.get(item_id, BACKS["back_classic"])

## Devolve se a cor mudou, para quem precisa refazer o que já foi desenhado.
static func use_back(item_id: String) -> bool:
	var tint := back_tint(item_id)
	if tint == _back:
		return false
	_back = tint
	return true

static func draw_back(ci: CanvasItem, rect: Rect2, tint: Color = Color.TRANSPARENT) -> void:
	if tint.a <= 0.0:
		tint = _back
	var ivory := Color(0.955, 0.94, 0.90)
	var gold := Color(0.80, 0.66, 0.30)
	ci.draw_rect(rect, ivory, true)

	var inset: float = rect.size.x * 0.055
	var inner := Rect2(rect.position + Vector2(inset, inset), rect.size - Vector2(inset, inset) * 2.0)
	ci.draw_rect(inner, tint, true)

	# Trama diagonal: duas familias de linhas cruzadas, recortadas pelo miolo.
	var step: float = rect.size.x * 0.11
	var light := tint.lightened(0.16)
	var total: float = inner.size.x + inner.size.y
	var n := int(total / step) + 2
	for i in range(n):
		var o: float = float(i) * step
		_clipped_line(ci, inner, inner.position + Vector2(o, 0.0),
			inner.position + Vector2(o - inner.size.y, inner.size.y), light, rect.size.x * 0.012)
		_clipped_line(ci, inner, inner.position + Vector2(o - inner.size.y, 0.0),
			inner.position + Vector2(o, inner.size.y), light, rect.size.x * 0.012)

	ci.draw_rect(Rect2(inner.position + Vector2(inset * 0.5, inset * 0.5),
		inner.size - Vector2(inset, inset)), gold, false, maxf(1.0, rect.size.x * 0.010))

	var c := rect.position + rect.size * 0.5
	var d: float = rect.size.x * 0.20
	ci.draw_colored_polygon(PackedVector2Array([
		c + Vector2(0.0, -d), c + Vector2(d * 0.66, 0.0),
		c + Vector2(0.0, d), c + Vector2(-d * 0.66, 0.0),
	]), gold)
	ci.draw_circle(c, rect.size.x * 0.055, tint)

	_round_corners(ci, rect, rect.size.x * 0.075)

static func _clipped_line(ci: CanvasItem, clip: Rect2, from: Vector2, to: Vector2,
		col: Color, width: float) -> void:
	# Recorte barato por amostragem: linhas da trama nao precisam de precisao
	# geometrica, so nao podem vazar para fora do miolo.
	var steps := 14
	var prev := Vector2.INF
	for i in range(steps + 1):
		var p := from.lerp(to, float(i) / float(steps))
		var inside := clip.has_point(p)
		if inside and prev != Vector2.INF:
			ci.draw_line(prev, p, col, width)
		prev = p if inside else Vector2.INF
