extends Control

const UI := preload("res://core/telas/CasinoUI.gd")
const Table := preload("res://games/roleta_americana/RouletteTable.gd")
const Wheel := preload("res://games/roleta_americana/RouletteWheel.gd")
const Chip := preload("res://games/roleta_americana/Chip.gd")
const MENU := "res://core/telas/MenuCassino.tscn"

enum Phase { SYNC, OPEN, FLIGHT, CLOSED, RESULT }
const LAUNCH := 10000
const FLIGHT := 10000
const CUTOFF := LAUNCH + FLIGHT * 7 / 10
const LAND := LAUNCH + FLIGHT
const CYCLE := LAND + 4000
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
var _recent: HBoxContainer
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
	_total = UIKit.rotulo("", 30, UIKit.OURO)
	_message = UIKit.paragrafo("", 27, Color.WHITE)
	_chips = UIKit.hbox(8)
	_actions = GridContainer.new()
	_strip = UIKit.rolagem(false, true)
	_recent = UIKit.hbox(8)
	_header = UIKit.hbox(10)
	if OS.has_feature("mobile"):
		_orientation = DisplayServer.screen_get_orientation()
		DisplayServer.screen_set_orientation(DisplayServer.SCREEN_SENSOR)
	var bg := ColorRect.new()
	bg.color = Color("#043822")
	add_child(bg)
	bg.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_balance.name = "Balance"
	_balance.add_theme_color_override("font_color", Color("#f7d36b"))
	_balance.tooltip_text = tr("CASINO_COINS_HINT")
	UI.connect_action(_balance, _open.bind("transactions"))
	_header.add_child(_balance)
	var title := UIKit.rotulo(tr("GAME_ROULETTE"), 26)
	title.name = "Title"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_header.add_child(UIKit.expandir(title))
	_header.add_child(_button("Help", "?", _open.bind("rules"), "ROULETTE_RULES"))
	_header.add_child(_button("Settings", "⚙", _open.bind("settings"), "CASINO_SETTINGS_LABEL"))
	_header.add_child(_button("Back", "×", _leave, "CASINO_EXIT"))
	add_child(_header)
	wheel.name = "Wheel"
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
	_message.max_lines_visible = 3
	_message.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_total.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_message)
	_deadline = UIKit.barra(CUTOFF, CUTOFF, Color("#98e4bd"), 8)
	add_child(_deadline)
	add_child(_total)
	add_child(_recent)
	add_child(_strip)
	_strip.follow_focus = true
	_strip.add_child(_chips)
	for amount: int in Table.CHIP_COLORS:
		var chip := Chip.new(amount)
		UI.connect_action(chip, _choose.bind(amount))
		_drag.bind_source(chip, amount, _strip)
		_chips.add_child(chip)
	_actions.add_theme_constant_override("h_separation", 10)
	_actions.add_theme_constant_override("v_separation", 10)
	add_child(_actions)
	_undo = _action("Undo", "BTN_UNDO", undo)
	_clear = _action("Clear", "ROULETTE_CLEAR", clear)
	_repeat = _action("Repeat", "ROULETTE_REPEAT", repeat)
	_positions = _action("Bets", "ROULETTE_BETS", _open.bind("bets"))
	_action("History", "ROULETTE_HISTORY", _open.bind("rounds"))
	_rooms = _action("Tables", "ROULETTE_ROOMS", _open.bind("tables"))
	_rooms.add_theme_font_size_override("font_size", 25)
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
	var button := UIKit.chip(label, Color("#81D0AC"))
	button.name = id
	button.accessibility_name = label if key.is_empty() else tr(key)
	button.tooltip_text = button.accessibility_name
	if not key.is_empty():
		button.add_theme_font_size_override("font_size", 38)
	UI.connect_action(button, func() -> void:
		if not button.disabled and not has_node("CasinoPanel"):
			action.call())
	return button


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
	var w := minf(2460, size.x - safe.x - safe.z - 32)
	var h := size.y - safe.y - safe.w - 32
	var x := safe.x + (size.x - safe.x - safe.z - w) / 2
	var y := safe.y + 16
	var wide := w > h and (w >= 1120 or h < 746)
	# O mínimo de um Label com quebra automática depende da largura anterior
	# e, no primeiro frame, chega a uma linha por letra.
	var title := _header.get_node("Title") as Label
	title.text = tr("GAME_ROULETTE").replace(" ", "\n") if w < 810 else tr("GAME_ROULETTE")
	var header_height := UIKit.TOQUE_MIN
	_position(_header, x, y, w, header_height)
	y += header_height + 12
	h -= header_height + 12
	var side := clampf(w * 0.145, 182, 304) if wide else 0.0
	var rail := clampf(w * 0.217, 252, 532) if wide else 0.0
	var game_width := w - side - rail - (40.0 if wide else 0.0)
	var count := _chips.get_child_count()
	var chip_size := clampf(floorf((game_width - 8 * (count - 1)) / count), 92, 152)
	var strip_h := chip_size + 20
	for chip in _chips.get_children():
		chip.custom_minimum_size = Vector2.ONE * chip_size
	_chips.alignment = BoxContainer.ALIGNMENT_CENTER
	_chips.size_flags_horizontal = SIZE_EXPAND_FILL
	_actions.columns = 1 if wide else 3
	var action_h := minf(h, maxf(_actions.get_combined_minimum_size().y, h * 0.72 if wide else 196.0))
	var footer := strip_h + 64 + (0.0 if wide else action_h + 12)
	var felt_h := maxf(140, minf(game_width * 0.49, h - footer - (0.0 if wide else 194.0)))
	var space := rail
	var recent_pos: Vector2
	if wide:
		_position(_actions, x + w - side, y + (h - action_h) / 2, side, action_h)
		var wheel_size := minf(rail, h - 226)
		var top := y + (h - wheel_size - 226) / 2
		_position(wheel, x + (rail - wheel_size) / 2, top, wheel_size, wheel_size)
		_position(_message, x, top + wheel_size + 6, rail, 150)
		recent_pos = Vector2(x, top + wheel_size + 160)
		x += rail + 20
		y += (h - footer - felt_h) / 2
	else:
		_position(_actions, x, y + h - action_h, w, action_h)
		var wheel_h := h - footer - felt_h - 12
		var wheel_size := minf(wheel_h, game_width * 0.56)
		_position(wheel, x, y + (wheel_h - wheel_size) / 2, wheel_size, wheel_size)
		var right := x + wheel_size + 8
		space = game_width - wheel_size - 8
		var shift := 32.0 if _recent.get_child_count() else 0.0
		_position(_message, right, y + wheel_h / 2 - 60 - shift, space, 120)
		recent_pos = Vector2(right, y + wheel_h / 2 + 30)
		y += wheel_h + 12
	for i in _recent.get_child_count():
		_recent.get_child(i).visible = (i + 1) * 65 <= space
	_recent.update_minimum_size()
	_position(_recent, recent_pos.x, recent_pos.y, space, 64)
	_position(_deadline, _message.position.x + space * 0.1, _message.position.y + _message.size.y - 9, space * 0.8, 8)
	var felt_w := minf(game_width, felt_h * 2.85)
	_position(table, x + (game_width - felt_w) / 2, y, felt_w, felt_h)
	_total.add_theme_font_size_override("font_size", 23 if game_width < 580 else 30)
	_position(_total, x, y + felt_h + 10, game_width, 44)
	_position(_strip, x, y + felt_h + 64, game_width, strip_h)


func _recent_results(past: Array) -> void:
	for child in _recent.get_children():
		_recent.remove_child(child)
		child.queue_free()
	_recent.alignment = BoxContainer.ALIGNMENT_CENTER
	for result in past.slice(0, 8):
		var item := UIKit.rotulo(result.pocket, 27)
		item.custom_minimum_size = Vector2(56, 54)
		item.size_flags_vertical = SIZE_SHRINK_CENTER
		item.accessibility_name = "%s · %s" % [result.pocket, tr("ROULETTE_" + result.color.to_upper())]
		item.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var bg := StyleBoxFlat.new()
		bg.bg_color = Wheel.color_of(result.pocket)
		bg.set_corner_radius_all(12)
		bg.border_color = Color("#cfddcf")
		bg.set_border_width_all(1)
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
	place(id)


func _move_bet(from: String, to: String) -> void:
	if _busy() or has_node("CasinoPanel") or not WalletService.can_play() or from == to \
			or not bets.has(from) or not WalletService.bet_options().has(to):
		return
	var amount: int = bets[from]
	_placements.append({"from": from, "id": to, "amount": amount})
	bets.erase(from)
	bets[to] = bets.get(to, 0) + amount
	_changed_bets()


func place(id: String) -> void:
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
	bets[last.id] -= amount
	if bets[last.id] == 0:
		bets.erase(last.id)
	_changed_bets()


func clear() -> void:
	if not _busy():
		bets.clear()
		_placements.clear()
		total = 0
		_changed_bets()


func repeat() -> void:
	if _busy() or _last.is_empty() or _last.stake > WalletService.balance() or total > 0:
		return
	for id in _last.bets:
		_placements.append({"id": id, "amount": _last.bets[id], "repeat": true})
	bets = _last.bets.duplicate()
	total = _last.stake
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
		_balance.text = "PT  " + WalletService.format_balance()
		_balance.accessibility_name = tr("CASINO_HISTORY") % WalletService.format_balance()
	table.set_state(bets, _pocket if phase == Phase.RESULT else "", busy)
	for chip in _chips.get_children():
		chip.update_state(_selected, 0 if busy else remaining)
	_update_total()
	_repeat.disabled = busy or total > 0 or _last.is_empty() or _last.stake > balance
	_undo.disabled = busy or total == 0
	_clear.disabled = _undo.disabled
	_positions.disabled = busy or remaining < WalletService.MIN_CHIP
	_rooms.text = (tr("ROULETTE_ROOM") % [_room_id, _seats]) if _network else tr("ROULETTE_LOCAL")
	_rooms.accessibility_name = tr("ROULETTE_ROOMS") + " · " + _rooms.text
	_rooms.disabled = phase == Phase.SYNC
	_caption(maxi(0, Time.get_ticks_msec() - _origin))


func roulette_result_pending() -> bool:
	return phase == Phase.CLOSED or (_network != null and phase != Phase.RESULT and _pocket != "")


func _update_total() -> void:
	if _notice_until > Time.get_ticks_msec():
		_total.text = tr("ROULETTE_FUNDS")
		return
	_notice_until = 0
	_total.text = tr("ROULETTE_TOTAL_AND_CHIP") % [WalletService.format_coins(total), tr("ROULETTE_CHIP") % WalletService.format_coins(_selected)]
	if _network and _network.pending:
		_total.text += " · " + tr("ROULETTE_SENDING")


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
			label += "\n" + tr("ROULETTE_CLOSING") % maxi(0, ceili((CUTOFF - ms) / 1000.0))
		Phase.CLOSED:
			label = tr("ROULETTE_CLOSED")
		Phase.RESULT:
			if _pocket.is_empty():
				label = tr("ROULETTE_REJECTED")
			else:
				label = _pocket + " · " + tr("ROULETTE_" + Wheel.color_key(_pocket).to_upper())
				if not _receipt.is_empty():
					label += "\n" + tr("ROULETTE_RETURN") % WalletService.format_coins(_receipt.payout)
	if _message.text != label:
		_message.text = label
		_deadline.accessibility_name = label
		_message.add_theme_color_override("font_color", UIKit.OURO if phase in [Phase.CLOSED, Phase.RESULT] else Color.WHITE)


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
	if ms - _last_frame >= 33 or ms < _last_frame or _last_frame == -1 or (phase == Phase.RESULT and wheel._pocket.is_empty()):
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
