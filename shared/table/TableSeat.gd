class_name TableSeat
extends Control

## Um adversário sentado à mesa: retrato com gestos, placa com nome e legenda.
## Usa o elenco e as poses do Hold'em. Quem manda no jogo é a tela; o assento só
## mostra o que ela diz.

const Gesture := preload("res://games/poker/HoldemGesture.gd")
const Kind := Gesture.Kind

enum Persona { NONE, YUMI, LEO, CLARA, RAUL }

## Altura da placa: uma linha com o nome, outra com a legenda.
const PLATE := 74.0

@export var persona := Persona.YUMI:
	set(value):
		persona = value
		queue_redraw()
var title := "":
	set(value):
		title = value
		accessibility_name = "%s %s" % [title, caption]
		queue_redraw()
var caption := "":
	set(value):
		caption = value
		accessibility_name = "%s %s" % [title, caption]
		queue_redraw()
## É a vez deste assento.
var active := false:
	set(value):
		if value and not active and not motion.moving():
			play(Kind.WATCH)
		active = value
		queue_redraw()
var winner := false:
	set(value):
		winner = value
		queue_redraw()
## Fora da rodada: escurece o retrato.
var dimmed := false:
	set(value):
		dimmed = value
		queue_redraw()

var motion := Gesture.new()


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(150, 200)
	set_process(false)


## Inicia um gesto. Com movimento reduzido vai direto à última pose.
func play(kind: Kind, delay := 0.0) -> void:
	motion.play(kind, delay)
	if Quality3D.reduced_motion():
		motion.advance(0, true)
	else:
		set_process(true)
	queue_redraw()


## Reage ao fim da rodada: 1 ganhou, 0 empatou, -1 perdeu.
func react(outcome: int, delay := 0.0) -> void:
	winner = outcome > 0
	play([Kind.LOSS, Kind.DRAW, Kind.WIN][clampi(outcome, -1, 1) + 1], delay)


func _process(delta: float) -> void:
	motion.advance(delta)
	queue_redraw()
	if not motion.moving():
		set_process(false)


## De onde saem as cartas e fichas deste assento, em coordenadas globais.
func hand_point() -> Vector2:
	return get_global_transform() * (_portrait().position + _portrait().size * Vector2(0.5, 0.88))


func _portrait() -> Rect2:
	var side := minf(size.x, size.y - PLATE * 0.62)
	return Rect2(Vector2((size.x - side) * 0.5, size.y - PLATE * 0.62 - side), Vector2.ONE * side)


func _draw() -> void:
	if persona == Persona.NONE or size.y < PLATE:
		return
	var rect := _portrait()
	var side := rect.size.x
	var chair := TableStyle.plate(Color("381620"), Color("72402c"), roundi(side * 0.24))
	chair.shadow_size = 12
	chair.shadow_offset = Vector2(0, 7)
	draw_style_box(chair, Rect2(rect.position + Vector2(0.052, 0.14) * side, Vector2(0.896, 0.84) * side))
	chair.bg_color = Color("541d29")
	chair.border_color = Color("912f34")
	chair.shadow_size = 0
	draw_style_box(chair, Rect2(rect.position + Vector2(0.083, 0.171) * side, Vector2(0.834, 0.79) * side))
	draw_texture_rect_region(Gesture.SHEETS[persona], rect, motion.source(persona),
		Color("73676af0") if dimmed else Color.WHITE)
	var rim := TableStyle.GREEN if winner else (TableStyle.GOLD if active else TableStyle.BRASS)
	var fill := Color("0c4638") if winner else (Color("603025") if active else TableStyle.NIGHT)
	var tall := PLATE if caption else PLATE * 0.66
	var box := Rect2(0, size.y - PLATE + (PLATE - tall) * 0.5, size.x, tall)
	draw_style_box(TableStyle.plate(fill, rim), box)
	var ink := TableStyle.MUTED if dimmed else TableStyle.CREAM
	_line(title, box.position.y + (tall * 0.28 if caption else tall * 0.5), 26, ink)
	if caption:
		_line(caption, box.position.y + tall * 0.72, 26, TableStyle.GREEN if winner else TableStyle.GOLD)


func _line(text: String, y: float, px: int, color: Color) -> void:
	var font := get_theme_default_font()
	var room := size.x - 16.0
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	if width > room:
		px = maxi(20, floori(px * room / width))
	draw_string(font, Vector2(8, y + (font.get_ascent(px) - font.get_descent(px)) * 0.5), text,
		HORIZONTAL_ALIGNMENT_CENTER, room, px, color)
