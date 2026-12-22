extends Control

## A mesa do 21: a crupiê, a mão da casa, a mão daqui e as placas com a soma. A
## tela diz que carta entrou e como a rodada acabou; aqui só se mostra. As somas
## contam apenas as cartas já abertas, para a placa não adiantar o que o voo
## ainda esconde.

signal arranged

const Art := preload("res://shared/casino/TableArt.gd")
const HOUSE := 0
const PLAYER := 1
const RATIO := 1.42
const GAP := 10.0
const PLATE := 50.0
const GESTURE := 0.36
const FLIP := 0.18
const SWEEP := 0.24
const REACT := 0.45


class MesaCard extends "res://shared/casino/CardStage.gd".Face:
	var open := true
	## Negativa enquanto a crupiê ainda não chegou nesta carta.
	var age := 0.0
	var turn := 0.0
	var spot := Rect2()
	var leaving := -1.0

	func _draw() -> void:
		super._draw()
		# Sem o contorno, faces sobrepostas viram uma carta só.
		if revealed and size.x > 2.0:
			draw_rect(Rect2(Vector2.ZERO, size), Color("4a3b34b0"), false, 1.5)


## Os adversários da rede, posicionados junto da crupiê.
var seats: Control = null:
	set(value):
		seats = value
		_layout()

## Quanto a crupiê pode subir além do topo, até a placa de estado.
var lift := 0.0:
	set(value):
		if not is_equal_approx(lift, value):
			lift = value
			_layout()

var _hands: Array = [[], []]
var _leaving: Array[MesaCard] = []
var _queue := 0.0
var _pose := 0
var _dealer := Rect2()
var _lanes := [Rect2(), Rect2()]
var _wide := false
var _outcome: Variant = null
var _react := [0.0, 0.0]
var _slot_frame := StyleBoxFlat.new()


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	_slot_frame.bg_color = Color("001a1428")
	_slot_frame.border_color = Color("e4dcae50")
	_slot_frame.set_corner_radius_all(12)
	_slot_frame.set_border_width_all(2)
	resized.connect(_layout)


## Altura da borda da mesa, em coordenadas globais.
func rim() -> float:
	return global_position.y + _dealer.position.y + Art.TRAY.y * _dealer.size.y


func deal(side: int, card: Card, open := true) -> void:
	var piece := MesaCard.new()
	piece.card = {"rank": (card.value - 1) % 13 + 1, "suit": CardArt2D.suit_code(card.get_suit_symbol())}
	piece.open = open
	piece.hide()
	add_child(piece)
	_hands[side].append(piece)
	if Quality3D.reduced_motion():
		piece.age = GESTURE
		piece.turn = 1.0 if open else 0.0
	else:
		piece.age = -_queue
		_queue += GESTURE * 0.8
	piece.spot = _home(side, _hands[side].size() - 1)
	_refresh()


## Onde fica uma mão com a placa dela, em coordenadas globais.
func hand_area(side: int) -> Rect2:
	return get_global_transform() * (_lanes[side] as Rect2)


## A casa vira a carta fechada.
func reveal() -> void:
	for piece: MesaCard in _hands[HOUSE]:
		if not piece.open:
			piece.open = true
			if Quality3D.reduced_motion():
				piece.turn = 1.0
			AudioManager.play_card_flip()
	_refresh()


## 1 a pessoa ganhou, 0 empatou, -1 a casa ganhou.
func settle(outcome: int) -> void:
	_outcome = outcome
	if outcome != 0:
		_react[PLAYER if outcome > 0 else HOUSE] = REACT
	_refresh()


func clear() -> void:
	_outcome = null
	_react = [0.0, 0.0]
	for old in _leaving:
		old.queue_free()
	_leaving.clear()
	for hand: Array in _hands:
		for piece: MesaCard in hand:
			if Quality3D.reduced_motion() or not piece.visible:
				piece.queue_free()
			else:
				piece.leaving = 0.0
				_leaving.append(piece)
		hand.clear()
	_queue = SWEEP if not _leaving.is_empty() else 0.0
	_refresh()


## Quanto falta para a última carta pousar e virar.
func remaining() -> float:
	var left := 0.0
	for hand: Array in _hands:
		for piece: MesaCard in hand:
			if piece.age < GESTURE:
				left = maxf(left, GESTURE - piece.age + FLIP)
	return left


func score(side: int) -> int:
	return BlackjackRules.calculate_score(_shown(side))


func _shown(side: int) -> Array:
	return _hands[side].filter(func(p: MesaCard) -> bool: return p.turn >= 0.5) \
		.map(func(p: MesaCard) -> Dictionary: return {"value": p.card.rank})


func _process(delta: float) -> void:
	_queue = maxf(0.0, _queue - delta)
	var moving := _queue > 0.0
	for side in 2:
		_react[side] = maxf(0.0, _react[side] - delta)
		moving = moving or _react[side] > 0.0
		var before := score(side)
		for i in _hands[side].size():
			var piece: MesaCard = _hands[side][i]
			var flying := piece.age < GESTURE
			if flying:
				piece.age += delta
				moving = true
				if piece.age >= GESTURE:
					AudioManager.play_card_flip()
			elif piece.open and piece.turn < 1.0:
				piece.turn = minf(1.0, piece.turn + delta / FLIP)
				moving = true
			var home := _home(side, i)
			if not piece.spot.is_equal_approx(home):
				var pull := 1.0 if flying else 1.0 - exp(-16.0 * delta)
				piece.spot = Rect2(piece.spot.position.lerp(home.position, pull), piece.spot.size.lerp(home.size, pull))
				if piece.spot.position.distance_to(home.position) < 0.5:
					piece.spot = home
				moving = true
		var now := score(side)
		if now != before and now >= 21:
			_react[side] = REACT
			moving = true
	for i in range(_leaving.size() - 1, -1, -1):
		var old := _leaving[i]
		old.leaving += delta / SWEEP
		moving = true
		if old.leaving >= 1.0:
			old.queue_free()
			_leaving.remove_at(i)
	_place_all()
	set_process(moving)


func _refresh() -> void:
	_place_all()
	set_process(true)


func _hand_point() -> Vector2:
	return Vector2(_dealer.get_center().x, _dealer.position.y) + Art.HAND * _dealer.size.y


func _place_all() -> void:
	_pose = 0
	for side in 2:
		var bust := score(side) > 21
		var lost: bool = _outcome != null and _outcome == (1 if side == HOUSE else -1)
		for piece: MesaCard in _hands[side]:
			var step := piece.age / GESTURE
			if step > 0.0 and step < 1.0:
				_pose = Art.pose_at(step)
			_place(piece, Art.flight_at(step), side)
			piece.modulate = Color(0.62, 0.58, 0.60) if bust or lost else Color.WHITE
	for old in _leaving:
		_place(old, 1.0 - smoothstep(0.0, 1.0, old.leaving), HOUSE)
	queue_redraw()


func _place(piece: MesaCard, flight: float, side: int) -> void:
	var home := piece.spot
	if home.size.x < 2.0:
		return
	var center := _hand_point().lerp(home.get_center(), 1.0 - pow(1.0 - flight, 1.6))
	center.y -= sin(PI * flight) * _dealer.size.y * 0.115
	var wave: float = _react[side] / REACT if piece.leaving < 0.0 else 0.0
	if wave > 0.0 and score(side) > 21:
		center.x += sin(wave * TAU * 3.0) * wave * 9.0
	elif wave > 0.0:
		center.y -= sin(PI * wave) * home.size.y * 0.07
	piece.size = home.size
	piece.pivot_offset = home.size * 0.5
	piece.position = (center - piece.pivot_offset).round()
	piece.rotation = (1.2 if side == PLAYER else -1.2) * (1.0 - flight)
	piece.scale = Vector2(maxf(0.02, absf(cos(PI * piece.turn))), 1.0) \
		* lerpf(Art.HELD_CARD * _dealer.size.y / home.size.x, 1.0, flight)
	piece.visible = flight > 0.0
	var up := piece.turn >= 0.5
	if piece.revealed != up:
		piece.revealed = up
		piece.queue_redraw()


# ---------------------------------------------------------------- disposição

func _layout() -> void:
	if size.x < 120.0 or size.y < 120.0:
		return
	_wide = size.x > size.y * 1.15
	var people := seats.get_child_count() if seats != null and seats.visible else 0
	# Até dois adversários cabem ao lado da crupiê; mais que isso, fazem fila.
	var row := 300.0 if people > 2 and not _wide else 0.0
	var free := size.y + lift - row
	var side := clampf(free * 0.52, 110.0, 420.0) if _wide else clampf(free * 0.36, 130.0, size.x * 0.62)
	# A figura tem folga acima da cabeça, que pode ficar atrás da placa.
	_dealer = Rect2((size.x - side) * 0.5, row - lift - side * (0.10 if row == 0.0 else 0.0), side, side)
	var crown := _dealer.end.y + side * 0.03
	var felt := size.y - crown
	if _wide:
		var half := minf(size.x * 0.5, 620.0)
		_lanes = [Rect2(size.x * 0.5 - half, crown, half, felt), Rect2(size.x * 0.5, crown, half, felt)]
	else:
		_lanes = [Rect2(0, crown, size.x, felt * 0.46), Rect2(0, crown + felt * 0.46, size.x, felt * 0.54)]
	if people:
		_seat_people(people, row, side)
	for i in 2:
		for index in _hands[i].size():
			_hands[i][index].spot = _home(i, index)
	_place_all()
	arranged.emit()


func _seat_people(people: int, row: float, side: float) -> void:
	seats.position = Vector2.ZERO
	seats.size = size
	for i in people:
		var seat := seats.get_child(i) as Control
		if row > 0.0:
			var pitch := (size.x - 16.0) / people
			seat.size = Vector2(minf(pitch - 8.0, 190.0), row - 6.0)
			seat.position = Vector2(8.0 + pitch * (i + 0.5) - seat.size.x * 0.5, -lift)
			continue
		# Alterna os lados, do mais perto da crupiê para fora.
		@warning_ignore("integer_division")
		var ring := i / 2
		var each := ceili(people / 2.0)
		var wing := (size.x - side * 0.80) * 0.5
		var pitch := wing / each
		seat.size = Vector2(minf(pitch - 12.0, 190.0), minf(side * 0.9, 300.0))
		var x := size.x * 0.5 + (side * 0.40 + pitch * (ring + 0.5)) * (1.0 if i % 2 else -1.0)
		seat.position = Vector2(x - seat.size.x * 0.5, _dealer.end.y - seat.size.y)


## Onde a carta repousa. Mão comprida se sobrepõe pela lateral e mantém o
## tamanho: o índice no canto continua à vista.
func _home(side: int, index: int, count := -1) -> Rect2:
	var lane: Rect2 = _lanes[side]
	if count < 0:
		count = maxi(2, _hands[side].size())
	var room := lane.size.x - 28.0
	var middle := lane.get_center().x
	var top := lane.position.y + 6.0
	var tall := lane.size.y - 14.0
	if _wide:
		room -= 190.0
		middle += 95.0 if side == HOUSE else -95.0
	else:
		top += PLATE + 4.0
		tall -= PLATE + 4.0
	var width := minf(tall / RATIO, room / 2.3)
	var pitch := minf(width + GAP, (room - width) / maxf(1.0, count - 1.0))
	var x := middle + (index - (count - 1) * 0.5) * pitch
	return Rect2((Vector2(x - width * 0.5, top + (tall - width * RATIO) * 0.5)).round(),
		Vector2(width, width * RATIO).round())


# ------------------------------------------------------------------- desenho

func _draw() -> void:
	if _dealer.size.x < 100.0:
		return
	Art.draw_dealer(self, Vector2(_dealer.get_center().x, _dealer.position.y), _dealer.size.y, _pose)
	var spoken := PackedStringArray()
	for side in 2:
		if _hands[side].size() <= 2:
			for i in 2:
				draw_style_box(_slot_frame, _home(side, i, 2))
		spoken.append(_draw_plate(side))
	accessibility_name = " / ".join(spoken)


func _draw_plate(side: int) -> String:
	var label := tr("SCORE_TABLE" if side == HOUSE else "SCORE_YOUR_HAND")
	label = label.left(1).to_upper() + label.substr(1)
	var cards := _shown(side)
	var total := score(side)
	var fill := TableStyle.NIGHT
	var rim_color := TableStyle.BRASS
	var ink := TableStyle.CREAM
	var value := ""
	if not cards.is_empty():
		value = str(total)
		if _hands[side].any(func(p: MesaCard) -> bool: return not p.open):
			value += "+"
	if total > 21:
		value += " · " + tr("BLACKJACK_SEAT_BUST")
		fill = Color("561a20")
		rim_color = TableStyle.RED
	elif total == 21:
		if cards.size() == 2:
			value += " · " + tr("BLACKJACK_SEAT_NATURAL")
		fill = Color("603025")
		rim_color = TableStyle.GOLD
	if _outcome != null and _outcome == (1 if side == PLAYER else -1):
		fill = Color("0c4638")
		rim_color = TableStyle.GREEN
	elif _outcome != null and _outcome != 0:
		ink = TableStyle.MUTED

	var font := get_theme_default_font()
	var small := 26
	var big := 34
	var gap := 12.0 if value else 0.0
	var room := 180.0 if _wide else size.x - 40.0
	var wide_label := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, small).x
	var wide_value := font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, big).x
	var lane: Rect2 = _lanes[side]
	if _wide:
		# Ao lado das cartas, em duas linhas: a altura curta fica para elas.
		var tall := 96.0 if value else PLATE
		if wide_value > room - 20.0:
			big = floori(big * (room - 20.0) / wide_value)
		var x := lane.position.x + 4.0 if side == HOUSE else lane.end.x - room - 4.0
		var box := Rect2(Vector2(x, lane.get_center().y - tall * 0.5).round(), Vector2(room, tall))
		draw_style_box(TableStyle.plate(fill, rim_color, 14), box)
		_line(font, label, box.position + Vector2(0, 25), room, small, ink)
		if value:
			_line(font, value, box.position + Vector2(0, 66), room, big, ink)
		return label + " " + value
	var extent := Vector2(maxf(190.0, wide_label + gap + wide_value + 40.0), PLATE)
	var plate := Rect2(Vector2((size.x - extent.x) * 0.5, lane.position.y + 6.0).round(), extent)
	draw_style_box(TableStyle.plate(fill, rim_color, 14), plate)
	var start := plate.get_center().x - (wide_label + gap + wide_value) * 0.5
	var y := plate.get_center().y
	_line(font, label, Vector2(start, y), -1.0, small, ink)
	_line(font, value, Vector2(start + wide_label + gap, y), -1.0, big, ink)
	return label + " " + value


func _line(font: Font, text: String, at: Vector2, width: float, px: int, color: Color) -> void:
	draw_string(font, at + Vector2(0, (font.get_ascent(px) - font.get_descent(px)) * 0.5), text,
		HORIZONTAL_ALIGNMENT_CENTER if width > 0.0 else HORIZONTAL_ALIGNMENT_LEFT, width, px, color)
