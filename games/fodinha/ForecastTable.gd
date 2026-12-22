extends Control

## A mesa da Fodinha: quatro lugares com palpite, vazas e erros à vista, a vaza
## no meio e a vira ao lado do monte. O que fica na mesa é sempre função da
## vista do motor; a animação pode ser cortada a qualquer momento.

const READING := preload("res://games/fodinha/ForecastReading.gd")
const PLATES := preload("res://games/fodinha/ForecastPlates.gd")
const CARD := preload("res://shared/social/truco/TrucoCard.gd")
const TRUCO_TABLE := preload("res://shared/social/truco/TrucoTable.gd")
const TRUCO_PLATES := preload("res://shared/social/truco/TrucoPlates.gd")
const Kind := TableSeat.Kind
const Phase := READING.Phase

## Medidas do desenho. O x parte do centro da mesa e o y do alto. Nas listas
## por lugar a ordem é você, direita, frente, esquerda.
const TALL := {
	"extent": Vector2(720, 1180), "room": 0.28,
	"partner": Vector3(0, 290, 226), "side": Vector3(254, 566, 200), "tally": 44.0,
	"slots": [Vector2(0, 636), Vector2(94, 532), Vector2(0, 430), Vector2(-94, 532)], "card": 116.0,
	"stock": Vector2(-304, 680), "vira": Vector2(-212, 680), "stock_card": 84.0, "note": Vector2(-258, 762),
	"piles": [Vector2(262, 716), Vector2(212, 654), Vector2(148, 316), Vector2(-150, 632)],
	"hand": Vector2(0, 950), "hand_card": 168.0, "hand_room": 684.0, "hand_gap": 160.0,
	"status": Vector2(0, 811), "status_room": 692.0,
	"score": Vector2(-239, 80), "bids": Vector2(239, 80), "plate": Vector2(190, 112),
	"mine": Rect2(-336, 1092, 672, 76), "mine_beside": Rect2(-336, 1092, 330, 76), "command": Rect2(6, 1082, 330, 94),
	"guess": Rect2(-146, 386, 292, 190),
}
const WIDE := {
	"extent": Vector2(1280, 620), "room": 0.30,
	"partner": Vector3(0, 172, 148), "side": Vector3(530, 356, 176), "tally": 38.0,
	"slots": [Vector2(60, 306), Vector2(180, 300), Vector2(-60, 294), Vector2(-180, 300)], "card": 106.0,
	"stock": Vector2(-500, 484), "vira": Vector2(-404, 484), "stock_card": 86.0, "note": Vector2(-452, 574),
	"piles": [Vector2(300, 440), Vector2(400, 380), Vector2(120, 190), Vector2(-400, 380)],
	"hand": Vector2(0, 519), "hand_card": 118.0, "hand_room": 540.0, "hand_gap": 117.0,
	"status": Vector2(0, 408), "status_room": 700.0,
	"score": Vector2(-530, 62), "bids": Vector2(530, 62), "plate": Vector2(186, 96),
	"mine": Rect2(300, 528, 324, 72), "mine_beside": Rect2(300, 528, 324, 72), "command": Rect2(300, 418, 324, 94),
	"guess": Rect2(-300, 236, 600, 128),
}
const SLOT_ANGLES := [-0.05, 0.11, 0.04, -0.12]
const DEAL_STEP := 0.05
const BID_STEP := 0.52
const THROW_STEP := 0.40
const RELEASE := 0.30
const FLIGHT := 0.30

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
var _status_text := ""
var _tween: Tween
var _t := 0.0
var _glance := 0
var _seats: Array[TableSeat] = [null]
var _fans: Array = [null]
var _tallies: Array = []
var _score := PLATES.Number.new()
var _bids := PLATES.Number.new()
var _balloon := TRUCO_PLATES.Balloon.new()
var _status := Label.new()
var _note := Label.new()
var _cards := Control.new()
var _plays: Array = []
var _vira: Control


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	_cards.mouse_filter = MOUSE_FILTER_IGNORE
	for i in range(1, 4):
		_seats.append(TableSeat.new())
		add_child(_seats[i])
	for i in 4:
		_tallies.append(PLATES.Tally.new())
		add_child(_tallies[i])
	for i in range(1, 4):
		_fans.append(TRUCO_TABLE.Fan.new())
		add_child(_fans[i])
	_score.name = "Score"
	_bids.name = "Bids"
	add_child(_score)
	add_child(_bids)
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
	_balloon.z_index = 5
	add_child(_balloon)


func _ready() -> void:
	var watch := Timer.new()
	watch.wait_time = 3.1
	watch.autostart = true
	watch.timeout.connect(_look_around)
	add_child(watch)


## Enquanto você pensa, um adversário de cada vez olha a mesa.
func _look_around() -> void:
	if now == null or now.turn != 0 or _busy() or Quality3D.reduced_motion() or not is_visible_in_tree():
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
	queue_redraw()


func room_share() -> float:
	return _l.room


func point(at: Vector2) -> Vector2:
	return Vector2(size.x * 0.5 + at.x * _spread, at.y * _fall)


## Retângulo do desenho na tela. Cresce em volta do próprio centro.
func zone(key: String) -> Rect2:
	var rect: Rect2 = _l[key]
	var extent := rect.size * Vector2(_spread, _s)
	return Rect2(point(rect.get_center()) - extent * 0.5, extent)


func hand_width() -> float:
	return _l.hand_card * _s


func hand_pose(i: int, count: int) -> Transform2D:
	var side := i - (count - 1) * 0.5
	var gap: float = minf(_l.hand_gap, (_l.hand_room - _l.hand_card) / maxf(1.0, count - 1))
	return Transform2D(side * 0.045, point(_l.hand) + Vector2(side * gap, side * side * _l.hand_card * 0.022) * _s)


func hand_zone() -> Rect2:
	var extent := Vector2(_l.hand_room, _l.hand_card * CARD.RATIO) * _s
	return Rect2(point(_l.hand) - extent * 0.5, extent)


func stock_pose() -> Transform2D:
	return Transform2D(0.0, point(_l.stock))


func _slot(seat: int) -> Transform2D:
	return Transform2D(SLOT_ANGLES[seat], point(_l.slots[seat]))


func _sit(seat: int) -> void:
	var spec: Vector3 = _l.partner if seat == 2 else _l.side
	var side := spec.z * _s
	var chair := _seats[seat]
	chair.custom_minimum_size = Vector2.ZERO
	chair.size = Vector2(side, side + TableSeat.PLATE * 0.62)
	var foot := point(Vector2(spec.x * [0, 1, 0, -1][seat], spec.y))
	chair.position = foot - Vector2(chair.size.x * 0.5, chair.size.y)
	_tallies[seat].fit(Rect2(foot.x - side * 0.5, foot.y + 2, side, _l.tally * maxf(_s, 0.8)))
	var width := maxf(28.0, side * 0.16)
	_fans[seat].card = width
	_fans[seat].position = chair.position + Vector2(side * [0.0, 0.22, 0.80, 0.78][seat],
		chair.size.y - TableSeat.PLATE - width * CARD.RATIO * 0.5 + 3.0)


func _hand_of(seat: int) -> Transform2D:
	var at := get_global_transform().affine_inverse() * _seats[seat].hand_point()
	return Transform2D(0.0, at).scaled_local(Vector2.ONE * 0.55)


# ---------------------------------------------------------------- estado final

func _busy() -> bool:
	return _tween != null and _tween.is_valid()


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


func _rebuild() -> void:
	for child in _cards.get_children():
		_cards.remove_child(child)
		child.queue_free()
	_plays.clear()
	if now == null:
		return
	for i in range(1, 4):
		_seats[i].persona = TRUCO_TABLE.CAST.get(now.names[i], TRUCO_TABLE.DEFAULT_CAST[i])
		_seats[i].title = now.names[i]
		_sit(i)
		_fans[i].count = now.held(i)
		_fans[i].show()
	for i in 3:
		_card("?", _l.stock_card, stock_pose().translated(Vector2(-i, -i * 2.5) * _s))
	_vira = _card(now.vira, _l.stock_card, Transform2D(0.04, point(_l.vira)))
	_write_note()
	for i in now.plays.size():
		_plays.append(_card(now.plays[i], _l.card, _slot(now.seat_of(i))))
	_sync()


func _write_note() -> void:
	_write(_note, phrase.call("Manilha ") + now.trump, point(_l.note), 200.0 * _s, 26)


func _errors_text(count: int) -> String:
	return "%s %d" % [phrase.call("Erros ·").trim_suffix(" ·"), count]


## Placas e destaque de acordo com a vista atual.
func _sync() -> void:
	_balloon.hide()
	_place_plates()
	_score.tell("%d/%d" % [now.round_number, READING.SIZES.size()])
	_bids.tell("%d/%d" % [now.bid_total(), now.size()])
	_write(_status, _status_text, point(_l.status), _l.status_room * maxf(_s, 0.75), 27)
	var ended := now.phase in [Phase.END_TRICK, Phase.END_HAND]
	for i in 4:
		_tallies[i].tell(now.won[i], now.guesses[i])
		_tallies[i].active = i == 0 and now.turn == 0
		_tallies[i].accessibility_name = "%s %d/%s. %s" % [now.names[i], now.won[i],
			"–" if now.guesses[i] < 0 else str(now.guesses[i]), _errors_text(now.errors[i])]
		if i == 0:
			continue
		_seats[i].caption = _errors_text(now.errors[i])
		_seats[i].active = now.turn == i
		_seats[i].winner = now.leads(i) if now.phase == Phase.OVER else ended and now.trick_winner() == i
	_tallies[0].note = _errors_text(now.errors[0])
	var best := now.best_play()
	for i in _plays.size():
		_plays[i].marked = i == best
		_plays[i].modulate = Color.WHITE if i == best or now.plays.size() < 4 else Color("b9b0a6")
	if best >= 0:
		_plays[best].move_to_front()
	queue_redraw()


func _place_plates() -> void:
	var extent: Vector2 = _l.plate * _s
	_score.title = phrase.call("Mão ").strip_edges()
	_bids.title = local.call("Palpites", "Bids", "Pronósticos")
	_score.fit(Rect2(point(_l.score) - extent * 0.5, extent))
	_bids.fit(Rect2(point(_l.bids) - extent * 0.5, extent))
	_tallies[0].title = phrase.call("Você")
	_tallies[0].fit(zone("mine" if now.phase in [Phase.GUESS, Phase.PLAY] else "mine_beside"))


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
	# Enquanto se palpita, os botões ocupam o meio da mesa.
	if now == null or now.phase == Phase.GUESS:
		return
	for seat in 4:
		var box := CARD.extent(_l.card * _s)
		var slot := _slot(seat)
		draw_set_transform(slot.origin, slot.get_rotation())
		var lit := aiming and seat == 0
		var mark := TableStyle.plate(Color("ffda8840") if lit else Color("001a1430"),
			TableStyle.GOLD if lit else Color("d5d49f4c"), roundi(box.x * 0.09))
		mark.shadow_size = 0
		draw_style_box(mark, Rect2(box * -0.5, box))
	draw_set_transform(Vector2.ZERO)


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
	if not moving:
		_rebuild()
		return 0.0
	var fresh := before == null or action == "restart" or before.round_number != now.round_number \
		or (before.phase == Phase.OVER and now.phase != Phase.OVER)
	_tween = create_tween().set_parallel()
	_t = 0.0
	var thrown := 0
	var bid := 0
	if fresh:
		_deal(before)
	else:
		bid = before.given()
		_balloon.hide()
		if before.plays.size() == 4 and now.plays.size() < 4:
			_gather(before)
		else:
			thrown = before.plays.size()
	_place_plates()
	queue_redraw()
	for order in range(bid, now.given()):
		_bid(now.seat_of(order) if now.phase == Phase.GUESS or now.plays.is_empty() else _bidder(before, order))
	if bid < now.given():
		_later(_t, _balloon.hide)
	for i in range(thrown, now.plays.size()):
		_throw(i, now.seat_of(i), origin)
	_later(_t, _conclude)
	_later(_t + 1.1, func() -> void:
		_tween = null
		_rebuild())
	return _t


## Quem abre os palpites também abre a primeira vaza.
func _bidder(before: READING, order: int) -> int:
	return ((before.leader if before != null and before.phase == Phase.GUESS else now.leader) + order) % 4


func _conclude() -> void:
	_sync()
	if now.phase not in [Phase.END_HAND, Phase.OVER]:
		return
	for i in range(1, 4):
		var glad := now.leads(i) if now.phase == Phase.OVER else now.missed(i) == 0
		_seats[i].react(1 if glad else -1, 0.05 * i)
	if now.phase == Phase.OVER:
		if now.leads(0):
			AudioManager.play_win()
		else:
			AudioManager.play_lose()


func _deal(before: READING) -> void:
	AudioManager.play_shuffle()
	_balloon.hide()
	if before != null:
		for card: Control in _plays + [_vira]:
			card.marked = false
			card.modulate = Color.WHITE
			card.fly(_tween, stock_pose().scaled_local(Vector2.ONE * (_l.stock_card / _l.card)), 0.0, 0.24, 8.0, "?")
			_later(0.25, card.hide)
		_t = 0.26
	else:
		_rebuild()
		for card: Control in _plays + [_vira]:
			card.hide()
	_plays.clear()
	_place_plates()
	_note.hide()
	_status.hide()
	_score.tell("%d/%d" % [now.round_number, READING.SIZES.size()])
	_bids.tell("0/%d" % now.size())
	for i in 4:
		_tallies[i].tell(0, READING.PENDING)
		_tallies[i].active = false
		if i:
			_fans[i].count = 0
			_seats[i].caption = _errors_text(now.errors[i])
			_seats[i].winner = false
			_seats[i].active = false
			_seats[i].play(Kind.REST)
	for n in now.size() * 4:
		var seat := now.seat_of(n)
		var at := _t + n * DEAL_STEP
		if n % 4 == 0:
			_later(at, AudioManager.play_card_flip)
		if seat == 0:
			hand_delays.append(at)
			continue
		var card := _card("?", _l.stock_card, stock_pose())
		var fan: Control = _fans[seat]
		card.hide()
		card.fly(_tween, Transform2D(0.0, fan.position).scaled_local(Vector2.ONE * fan.card / card.size.x), at, 0.24, 14.0)
		_later(at + 0.25, func() -> void:
			card.hide()
			fan.count += 1)
	_t += now.size() * 4 * DEAL_STEP + 0.10
	var turned := _card("?", _l.stock_card, stock_pose())
	turned.hide()
	turned.fly(_tween, Transform2D(0.04, point(_l.vira)), _t, 0.26, 18.0, now.vira)
	_vira = turned
	_t += 0.28
	_later(_t, _write_note)


## Cada um fala o seu número e a placa dele passa a mostrar a meta.
func _bid(seat: int) -> void:
	var guess := now.guesses[seat]
	_later(_t, func() -> void:
		var total := 0
		_tallies[seat].tell(0, guess)
		for tally in _tallies:
			total += maxi(0, tally.guess)
		_bids.tell("%d/%d" % [total, now.size()])
		if seat == 0:
			return
		var chair := _seats[seat]
		var side := chair.size.x
		var mouth := chair.position + Vector2(side * [0.0, 0.26, 0.70, 0.74][seat], side * 0.40)
		var offset := Vector2(side * [0.0, -0.42, 0.52, 0.42][seat], side * [0.0, -0.40, 0.10, -0.40][seat])
		_balloon.say(str(guess), mouth, mouth + offset, Rect2(Vector2.ZERO, size), true)
		chair.play(Kind.CHECK)
		AudioManager.play_piece_place())
	_t += BID_STEP if seat else 0.12


## Quem ganhou puxa as cartas. A vaza empatada volta ao monte.
func _gather(before: READING) -> void:
	var seat := before.trick_winner()
	var goal := stock_pose() if seat < 0 else Transform2D(0.1, point(_l.piles[seat]))
	if seat > 0:
		_seats[seat].winner = false
		_seats[seat].play(Kind.CHECK)
	AudioManager.play_card_flip()
	for i in _plays.size():
		var card: Control = _plays[i]
		card.marked = false
		card.modulate = Color.WHITE
		card.fly(_tween, goal.scaled_local(Vector2.ONE * 0.5), 0.10 + i * 0.03, 0.32, 12.0, "?")
		_later(0.44 + i * 0.03, card.hide)
	_plays.clear()
	_place_plates()
	_t = 0.46


func _throw(i: int, seat: int, origin: Transform2D) -> void:
	if seat == 0:
		var mine := _card(now.plays[i], _l.card, origin.scaled_local(Vector2.ONE * hand_width() / (_l.card * _s)))
		mine.fly(_tween, _slot(0), _t, 0.26, 18.0)
		_plays.append(mine)
		_t += 0.14
		return
	var chair := _seats[seat]
	var fan: Control = _fans[seat]
	var spin: float = [0.0, 1.1, -0.9, -1.1][seat]
	var card := _card(now.plays[i], _l.card, Transform2D(spin, _hand_of(seat).origin).scaled_local(Vector2.ONE * 0.55))
	card.hide()
	card.fly(_tween, _slot(seat), _t + RELEASE, FLIGHT, 34.0)
	_plays.append(card)
	_later(_t, func() -> void:
		chair.active = true
		fan.hide()
		chair.play(Kind.FOLD, -0.2))
	_later(_t + RELEASE, func() -> void:
		fan.count = maxi(0, fan.count - 1)
		fan.show())
	_later(_t + RELEASE + 0.26, func() -> void:
		chair.active = false
		chair.play(Kind.REST))
	_t += THROW_STEP
	if i == now.plays.size() - 1:
		_t += RELEASE
