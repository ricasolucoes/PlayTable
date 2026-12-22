extends Control

## As outras pessoas da mesa: retrato, nome, soma, situação e as cartas em
## miniatura. Quem posiciona cada lugar é BlackjackStage.

const RATIO := 1.42
const STRIP := 58.0
const TEXT := 26
const LINE := 36.0


class Place extends Control:
	var seat := TableSeat.new()
	var cards: Array = []
	var who := _line(TableStyle.CREAM)
	var total := _line(TableStyle.GOLD)
	var situation := _line(TableStyle.CREAM)
	var plate := Panel.new()
	var _score := 0
	var _state := ""

	func _init() -> void:
		mouse_filter = MOUSE_FILTER_IGNORE
		seat.custom_minimum_size = Vector2.ZERO
		plate.mouse_filter = MOUSE_FILTER_IGNORE
		for part: Control in [seat, plate, who, total, situation]:
			add_child(part)
		resized.connect(_arrange)

	func _line(color: Color) -> Label:
		var label := UIKit.rotulo("", TEXT, color) as Label
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		label.clip_text = true
		label.mouse_filter = MOUSE_FILTER_IGNORE
		return label

	func show_hand(score: int, state: String) -> void:
		_score = score
		_state = state
		_arrange()

	## Lugar baixo põe as cartas ao lado do retrato, e não embaixo.
	func _beside() -> bool:
		return size.y < 230.0 and size.x >= 160.0

	func _arrange() -> void:
		# A placa do assento encolhe o nome comprido até 14 px. Esta mantém o
		# tamanho e corta com reticências; o estado ganha linha própria se a
		# soma e ele não cabem juntos.
		var together := size.x >= 160.0
		total.text = str(_score) if _state == "" or not together else "%d · %s" % [_score, _state]
		situation.text = "" if together else _state
		situation.visible = not together
		var tall := LINE * (2.0 if together else 3.0) + 8.0
		var top := size.y - tall - (0.0 if _beside() else STRIP)
		plate.position = Vector2(0, top)
		plate.size = Vector2(size.x, tall)
		var y := top + 4.0
		for label: Label in [who, total, situation]:
			label.position = Vector2(6, y)
			label.size = Vector2(size.x - 12.0, LINE)
			y += LINE
		seat.size = Vector2(size.x * (0.56 if _beside() else 1.0), top + 55.0)
		var rim := TableStyle.GREEN if seat.winner else (TableStyle.GOLD if seat.active else TableStyle.BRASS)
		var fill := Color("0c4638") if seat.winner else (Color("603025") if seat.active else TableStyle.NIGHT)
		plate.add_theme_stylebox_override("panel", TableStyle.plate(fill, rim))
		queue_redraw()

	func _draw() -> void:
		if cards.is_empty():
			return
		var tall := STRIP - 6.0
		var wide := tall / RATIO
		var left := size.x * 0.56 if _beside() else 0.0
		var room := size.x - left
		var pitch := minf(wide + 4.0, (room - wide) / maxf(1.0, cards.size() - 1.0))
		var x := left + (room - wide - pitch * (cards.size() - 1)) * 0.5
		var y := plate.position.y - tall - 8.0 if _beside() else size.y - tall
		for card: Card in cards:
			CardArt2D.draw_table_face(self, Rect2(Vector2(x, y), Vector2(wide, tall)),
				card.get_display_value(), CardArt2D.suit_code(card.get_suit_symbol()))
			draw_rect(Rect2(Vector2(x, y), Vector2(wide, tall)), Color("4a3b34b0"), false, 1.0)
			x += pitch


var _places: Dictionary = {}   # cadeira -> Place


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE


## `names` traz a cadeira e o nome de cada pessoa que aparece.
func seat_people(names: Dictionary) -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_places.clear()
	for id: int in names:
		var place := Place.new()
		# A mesma cadeira tem o mesmo retrato em todos os aparelhos.
		place.seat.persona = (id % 4 + 1) as TableSeat.Persona
		place.who.text = names[id]
		add_child(place)
		_places[id] = place


func show_hand(id: int, score: int, cards: Array, state: String, active: bool) -> void:
	if not _places.has(id):
		return
	var place: Place = _places[id]
	place.seat.active = active
	place.seat.dimmed = score > 21
	if cards.size() > place.cards.size() and not place.cards.is_empty():
		place.seat.play(TableSeat.Kind.WATCH)
	place.cards = cards.duplicate()
	place.show_hand(score, state)


## 1 ganhou da casa, 0 empatou, -1 perdeu.
func react(id: int, outcome: int) -> void:
	if _places.has(id):
		_places[id].seat.react(outcome)
		_places[id]._arrange()
