extends Control

## A mesa do truco: quatro lugares, a vaza no meio, o monte com a vira e as
## vazas recolhidas. O que fica na mesa é sempre função da vista do motor. A
## animação conta como se chegou ali e pode ser cortada a qualquer momento.

const READING := preload("res://shared/social/truco/TrucoReading.gd")
const CARD := preload("res://shared/social/truco/TrucoCard.gd")
const PLATES := preload("res://shared/social/truco/TrucoPlates.gd")
const CARD_SCREEN := preload("res://shared/social/CardScreen.gd")
const Kind := TableSeat.Kind
const Persona := TableSeat.Persona
const Phase := READING.Phase

## Quem o motor chamar pelo nome do elenco usa o próprio retrato.
const CAST := {"Yumi": Persona.YUMI, "Léo": Persona.LEO, "Clara": Persona.CLARA, "Raul": Persona.RAUL}
const DEFAULT_CAST := [Persona.NONE, Persona.CLARA, Persona.LEO, Persona.YUMI]

## Medidas do desenho. O x parte do centro da mesa e o y do alto. Nas listas
## por lugar a ordem é você, direita, frente, esquerda.
const TALL := {
	"extent": Vector2(720, 1068), "room": 0.30,
	"partner": Vector3(0, 288, 226), "side": Vector3(254, 566, 200),
	"slots": [Vector2(0, 586), Vector2(100, 492), Vector2(0, 398), Vector2(-100, 492)], "card": 106.0, "open_gap": 0.84,
	"stock": Vector2(-306, 640), "vira": Vector2(-218, 640), "stock_card": 80.0,
	"trumps": Vector2(-244, 632), "trump_card": 52.0, "fixed_stock": Vector2(306, 640),
	"note": Vector2(-262, 720), "trumps_note": Vector2(-244, 694),
	"piles": [Vector2(314, 836), Vector2(212, 640), Vector2(98, 366), Vector2(-100, 640)], "pile_card": 52.0,
	"hand": Vector2(0, 862), "hand_card": 168.0, "hand_gap": 160.0,
	"status": Vector2(0, 1020), "status_room": 692.0,
	"score": Vector2(-239, 80), "stake": Vector2(239, 80), "plate": Vector2(214, 116),
}
const WIDE := {
	"extent": Vector2(1280, 620), "room": 0.33,
	"partner": Vector3(0, 206, 160), "side": Vector3(528, 392, 176),
	"slots": [Vector2(58, 306), Vector2(174, 298), Vector2(-58, 290), Vector2(-174, 298)], "card": 106.0, "open_gap": 1.06,
	"stock": Vector2(-500, 498), "vira": Vector2(-404, 498), "stock_card": 86.0,
	"trumps": Vector2(-466, 490), "trump_card": 56.0, "fixed_stock": Vector2(-300, 498),
	"note": Vector2(-452, 586), "trumps_note": Vector2(-466, 556),
	"piles": [Vector2(-232, 520), Vector2(340, 330), Vector2(-262, 236), Vector2(-340, 330)], "pile_card": 48.0,
	"hand": Vector2(0, 522), "hand_card": 122.0, "hand_gap": 117.0,
	"status": Vector2(0, 404), "status_room": 640.0,
	"score": Vector2(-518, 66), "stake": Vector2(518, 66), "plate": Vector2(220, 104),
}
const SLOT_ANGLES := [-0.05, 0.11, 0.04, -0.12]

const DEAL_STEP := 0.055
const THROW_STEP := 0.40
## Do início do gesto até a carta sair da mão, e quando a mão volta à mesa.
const RELEASE := 0.30
const FLIGHT := 0.30


class Fan extends Control:
	var count := 0:
		set(next):
			count = next
			queue_redraw()
	var card := 40.0

	func _init() -> void:
		mouse_filter = MOUSE_FILTER_IGNORE

	func _draw() -> void:
		for i in count:
			var side := i - (count - 1) * 0.5
			draw_set_transform(Vector2(side * card * 0.42, absf(side) * card * 0.07), side * 0.16)
			CARD.paint(self, Rect2(CARD.extent(card) * -0.5, CARD.extent(card)), "?")


## Tradução das frases do motor e texto curto nos três idiomas da tela.
var phrase: Callable
var local: Callable

var now: READING
## Em quantos segundos cada carta da sua mão sai do monte. Vazio sem distribuição.
var hand_delays: Array[float] = []
var aiming := false:
	set(next):
		if aiming != next:
			aiming = next
			queue_redraw()

var _l: Dictionary = TALL
var _s := 1.0
var _spread := 1.0
var _fall := 1.0
var _grow := 1.0
var _status_text := ""
var _tween: Tween
var _t := 0.0
var _glance := 0

var _seats: Array[TableSeat] = [null]
var _fans: Array[Fan] = [null]
var _score := PLATES.Score.new()
var _stake := PLATES.Stake.new()
var _balloon := PLATES.Balloon.new()
var _status := Label.new()
var _note := Label.new()
var _cards := Control.new()
var _plays: Array = []
var _stock: Array = []
var _vira: Control
var _piles: Array = []
var _open: Array = []


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	_cards.mouse_filter = MOUSE_FILTER_IGNORE
	for i in range(1, 4):
		var seat := TableSeat.new()
		seat.persona = DEFAULT_CAST[i]
		_seats.append(seat)
		add_child(seat)
	for i in range(1, 4):
		_fans.append(Fan.new())
		add_child(_fans[i])
	_score.name = "Score"
	add_child(_score)
	add_child(_stake)
	add_child(_cards)
	for plate: Label in [_note, _status]:
		plate.mouse_filter = MOUSE_FILTER_IGNORE
		plate.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		plate.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		plate.add_theme_stylebox_override("normal", TableStyle.plate())
		add_child(plate)
	_status.name = "Status"
	_status.add_theme_color_override("font_color", TableStyle.GOLD)
	_note.add_theme_color_override("font_color", TableStyle.CREAM)
	add_child(_balloon)
	_balloon.z_index = 5


func _ready() -> void:
	# Enquanto você pensa, um adversário de cada vez olha a mesa.
	var watch := Timer.new()
	watch.wait_time = 3.1
	watch.autostart = true
	watch.timeout.connect(_look_around)
	add_child(watch)


func _look_around() -> void:
	if now == null or now.phase != Phase.PLAY or _busy() or Quality3D.reduced_motion() or not is_visible_in_tree():
		return
	_glance = _glance % 3 + 1
	if not _seats[_glance].motion.moving():
		_seats[_glance].play(Kind.WATCH)


# ---------------------------------------------------------------- medidas

func arrange(extent: Vector2, wide: bool) -> void:
	size = extent
	_l = WIDE if wide else TALL
	var base: Vector2 = _l.extent
	_s = clampf(minf(extent.x / base.x, extent.y / base.y), 0.6, 1.5)
	_spread = _s * clampf(extent.x / (base.x * _s), 1.0, 1.2)
	_fall = extent.y / base.y
	# Em tela alta a mão e quem está à sua frente crescem com a sobra.
	_grow = clampf(_fall / _s, 1.0, 1.13)
	queue_redraw()


func room_share() -> float:
	return _l.room


func point(at: Vector2) -> Vector2:
	return Vector2(size.x * 0.5 + at.x * _spread, at.y * _fall)


func hand_width() -> float:
	return _l.hand_card * _s * _grow


## Pose da carta `i` numa mão de `count`, em leque.
func hand_pose(i: int, count: int) -> Transform2D:
	var side := i - (count - 1) * 0.5
	var center := point(_l.hand) + Vector2(side * _l.hand_gap, side * side * 9.0) * _s * _grow
	return Transform2D(side * 0.07, center)


func hand_zone() -> Rect2:
	var extent := Vector2(_l.hand_gap * 3.0, _l.hand_card * CARD.RATIO) * _s * _grow
	return Rect2(point(_l.hand) - extent * 0.5, extent)


func stock_pose() -> Transform2D:
	return Transform2D(0.0, point(_l.fixed_stock if _is_fixed() else _l.stock))


func _is_fixed() -> bool:
	return now != null and now.vira.is_empty()


## Onde a cadeira senta. As duplas se alternam; quem olha para a direita fica à
## esquerda, para que todos olhem para a mesa.
func _place(seat: int) -> int:
	if _seats[1].persona in [Persona.YUMI, Persona.LEO]:
		return (4 - seat) % 4
	return seat


func _slot(seat: int) -> Transform2D:
	var place := _place(seat)
	return Transform2D(SLOT_ANGLES[place], point(_l.slots[place]))


func _pile(seat: int, layer: int) -> Transform2D:
	return Transform2D(0.10 - 0.24 * (layer % 2), point(_l.piles[_place(seat)]) + Vector2(layer * 13, -layer * 7) * _s)


func _sit(seat: int) -> void:
	var place := _place(seat)
	var spec: Vector3 = _l.partner if place == 2 else _l.side
	var side := spec.z * _s * (_grow if place == 2 else 1.0)
	var chair := _seats[seat]
	chair.custom_minimum_size = Vector2.ZERO
	chair.size = Vector2(side, side + TableSeat.PLATE * 0.62)
	var foot := point(Vector2(spec.x * [0, 1, 0, -1][place], spec.y))
	chair.position = foot - Vector2(chair.size.x * 0.5, chair.size.y)
	# As cartas de quem joga ficam junto ao braço que dá para o centro da mesa,
	# apoiadas na placa sem cobrir o nome.
	var width := maxf(30.0, side * 0.17)
	_fans[seat].card = width
	_fans[seat].position = chair.position + Vector2(side * [0.0, 0.20, 0.82, 0.80][place],
		chair.size.y - TableSeat.PLATE - width * CARD.RATIO * 0.5 + 3.0)


func _mouth(seat: int) -> Vector2:
	if seat == 0:
		return hand_zone().get_center() - Vector2(0, hand_zone().size.y * 0.42)
	var chair := _seats[seat]
	var side := chair.size.x
	return chair.position + Vector2(side * [0.0, 0.26, 0.70, 0.74][_place(seat)], side * 0.40)


func _speech(seat: int) -> Vector2:
	var mouth := _mouth(seat)
	var side := _seats[seat].size.x if seat else 0.0
	var inward := Vector2(side * 0.55, -side * 0.55) if _l == WIDE else Vector2(0, -side * 0.66)
	match _place(seat):
		1: return mouth + inward * Vector2(-1, 1)
		2: return mouth + Vector2(side * 0.72, side * 0.24)
		3: return mouth + inward
	return mouth - Vector2(0, 62)


# ---------------------------------------------------------------- estado final

func _busy() -> bool:
	return _tween != null and _tween.is_valid()


## Corta a animação em curso e põe tudo no lugar.
func settle() -> void:
	if not _busy():
		return
	_tween.kill()
	_tween = null
	for i in range(1, 4):
		_seats[i].play(Kind.REST)
	_rebuild()


func _card(face: String, width: float, at: Transform2D) -> Control:
	var card := CARD.new(face, width * _s)
	card.place(at)
	_cards.add_child(card)
	return card


func _clear_cards() -> void:
	for child in _cards.get_children():
		_cards.remove_child(child)
		child.queue_free()
	_plays.clear()
	_stock.clear()
	_piles.clear()
	_open.clear()
	_vira = null


func _rebuild() -> void:
	_clear_cards()
	if now == null:
		return
	for i in range(1, 4):
		var chair := _seats[i]
		chair.persona = CAST.get(now.names[i], DEFAULT_CAST[i])
		chair.title = now.names[i]
		chair.caption = phrase.call("Nós" if i == 2 else "Elas")
	for i in range(1, 4):
		_sit(i)
	_build_stock()
	for i in now.gathered():
		if i < now.takers.size() and now.takers[i] >= 0:
			_piles.append(_card("?", _l.pile_card, _pile(now.takers[i], _layer(i))))
	for i in now.plays.size():
		_plays.append(_card(now.plays[i], _l.card, _slot(now.seat_of(i))))
	for i in now.partner_hand.size():
		_open.append(_card(now.partner_hand[i], _l.card, _open_pose(i)))
	for i in range(1, 4):
		_fans[i].count = 0 if i == 2 and not _open.is_empty() else now.held(i)
		_fans[i].show()
	_sync(false)


## Quantas vazas a mesma cadeira já tinha recolhido antes da vaza `index`.
func _layer(index: int) -> int:
	return now.takers.slice(0, index).count(now.takers[index])


func _open_pose(i: int) -> Transform2D:
	var center := (point(_l.slots[0]) + point(_l.slots[2])) * 0.5
	return Transform2D((i - 1) * 0.05, center + Vector2((i - 1) * _l.card * _l.open_gap * _s, absi(i - 1) * 4.0))


func _build_stock() -> void:
	var at := stock_pose()
	for i in 3:
		_stock.append(_card("?", _l.stock_card, at.translated(Vector2(-i, -i * 2.5) * _s)))
	if _is_fixed():
		# As manilhas do Mineiro não mudam: ficam à vista, da maior para a menor.
		var width: float = _l.trump_card * _s
		for i in now.fixed_trumps.size():
			var face := CARD_SCREEN.Face.new()
			face.value = now.fixed_trumps[i]
			face.mouse_filter = MOUSE_FILTER_IGNORE
			face.size = CARD.extent(width)
			face.position = point(_l.trumps) + Vector2((i - 1.5) * (width + 3), 0) - face.size * 0.5
			_cards.add_child(face)
	else:
		_vira = _card(now.vira, _l.stock_card, Transform2D(0.04, point(_l.vira)))
	_write_note()


func _write_note() -> void:
	_write(_note, phrase.call("Manilhas ").strip_edges() if _is_fixed() else phrase.call("Manilha ") + now.trump,
		point(_l.trumps_note if _is_fixed() else _l.note), 220.0 * _s, 26)


## Placas, balão e destaque de acordo com a vista atual.
func _sync(animated: bool) -> void:
	_score.fit(_plate_rect(_l.score))
	_score.titles = [phrase.call("Nós"), phrase.call("Elas")]
	_score.accessibility_name = "%s %d × %d %s" % [_score.titles[0], now.score[0], now.score[1], _score.titles[1]]
	_stake.fit(_plate_rect(_l.stake))
	_stake.title = phrase.call("Vale ").strip_edges()
	_stake.tricks_title = phrase.call("Vazas ·").trim_suffix(" ·")
	_score.show_points(now.score)
	_stake.show_worth(now.asked if now.phase == Phase.SPECIAL else now.value)
	_stake.show_tricks(now.tricks)
	_stake.accessibility_name = "%s %d" % [_stake.title, _stake.worth]
	_set_status(_status_text)
	var best := now.best_play()
	for i in _plays.size():
		_plays[i].marked = i == best
		_plays[i].modulate = Color.WHITE if i == best or now.plays.size() < 4 else Color("b9b0a6")
	if best >= 0:
		_plays[best].move_to_front()
	for i in range(1, 4):
		_seats[i].active = i == (now.caller if now.phase == Phase.OFFER else now.turn)
		_seats[i].winner = i % 2 == now.hand_winner() or (now.phase == Phase.END_TRICK and i == now.trick_winner())
	if now.phase == Phase.OFFER:
		_say(now.caller, _shout(now.asked), animated)
	else:
		_balloon.hide()
	queue_redraw()


func _plate_rect(at: Vector2) -> Rect2:
	var extent: Vector2 = _l.plate * _s
	return Rect2(point(at) - extent * 0.5, extent)


func _set_status(text: String) -> void:
	_write(_status, text, point(_l.status), _l.status_room * maxf(_s, 0.75), 27)


func _write(plate: Label, text: String, center: Vector2, room: float, px: int) -> void:
	var font := plate.get_theme_font("font")
	var needed := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	if needed > room - 32:
		px = floori(px * (room - 32) / needed)
		needed = room - 32
	plate.visible = not text.is_empty()
	plate.text = text
	plate.add_theme_font_size_override("font_size", px)
	plate.size = Vector2(needed + 36, 42)
	plate.position = center - plate.size * 0.5


func _draw() -> void:
	if now == null or now.phase == Phase.SPECIAL:
		return
	# Os quatro lugares da vaza vêm marcados no feltro. O seu acende enquanto a
	# carta está no dedo.
	for seat in 4:
		var box := CARD.extent(_l.card * _s)
		var slot := _slot(seat)
		draw_set_transform(slot.origin, slot.get_rotation())
		var lit := aiming and seat == 0
		var mark := TableStyle.plate(Color("001a1430") if not lit else Color("ffda8840"),
			TableStyle.GOLD if lit else Color("d5d49f4c"), roundi(box.x * 0.09))
		mark.shadow_size = 0
		draw_style_box(mark, Rect2(box * -0.5, box))
	draw_set_transform(Vector2.ZERO)


# ---------------------------------------------------------------- falas

func _shout(value: int) -> String:
	if now.steps.find(value) == 1:
		return local.call("Truco!", "Truco!", "¡Truco!")
	match value:
		6: return local.call("Seis!", "Six!", "¡Seis!")
		9: return local.call("Nove!", "Nine!", "¡Nueve!")
		10: return local.call("Dez!", "Ten!", "¡Diez!")
	return local.call("Doze!", "Twelve!", "¡Doce!")


func _say(seat: int, text: String, animated := true) -> void:
	_balloon.say(text, _mouth(seat), _speech(seat), Rect2(Vector2.ZERO, size), animated)


# ---------------------------------------------------------------- animação

func _later(at: float, action: Callable) -> void:
	_tween.tween_callback(action).set_delay(maxf(at, 0.001))


## Conta a passagem da vista anterior para `next`. `origin` é de onde sai a sua
## carta. Devolve em quantos segundos a decisão volta para você.
func tell(next: READING, action: String, status: String, origin: Transform2D, moving: bool) -> float:
	settle()
	var before := now
	now = next
	_status_text = status
	hand_delays.clear()
	var fresh := before == null or action == "restart" or _is_new_hand(before, action)
	var gathers := not fresh and before.plays.size() == 4 and now.plays.size() < 4
	if not fresh:
		now.takers = before.takers.duplicate()
		if gathers:
			now.takers.append(before.trick_winner())
	if not moving:
		_rebuild()
		return 0.0
	_tween = create_tween().set_parallel()
	_t = 0.0
	var seen := 0
	if fresh:
		_deal(before)
	elif gathers:
		_gather(before)
	else:
		seen = before.plays.size()
		_balloon.hide()
		if not _open.is_empty():
			_take_back()
		if action == "raise":
			_my_call(before)
		elif before.phase == Phase.OFFER and before.caller % 2 == 0 and now.phase != Phase.OFFER:
			# O pedido da sua dupla ficou na mesa até alguém da outra responder.
			_reply((before.caller + 1) % 4, not now.they_folded())
	var partner_calls := _partner_called(before, action, fresh)
	if not fresh and (seen < now.plays.size() or partner_calls):
		_set_status(phrase.call(now.order_text))
	for i in range(seen, now.plays.size()):
		var seat := now.seat_of(i)
		if seat == 2 and partner_calls:
			_partner_call()
			partner_calls = false
		_throw(i, seat, origin)
	if partner_calls:
		_partner_call()
	_later(_t, _conclude.bind(before))
	_later(_t + 1.1, func() -> void:
		_tween = null
		_rebuild())
	return _t


func _is_new_hand(before: READING, action: String) -> bool:
	return action != "resize" and before.phase in [Phase.END_HAND, Phase.OVER] \
		and (action == "next" or now.phase != before.phase or now.score != before.score)


## A dupla decidiu ou a vaza fechou: placas, destaque e reação de quem joga.
func _conclude(before: READING) -> void:
	_sync(true)
	if now.phase == Phase.OFFER:
		AudioManager.play_piece_place()
		if now.caller > 0:
			_seats[now.caller].play(Kind.WIN)
		return
	var team := now.hand_winner()
	if now.phase == Phase.OVER and now.tied:
		for i in range(1, 4):
			_seats[i].react(0, 0.05 * i)
	if team == READING.TIE or (before != null and before.phase in [Phase.END_HAND, Phase.OVER] and before.score == now.score):
		return
	for i in range(1, 4):
		_seats[i].react(1 if i % 2 == team else -1, 0.05 * i)
	if now.phase == Phase.OVER:
		if team == 0:
			AudioManager.play_win()
		else:
			AudioManager.play_lose()


func _deal(before: READING) -> void:
	AudioManager.play_shuffle()
	_balloon.hide()
	if before != null:
		# Tudo volta ao monte antes da nova distribuição.
		for card: Control in _plays + _piles + _open + ([_vira] if _vira else []):
			card.marked = false
			card.modulate = Color.WHITE
			card.fly(_tween, stock_pose().scaled_local(Vector2.ONE * (_l.stock_card / _l.card)), 0.0, 0.24, 8.0, "?")
			_later(0.25, card.hide)
		_t = 0.26
	else:
		_rebuild()
		for card: Control in _plays + _open + ([_vira] if _vira else []):
			card.hide()
	_plays.clear()
	for i in range(1, 4):
		_fans[i].count = 0
		_seats[i].winner = false
		_seats[i].active = false
		_seats[i].play(Kind.REST)
	_stake.show_worth(now.steps[0])
	_stake.show_tricks([] as Array[int])
	_set_status(phrase.call(now.message))
	var deck := stock_pose()
	for n in 12:
		var seat := now.seat_of(n)
		var at := _t + n * DEAL_STEP
		if n % 4 == 0:
			_later(at, AudioManager.play_card_flip)
		if seat == 0:
			hand_delays.append(at)
			continue
		var card := _card("?", _l.stock_card, deck)
		card.hide()
		var fan := _fans[seat]
		card.fly(_tween, Transform2D(0.0, fan.position).scaled_local(Vector2.ONE * fan.card / card.size.x), at, 0.24, 14.0)
		_later(at + 0.25, func() -> void:
			card.hide()
			fan.count += 1)
	_t += 12 * DEAL_STEP + 0.20
	if not now.vira.is_empty():
		_note.hide()
		var turned := _card("?", _l.stock_card, deck)
		turned.hide()
		turned.fly(_tween, Transform2D(0.04, point(_l.vira)), _t - 0.12, 0.26, 18.0, now.vira)
		_later(_t - 0.12, AudioManager.play_card_flip)
		_t += 0.16
		_later(_t, _write_note)
	if not now.partner_hand.is_empty():
		_later(_t, func() -> void: _fans[2].count = 0)
		for i in now.partner_hand.size():
			var card := _card("?", _l.card, _hand_of(2))
			card.hide()
			card.fly(_tween, _open_pose(i), _t + i * 0.08, 0.30, 12.0, now.partner_hand[i])
		_t += 0.46
		return
	# Quem ainda não joga agora levanta as cartas para ver a mão.
	for i in range(1, 4):
		if now.held(i) == 3 and i != now.caller:
			_later(_t, _seats[i].play.bind(Kind.PEEK))
			_later(_t + 0.2, _fans[i].hide)
			_later(_t + 0.85, _fans[i].show)


func _hand_of(seat: int) -> Transform2D:
	var at := get_global_transform().affine_inverse() * _seats[seat].hand_point()
	return Transform2D(0.0, at).scaled_local(Vector2.ONE * 0.55)


## Quem ganhou a vaza puxa as quatro cartas. A vaza amarrada volta ao monte.
func _gather(before: READING) -> void:
	var seat := before.trick_winner()
	var goal := stock_pose() if seat < 0 else _pile(seat, _layer(now.takers.size() - 1))
	if seat > 0:
		_seats[seat].winner = false
		_seats[seat].play(Kind.CHECK)
	AudioManager.play_card_flip()
	for i in _plays.size():
		var card: Control = _plays[i]
		card.marked = false
		card.modulate = Color.WHITE
		card.fly(_tween, goal.scaled_local(Vector2.ONE * (_l.pile_card / _l.card)), 0.10 + i * 0.03, 0.32, 12.0, "?")
	_plays.clear()
	_t = 0.46


func _take_back() -> void:
	for i in _open.size():
		_open[i].fly(_tween, _hand_of(2), i * 0.04, 0.26, 10.0, "?")
		_later(i * 0.04 + 0.27, _open[i].hide)
	_later(0.34, func() -> void: _fans[2].count = 3)
	_t = 0.36


func _throw(i: int, seat: int, origin: Transform2D) -> void:
	if seat == 0:
		var mine := _card(now.plays[i], _l.card, origin.scaled_local(Vector2.ONE * hand_width() / (_l.card * _s)))
		mine.fly(_tween, _slot(0), _t, 0.26, 18.0)
		_plays.append(mine)
		_t += 0.14
		return
	var chair := _seats[seat]
	var spin: float = [0.0, 1.1, -0.9, -1.1][_place(seat)]
	var hand := _hand_of(seat)
	var card := _card(now.plays[i], _l.card, Transform2D(spin, hand.origin).scaled_local(Vector2.ONE * 0.55))
	card.hide()
	card.fly(_tween, _slot(seat), _t + RELEASE, FLIGHT, 34.0)
	_plays.append(card)
	_later(_t, func() -> void:
		chair.active = true
		_fans[seat].hide()
		# O gesto do Hold'em começa com um olhar; aqui a carta já sai da mão.
		chair.play(Kind.FOLD, -0.2))
	_later(_t + RELEASE, func() -> void:
		_fans[seat].count = maxi(0, _fans[seat].count - 1)
		_fans[seat].show())
	_later(_t + RELEASE + 0.26, func() -> void:
		chair.active = false
		chair.play(Kind.REST))
	_t += THROW_STEP
	if i == now.plays.size() - 1:
		_t += RELEASE


## O seu pedido e a resposta da adversária à direita.
func _my_call(before: READING) -> void:
	_set_status("")
	var step := before.level() + (2 if before.phase == Phase.OFFER else 1)
	_say(0, _shout(now.steps[mini(step, now.steps.size() - 1)]))
	AudioManager.play_piece_place()
	_t = 0.60
	if now.they_folded():
		_reply(1, false)
	elif now.phase != Phase.OFFER:
		_reply(1, true)


func _reply(seat: int, accepted: bool) -> void:
	var text: String = local.call("Aceito!", "Accepted!", "¡Acepto!") if accepted \
		else local.call("Corro!", "Fold!", "¡Me retiro!")
	_later(_t, func() -> void:
		_say(seat, text)
		_seats[seat].play(Kind.CHECK if accepted else Kind.LOSS))
	_t += 0.70
	_later(_t, _balloon.hide)


## O motor não anota o pedido de quem joga com você. Ele aparece como um degrau
## a mais no valor, ou como a desistência delas sem você ter pedido.
func _partner_called(before: READING, action: String, fresh: bool) -> bool:
	if action == "raise" or (before != null and before.leads_to_special()):
		return false
	if fresh:
		return now.they_folded() or now.level() > 0
	var asked := before.phase == Phase.OFFER
	if now.they_folded():
		return not asked or before.caller % 2 == 1
	# Um pedido que já estava na mesa responde por um degrau.
	return now.level() - before.level() - (1 if asked else 0) > 0


func _partner_call() -> void:
	var folded := now.they_folded()
	var step := now.level() + (1 if folded else 0)
	_later(_t, func() -> void:
		_say(2, _shout(now.steps[mini(step, now.steps.size() - 1)]))
		_seats[2].active = true
		_seats[2].play(Kind.WIN)
		AudioManager.play_piece_place())
	_t += 0.70
	_later(_t, func() -> void: _seats[2].active = false)
	if folded:
		_reply(3, false)
	elif now.phase != Phase.OFFER or now.caller != 3:
		_reply(3, true)
