extends Control

## Em Dragão x Tigre os versos viajam antes de o motor informar as cartas.
## No Baccarat a distribuição e a virada seguem o recibo completo.
const BRASS := Color("#edc77f")
const FELT := Color("#084133")
const NIGHT := Color("#102437")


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
		draw_rect(Rect2(Vector2(2, 5), size), Color(0, 0, 0, 0.28))
		if revealed:
			CardArt2D.draw_table_face(self, Rect2(Vector2.ZERO, size), CardArt2D.RANKS[card.rank - 1], card.suit)
		else:
			CardArt2D.draw_back(self, Rect2(Vector2.ZERO, size))


var _baccarat := false
var _sides := []
var _portraits: Array[Texture2D] = []
var _hands: Array = [[], []]
var _score := ["—", "—"]
var _deal := {}
var _travel := 0.0
var _time := 0.0
var _duration := 0.0
var _revealed := 0
var _frame := StyleBoxFlat.new()


func setup(baccarat: bool) -> void:
	_baccarat = baccarat
	_sides = ["player", "banker"] if baccarat else ["dragon", "tiger"]
	_frame.bg_color = FELT if _baccarat else NIGHT
	_frame.border_color = BRASS
	_frame.set_corner_radius_all(22)
	_frame.set_border_width_all(2)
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
	size_flags_vertical = SIZE_EXPAND_FILL
	custom_minimum_size.y = 248
	resized.connect(_layout)
	_layout()


## No telefone alto, dar uma faixa inteira a cada mão evita cartas pequenas.
func _stacked() -> bool:
	return size.y > maxf(520.0, size.x * 0.88)


func _lane(side: int) -> Rect2:
	if _stacked():
		return Rect2(0, side * size.y * 0.5, size.x, size.y * 0.5)
	return Rect2(side * size.x * 0.5, 0, size.x * 0.5, size.y)


func _shoe() -> Vector2:
	return Vector2(size.x - 44 if _stacked() else size.x * 0.5, 38)


func _draw() -> void:
	if size.x < 120 or size.y < 96:
		return
	draw_style_box(_frame, Rect2(Vector2.ZERO, size))
	if _stacked():
		draw_line(Vector2(12, size.y / 2), Vector2(size.x - 12, size.y / 2), Color(BRASS, 0.4), 2)
	else:
		draw_line(Vector2(size.x / 2, 78), Vector2(size.x / 2, size.y - 12), Color(BRASS, 0.4), 2)
	CardArt2D.draw_back(self, Rect2(_shoe() - Vector2(20, 28), Vector2(40, 56)))
	for side in 2:
		var lane := _lane(side)
		var name_key: String = "CARD_" + _sides[side].to_upper()
		var label := "%s  ·  %s" % [tr(name_key), _score[side]]
		var won: bool = not _deal.is_empty() and _time >= _duration and _deal.winner == _sides[side]
		if won:
			label = "✓ " + label
		var font := get_theme_default_font()
		var px := mini(36, floori(36 * (lane.size.x - 58) / font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 36).x))
		var offset := 20 if _stacked() else (4 if side == 0 else 36)
		draw_string(font, lane.position + Vector2(offset, 49), label,
			HORIZONTAL_ALIGNMENT_CENTER, lane.size.x - 40, px, BRASS if won else Color.WHITE)
		if not _baccarat:
			var diameter := minf(lane.size.y - 88, lane.size.x * 0.49)
			var x := 10.0 if side == 0 else size.x - 10 - diameter
			draw_texture_rect(_portraits[side], Rect2(Vector2(x, lane.get_center().y + 30 - diameter / 2),
				Vector2.ONE * diameter), false)


func _prepare(result: Dictionary) -> void:
	_deal = result
	_revealed = 0
	if result.is_empty():
		_duration = 0.0
		for hand in _hands:
			for face: Face in hand:
				face.card = {}
				face.revealed = false
				face.queue_redraw()
		return
	var total: int = result.left.size() + result.right.size()
	_duration = 0.26 * (total - 1) + 0.48 if _baccarat else 0.86
	for side in 2:
		var cards: Array = result.left if side == 0 else result.right
		for i in cards.size():
			var face: Face = _hands[side][i]
			face.card = cards[i]
			face.revealed = false
			face.queue_redraw()


## A mesa contínua usa o tempo da rodada. Quem entra durante a distribuição
## vê o mesmo ponto da virada e não inicia uma animação independente.
func render_deal(result: Dictionary, progress: float, travel: float) -> void:
	if _deal != result:
		_prepare(result)
	elif _travel == travel and _time == progress * _duration:
		return
	_travel = travel
	_set_time(progress * _duration)


func present(result: Dictionary, motion: bool) -> void:
	_prepare(result)
	if motion:
		_set_time(0.0)
		var tween := create_tween()
		tween.tween_method(_set_time, 0.0, _duration, _duration)
		await tween.finished
	else:
		_set_time(_duration)


func _set_time(t: float) -> void:
	_time = t
	_layout()


func _layout() -> void:
	if size.x < 120 or size.y < 96:
		return
	var shown := 0
	var description := PackedStringArray()
	for side in 2:
		var lane := _lane(side)
		var cards: Array = [] if _deal.is_empty() else (_deal.left if side == 0 else _deal.right)
		var count := cards.size() if cards else (2 if _baccarat else 1)
		var slots := maxi(_deal.left.size(), _deal.right.size()) if cards and _baccarat else count
		var max_width := (lane.size.x - 28 - 8 * (slots - 1)) / slots if _baccarat else lane.size.x * 0.40
		var width := minf((lane.size.y - 94) / 1.42, max_width)
		var step := minf(width + 8.0, (lane.size.x - width - 26) / maxi(1, count - 1))
		var center := lane.get_center() + Vector2(0, 30)
		if not _baccarat:
			center.x += lane.size.x * (0.24 if side == 0 else -0.24)
		var visible_cards := PackedStringArray()
		var score := 0
		for index: int in _hands[side].size():
			var face: Face = _hands[side][index]
			if index >= count:
				face.hide()
				continue
			var order := index * 2 + side
			if index == 2 and side == 1 and _deal.left.size() == 2:
				order = 4
			var start := order * 0.26
			var travel := smoothstep(side, side + 1, _travel * 2.0)
			if _baccarat:
				travel = smoothstep(start, start + 0.25, _time) if cards else 1.0
			var flip_at := start + 0.25 if _baccarat else 0.56
			var flip := smoothstep(flip_at, flip_at + 0.22, _time) if cards else 0.0
			var landing := center + Vector2((index - 0.5 * (count - 1)) * step, 0)
			face.size = Vector2(width, width * 1.42).round()
			face.pivot_offset = face.size / 2
			face.position = (_shoe().lerp(landing, travel) - face.pivot_offset).round()
			face.scale = Vector2(maxf(0.02, absf(cos(PI * flip))), 1.0) * lerpf(40.0 / width, 1.0, travel)
			face.visible = travel > 0
			face.modulate.a = 0.56 if _baccarat and cards.is_empty() else 1.0
			if face.revealed != (flip >= 0.5):
				face.revealed = flip >= 0.5
				face.queue_redraw()
			if face.revealed:
				shown += 1
				var rank: int = face.card.rank
				score += rank if rank < 10 else 0
				visible_cards.append(CardArt2D.RANKS[rank - 1] + CardArt2D.suit_symbol(face.card.suit))
		_score[side] = "—" if visible_cards.is_empty() else str(score % 10)
		if cards and visible_cards.size() == count:
			_score[side] = str(_deal.left_score if side == 0 else _deal.right_score)
		description.append("%s · %s · %s" % [tr("CARD_" + _sides[side].to_upper()),
			" ".join(visible_cards), _score[side]])
	if shown > _revealed:
		WalletService.play_effect("card_flip")
		_revealed = shown
	# As cartas são nós independentes. O feltro só muda com o placar e o vencedor.
	var text := " / ".join(description)
	if text != accessibility_name or _time >= _duration:
		accessibility_name = text
		queue_redraw()
