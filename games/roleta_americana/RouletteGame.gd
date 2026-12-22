extends Control

const UI := preload("res://core/telas/CasinoUI.gd")
const Table := preload("res://games/roleta_americana/RouletteTable.gd")
const Wheel := preload("res://games/roleta_americana/RouletteWheel.gd")
const Chip := preload("res://games/roleta_americana/Chip.gd")
const Flight := preload("res://shared/casino/ChipFlight.gd")
const MENU := "res://core/telas/MenuCassino.tscn"

enum Phase { SYNC, OPEN, FLIGHT, CLOSED, RESULT }
const LAUNCH := 10000
const FLIGHT := 10000
const CUTOFF := LAUNCH + FLIGHT * 7 / 10
const LAND := LAUNCH + FLIGHT
const CYCLE := LAND + 4000
## A banca recolhe depois que se lê a casa, e o retorno volta em seguida.
const COLLECT := LAND + 900
const MARGIN := 12.0
const MAX_FLIGHTS := 12
var phase := Phase.OPEN
var _origin := 0
var _round := -1
var _pocket := ""
var _receipt := {}
var _recent_pockets := []
var _room_id := 1
var _seats := 1
var _last_frame := -1
var _frozen := false
var _motion := true
var _network := WalletService.network
var table: Table
var wheel: Wheel
var bets := {}
var total := 0
var _selected := WalletService.MIN_CHIP
@onready var _drag := preload("res://shared/ui/PieceDrag.gd").new()
var _placements: Array[Dictionary] = []
var _last := {}
var _balance: Button
var _notice_until := 0
var _total: Label
var _message: Label
var _deadline: ProgressBar
var _chips: HBoxContainer
var _actions: GridContainer
var _strip: ScrollContainer
var _recent: BoxContainer
var _room: TableRoom
var _flight: Flight
var _collected := false
var _cleared_ms := -1000
var _known_balance := "—"
var _history: Button
var _title: Label
var _wide := false
var _total_area := Rect2()
var _header: HBoxContainer
var _rooms: Button
var _repeat: Button
var _undo: Button
var _clear: Button
var _positions: Button
var _orientation := -1


func _ready() -> void:
	add_child(_drag)
	if not WalletService.can_play():
		# Também protege atalhos e restauração direta da cena.
		set_process(false)
		_leave.call_deferred()
		return
	table = Table.new()
	wheel = Wheel.new()
	_balance = UIKit.botao("")
	_total = UIKit.rotulo("", 28, TableStyle.GOLD)
	_message = UIKit.paragrafo("", 26, TableStyle.CREAM)
	_chips = UIKit.hbox(8)
	_actions = GridContainer.new()
	_strip = UIKit.rolagem(false, true)
	_recent = BoxContainer.new()
	_recent.add_theme_constant_override("separation", 6)
	_header = UIKit.hbox(6)
	if OS.has_feature("mobile"):
		_orientation = DisplayServer.screen_get_orientation()
		DisplayServer.screen_set_orientation(DisplayServer.SCREEN_SENSOR)
	_room = TableRoom.new()
	add_child(_room)
	_build_header()
	add_child(_header)
	wheel.name = "Wheel"
	wheel.tilt = 0.86
	add_child(wheel)
	table.name = "Table"
	table.bet_selected.connect(place)
	table.bet_moved.connect(_move_bet)
	add_child(table)
	_drag.preview_above = true
	_drag.tapped.connect(_choose)
	_drag.moved.connect(_preview_chip)
	_drag.dropped.connect(_drop_chip)
	_drag.canceled.connect(table.preview.bind(""))
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_message.max_lines_visible = 2
	_message.add_theme_constant_override("line_spacing", -6)
	var plate := TableStyle.plate()
	plate.content_margin_left = 14
	plate.content_margin_right = 14
	plate.content_margin_top = 2
	plate.content_margin_bottom = 6
	_message.add_theme_stylebox_override("normal", plate)
	var tag := plate.duplicate() as StyleBoxFlat
	tag.content_margin_top = 2
	tag.content_margin_bottom = 2
	_total.add_theme_stylebox_override("normal", tag)
	_total.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_message.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_total.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_message)
	_deadline = UIKit.barra(CUTOFF, CUTOFF, TableStyle.GOLD, 6)
	add_child(_deadline)
	add_child(_total)
	add_child(_recent)
	add_child(_strip)
	_strip.follow_focus = true
	_strip.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_strip.add_child(_chips)
	for amount: int in Table.CHIP_COLORS:
		var chip := Chip.new(amount)
		UI.connect_action(chip, _choose.bind(amount))
		_drag.bind_source(chip, amount, _strip)
		_chips.add_child(chip)
	_actions.columns = 4
	_actions.add_theme_constant_override("h_separation", 8)
	add_child(_actions)
	_undo = _action("Undo", "BTN_UNDO", undo)
	_clear = _action("Clear", "ROULETTE_CLEAR", clear)
	_repeat = _action("Repeat", "ROULETTE_REPEAT", _repeat_pressed)
	_positions = _action("Bets", "ROULETTE_BETS", _open.bind("bets"))
	_rooms = _action("Tables", "ROULETTE_ROOMS", _open.bind("tables"))
	_flight = Flight.new()
	add_child(_flight)
	var past := WalletService.recent("roleta_americana")
	if not past.is_empty():
		_last = past.front()
	for entry in past.slice(0, 8):
		_recent_pockets.append(entry.pocket)
	_recent_results(past)
	resized.connect(_layout)
	WalletService.settings_changed.connect(_refresh)
	_origin = Time.get_ticks_msec()
	_refresh()
	_layout()
	_layout.call_deferred()
	if _network:
		_network.room_changed.connect(_sync)
		_network.connection_lost.connect(_lost)
		_lost()
		_network.join()
	else:
		_tick(0)


func _exit_tree() -> void:
	if _network and table:
		_network.leave()
	elif table:
		_tick(Time.get_ticks_msec() - _origin)
	if _orientation != -1:
		DisplayServer.screen_set_orientation(_orientation as DisplayServer.ScreenOrientation)


func _button(id: String, label: String, action: Callable, key: String = "") -> Button:
	var button := UIKit.botao(label)
	button.name = id
	TableStyle.style_button(button)
	button.accessibility_name = label if key.is_empty() else tr(key)
	button.tooltip_text = button.accessibility_name
	button.add_theme_font_size_override("font_size", 26 if key.is_empty() else 36)
	UI.connect_action(button, func() -> void:
		if not button.disabled and not has_node("CasinoPanel"):
			action.call())
	return button


## O mesmo cabeçalho de uma linha das outras mesas do cassino.
func _build_header() -> void:
	_header.add_child(_button("Back", "‹", _leave, "CASINO_BACK"))
	_title = UIKit.paragrafo(tr("GAME_ROULETTE"), 32, UIKit.OURO)
	_title.name = "Title"
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_header.add_child(_title)
	TableStyle.style_button(_balance)
	_balance.name = "Balance"
	_balance.add_theme_font_size_override("font_size", 27)
	for state in ["font_color", "font_focus_color", "font_hover_color", "font_pressed_color"]:
		_balance.add_theme_color_override(state, UIKit.OURO)
	_balance.tooltip_text = tr("CASINO_COINS_HINT")
	UI.connect_action(_balance, _open.bind("transactions"))
	_header.add_child(_balance)
	_history = _button("History", "", _open.bind("rounds"), "ROULETTE_HISTORY")
	_history.add_theme_font_size_override("font_size", 27)
	_history.draw.connect(_draw_clock)
	_header.add_child(_history)
	_header.add_child(_button("Help", "?", _open.bind("rules"), "ROULETTE_RULES"))
	var gear := _button("Settings", "", _open.bind("settings"), "CASINO_SETTINGS_LABEL")
	gear.draw.connect(_draw_gear.bind(gear))
	_header.add_child(gear)


func _draw_clock() -> void:
	if not _history.text.is_empty():
		return
	var ink := _history.get_theme_color("font_color")
	var c := _history.size * 0.5
	_history.draw_arc(c, 19, -PI, PI * 0.76, 40, ink, 3.5, true)
	_history.draw_polyline(PackedVector2Array([c + Vector2(0, -11), c, c + Vector2(9, 5)]), ink, 3.5, true)
	# A seta para trás distingue o histórico de um relógio.
	var tip := c + Vector2(-19, 0)
	_history.draw_colored_polygon(PackedVector2Array([tip + Vector2(-9, -2), tip + Vector2(9, -2), tip + Vector2(0, 9)]), ink)


func _draw_gear(gear: Button) -> void:
	var ink := gear.get_theme_color("font_color")
	var c := gear.size * 0.5
	for i in 8:
		var tooth := Vector2.from_angle(i * TAU / 8.0)
		gear.draw_line(c + tooth * 12, c + tooth * 21, ink, 8.0, true)
	gear.draw_circle(c, 12, ink, false, 7.0, true)


func _action(id: String, key: String, action: Callable) -> Button:
	var button := _button(id, tr(key), action)
	button.size_flags_vertical = SIZE_EXPAND_FILL
	_actions.add_child(UIKit.expandir(button))
	return button


func _position(c: Control, x: float, y: float, w: float, h: float) -> void:
	c.position = Vector2(x, y).round()
	c.size = Vector2(w, h).round()


func _layout() -> void:
	var safe := JogosSafeArea.insets(get_viewport())
	var w := minf(1800, size.x - safe.x - safe.z - MARGIN * 2)
	var h := size.y - safe.y - safe.w - MARGIN * 2
	var x := safe.x + (size.x - safe.x - safe.z - w) / 2
	var y := safe.y + MARGIN
	_wide = w > h and (w >= 1120 or h < 746)
	_history.text = tr("ROULETTE_HISTORY") if _wide else ""
	_show_balance()
	_position(_header, x, y, w, UIKit.TOQUE_MIN)
	var bar := _header.get_combined_minimum_size().x
	_title.add_theme_font_size_override("font_size", 32 if w - bar > 330 or w < 640 else 30)
	y += UIKit.TOQUE_MIN + 8
	h -= UIKit.TOQUE_MIN + 8
	var rail := clampf(w * 0.36, 300, 640) if _wide else 0.0
	var game_width := w - rail - (20.0 if _wide else 0.0)
	var game_x := x + w - game_width
	var count := _chips.get_child_count()
	var chip_size := clampf(floorf((game_width - 8 * (count - 1)) / count), 92, 132)
	var strip_h := chip_size + 8
	for chip in _chips.get_children():
		chip.custom_minimum_size = Vector2.ONE * chip_size
	_chips.alignment = BoxContainer.ALIGNMENT_CENTER
	_chips.size_flags_horizontal = SIZE_EXPAND_FILL
	# De baixo para cima: botões, fichas, total e pano. A roda fica com o resto.
	var bottom := y + h
	_position(_actions, game_x, bottom - UIKit.TOQUE_MIN, game_width, UIKit.TOQUE_MIN)
	bottom -= UIKit.TOQUE_MIN + 8 + strip_h
	_position(_strip, game_x, bottom, game_width, strip_h)
	# O total fica numa placa sobre o couro da mesa, como nas outras mesas.
	bottom -= 54
	_total_area = Rect2(game_x, bottom, game_width, 46)
	bottom -= 26
	var free := bottom - y
	var felt_h: float
	var beside := false
	if _wide:
		felt_h = clampf(game_width * 0.52, 140, free - 8)
	else:
		felt_h = clampf(free * 0.40, game_width * 0.44, game_width * 0.56)
		if free - felt_h < 380:
			beside = true
			felt_h = clampf(free - 250, 140, game_width * 0.44)
	var felt_w := minf(game_width, felt_h * 2.9)
	var felt_y := bottom - felt_h if not _wide else y + (free - felt_h) * 0.7
	_position(table, game_x + (game_width - felt_w) / 2, felt_y, felt_w, felt_h)
	if _wide:
		_total_area.position.y = minf(_total_area.position.y, felt_y + felt_h + 26)
	_fit_total()
	_place_wheel(Rect2(x, y, rail if _wide else game_width, h if _wide else felt_y - y - 8), beside)
	_position(_deadline, _message.position.x + 16, _message.position.y + _message.size.y - 11, _message.size.x - 32, 6)
	var room_top := y - 2
	var room_end := size.y if _wide else _strip.position.y - 2
	_room.room_share = 0.30 if _wide else (0.20 if beside else 0.24)
	_room.arrange(Rect2(0, room_top, size.x, maxf(0, room_end - room_top)))
	_flight.radius = table.chip_radius()


## Roda, placa de estado e últimas casas. As casas vão numa coluna ao lado da
## roda, ou numa linha sob a placa quando falta altura.
func _place_wheel(area: Rect2, beside: bool) -> void:
	var plate_h := 80.0
	var count := _recent.get_child_count()
	var box := area
	if beside:
		box.size.x = minf(area.size.x * 0.5, area.size.y * 1.1)
		var left := box.end.x + 12
		var span := area.end.x - left
		var top := area.get_center().y - (plate_h + 60) / 2
		_position(_message, left, top, span, plate_h)
		_show_recent(false, Rect2(left, top + plate_h + 8, span, 52))
	elif _wide:
		_position(_message, area.position.x, area.end.y - 52 - 8 - plate_h, area.size.x, plate_h)
		_show_recent(false, Rect2(area.position.x, area.end.y - 52, area.size.x, 52))
		box.size.y -= 52 + 16 + plate_h
	else:
		_position(_message, area.position.x, area.end.y - plate_h, area.size.x, plate_h)
		box.size.y -= plate_h + 8
		_show_recent(true, Rect2(area.end.x - 58, box.position.y + 4, 58, box.size.y - 8))
	# A largura e a altura da roda deitada guardam a mesma proporção sempre.
	var extent := Vector2(1.0, 0.95)
	extent *= minf(box.size.x / extent.x, box.size.y / extent.y)
	var left_edge := box.get_center().x - extent.x / 2
	if count and not beside and not _wide:
		# Só sai do centro quando a coluna das últimas casas encostaria nela.
		extent *= minf(1.0, (box.size.x - 64) / extent.x)
		left_edge = minf(box.get_center().x - extent.x / 2, box.end.x - 64 - extent.x)
	_position(wheel, left_edge, box.get_center().y - extent.y / 2, extent.x, extent.y)


func _show_recent(vertical: bool, area: Rect2) -> void:
	_recent.vertical = vertical
	_recent.alignment = BoxContainer.ALIGNMENT_BEGIN if vertical else BoxContainer.ALIGNMENT_CENTER
	var pitch := 52.0 if vertical else 62.0
	for i in _recent.get_child_count():
		_recent.get_child(i).visible = (i + 1) * pitch <= (area.size.y if vertical else area.size.x)
	_recent.update_minimum_size()
	_position(_recent, area.position.x, area.position.y, area.size.x, area.size.y)


func _recent_results(past: Array) -> void:
	for child in _recent.get_children():
		_recent.remove_child(child)
		child.queue_free()
	for result in past.slice(0, 8):
		var item := UIKit.rotulo(result.pocket, 27)
		item.custom_minimum_size = Vector2(56, 46)
		item.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		item.size_flags_vertical = SIZE_SHRINK_CENTER
		# A última casa é a de borda clara; as anteriores recuam.
		var latest := _recent.get_child_count() == 0
		item.accessibility_name = "%s · %s" % [result.pocket, tr("ROULETTE_" + result.color.to_upper())]
		item.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var bg := StyleBoxFlat.new()
		bg.bg_color = Wheel.color_of(result.pocket)
		bg.set_corner_radius_all(8)
		bg.border_color = TableStyle.CREAM if latest else TableStyle.BRASS
		bg.set_border_width_all(3 if latest else 1)
		item.add_theme_stylebox_override("normal", bg)
		_recent.add_child(item)


func _open(mode: String) -> void:
	_drag.cancel()
	table.cancel()
	WalletService._panel(self, mode)


func _busy() -> bool:
	return phase not in [Phase.OPEN, Phase.FLIGHT] or Time.get_ticks_msec() - _origin >= CUTOFF


func _choose(amount: int) -> void:
	if _busy() or has_node("CasinoPanel") or amount > WalletService.balance() - total:
		return
	_selected = amount
	_refresh()


func _preview_chip(_amount: int, point: Vector2) -> void:
	table.preview(table.bet_at(table.get_global_transform_with_canvas().affine_inverse() * point))


func _drop_chip(amount: int, point: Vector2) -> void:
	table.preview("")
	var id := table.bet_at(table.get_global_transform_with_canvas().affine_inverse() * point)
	if id.is_empty() or _busy() or has_node("CasinoPanel") or total + amount > WalletService.balance():
		return
	_selected = amount
	place(id, false)


func _move_bet(from: String, to: String) -> void:
	if _busy() or has_node("CasinoPanel") or not WalletService.can_play() or from == to \
			or not bets.has(from) or not WalletService.bet_options().has(to):
		return
	var amount: int = bets[from]
	_placements.append({"from": from, "id": to, "amount": amount})
	bets.erase(from)
	bets[to] = bets.get(to, 0) + amount
	_changed_bets()


## De onde a ficha sai e para onde volta, em coordenadas globais.
func _chip_point(amount: int) -> Vector2:
	var strip := _strip.get_global_rect()
	var center := strip.get_center()
	for chip: Control in _chips.get_children():
		if chip.value <= amount:
			center.x = chip.get_global_rect().get_center().x
	return Vector2(clampf(center.x, strip.position.x + 40, strip.end.x - 40), center.y)


func _bet_point(id: String) -> Vector2:
	return table.get_global_transform() * table._chip_center(id)


func _throw_in(id: String, amount: int, delay := 0.0) -> void:
	if not _motion:
		return
	table.hold(id, amount)
	_flight.send(amount * 100, _chip_point(amount), _bet_point(id), delay, table.release.bind(id, amount))


func _take_back(id: String, amount: int, delay := 0.0) -> void:
	if _motion:
		_flight.send(amount * 100, _bet_point(id), _chip_point(amount), delay)


## Perdas seguem para a banca. O retorno sai da banca e volta para a pilha.
func _collect() -> void:
	_collected = true
	if not _motion or _pocket.is_empty() or _receipt.is_empty():
		return
	# A banca fica do outro lado da mesa, ao lado da roda.
	var house := get_global_transform() * Vector2(minf(wheel.position.x + wheel.size.x + 30, size.x - 40), _room.table_top())
	var options := WalletService.bet_options()
	var sent := 0
	for id: String in bets:
		if sent >= MAX_FLIGHTS:
			table.settle(id)
			continue
		var delay := sent * 0.05
		if Table.covers(id, _pocket):
			var back: int = bets[id] * int(options[id])
			_flight.send((back - bets[id]) * 100, house, _bet_point(id), delay, table.settle.bind(id))
			_flight.send(back * 100, _bet_point(id), _chip_point(back), delay + Flight.TIME)
		else:
			table.settle(id)
			_flight.send(bets[id] * 100, _bet_point(id), house, delay)
		sent += 1


## `thrown` diz que a ficha ainda precisa ir da pilha ao pano. Quem arrastou já
## a levou.
func place(id: String, thrown := true) -> void:
	if _busy() or not WalletService.can_play() or not WalletService.bet_options().has(id):
		return
	if total + _selected > WalletService.balance():
		_notice_until = Time.get_ticks_msec() + 2000
		_update_total()
		return
	_placements.append({"id": id, "amount": _selected})
	bets[id] = bets.get(id, 0) + _selected
	total += _selected
	WalletService.play_effect("chip_drop")
	if thrown:
		_throw_in(id, _selected)
	_changed_bets()


func undo() -> void:
	if _busy() or _placements.is_empty():
		return
	var last: Dictionary = _placements.back()
	# Repetir usa blocos de fichas para não alocar um nó por moeda.
	var amount: int = last.amount
	if last.has("repeat"):
		amount = WalletService.MIN_CHIP
		for denomination: int in Table.CHIP_COLORS:
			if last.amount >= denomination:
				amount = denomination
	last.amount -= amount
	if last.amount == 0:
		_placements.pop_back()
	if last.has("from"):
		bets[last.from] = amount
	else:
		total -= amount
		_take_back(last.id, amount)
	bets[last.id] -= amount
	if bets[last.id] == 0:
		bets.erase(last.id)
	_changed_bets()


func clear() -> void:
	if not _busy():
		for id: String in bets.keys().slice(0, MAX_FLIGHTS):
			_take_back(id, bets[id])
		_cleared_ms = Time.get_ticks_msec()
		bets.clear()
		_placements.clear()
		total = 0
		_changed_bets()


## Repetir ocupa o lugar de Limpar. Um segundo toque no mesmo ponto não pode
## recolocar as fichas que a pessoa acabou de tirar.
func _repeat_pressed() -> void:
	if Time.get_ticks_msec() - _cleared_ms >= 400:
		repeat()


func repeat() -> void:
	if _busy() or _last.is_empty() or _last.stake > WalletService.balance() or total > 0:
		return
	for id in _last.bets:
		_placements.append({"id": id, "amount": _last.bets[id], "repeat": true})
	bets = _last.bets.duplicate()
	total = _last.stake
	for id: String in bets.keys().slice(0, MAX_FLIGHTS):
		_throw_in(id, bets[id])
	_changed_bets()


func _changed_bets() -> void:
	_notice_until = 0
	if _network:
		_network.select(bets)
	_refresh()


func _refresh() -> void:
	var busy := _busy()
	if busy:
		_drag.cancel()
	var balance := WalletService.balance()
	var remaining := balance - total
	_motion = WalletService.animations_enabled()
	if not busy and remaining < _selected:
		_selected = WalletService.MIN_CHIP
	if not roulette_result_pending():
		_known_balance = WalletService.format_balance()
	_show_balance()
	table.set_state(bets, _pocket if phase == Phase.RESULT else "", busy)
	for chip in _chips.get_children():
		chip.update_state(_selected, 0 if busy else remaining)
	_update_total()
	_repeat.disabled = busy or total > 0 or _last.is_empty() or _last.stake > balance
	_undo.disabled = busy or total == 0
	_clear.disabled = _undo.disabled
	_clear.visible = total > 0
	_repeat.visible = total == 0
	_positions.disabled = busy or remaining < WalletService.MIN_CHIP
	_rooms.text = (tr("ROULETTE_ROOM") % [_room_id, _seats]) if _network else tr("ROULETTE_LOCAL")
	_rooms.accessibility_name = tr("ROULETTE_ROOMS") + " · " + _rooms.text
	_rooms.disabled = phase == Phase.SYNC
	_caption(maxi(0, Time.get_ticks_msec() - _origin))


func _show_balance() -> void:
	_balance.text = ("PT  %s" if _wide else "%s\nPT") % _known_balance
	_balance.accessibility_name = tr("CASINO_HISTORY") % _known_balance


func roulette_result_pending() -> bool:
	return phase == Phase.CLOSED or (_network != null and phase != Phase.RESULT and _pocket != "")


func _fit_total() -> void:
	if _total_area.size.x < 1.0:
		return
	var span := minf(_total.get_combined_minimum_size().x, _total_area.size.x)
	_position(_total, _total_area.get_center().x - span / 2, _total_area.position.y, span, _total_area.size.y)


func _update_total() -> void:
	if _notice_until > Time.get_ticks_msec():
		_total.text = tr("ROULETTE_FUNDS")
		_fit_total()
		return
	_notice_until = 0
	_total.text = tr("ROULETTE_TOTAL_AND_CHIP") % [WalletService.format_coins(total), tr("ROULETTE_CHIP") % WalletService.format_coins(_selected)]
	if _network and _network.pending:
		_total.text += " · " + tr("ROULETTE_SENDING")
	_fit_total()


func _caption(ms: int) -> void:
	if _notice_until and Time.get_ticks_msec() >= _notice_until:
		_update_total()
	_deadline.visible = phase in [Phase.OPEN, Phase.FLIGHT]
	if _deadline.visible:
		_deadline.value = CUTOFF - ms if _motion else CUTOFF - (ms / 1000) * 1000
	var label := ""
	match phase:
		Phase.SYNC:
			label = tr("ROULETTE_SYNC")
		Phase.OPEN, Phase.FLIGHT:
			if WalletService.balance() < WalletService.MIN_CHIP:
				label = tr("ROULETTE_FUNDS")
			elif phase == Phase.OPEN:
				label = tr("ROULETTE_LAUNCH") % ceili((LAUNCH - ms) / 1000.0)
			else:
				label = tr("ROULETTE_FLYING")
			label += "  ·  " + tr("ROULETTE_CLOSING") % maxi(0, ceili((CUTOFF - ms) / 1000.0))
		Phase.CLOSED:
			label = tr("ROULETTE_CLOSED")
		Phase.RESULT:
			if _pocket.is_empty():
				label = tr("ROULETTE_REJECTED")
			else:
				label = _pocket + " · " + tr("ROULETTE_" + Wheel.color_key(_pocket).to_upper())
				if not _receipt.is_empty():
					# O líquido acompanha o retorno: só ele diz se a rodada pagou.
					label = UI.round_result(_receipt)
	if _message.text != label:
		_message.text = label
		_deadline.accessibility_name = label
		_message.add_theme_color_override("font_color", TableStyle.GOLD if _paid() else TableStyle.CREAM)


func _paid() -> bool:
	return phase == Phase.RESULT and not _receipt.is_empty() and _receipt.payout > _receipt.stake


func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	if _network and (_frozen or now - _network.received_at > 2400):
		if not _frozen:
			_lost()
		return
	_tick(maxi(now - _origin, 0))


func _tick(ms: int) -> void:
	if ms >= CUTOFF and phase in [Phase.OPEN, Phase.FLIGHT]:
		phase = Phase.CLOSED
		if not _network:
			if total:
				_receipt = WalletService.spin(bets, WalletService.revision())
				_pocket = _receipt.get("pocket", "")
			else:
				_pocket = WalletService.spectator_pocket()
		_refresh()
	if ms >= LAND and phase == Phase.CLOSED and (not _network or _pocket != ""):
		phase = Phase.RESULT
		if not _receipt.is_empty():
			_last = _receipt
			WalletService.vibrate()
		if not _network and not _pocket.is_empty():
			_recent_pockets.push_front(_pocket)
			_recent_pockets.resize(mini(8, _recent_pockets.size()))
			_update_strip()
		_refresh()
		var panel := get_node_or_null("CasinoPanel")
		if panel:
			panel.refresh_roulette_history()
	if ms >= CYCLE:
		if _network:
			# A próxima rodada só abre ao receber o novo identificador.
			return
		_origin += ms - ms % CYCLE
		ms %= CYCLE
		_reset_round()
		if ms >= CUTOFF:
			_tick(ms)
			return
	if ms >= LAUNCH and phase == Phase.OPEN:
		phase = Phase.FLIGHT
		WalletService.play_effect("chip_drop")
	_caption(ms)
	if phase == Phase.RESULT and ms >= COLLECT and not _collected:
		_collect()
	if ms - _last_frame >= 15 or ms < _last_frame or _last_frame == -1 or (phase == Phase.RESULT and wheel._pocket.is_empty()):
		wheel.render_time(ms, _pocket, _motion)
		_last_frame = ms


func _reset_round() -> void:
	_drag.cancel()
	table.cancel()
	_placements.clear()
	total = 0
	bets = {}
	_pocket = ""
	_receipt = {}
	phase = Phase.OPEN
	_collected = false
	_cleared_ms = -1000
	_flight.clear()
	table._airborne.clear()
	_last_frame = -1
	_refresh()


func _lost() -> void:
	_frozen = true
	phase = Phase.SYNC
	_refresh()


func _sync() -> void:
	var room := _network.room
	var ms: int = room.ms + Time.get_ticks_msec() - _network.received_at
	_origin = Time.get_ticks_msec() - ms
	if _round != room.round or _room_id != room.id or _frozen:
		_room_id = room.id
		_round = room.round
		_frozen = false
		_reset_round()
	for row in room.tables:
		if row[0] == _room_id:
			_seats = row[1]
	if not _network.pending and bets != room.bets:
		bets = room.bets.duplicate()
		total = 0
		_placements.clear()
		for id in bets:
			total += bets[id]
			_placements.append({"id":id, "amount":bets[id], "repeat":true})
	_pocket = room.pocket
	var past := WalletService.recent("roleta_americana")
	if not past.is_empty():
		_last = past.front()
		if _last.table_round == "%d:%d" % [_room_id, _round]:
			_receipt = _last
	var recent: Array = room.recent.duplicate()
	if _pocket != "" and ms < LAND:
		recent.pop_front()
	if recent != _recent_pockets:
		_recent_pockets = recent
		_update_strip()
	_tick(ms)
	_refresh()


func _update_strip() -> void:
	var past := []
	for pocket in _recent_pockets:
		past.append({"pocket":pocket, "color":Wheel.color_key(pocket)})
	_recent_results(past)
	_layout()


func handle_back() -> bool:
	if not UI.dismiss_panel(self):
		_leave()
	return true


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		handle_back()


func _leave() -> void:
	SceneManager.goto_scene(MENU if WalletService.is_available() else "res://core/telas/MainMenu.tscn")
