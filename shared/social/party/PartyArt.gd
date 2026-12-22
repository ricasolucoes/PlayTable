extends RefCounted

## Peças desenhadas dos jogos de Festa: o dado de face, a faixa clara dos
## controles e o fundo de couro onde os seus dados descansam.

const IVORY := Color("f7eeda")
const PIP := Color("24191a")
const BAND := Color("ecdfc1")
const LEATHER := Color("3a2118")

const SPOTS := [
	[], [Vector2.ZERO],
	[Vector2(-1, -1), Vector2(1, 1)],
	[Vector2(-1, -1), Vector2.ZERO, Vector2(1, 1)],
	[Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)],
	[Vector2(-1, -1), Vector2(1, -1), Vector2.ZERO, Vector2(-1, 1), Vector2(1, 1)],
	[Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 0), Vector2(1, 0), Vector2(-1, 1), Vector2(1, 1)],
]


## Fica numa classe própria porque as outras classes daqui também a chamam.
class Brush:
	static func draw_die(ci: CanvasItem, center: Vector2, side: float, face: int, body := IVORY, pip := PIP) -> void:
		var box := StyleBoxFlat.new()
		box.bg_color = body
		box.border_color = body.darkened(0.30)
		box.border_width_bottom = maxi(2, roundi(side * 0.07))
		box.set_corner_radius_all(roundi(side * 0.20))
		box.shadow_color = Color(0, 0, 0, 0.34 * body.a)
		box.shadow_size = maxi(2, roundi(side * 0.05))
		box.shadow_offset = Vector2(0, side * 0.04)
		ci.draw_style_box(box, Rect2(center - Vector2.ONE * side * 0.5, Vector2.ONE * side))
		for spot: Vector2 in SPOTS[clampi(face, 0, 6)]:
			ci.draw_circle(center + spot * side * 0.25 - Vector2(0, side * 0.025), side * 0.088, pip, true, -1, true)


static func draw_die(ci: CanvasItem, center: Vector2, side: float, face: int) -> void:
	Brush.draw_die(ci, center, side, face)


static func band() -> StyleBoxFlat:
	var style := TableStyle.plate(BAND, TableStyle.BRASS, 20)
	style.set_content_margin_all(12)
	return style


static func leather() -> StyleBoxFlat:
	var style := TableStyle.plate(LEATHER, TableStyle.BRASS, 26)
	style.set_border_width_all(4)
	style.shadow_size = 10
	return style


## Uma face solta. `lit` contorna em âmbar, `struck` risca a face anulada.
class DieFace extends Control:
	var face := 1:
		set(value):
			face = value
			queue_redraw()
	var lit := false:
		set(value):
			lit = value
			queue_redraw()
	var faded := false:
		set(value):
			faded = value
			queue_redraw()
	var struck := false:
		set(value):
			struck = value
			queue_redraw()
	## Dado virado para baixo: a escolha está feita e ninguém vê.
	var secret := false:
		set(value):
			secret = value
			queue_redraw()
	var rim := TableStyle.AMBER

	func _init() -> void:
		mouse_filter = MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var side := minf(size.x, size.y) * 0.80
		var center := size * 0.5
		if lit:
			var ring := TableStyle.plate(rim, TableStyle.DARK, roundi(side * 0.26))
			ring.shadow_size = 0
			draw_style_box(ring, Rect2(center - Vector2.ONE * side * 0.60, Vector2.ONE * side * 1.20))
		var body := IVORY
		var pip := PIP
		if secret:
			body = Color("6d2a26")
		elif faded:
			body = Color("a89c86")
			pip = Color("6e6354")
		Brush.draw_die(self, center, side, 0 if secret else face, body, pip)
		if secret:
			draw_circle(center, side * 0.20, TableStyle.BRASS, false, maxf(2, side * 0.04), true)
		if struck:
			var arm := Vector2(side * 0.52, -side * 0.52)
			draw_line(center - arm, center + arm, Color("2a0d0d"), side * 0.17, true)
			draw_line(center - arm, center + arm, Color("d8443c"), side * 0.10, true)


## Botão cujo rosto é um dado. O nome acessível continua sendo o número.
static func dress(button: Button, face: int) -> DieFace:
	var die := DieFace.new()
	die.face = face
	button.text = ""
	for key in ["normal", "hover", "pressed", "disabled"]:
		button.add_theme_stylebox_override(key, StyleBoxEmpty.new())
	var focus := TableStyle.plate(Color.TRANSPARENT, TableStyle.BRASS, 18)
	focus.shadow_size = 0
	button.add_theme_stylebox_override("focus", focus)
	button.add_child(die)
	die.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return die
