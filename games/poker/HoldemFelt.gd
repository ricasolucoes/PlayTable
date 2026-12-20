extends Control

## A posição de uma carta é calculada no quadro atual. Assim a distribuição
## continua apontando para a cadeira certa mesmo com a tela em rotação.
signal dealt

const Rules := preload("res://games/poker/HoldemRules.gd")
const Hud := preload("res://games/poker/PokerHUD.gd")
const ROOM := preload("res://shared/assets/poker/sala_holdem.png")
const DEALER := preload("res://shared/assets/poker/crupie.png")
const RIVALS := preload("res://shared/assets/poker/rivais.png")
const NAMES := ["HE_YOU", "Yumi", "Léo", "Clara", "Raul"]
const PORTRAITS := [-1, 2, 0, 1, 3]
const GOLD := Color("ffdb8a")
const IVORY := Color("fff7e1")
const NIGHT := Color("181019ef")
const GREEN := Color("74ffbc")
const CHIP := [Color("b22730"), Color("1a539c"), Color("20836a"), Color("502387")]
const COMMUNITY := 5
const RELEASE := 0.46
const POSES := [0, 1, 2, 3, 4, 5, 5, 4, 1, 0]

var game: Rules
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
var _chip_from := -1
var _chip_time := 0.0


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	set_process(false)


func distribute() -> void:
	_deliveries.clear()
	if game.board.is_empty():
		visible_board = 0
		visible_hands.fill(0)
		for pass_index in 2:
			for i in game.order:
				_deliveries.append(Vector2i(i, pass_index))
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


func send_chips(i: int) -> void:
	if not Quality3D.reduced_motion():
		_chip_from = i
		_chip_time = 0
		set_process(true)


func _process(delta: float) -> void:
	if _chip_from >= 0:
		_chip_time += delta / 0.32
		if _chip_time >= 1:
			_chip_from = -1
		queue_redraw()
	if not dealing:
		set_process(_chip_from >= 0)
		return
	var reduced := Quality3D.reduced_motion()
	var seconds := 0.04 if reduced else (0.42 if game.street == 0 else 0.55)
	_elapsed += delta
	while _elapsed >= seconds and _cursor < _deliveries.size():
		_elapsed -= seconds
		var slot := _deliveries[_cursor]
		if slot.x == COMMUNITY:
			visible_board += 1
		else:
			visible_hands[slot.x] += 1
		_cursor += 1
		if not reduced or _cursor == _deliveries.size():
			AudioManager.play_card_flip()
	queue_redraw()
	if _cursor == _deliveries.size():
		pose = 0
		dealing = false
		set_process(false)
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
	draw_style_box(Hud._plate(fill, border, roundi(15 * _scale)), Rect2(center - extent * 0.5, extent))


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
	for i in visible_hands[0]:
		_card(_slot(0, i), game.seats[0].hand[i], (i * 2 - 1) * 0.07, true)
	if game.number and not game.seats[0].folded:
		_draw_hero_bet()
	var status := _point(0.5, 0.95)
	var max_width := _width * (0.96 if _portrait else 0.73)
	var font_width := get_theme_default_font().get_string_size(message, HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(27 * _scale)).x
	var width := minf(max_width, maxf(213 * _scale, font_width + 48 * _scale))
	_plate(status, Vector2(width, 46 * _scale), Color("b08751"), Color("180f15f7"))
	_text(message, status, width - 22, 27, GOLD)
	if _chip_from >= 0:
		var p := _slot(_chip_from, 0).get_center().lerp(_pot_center(), ease(_chip_time, 0.55))
		_stack(p, 3, 15 * _scale, _chip_from)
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


func _draw_opponent(i: int) -> void:
	var left := i <= 2
	var upper := i == 2 or i == 3
	var seat := game.seats[i]
	var active := game.actor == i and not dealing
	var winner := seat.prize > 0
	var dim := seat.folded or (game.number == 0 and seat.stack == 0)
	var x := 0.158 if _portrait else (0.204 if upper else 0.094)
	var y := (0.258 if upper else 0.826) if _portrait else (0.34 if upper else 0.81)
	var center := _point(x if left else 1 - x, y)
	var side := minf(_width * (0.303 if _portrait else 0.19), size.y * (0.225 if _portrait else 0.338))
	var img := PORTRAITS[i] as int
	var src := RIVALS.get_size() * 0.5
	var at := center - Vector2(0.5, 1) * side
	if not upper:
		var chair := Hud._plate(Color("381620"), Color("72402c"), roundi(side * 0.24))
		chair.shadow_size = 12
		chair.shadow_offset = Vector2(0, 7)
		draw_style_box(chair, Rect2(at + Vector2(0.052, 0.14) * side, Vector2(0.896, 0.86) * side))
		chair.bg_color = Color("541d29")
		chair.border_color = Color("912f34")
		chair.shadow_size = 0
		draw_style_box(chair, Rect2(at + Vector2(0.083, 0.171) * side, Vector2(0.834, 0.807) * side))
	var tint := Color("73676af0") if dim else Color.WHITE
	draw_texture_rect_region(RIVALS, Rect2(at, Vector2.ONE * side),
		Rect2(Vector2(img % 2, floori(img / 2.0)) * src, src), tint)
	var title := "%s   %d" % [NAMES[i], seat.stack]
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
	if game.number and game.button == i:
		_draw_button(center + Vector2((1 if left else -1) * width * 0.445, -26 * _scale))
	if not _portrait and seat.stack > 0 and (not upper or _width >= 1240 * _scale):
		var spot := center + Vector2((1 if left else -1) * (0.5 * width + 27 * _scale), 10 * _scale)
		if upper:
			spot.y += 41 * _scale
			spot.x += (1 if left else -1) * 25 * _scale
		for column in 2:
			_stack(spot + Vector2((1 if left else -1) * 28 * column, 2 * column) * _scale, 6 - column * 2, 15 * _scale, i + column)
	if not dim:
		for k in visible_hands[i]:
			_card(_slot(i, k), seat.hand[k], (k * 2 - 1) * 0.085, game.showdown)


func _draw_button(center: Vector2) -> void:
	draw_circle(center, 17 * _scale, Color("3c1f0e"))
	draw_circle(center, 15 * _scale, IVORY)
	_text("D", center, 24 * _scale, 19, Color("322116"))


func _draw_hero_bet() -> void:
	var seat := game.seats[0]
	var spot := _slot(0, 0).get_center()
	var gap := _slot(0, 0).size.x * 0.94
	if game.button == 0:
		_draw_button(spot - Vector2(gap, 0) if not _portrait else _point(0.5, 0.68))
	if seat.bet > 0 and not game.finished:
		spot = _slot(0, 1).get_center() + Vector2(gap + 23 * _scale, 0) if not _portrait else _point(0.5, 0.738)
		Hud.Chips.draw_chip(self, spot, 24 * _scale, CHIP[1], str(seat.bet), false)


func _pot_center() -> Vector2:
	return _point(0.5, 0.371 if _portrait else 0.38)


func _draw_pot() -> void:
	var center := _pot_center()
	var text := "%s  %d" % [tr("HE_POT"), game.pot()]
	var w := minf(_width * 0.43, 306 * _scale)
	_plate(center, Vector2(w, 52 * _scale), Color("bf925d"), Color("06261df2"))
	var icon := center - Vector2(w * 0.5 - 27 * _scale, 0)
	_stack(icon + Vector2(0, 7) * _scale, clampi(2 + floori(game.pot() / 10.0), 2, 5), 18 * _scale, 0)
	_text(text, center - Vector2(w * 0.119, 0), w * 0.41, 25, GOLD)
	_text(tr(Rules.STREETS[game.street]), center + Vector2(w * 0.268, 0), w * 0.395, 22)


func _slot(i: int, k: int) -> Rect2:
	var width: float
	var base: Vector2
	if i == COMMUNITY:
		width = minf(_width * (0.168 if _portrait else 0.086), size.y * (0.121 if _portrait else 0.132))
		base = _point(0.5, 0.51 if _portrait else 0.551) + Vector2((k - 2) * width * 1.088, 0)
	elif i == 0:
		width = minf(_width * 0.165, size.y * (0.135 if _portrait else 0.143))
		base = _point(0.5, 0.81 if _portrait else 0.797) + Vector2((k - 0.5) * width * 1.01, 0)
	else:
		var upper := i == 2 or i == 3
		var x := (0.158 if upper else 0.345) if _portrait else (0.205 if upper else 0.234)
		var y := (0.36 if upper else 0.658) if _portrait else (0.504 if upper else 0.694)
		width = minf(_width * (0.096 if _portrait else 0.049), size.y * (0.072 if _portrait else 0.114))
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


func _draw_flight() -> void:
	var slot := _deliveries[_cursor]
	var dest := _slot(slot.x, slot.y)
	var t := (_progress - RELEASE) / (1.0 - RELEASE)
	var start := _point(0.5, 0) + Vector2(-0.22, 0.84) * _dealer_size()
	var center := start.lerp(dest.get_center(), 1 - pow(1 - t, 1.6))
	center.y -= sin(PI * t) * _dealer_size() * 0.115
	var width := lerpf(_dealer_size() * 0.102, dest.size.x, t)
	var card: Card = game.board[slot.y] if slot.x == COMMUNITY else game.seats[slot.x].hand[slot.y]
	var extent := Vector2(width, width * 1.36)
	var angle := (1.2 if dest.get_center().x < size.x * 0.5 else -1.2) * (1 - t)
	_card(Rect2(center - extent * 0.5, extent), card, angle, false)
