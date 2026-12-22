extends Control

## A mesa do Sete e Meio. A banca é a crupiê: ela distribui, vira a carta
## fechada e compra. O que fica na mesa é sempre função da vista do motor; a
## animação pode ser cortada a qualquer momento.

const PLATES := preload("res://games/sete_e_meio/SevenPlates.gd")
const CARD := preload("res://shared/social/truco/TrucoCard.gd")
const TRUCO_TABLE := preload("res://shared/social/truco/TrucoTable.gd")
const DEALER := preload("res://shared/assets/poker/crupie.png")
const Kind := TableSeat.Kind
const LIMIT := PLATES.LIMIT

const TALL := {
	"extent": Vector2(720, 1068), "room": 0.31,
	"dealer": 344.0, "tray": 330.0,
	"bank": Vector2(0, 449), "bank_card": 128.0, "bank_room": 640.0,
	"bank_gauge": Rect2(-250, 548, 500, 54),
	"others": 744.0, "other": 96.0,
	"hand": Vector2(0, 774), "hand_card": 206.0, "hand_room": 660.0,
	"crowd_hand": Vector2(0, 841), "crowd_card": 130.0,
	"gauge": Rect2(-336, 938, 672, 72), "status": Vector2(0, 1040),
	"mine": Vector2(-250, 74), "theirs": Vector2(250, 74), "plate": Vector2(180, 108),
}
const WIDE := {
	"extent": Vector2(1280, 620), "room": 0.36,
	"dealer": 236.0, "tray": 226.0,
	"bank": Vector2(-330, 336), "bank_card": 124.0, "bank_room": 560.0,
	"bank_gauge": Rect2(-590, 436, 520, 56),
	"others": 232.0, "other": 100.0,
	"hand": Vector2(330, 326), "hand_card": 138.0, "hand_room": 560.0,
	"crowd_hand": Vector2(330, 336), "crowd_card": 124.0,
	"gauge": Rect2(70, 436, 520, 56), "status": Vector2(-330, 552),
	"mine": Vector2(530, 66), "theirs": Vector2(-530, 66), "plate": Vector2(186, 104),
}
const POSES := [0, 1, 1, 2, 2, 3, 3, 4, 5, 5]
## Quando a carta deixa a mão da crupiê, dentro do gesto.
const RELEASE := 0.24
const GESTURE := 0.42
const DRAW_STEP := 0.62

var phrase: Callable
var local: Callable

var _l: Dictionary = TALL
var _s := 1.0
var _spread := 1.0
var _fall := 1.0
var _view: Dictionary = {}
var _status_text := ""
var _pose := 0
var _tween: Tween
var _t := 0.0
var _hand: Array = []
var _bank: Array = []
var _seats: Array[TableSeat] = []
var _seat_cards: Array = []
var _cards := Control.new()
var _score := PLATES.Points.new()
var _bank_score := PLATES.Points.new()
var _gauge := PLATES.Gauge.new()
var _bank_gauge := PLATES.Gauge.new()
var _status := Label.new()


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	_cards.mouse_filter = MOUSE_FILTER_IGNORE
	_score.name = "Score"
	_bank_score.name = "BankScore"
	_bank_score.ink = TableStyle.RED
	_gauge.name = "Total"
	_bank_gauge.name = "BankTotal"
	for part: Control in [_score, _bank_score, _gauge, _bank_gauge, _cards, _status]:
		add_child(part)
	_status.name = "Status"
	_status.mouse_filter = MOUSE_FILTER_IGNORE
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_status.add_theme_stylebox_override("normal", TableStyle.plate())
	_status.add_theme_color_override("font_color", TableStyle.GOLD)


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


func _zone(rect: Rect2) -> Rect2:
	var extent := rect.size * _s
	return Rect2(point(rect.get_center()) - extent * 0.5, extent)


func _crowd() -> int:
	return _view.rows.size() - 2


func _dealer_rect() -> Rect2:
	var side: float = _l.dealer * _s
	return Rect2(Vector2(size.x * 0.5 - side * 0.5, _l.tray * _fall - side * 0.965), Vector2.ONE * side)


## De onde a carta sai: a ponta da mão da crupiê no quadro do lançamento.
func _source() -> Transform2D:
	var rect := _dealer_rect()
	return Transform2D(0.15, rect.position + rect.size * Vector2(0.30, 0.82))


func _hand_width() -> float:
	return _l.crowd_card if _crowd() else _l.hand_card


## Fileira centrada que se aperta quando as cartas não cabem lado a lado.
func _row(center: Vector2, width: float, room: float, i: int, count: int) -> Transform2D:
	var gap := minf(width * 1.06, (room - width) / maxf(1.0, count - 1))
	return Transform2D(0.0, point(center) + Vector2((i - (count - 1) * 0.5) * gap * _s, 0))


func hand_pose(i: int, count: int) -> Transform2D:
	return _row(_l.crowd_hand if _crowd() else _l.hand, _hand_width(), _l.hand_room, i, count)


func _bank_pose(i: int, count: int) -> Transform2D:
	return _row(_l.bank, _l.bank_card, _l.bank_room, i, count)


# ---------------------------------------------------------------- contas de tela

## Em meios pontos, só para a régua acompanhar a carta que acabou de cair.
static func half_points(faces: Array) -> int:
	var sum := 0
	for face: String in faces:
		if face == "?":
			return -1
		var rank := face.left(-1)
		sum += 1 if rank in ["J", "Q", "K"] else (2 if rank == "A" else int(rank) * 2)
	return sum


func _faces(cards: Array) -> Array:
	return cards.map(func(card: Dictionary) -> String: return str(card.face))


func _number(half: int) -> String:
	if half < 0:
		return "?"
	return phrase.call("%d%s" % [floori(half / 2.0), ",5" if half % 2 else ""])


func _tell_gauges(mine: int, bank: int) -> void:
	_gauge.tell(mine, _number(mine))
	_bank_gauge.tell(bank, _number(bank))


# ---------------------------------------------------------------- estado final

func _busy() -> bool:
	return _tween != null and _tween.is_valid()


func settle() -> void:
	if _busy():
		_tween.kill()
		_tween = null
		_rebuild()


func _card(face: String, width: float, at: Transform2D) -> Control:
	var card := CARD.new(face, width * _s)
	card.place(at)
	_cards.add_child(card)
	return card


func _place_plates() -> void:
	var extent: Vector2 = _l.plate * _s
	_score.title = phrase.call("Você")
	_bank_score.title = phrase.call("Banca")
	_score.fit(Rect2(point(_l.mine) - extent * 0.5, extent))
	_bank_score.fit(Rect2(point(_l.theirs) - extent * 0.5, extent))
	_gauge.title = phrase.call("Você")
	_bank_gauge.title = phrase.call("Banca")
	_gauge.fit(_zone(_l.gauge))
	_bank_gauge.fit(_zone(_l.bank_gauge))
	_bank_score.visible = _crowd() == 0


## Em rede, as outras pessoas sentam entre a banca e a sua mão.
func _place_seats() -> void:
	while _seats.size() < _crowd():
		var fresh := TableSeat.new()
		_seats.append(fresh)
		add_child(fresh)
		move_child(fresh, _cards.get_index())
	_seat_cards.clear()
	for i in _seats.size():
		var chair := _seats[i]
		chair.visible = i < _crowd()
		if not chair.visible:
			continue
		var side: float = _l.other * _s
		chair.persona = TRUCO_TABLE.CAST.get(_view.names[i + 1], TRUCO_TABLE.DEFAULT_CAST[i % 3 + 1])
		chair.title = _view.names[i + 1]
		var cards: Array = _view.rows[i + 1].cards
		var sum := half_points(_faces(cards))
		chair.caption = "%s · %d/%d" % [_number(sum), _points_of(i + 1), PLATES.GOAL]
		chair.active = _view.get("turn") != null and int(_view.turn) == i + 1
		chair.winner = _won_hand(sum)
		chair.dimmed = sum > LIMIT
		var gap := minf(230.0, 700.0 / _crowd())
		var x := (i - (_crowd() - 1) * 0.5) * gap
		if _l == WIDE:
			# Deitado, a crupiê fica no meio e as pessoas dos dois lados dela.
			gap = 150.0
			x = (190.0 + floori(i / 2.0) * 158.0) * (-1.0 if i % 2 == 0 else 1.0)
		chair.custom_minimum_size = Vector2.ZERO
		chair.size = Vector2(minf(gap - 10.0, 176.0) * _s, side + TableSeat.PLATE * 0.62)
		var foot := point(Vector2(x, _l.others))
		chair.position = foot - Vector2(chair.size.x * 0.5, chair.size.y)
		for j in cards.size():
			var step := minf(14.0, 30.0 / cards.size())
			_card(cards[j].face, 40.0, Transform2D(0.0, foot + Vector2(side * 0.40 + j * step * _s, -TableSeat.PLATE - 24.0 * _s)))


## Quem bate a banca nesta mão. Igual ao motor: empate é da banca.
func _won_hand(sum: int) -> bool:
	var bank := half_points(_faces(_view.rows[0].cards))
	return bank >= 0 and sum <= LIMIT and (bank > LIMIT or sum > bank)


## O placar do motor é uma frase, com você primeiro.
func _points_of(seat: int) -> int:
	if _crowd() == 0:
		var pair := RegEx.create_from_string("(\\d+) × (\\d+)").search(_view.score)
		return int(pair.get_string(seat + 1)) if pair else 0
	var parts: PackedStringArray = str(_view.score).split(" · ")
	var part := parts[parts.size() - _crowd() - 1 + seat]
	return int(part.get_slice(" ", part.get_slice_count(" ") - 1))


func _rebuild() -> void:
	for child in _cards.get_children():
		_cards.remove_child(child)
		child.queue_free()
	_hand.clear()
	_bank.clear()
	_pose = 0
	_place_plates()
	_place_seats()
	var bank: Array = _faces(_view.rows[0].cards)
	var mine: Array = _faces(_view.hand)
	for i in bank.size():
		_bank.append(_card(bank[i], _l.bank_card, _bank_pose(i, bank.size())))
	for i in mine.size():
		_hand.append(_card(mine[i], _hand_width(), hand_pose(i, mine.size())))
		_name(_hand[i], i, mine[i])
	_conclude(false)


func _name(card: Control, i: int, face: String) -> void:
	card.name = "Hand_%d" % i
	card.accessibility_name = face


## Placas e destaque de quando a mesa parou.
func _conclude(animated: bool) -> void:
	var bank := half_points(_faces(_view.rows[0].cards))
	var mine := half_points(_faces(_view.hand))
	_pose = 0
	_tell_gauges(mine, bank)
	_score.tell(_points_of(0))
	if _crowd() == 0:
		_bank_score.tell(_points_of(1))
	var ended := bank >= 0
	var won := _won_hand(mine)
	_gauge.winner = ended and won
	_bank_gauge.winner = ended and not won and bank <= LIMIT
	_tint(_hand, mine > LIMIT, ended and won)
	_tint(_bank, bank > LIMIT, _bank_gauge.winner)
	_write_status(_status_text)
	queue_redraw()
	if animated and ended:
		if won:
			AudioManager.play_win()
		else:
			AudioManager.play_lose()


## As cartas que passaram do limite escurecem; as que valeram o ponto ganham filete.
func _tint(cards: Array, bust: bool, winner: bool) -> void:
	for card: Control in cards:
		card.modulate = Color("c98f84") if bust else Color.WHITE
		card.marked = winner


func _write_status(text: String) -> void:
	var font := _status.get_theme_font("font")
	var room: float = 672.0 * _s if _l == TALL else 560.0 * _s
	var px := 27
	var needed := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	if needed > room - 32:
		px = floori(px * (room - 32) / needed)
		needed = room - 32
	_status.text = text
	_status.visible = not text.is_empty()
	_status.add_theme_font_size_override("font_size", px)
	_status.size = Vector2(needed + 36, 42)
	_status.position = point(_l.status) - _status.size * 0.5


func _draw() -> void:
	if _view.is_empty():
		return
	var rect := _dealer_rect()
	var frame := DEALER.get_size() / Vector2(3, 2)
	draw_texture_rect_region(DEALER, rect, Rect2(Vector2(_pose % 3, floori(_pose / 3.0)) * frame, frame))
	# A bandeja cobre a cintura, deixando livre a mão que lança a carta.
	var tray := Rect2(rect.position + rect.size * Vector2(0.27, 0.925), rect.size * Vector2(0.53, 0.080))
	draw_style_box(TableStyle.plate(Color("421b0b"), Color("c99348"), 6), tray)
	var radius := tray.size.y * 0.42
	for i in 7:
		var at := tray.position + tray.size * Vector2((i + 0.5) / 7.0, 0.46)
		for layer in 3:
			_chip(at - Vector2(0, layer * radius * 0.26), radius, TableStyle.CHIPS[i % 4])


func _chip(at: Vector2, radius: float, color: Color) -> void:
	draw_set_transform(at, 0.0, Vector2(1, 0.6))
	draw_circle(Vector2(0, radius * 0.14), radius, color.darkened(0.6), true, -1, true)
	draw_circle(Vector2.ZERO, radius, color, true, -1, true)
	draw_circle(Vector2.ZERO, radius * 0.66, TableStyle.CREAM, false, 1.4, true)
	draw_set_transform(Vector2.ZERO)


# ---------------------------------------------------------------- animação

func _later(at: float, action: Callable) -> void:
	_tween.tween_callback(action).set_delay(maxf(at, 0.001))


## Conta a passagem da vista anterior para `next`. Devolve em quantos segundos
## a decisão volta para você.
func tell(next: Dictionary, action: String, status: String, moving: bool) -> float:
	settle()
	var before := _view
	_view = next
	_status_text = status
	if not moving:
		_rebuild()
		return 0.0
	var bank: Array = _faces(next.rows[0].cards)
	var mine: Array = _faces(next.hand)
	var had_bank: Array = [] if before.is_empty() else _faces(before.rows[0].cards)
	var had: Array = [] if before.is_empty() else _faces(before.hand)
	var fresh: bool = before.is_empty() or action in ["restart", "next"] or mine.slice(0, had.size()) != had \
		or (had_bank[0] != "?" and bank != had_bank)
	_tween = create_tween().set_parallel()
	_t = 0.0
	if fresh:
		_clear_table(before.is_empty())
		had = []
		had_bank = []
	else:
		_place_seats_again()
	for i in range(had.size(), mine.size()):
		_deal_mine(i, mine)
	if had_bank.is_empty():
		_deal_bank(0, bank, "?", mine)
	if bank[0] != "?":
		_reveal(bank, mine)
	_later(_t, _conclude.bind(true))
	_later(_t + 0.6, func() -> void:
		_tween = null
		_rebuild())
	return _t


## As mãos dos outros mudam a cada jogada em rede; as cartas deles são refeitas.
func _place_seats_again() -> void:
	if _crowd() == 0:
		return
	for child in _cards.get_children():
		if child not in _hand and child not in _bank:
			_cards.remove_child(child)
			child.queue_free()
	_place_seats()


func _clear_table(first: bool) -> void:
	_place_plates()
	_tell_gauges(0, -1)
	_gauge.winner = false
	_bank_gauge.winner = false
	_status.hide()
	_score.tell(_points_of(0))
	if _crowd() == 0:
		_bank_score.tell(_points_of(1))
	var gone := _cards.get_children()
	_hand.clear()
	_bank.clear()
	_place_seats()
	if first or gone.is_empty():
		return
	AudioManager.play_shuffle()
	for card: Control in gone:
		card.name = "Gone"
		card.marked = false
		card.modulate = Color.WHITE
		card.fly(_tween, _source().scaled_local(Vector2.ONE * 0.3), 0.0, 0.26, 10.0, "?")
		_later(0.27, card.hide)
	_t = 0.28


## A crupiê separa a carta do baralho e lança. Ela sai fechada e vira no caminho.
func _throw(face: String, width: float, goal: Transform2D) -> Control:
	var at := _t
	_tween.tween_method(func(t: float) -> void:
		var frame: int = POSES[mini(9, int(t * 10))]
		if frame != _pose:
			_pose = frame
			queue_redraw()
	, 0.0, 1.0, GESTURE).set_delay(at)
	_later(at + GESTURE + 0.12, func() -> void:
		_pose = 0
		queue_redraw())
	var card := _card("?", width, _source().scaled_local(Vector2.ONE * 0.32))
	card.hide()
	card.fly(_tween, goal, at + RELEASE, 0.32, 22.0, face if face != "?" else "")
	_later(at + RELEASE, AudioManager.play_card_flip)
	return card


## As que já estavam na mesa abrem espaço para a nova.
func _make_room(cards: Array, pose: Callable, count: int) -> void:
	for j in cards.size():
		cards[j].fly(_tween, pose.call(j, count), _t + 0.10, 0.22, 0.0)


func _deal_mine(i: int, mine: Array) -> void:
	_make_room(_hand, hand_pose, i + 1)
	var card := _throw(mine[i], _hand_width(), hand_pose(i, i + 1))
	_name(card, i, mine[i])
	_hand.append(card)
	var sum := half_points(mine.slice(0, i + 1))
	_later(_t + RELEASE + 0.30, func() -> void:
		_gauge.tell(sum, _number(sum))
		_tint(_hand, sum > LIMIT, false))
	_t += DRAW_STEP


func _deal_bank(i: int, bank: Array, face: String, _mine: Array) -> void:
	_make_room(_bank, _bank_pose, i + 1)
	_bank.append(_throw(face, _l.bank_card, _bank_pose(i, i + 1)))
	if face != "?":
		var sum := half_points(bank.slice(0, i + 1))
		_later(_t + RELEASE + 0.30, func() -> void:
			_bank_gauge.tell(sum, _number(sum))
			_tint(_bank, sum > LIMIT, false))
	_t += DRAW_STEP


## A carta fechada vira no lugar e a banca compra até alcançar a soma.
func _reveal(bank: Array, mine: Array) -> void:
	_status.hide()
	_t += 0.18
	var closed: Control = _bank[0]
	closed.fly(_tween, _bank_pose(0, 1), _t, 0.40, 26.0, bank[0])
	_later(_t, AudioManager.play_card_flip)
	var sum := half_points(bank.slice(0, 1))
	_later(_t + 0.36, func() -> void: _bank_gauge.tell(sum, _number(sum)))
	_t += 0.62
	for i in range(1, bank.size()):
		_deal_bank(i, bank, bank[i], mine)
