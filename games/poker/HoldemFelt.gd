extends Control

## A posição de uma carta é calculada no quadro atual. Assim a distribuição
## continua apontando para a cadeira certa mesmo com a tela em rotação.
signal dealt

const Rules := preload("res://games/poker/HoldemRules.gd")
const Chips := preload("res://games/roleta_americana/RouletteTable.gd")
const ROOM := preload("res://shared/assets/poker/sala_holdem.png")
const DEALER := preload("res://shared/assets/poker/crupie.png")
const Gesture := preload("res://games/poker/HoldemGesture.gd")
const Kind := Gesture.Kind
const NAMES := ["HE_YOU", "Yumi", "Léo", "Clara", "Raul"]
const GOLD := Color("ffdb8a")
const IVORY := Color("fff7e1")
const NIGHT := Color("181019ef")
const GREEN := Color("74ffbc")
const CHIP := [Color("b22730"), Color("1a539c"), Color("20836a"), Color("502387")]
const COMMUNITY := 5
const RELEASE := 0.46
const POSES := [0, 1, 2, 3, 4, 5, 5, 4, 1, 0]

var game: Rules
## Cadeira de quem está no aparelho. As regras usam a cadeira da mesa; o desenho,
## os gestos e `visible_hands` usam a posição na tela, com esta cadeira embaixo.
var me := 0
## Nomes das pessoas da partida em rede, por cadeira.
var people := {}
var message := ""
var dealing := false
var pose := 0
var visible_board := 0
var visible_hands := [0, 0, 0, 0, 0]
var _deliveries: Array[Vector2i] = []
var _elapsed := 0.0
var _cursor := 0
var _progress := 0.0
var _portrait := false
var _width := 0.0
var _scale := 1.0
var gestures: Array[Gesture] = []
var _glance_in := 0.0
var _observer := 0
var _award_time := 1.0


func _ready() -> void:
	for i in Rules.COUNT:
		gestures.append(Gesture.new())
	mouse_filter = MOUSE_FILTER_IGNORE
	set_process(false)


## Posição na tela de uma cadeira da mesa.
func place_of(seat: int) -> int:
	return posmod(seat - me, Rules.COUNT)


## Cadeira da mesa que aparece numa posição da tela.
func seat_at(place: int) -> int:
	return (place + me) % Rules.COUNT


## O retrato acompanha a cadeira. A cadeira 0 não tem retrato e, vista por outra
## pessoa, usa o da cadeira de quem olha, que ali ninguém vê.
func _face(place: int) -> int:
	var seat := seat_at(place)
	return seat if seat > 0 else me


func seat_name(seat: int) -> String:
	if seat == me:
		return tr("HE_YOU")
	return people.get(seat, NAMES[_face(place_of(seat))])


## Mesa vazia, sem nada a caminho.
func clear() -> void:
	dealing = false
	visible_board = 0
	visible_hands.fill(0)
	_deliveries.clear()
	_cursor = 0
	_progress = 0.0
	_award_time = 1.0
	for motion in gestures:
		motion.play(Kind.REST)
	queue_redraw()


func distribute() -> void:
	_deliveries.clear()
	if game.board.is_empty():
		visible_board = 0
		visible_hands.fill(0)
		_award_time = 1
		for motion in gestures:
			motion.play(Kind.REST)
		if not Quality3D.reduced_motion():
			# Os blinds entram enquanto a crupiê começa a distribuir.
			if game.small != me:
				gestures[place_of(game.small)].play(Kind.BET)
			if game.big != me:
				gestures[place_of(game.big)].play(Kind.BET, 0.27)
		for pass_index in 2:
			for i in game.order:
				_deliveries.append(Vector2i(place_of(i), pass_index))
	else:
		for i in range(visible_board, game.board.size()):
			_deliveries.append(Vector2i(COMMUNITY, i))
	pose = 0
	_progress = 0.0
	_cursor = 0
	_elapsed = 0.0
	dealing = true
	set_process(true)
	queue_redraw()


func show_action(i: int) -> void:
	var seat := game.seats[i]
	var motion := gestures[place_of(i)]
	if seat.folded:
		motion.play(Kind.FOLD)
	elif seat.action == "HE_CHECKED":
		AudioManager.play_click()
		motion.play(Kind.CHECK)
	else:
		motion.play(Kind.BET)
	# A cadeira local não tem retrato. O objeto parte direto do feltro.
	if Quality3D.reduced_motion():
		motion.advance(0, true)
	elif i == me:
		motion.advance(Gesture.FOLD_RELEASE if seat.folded else Gesture.BET_RELEASE)
	set_process(true)
	queue_redraw()


func turn_started() -> float:
	_glance_in = 2.7
	if Quality3D.reduced_motion():
		return 0
	if game.actor < 0:
		# Com o jogador fora da mão a IA joga mais rápido. Só a mudança de
		# rua precisa esperar que a última carta ou ficha chegue ao destino.
		var wait := 0.0
		for motion in gestures:
			wait = maxf(wait, motion.remaining_flight())
		return wait
	if game.actor != me and not gestures[place_of(game.actor)].moving():
		gestures[place_of(game.actor)].play(Kind.WATCH)
	set_process(true)
	return 0


func show_result() -> void:
	var reduced := Quality3D.reduced_motion()
	_award_time = 1.0 if reduced else 0.0
	for i in range(1, Rules.COUNT):
		var seat := game.seats[seat_at(i)]
		var motion := gestures[i]
		if seat.folded:
			continue
		# Um prêmio de pote paralelo pode ser menor que o total investido.
		var result := Kind.DRAW
		if seat.prize != seat.paid:
			result = Kind.WIN if seat.prize > seat.paid else Kind.LOSS
		motion.play(result, (0.06 if result == Kind.WIN else 0.18) + 0.04 * i)
		if reduced:
			motion.advance(0, true)
	set_process(not reduced)
	queue_redraw()


func _watch_table(delta: float) -> void:
	# Enquanto a pessoa decide, só uma das cadeiras ativas muda o olhar.
	# O rodízio não consome números aleatórios do baralho nem da IA.
	_glance_in -= delta
	if _glance_in > 0:
		return
	for step in Rules.COUNT - 1:
		_observer = _observer % (Rules.COUNT - 1) + 1
		if not game.seats[seat_at(_observer)].folded and not gestures[_observer].moving():
			gestures[_observer].play(Kind.WATCH)
			break
	_glance_in = 2.8 + 0.23 * _observer


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	var reduced := Quality3D.reduced_motion()
	var observing := not reduced and not dealing and game.actor == me
	if observing:
		_watch_table(delta)
	var animating := _award_time < 1.0
	if animating:
		_award_time = 1.0 if reduced else minf(1, _award_time + delta)
	for motion in gestures:
		if motion.moving():
			motion.advance(delta, reduced)
			animating = true
	if not dealing:
		if animating:
			queue_redraw()
		set_process(animating or observing)
		return
	var seconds := 0.04 if reduced else (0.42 if game.street == 0 else 0.55)
	_elapsed += delta
	while _elapsed >= seconds and _cursor < _deliveries.size():
		_elapsed -= seconds
		var slot := _deliveries[_cursor]
		if slot.x == COMMUNITY:
			visible_board += 1
		else:
			visible_hands[slot.x] += 1
			if not reduced and slot.x > 0 and slot.y == 1:
				var peek := gestures[slot.x]
				peek.play(Kind.PEEK, 0.06)
				peek.advance(_elapsed)
		_cursor += 1
		if not reduced or _cursor == _deliveries.size():
			AudioManager.play_card_flip()
	queue_redraw()
	if _cursor == _deliveries.size():
		pose = 0
		dealing = false
		dealt.emit()
		return
	_progress = 0.0 if reduced else _elapsed / seconds
	pose = POSES[mini(9, int(_progress * 10))]


func _point(x: float, y: float) -> Vector2:
	return Vector2(size.x * 0.5 + (x - 0.5) * _width, y * size.y)


func _text(value: String, center: Vector2, width: float, px: float, color := IVORY) -> void:
	var font := get_theme_default_font()
	var height := maxi(26 if px >= 20 else 18, roundi(px * _scale))
	var needed := font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, height).x
	if needed > width:
		height = floori(height * width / needed)
	var at := center + Vector2(-width * 0.5, (font.get_ascent(height) - font.get_descent(height)) * 0.5)
	draw_string_outline(font, at, value, HORIZONTAL_ALIGNMENT_CENTER, width + 1, height, 4, Color("190d12ce"))
	draw_string(font, at, value, HORIZONTAL_ALIGNMENT_CENTER, width + 1, height, color)


func _plate(center: Vector2, extent: Vector2, border: Color, fill := NIGHT) -> void:
	draw_style_box(TableStyle.plate(fill, border, roundi(15 * _scale)), Rect2(center - extent * 0.5, extent))


func _draw() -> void:
	if not game or size.y < 50:
		return
	_width = minf(size.x, size.y * 2.55)
	_portrait = _width < size.y * 1.3
	_scale = clampf(minf(_width / (720 if _portrait else 1160), size.y / (940 if _portrait else 540)), 0.82, 1.55)
	var source := ROOM.get_size()
	var view := minf(source.x, source.y * maxf(1.21, size.aspect()))
	draw_texture_rect_region(ROOM, Rect2(Vector2.ZERO, size),
		Rect2((source.x - view) * 0.5, 0, view, source.y))
	_draw_dealer()
	for i in range(1, Rules.COUNT):
		_draw_opponent(i)
	_draw_pot()
	for i in 5:
		var slot := _slot(COMMUNITY, i)
		if i < visible_board:
			_card(slot, game.board[i], 0, true)
		else:
			_plate(slot.get_center(), slot.size, Color("d5d49f60"), Color("001a1428"))
	if game.number and not game.seats[me].folded:
		for i in visible_hands[0]:
			_card(_slot(0, i), game.seats[me].hand[i], (i * 2 - 1) * 0.07, true)
		_draw_hero_bet()
	for i in Rules.COUNT:
		_draw_objects(i)
	if _award_time < 1.0:
		_draw_awards()
	var status := _point(0.5, 0.95)
	var max_width := _width * (0.96 if _portrait else 0.73)
	var font_width := get_theme_default_font().get_string_size(message, HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(27 * _scale)).x
	var width := minf(max_width, maxf(213 * _scale, font_width + 48 * _scale))
	_plate(status, Vector2(width, 46 * _scale), Color("b08751"), Color("180f15f7"))
	_text(message, status, width - 22, 27, GOLD)
	if dealing and _progress >= RELEASE:
		_draw_flight()


func _dealer_size() -> float:
	return minf(size.y * (0.29 if _portrait else 0.315), _width * 0.48)


func _draw_dealer() -> void:
	var side := _dealer_size()
	var src := DEALER.get_size() / Vector2(3, 2)
	var origin := _point(0.5, 0) - Vector2(side * 0.5, 0)
	draw_texture_rect_region(DEALER, Rect2(origin, Vector2.ONE * side),
		Rect2(Vector2(pose % 3, floori(pose / 3.0)) * src, src))
	# A bandeja cobre a cintura, deixando a mão que lança a carta livre.
	var tray := origin + Vector2(0.536, 0.969) * side
	var tray_size := Vector2(0.57, 0.077) * side
	draw_rect(Rect2(tray - tray_size * 0.5, tray_size), Color("421b0b"))
	for i in 8:
		_stack(tray + Vector2((i - 3.5) * 0.068, 0.006) * side, 3, side * 0.034, i)
	draw_rect(Rect2(tray - tray_size * 0.5, tray_size), Color("ffc870"), false, 2.0)


func _stack(p: Vector2, height: int, radius: float, tone: int) -> void:
	var color: Color = CHIP[tone % CHIP.size()]
	for layer in height:
		var top := layer == height - 1
		draw_set_transform(p - Vector2(0, layer * radius * 0.24), 0, Vector2(1, 0.6))
		draw_circle(Vector2(0, radius * 0.12), radius, color.darkened(0.62), true, -1, true)
		draw_circle(Vector2.ZERO, radius, color, true, -1, true)
		for i in 8:
			var dir := Vector2.UP.rotated(i * PI / 4.0 + 0.24 * layer)
			draw_line(dir * radius * 0.72, dir * radius, IVORY, radius * 0.26, true)
		if top:
			draw_circle(Vector2.ZERO, radius * 0.6, GOLD, false, 1.2, true)
	draw_set_transform(Vector2.ZERO)


func _actor_side() -> float:
	return minf(_width * (0.303 if _portrait else 0.185), size.y * (0.216 if _portrait else 0.31))


func _seat_center(i: int) -> Vector2:
	var upper := i == 2 or i == 3
	var x := 0.158 if _portrait else (0.204 if upper else 0.094)
	var y := (0.258 if upper else 0.826) if _portrait else (0.36 if upper else 0.81)
	var center := _point(x if i <= 2 else 1 - x, y)
	if _portrait and not upper:
		# Na tela 4:3 a cabeça precisa ficar abaixo da última carta da mesa.
		var below := _slot(COMMUNITY, 0).end.y + _actor_side() + 37 * maxf(1, _scale)
		center.y = maxf(center.y, minf(below, size.y * 0.86))
	return center


func _actor_rect(i: int) -> Rect2:
	# A placa tem uma ou duas linhas. Reservar as duas mantém os pulsos na
	# mesma altura quando a legenda muda e deixa as mãos acima do nome.
	var base := _seat_center(i) - Vector2(0, 33 * maxf(1, _scale))
	var side := clampf(_actor_side(), 1, maxf(1, base.y - 1))
	return Rect2(base - Vector2(0.5, 1) * side, Vector2.ONE * side)


func _draw_opponent(i: int) -> void:
	var left := i <= 2
	var upper := i == 2 or i == 3
	var seat := game.seats[seat_at(i)]
	var motion := gestures[i]
	var active := game.actor == seat_at(i) and not dealing
	var winner := seat.prize > 0
	var dim := seat.folded or (game.number == 0 and seat.stack == 0)
	var center := _seat_center(i)
	var rect := _actor_rect(i)
	var side := rect.size.x
	var at := rect.position
	if not upper:
		var chair := TableStyle.plate(Color("381620"), Color("72402c"), roundi(side * 0.24))
		chair.shadow_size = 12
		chair.shadow_offset = Vector2(0, 7)
		draw_style_box(chair, Rect2(at + Vector2(0.052, 0.14) * side, Vector2(0.896, 0.86) * side))
		chair.bg_color = Color("541d29")
		chair.border_color = Color("912f34")
		chair.shadow_size = 0
		draw_style_box(chair, Rect2(at + Vector2(0.083, 0.171) * side, Vector2(0.834, 0.807) * side))
	var tint := Color("73676af0") if dim else Color.WHITE
	if motion.kind == Kind.FOLD:
		tint = Color.WHITE.lerp(tint, smoothstep(0.72, 1.2, motion.time))
	draw_texture_rect_region(Gesture.SHEETS[_face(i)], rect, motion.source(_face(i)), tint)
	var title := "%s   %d" % [seat_name(seat_at(i)), seat.stack]
	var action: String = seat.action
	if winner:
		action = "+%d" % seat.prize
	elif seat.hand.is_empty() and seat.stack == 0:
		action = tr("HE_OUT")
	elif active:
		action = "•  •  •"
	else:
		action = tr(action) if action else ""
		if seat.bet and not dim:
			action += "  %d" % seat.bet
	var width := minf(maxf(196, 201 * _scale), _width * (0.29 if _portrait else 0.18))
	var rim := GREEN if winner else (GOLD if active else Color("986c45"))
	var fill := Color("0c4638") if winner else (Color("603025") if active else NIGHT)
	var tall := action != ""
	var text_scale := maxf(1, _scale)
	_plate(center, Vector2(width, (68 if tall else 43) * text_scale), rim, fill)
	_text(title, center - Vector2(0, 14 if tall else 0) * text_scale, width - 16, 24, IVORY if not dim else Color("bcb4ac"))
	if tall:
		_text(action.strip_edges(), center + Vector2(0, 15) * text_scale, width - 14, 21, GREEN if winner else GOLD)
	if game.number and game.button == seat_at(i):
		_draw_button(center + Vector2((1 if left else -1) * width * 0.445, -26 * _scale))
	if not _portrait and seat.stack > 0 and (not upper or _width >= 1240 * _scale):
		var spot := center + Vector2((1 if left else -1) * (0.5 * width + 27 * _scale), 10 * _scale)
		if upper:
			spot.y += 41 * _scale
			spot.x += (1 if left else -1) * 25 * _scale
		for column in 2:
			_stack(spot + Vector2((1 if left else -1) * 28 * column, 2 * column) * _scale, 6 - column * 2, 15 * _scale, i + column)
	if not dim and motion.lift() == 0:
		for k in visible_hands[i]:
			_card(_slot(i, k), seat.hand[k], (k * 2 - 1) * 0.085, game.showdown)


func _draw_button(center: Vector2) -> void:
	draw_circle(center, 17 * _scale, Color("3c1f0e"))
	draw_circle(center, 15 * _scale, IVORY)
	_text("D", center, 24 * _scale, 19, Color("322116"))


func _draw_hero_bet() -> void:
	var seat := game.seats[me]
	var spot := _slot(0, 0).get_center()
	var gap := _slot(0, 0).size.x * 0.94
	if game.button == me:
		_draw_button(spot - Vector2(gap, 0) if not _portrait else _point(0.5, 0.68))
	if seat.bet > 0 and not game.finished:
		spot = _slot(0, 1).get_center() + Vector2(gap + 23 * _scale, 0) if not _portrait else _point(0.5, 0.738)
		Chips.draw_chip(self, spot, 24 * _scale, CHIP[1], str(seat.bet), false)


func _pot_center() -> Vector2:
	return _point(0.5, 0.371 if _portrait else 0.38)


func _pot_icon() -> Vector2:
	var w := minf(_width * 0.43, 306 * _scale)
	return _pot_center() + Vector2(27 * _scale - w * 0.5, 7 * _scale)


func _draw_pot() -> void:
	var center := _pot_center()
	var text := "%s  %d" % [tr("HE_POT"), game.pot()]
	var w := minf(_width * 0.43, 306 * _scale)
	_plate(center, Vector2(w, 52 * _scale), Color("bf925d"), Color("06261df2"))
	_stack(_pot_icon(), clampi(2 + floori(game.pot() / 10.0), 2, 5), 18 * _scale, 0)
	_text(text, center - Vector2(w * 0.119, 0), w * 0.41, 25, GOLD)
	_text(tr(Rules.STREETS[game.street]), center + Vector2(w * 0.268, 0), w * 0.395, 22)


func _slot(i: int, k: int) -> Rect2:
	var width: float
	var base: Vector2
	if i == COMMUNITY:
		width = minf(_width * (0.168 if _portrait else 0.073), size.y * (0.121 if _portrait else 0.132))
		base = _point(0.5, 0.51 if _portrait else 0.551) + Vector2((k - 2) * width * 1.088, 0)
	elif i == 0:
		width = minf(_width * 0.165, size.y * (0.135 if _portrait else 0.143))
		base = _point(0.5, 0.81 if _portrait else 0.797) + Vector2((k - 0.5) * width * 1.01, 0)
	else:
		var upper := i == 2 or i == 3
		var x := (0.158 if upper else 0.361) if _portrait else (0.205 if upper else 0.234)
		var y := (0.36 if upper else 0.658) if _portrait else (0.52 if upper else 0.7)
		width = minf(_width * (0.096 if _portrait else 0.049), size.y * (0.072 if _portrait else 0.114))
		if _portrait and not upper:
			width = minf(width, _width * 0.084)
		elif not _portrait:
			# Reserve espaço para os dois valores abertos e o cotovelo mais próximo.
			var elbow := _seat_center(1).x + 0.5 * _actor_side()
			x = maxf(x, 0.5 + (elbow + width * 1.10 + 2 - size.x * 0.5) / _width)
		base = _point(x if i <= 2 else 1 - x, y) + Vector2((k - 0.5) * width * (1.015 if game.showdown else 0.67), 0)
	var extent := Vector2(width, width * 1.36)
	return Rect2(base - extent * 0.5, extent)


func _card(rect: Rect2, card: Card, angle: float, open: bool) -> void:
	draw_set_transform(rect.get_center(), angle)
	var area := Rect2(-rect.size * 0.5, rect.size)
	draw_rect(Rect2(area.position + Vector2(0, 4), rect.size), Color("00000060"))
	if open:
		CardArt2D.draw_table_face(self, area, card.get_display_value(), card.get_suit_symbol())
	else:
		CardArt2D.draw_back(self, area)
	draw_set_transform(Vector2.ZERO)


func _draw_objects(i: int) -> void:
	var motion := gestures[i]
	if not motion.moving():
		return
	var lift := motion.lift()
	if i > 0 and lift > 0 and lift < 1:
		var rect := _actor_rect(i)
		var grip := rect.position + rect.size * Vector2(0.5, 0.81)
		var t := smoothstep(0, 1, lift)
		for k in 2:
			var slot := _slot(i, k)
			var side := k * 2 - 1
			var pos := slot.get_center().lerp(grip + Vector2(side * rect.size.x * 0.05, 0), t)
			var extent := slot.size.lerp(Vector2(0.115, 0.156) * rect.size, t)
			_card(Rect2(pos - extent * 0.5, extent), null, side * lerpf(0.085, 0.16, t), false)
	if motion.kind != Kind.BET and motion.kind != Kind.FOLD:
		return
	var progress := motion.flight()
	if progress <= 0 or progress >= 1:
		return
	if motion.kind == Kind.FOLD:
		_draw_muck(i, progress)
	else:
		var start := _slot(0, 1).get_center()
		var radius := 16.0 * _scale
		if i != 0:
			var rect := _actor_rect(i)
			start = rect.position + Gesture.CHIPS[_face(i)] * rect.size
			radius = rect.size.x * 0.055
		var p := start.lerp(_pot_icon(), ease(progress, 0.62))
		p.y -= sin(PI * progress) * 22 * _scale
		_stack(p, 3, lerpf(radius, 16 * _scale, progress), 0 if i else 1)


func _draw_muck(i: int, progress: float) -> void:
	var direction := 1 if i <= 2 else -1
	var target := _point(0.5 - direction * (0.075 if _portrait else 0.105), 0.307)
	for k in 2:
		var slot := _slot(i, k)
		var start := slot.get_center()
		var width := slot.size.x
		if i > 0:
			var rect := _actor_rect(i)
			start = rect.position + Gesture.CARDS[_face(i)] * rect.size
			width = rect.size.x * 0.145
		# Os dois dorsos se separam no ar e se juntam perto da crupiê.
		var t := clampf((progress - k * 0.085) / (1.0 - k * 0.085), 0, 1)
		var arc := sin(PI * t)
		var pos := start.lerp(target, ease(t, 0.66))
		pos += Vector2(direction * (0.5 - k) * 38, -36 - k * 12) * arc * _scale
		width = lerpf(width, 21 * _scale, t) + 15 * arc * _scale
		var extent := Vector2(width, 1.36 * width)
		var angle := direction * (1.05 - (2.1 + k * 0.62) * t)
		_card(Rect2(pos - extent * 0.5, extent), null, angle, false)


func _draw_awards() -> void:
	for winner in game.winners:
		var i := place_of(winner)
		var target := _slot(0, 0).get_center()
		if i > 0:
			var rect := _actor_rect(i)
			target = rect.position + Vector2(0.5, 0.93) * rect.size
		for k in 3:
			var t := (_award_time - 0.23 - k * 0.09) / 0.53
			if t <= 0 or t >= 1:
				continue
			var p := _pot_icon().lerp(target, smoothstep(0, 1, t))
			p += Vector2(25 * (k - 1), -22) * sin(PI * t) * _scale
			_stack(p, 3, 15 * _scale, k)


func _draw_flight() -> void:
	var slot := _deliveries[_cursor]
	var dest := _slot(slot.x, slot.y)
	var t := (_progress - RELEASE) / (1.0 - RELEASE)
	var start := _point(0.5, 0) + Vector2(-0.22, 0.84) * _dealer_size()
	var center := start.lerp(dest.get_center(), 1 - pow(1 - t, 1.6))
	center.y -= sin(PI * t) * _dealer_size() * 0.115
	var width := lerpf(_dealer_size() * 0.102, dest.size.x, t)
	var card: Card = game.board[slot.y] if slot.x == COMMUNITY else game.seats[seat_at(slot.x)].hand[slot.y]
	var extent := Vector2(width, width * 1.36)
	var angle := (1.2 if dest.get_center().x < size.x * 0.5 else -1.2) * (1 - t)
	_card(Rect2(center - extent * 0.5, extent), card, angle, false)
