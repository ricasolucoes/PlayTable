extends Control

## As duas mãos e a crupiê. Em Dragão x Tigre os versos viajam antes de o motor
## informar as cartas. No Baccarat a distribuição segue o recibo completo.
const Art := preload("res://shared/casino/TableArt.gd")
const RATIO := 1.42
const GAP := 8.0
const LABEL := 58.0

## Passos do Baccarat, em segundos: o gesto da crupiê, a pausa e a virada.
const DEAL := 0.34
const PAUSE := 0.12
const FLIP := 0.24
## Viradas de Dragão x Tigre, em fração do tempo que a mesa reserva para elas.
const TURNS := [[0.64, 0.80], [0.695, 0.97]]


class Face extends Control:
	var card := {}
	var revealed := false

	func _init() -> void:
		mouse_filter = MOUSE_FILTER_IGNORE
		# As cartas se cruzam somente durante a distribuição.
		set_meta("allow_overlay", true)

	func _draw() -> void:
		if size.x < 2.0:
			return
		draw_rect(Rect2(Vector2(2, 5), size), Color(0, 0, 0, 0.34))
		if revealed:
			CardArt2D.draw_table_face(self, Rect2(Vector2.ZERO, size), CardArt2D.RANKS[card.rank - 1], card.suit)
		else:
			CardArt2D.draw_back(self, Rect2(Vector2.ZERO, size))


## Lado da crupiê e altura em que o feltro começa. Quem mede é a tela.
var dealer_side := 0.0
var crown := 0.0

var _baccarat := false
var _sides := []
var _portraits: Array[Texture2D] = []
var _hands: Array = [[], []]
var _score := ["—", "—"]
var _deal := {}
var _starts := [[], []]
var _flips := [[], []]
var _third := INF
var _travel := 0.0
var _time := 0.0
var _duration := 0.0
var _revealed := 0
var _landed := 0
var _pose := 0
var _sweep := 0.0
var _motion: Tween
var _slot_frame := StyleBoxFlat.new()


func setup(baccarat: bool) -> void:
	_baccarat = baccarat
	_sides = ["player", "banker"] if baccarat else ["dragon", "tiger"]
	_slot_frame.bg_color = Color("001a1428")
	_slot_frame.border_color = Color("e4dcae78")
	_slot_frame.set_corner_radius_all(12)
	_slot_frame.set_border_width_all(2)
	if not baccarat:
		for id: String in _sides:
			_portraits.append(load("res://shared/casino/art/%s.png" % id))
	for side in 2:
		for i in (3 if baccarat else 1):
			var card := Face.new()
			card.name = "%s%d" % [_sides[side], i + 1]
			add_child(card)
			_hands[side].append(card)
	mouse_filter = MOUSE_FILTER_IGNORE
	resized.connect(_layout)
	_layout()


## Bandeja da casa, em coordenadas globais.
func tray_point() -> Vector2:
	return get_global_transform() * (Vector2(size.x * 0.5, 0) + Art.TRAY * dealer_side)


func _hand_point() -> Vector2:
	return Vector2(size.x * 0.5, 0) + Art.HAND * dealer_side if dealer_side > 0.0 else Vector2(size.x * 0.5, 24)


func _cards(side: int) -> Array:
	return [] if _deal.is_empty() else (_deal.left if side == 0 else _deal.right)


func _lane(side: int) -> Rect2:
	return Rect2(side * size.x * 0.5, crown, size.x * 0.5, size.y - crown)


## Em feltro baixo as placas sobem para o salão, ao lado da crupiê, e a altura
## inteira fica para as cartas.
func labels_up() -> bool:
	var lane := _lane(0)
	return dealer_side > 120.0 and (lane.size.y - LABEL) / RATIO < lane.size.x * 0.40


func _header_height() -> float:
	return 0.0 if labels_up() else LABEL


## Onde a carta repousa. A terceira carta abre espaço só quando sai do baralho,
## para o tamanho das outras não anunciar a compra.
func _landing(side: int, index: int) -> Rect2:
	var lane := _lane(side)
	var above := _header_height()
	var center := lane.position + Vector2(lane.size.x * 0.5, above + (lane.size.y - above) * 0.5)
	var tall := (lane.size.y - above - 10.0) / RATIO
	var width: float
	if _baccarat:
		var grow := smoothstep(_third - 0.03, _third + DEAL * Art.RELEASE, _time)
		var most := lerpf(2.0, 3.0, grow)
		width = minf(tall, (lane.size.x - 22.0 - GAP * (most - 1.0)) / most)
		var mine := most if _cards(side).size() == 3 else 2.0
		center.x += (index - (mine - 1.0) * 0.5) * (width + GAP)
	else:
		width = minf(tall, lane.size.x * 0.43)
		center.x += (_portrait_side() + 10.0) * (0.5 if side == 0 else -0.5)
	var extent := Vector2(width, width * RATIO).round()
	return Rect2((center - extent * 0.5).round(), extent)


func _portrait_side() -> float:
	var lane := _lane(0)
	return minf(lane.size.y - _header_height() - 4.0, lane.size.x * 0.48)


func _portrait_rect(side: int) -> Rect2:
	var card := _landing(side, 0)
	var extent := _portrait_side()
	var x := card.position.x - 10.0 - extent if side == 0 else card.end.x + 10.0
	return Rect2(Vector2(x, card.get_center().y - extent * 0.5), Vector2.ONE * extent)


func _finished() -> bool:
	return not _deal.is_empty() and _time >= _duration and _sweep == 0.0


func _draw() -> void:
	if size.x < 120 or size.y < 96:
		return
	if dealer_side > 60.0:
		Art.draw_dealer(self, Vector2(size.x * 0.5, 0), dealer_side, _pose)
	for side in 2:
		var won: bool = _finished() and _deal.winner == _sides[side]
		var lost: bool = _finished() and not won and _deal.winner != "tie"
		for index in (2 if _baccarat else 1):
			draw_style_box(_slot_frame, _landing(side, index))
		if not _baccarat:
			draw_texture_rect(_portraits[side], _portrait_rect(side), false,
				Color(0.5, 0.45, 0.47) if lost else Color.WHITE)
		_draw_label(side, won, lost)


func _draw_label(side: int, won: bool, lost: bool) -> void:
	var lane := _lane(side)
	var label := tr("CARD_" + _sides[side].to_upper())
	if _score[side] != "—":
		label += "   " + _score[side]
	if won:
		label = "✓ " + label
	var font := get_theme_default_font()
	var px := 30
	var center := Vector2(lane.get_center().x, lane.position.y + LABEL * 0.5)
	var room := minf(lane.size.x - 20.0, 300.0)
	if labels_up():
		# A placa cabe entre a borda e o ombro da crupiê, rente ao latão.
		var free := size.x * 0.5 - dealer_side * 0.36
		center = Vector2(minf(center.x, free * 0.5), dealer_side - LABEL * 0.5)
		if side:
			center.x = size.x - center.x
		room = minf(room, free)
	var wide := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	if wide > room - 24.0:
		px = floori(px * (room - 24.0) / wide)
		wide = room - 24.0
	var extent := Vector2(maxf(wide + 40.0, minf(180.0, room)), LABEL - 10.0)
	var box := Rect2((center - extent * 0.5).round(), extent)
	draw_style_box(TableStyle.plate(Color("0c4638") if won else TableStyle.NIGHT,
		TableStyle.GREEN if won else TableStyle.BRASS, 14), box)
	draw_string(font, box.position + Vector2(0, (extent.y + font.get_ascent(px) - font.get_descent(px)) * 0.5),
		label, HORIZONTAL_ALIGNMENT_CENTER, extent.x, px, TableStyle.MUTED if lost else TableStyle.CREAM)


func _prepare(result: Dictionary) -> void:
	if _motion:
		_motion.kill()
		_motion = null
	_deal = result
	_revealed = 0
	_landed = 0
	_sweep = 0.0
	_starts = [[], []]
	_flips = [[], []]
	_third = INF
	_duration = 0.0
	for side in 2:
		var cards := _cards(side)
		for i in _hands[side].size():
			var face: Face = _hands[side][i]
			face.card = cards[i] if i < cards.size() else {}
			face.revealed = false
			face.queue_redraw()
	if result.is_empty():
		return
	if not _baccarat:
		_duration = 1.0
		return
	var t := 0.0
	for i in 2:
		for side in 2:
			_starts[side].append(t)
			t += DEAL
	for side in 2:
		t += PAUSE
		_flips[side].append_array([t, t])
		t += FLIP
	for side in 2:
		if _cards(side).size() == 3:
			t += PAUSE
			_third = minf(_third, t)
			_starts[side].append(t)
			t += DEAL
			_flips[side].append(t)
			t += FLIP
	_duration = t + PAUSE


## A mesa contínua usa o tempo da rodada. Quem entra durante a distribuição
## vê o mesmo ponto da virada e não inicia uma animação independente.
func render_deal(result: Dictionary, progress: float, travel: float) -> void:
	if _deal != result:
		_prepare(result)
	elif _travel == travel and _time == progress * _duration and _sweep == 0.0:
		return
	_travel = travel
	_sweep = 0.0
	_set_time(progress * _duration)


func present(result: Dictionary, motion: bool) -> void:
	_prepare(result)
	if motion:
		_set_time(0.0)
		_motion = create_tween()
		_motion.tween_method(_set_time, 0.0, _duration, _duration)
		await _motion.finished
	else:
		_set_time(_duration)


## Um toque na mesa leva a distribuição ao fim. O recibo já existe.
func finish() -> void:
	if _motion and _motion.is_running() and _time < _duration:
		_motion.custom_step(_duration)


## Recolhe as cartas da rodada anterior para a mão da crupiê. `amount` vai de 0,
## cartas na mesa, a 1, mesa limpa.
func sweep(amount: float) -> void:
	_sweep = amount
	_layout()
	queue_redraw()


func clear(motion: bool) -> void:
	if _deal.is_empty():
		return
	if not motion:
		_prepare({})
		_set_time(0.0)
		return
	finish()
	_motion = create_tween()
	_motion.tween_method(sweep, 0.0, 1.0, 0.26)
	_motion.tween_callback(func() -> void:
		_prepare({})
		_set_time(0.0))


func _set_time(t: float) -> void:
	_time = t
	_layout()
	queue_redraw()


## Andamento do gesto que distribui a carta. Fora de 0 a 1 a mão está parada.
func _gesture(side: int, index: int) -> float:
	if not _baccarat:
		return _travel * 2.0 - side
	return -1.0 if _deal.is_empty() else (_time - float(_starts[side][index])) / DEAL


func _turn(side: int, index: int) -> float:
	if _deal.is_empty():
		return 0.0
	if _baccarat:
		var at: float = _flips[side][index]
		return smoothstep(at, at + FLIP, _time)
	return smoothstep(TURNS[side][0], TURNS[side][1], _time)


func _layout() -> void:
	if size.x < 120 or size.y < 96:
		return
	var shown := 0
	var down := 0
	var description := PackedStringArray()
	_pose = 0
	for side in 2:
		var count := (_cards(side).size() if _baccarat else 1)
		var visible_cards := PackedStringArray()
		var score := 0
		for index: int in _hands[side].size():
			var face: Face = _hands[side][index]
			if index >= count:
				face.hide()
				continue
			var gesture := _gesture(side, index)
			if gesture > 0.0 and gesture < 1.0:
				_pose = Art.pose_at(gesture)
			var flight := Art.flight_at(gesture)
			_place(face, _landing(side, index), flight, _turn(side, index), -1.2 if side else 1.2)
			down += int(flight >= 1.0)
			if face.revealed:
				shown += 1
				var rank: int = face.card.rank
				score += rank if rank < 10 else 0
				visible_cards.append(CardArt2D.RANKS[rank - 1] + CardArt2D.suit_symbol(face.card.suit))
		_score[side] = "—" if visible_cards.is_empty() or _sweep > 0.0 else str(score % 10)
		if _sweep == 0.0 and count and visible_cards.size() == count:
			_score[side] = str(_deal.left_score if side == 0 else _deal.right_score)
		description.append("%s · %s · %s" % [tr("CARD_" + _sides[side].to_upper()),
			" ".join(visible_cards), _score[side]])
	if shown > _revealed or down > _landed:
		WalletService.play_effect("card_flip")
	_revealed = shown
	_landed = down
	accessibility_name = " / ".join(description)


func _place(face: Face, landing: Rect2, flight: float, turn: float, spin: float) -> void:
	var hand := _hand_point()
	var small := Art.HELD_CARD * dealer_side / landing.size.x if dealer_side > 0.0 else 0.3
	var center := hand.lerp(landing.get_center(), 1.0 - pow(1.0 - flight, 1.6))
	center.y -= sin(PI * flight) * dealer_side * 0.115
	var zoom := lerpf(small, 1.0, flight)
	face.rotation = spin * (1.0 - flight)
	face.modulate.a = 1.0
	if _sweep > 0.0:
		var back := smoothstep(0.0, 1.0, _sweep)
		center = landing.get_center().lerp(hand, back)
		zoom = lerpf(1.0, small, back)
		face.modulate.a = 1.0 - smoothstep(0.75, 1.0, _sweep)
	face.size = landing.size
	face.pivot_offset = landing.size * 0.5
	face.position = (center - face.pivot_offset).round()
	face.scale = Vector2(maxf(0.02, absf(cos(PI * turn))), 1.0) * zoom
	face.visible = flight > 0.0
	var open := turn >= 0.5
	if face.revealed != open:
		face.revealed = open
		face.queue_redraw()
