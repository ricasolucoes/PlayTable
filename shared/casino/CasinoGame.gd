extends Control

## O tabuleiro recebe uma configuração somente de leitura e o recibo final.
## A carteira é o único ponto de confirmação, inclusive após reconexões.
const UI := preload("res://core/telas/CasinoUI.gd")
const Chip := preload("res://games/roleta_americana/Chip.gd")
const MENU := "res://core/telas/MenuCassino.tscn"
const TRAY_WIDTH := 500.0
## Cor do feltro e parte da mesa que mostra o salão. As cartas pedem mais salão
## porque a crupiê fica nele.
const ROOMS := {
	"baccarat": [TableRoom.FELT_GREEN, 0.37],
	"dragon_tiger": [Color("43264a"), 0.37],
	"keno": [TableRoom.FELT_NAVY, 0.045],
	"caca_niqueis": [TableRoom.FELT_WINE, 0.26],
	"roda_da_fortuna": [TableRoom.FELT_TEAL, 0.26],
}

@export var board_script: Script
@export var action_key: String
var board: Control
var game_id: String
var bets := {}
var locked := false
var _config: Dictionary
var _cards := false
var _placements: Array[Dictionary] = []
var _last := {}
var _chip := WalletService.MIN_CHIP
@onready var _drag := preload("res://shared/ui/PieceDrag.gd").new()
var _room: TableRoom
var _margin: MarginContainer
var _header: HBoxContainer
var _title: Label
var _chips: GridContainer
var _strip: ScrollContainer
var _layout_row: HBoxContainer
var _column: VBoxContainer
var _scroll: ScrollContainer
var _tray: VBoxContainer
var _status: CenterContainer
var _actions: BoxContainer
var _wide := false
var _low: Label
var _balance: Button
var _known_balance := "—"
var _history: Button
var _recent: Label
var _message: Label
var _hint: Label
var _total: Label
var _submit: Button
var _next_submit_ms := 0
var _plus: Button
var _minus: Button
var _other: Button
var _undo: Button
var _clear: Button
var _repeat: Button
var _cleared_ms := -1000


func _ready() -> void:
	add_child(_drag)
	game_id = GameCatalog.id_from_scene_path(scene_file_path)
	_config = WalletService.game_config(game_id)
	if not WalletService.can_play() or _config.is_empty():
		_leave.call_deferred()
		return
	_cards = _config.has("returns_percent")
	_margin = MarginContainer.new()
	_chips = GridContainer.new()
	_chips.mouse_filter = MOUSE_FILTER_PASS
	_chips.columns = Chip.Table.CHIP_COLORS.size()
	_chips.size_flags_horizontal = SIZE_EXPAND | SIZE_SHRINK_CENTER
	if not _cards:
		bets["stake"] = _chip
	var look: Array = ROOMS.get(game_id, [TableRoom.FELT_GREEN, 0.2])
	_room = TableRoom.new()
	add_child(_room)
	_room.set_felt(look[0])
	_room.room_share = look[1]
	add_child(_margin)
	_margin.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var page := UIKit.vbox(12)
	_margin.add_child(page)
	_header = _build_header()
	page.add_child(_header)
	_layout_row = UIKit.hbox(20)
	_layout_row.size_flags_vertical = SIZE_EXPAND_FILL
	page.add_child(_layout_row)
	_column = UIKit.vbox(8)
	_layout_row.add_child(UIKit.expandir(_column))
	_recent = _plate_label("Recent", 26, TableStyle.CREAM)
	_recent.clip_text = true
	_recent.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_column.add_child(_recent)

	_scroll = UIKit.rolagem()
	_scroll.follow_focus = true
	_column.add_child(_scroll)
	board = board_script.new()
	board.size_flags_vertical = SIZE_EXPAND_FILL
	_scroll.add_child(UIKit.expandir(board))
	board.setup(self, _config)
	board.name = "Board"
	_tray = UIKit.vbox(8)
	_tray.alignment = BoxContainer.ALIGNMENT_CENTER
	_column.add_child(_tray)
	# A placa fica sobre o couro da mesa. A altura reservada para duas linhas,
	# ou três na coluna estreita ao lado da mesa larga, impede que o resto mude
	# de lugar quando o texto muda.
	_status = CenterContainer.new()
	_status.custom_minimum_size.y = 88
	_tray.add_child(_status)
	_message = _plate_label("Result", 27, TableStyle.GOLD)
	_hint = _plate_label("Hint", 27, TableStyle.CREAM)
	_status.add_child(_message)
	_status.add_child(_hint)
	_low = UIKit.paragrafo(tr("CASINO_LOW"), 26, UIKit.TEXTO)
	_low.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tray.add_child(_low)
	_build_controls(_tray)
	resized.connect(_layout)
	for part: Control in [_scroll, _tray, _status, board]:
		part.item_rect_changed.connect(_arrange_room)
	_layout()
	WalletService.changed.connect(_wallet_changed)
	WalletService.settings_changed.connect(_refresh)
	if WalletService.network:
		WalletService.network.connection_lost.connect(_lost)
	_wallet_changed()


func _plate_label(id: String, px: int, color: Color) -> Label:
	var label := UIKit.rotulo("", px, color)
	label.name = id
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var plate := TableStyle.plate()
	plate.content_margin_left = 14
	plate.content_margin_right = 14
	plate.content_margin_top = 5
	plate.content_margin_bottom = 5
	label.add_theme_stylebox_override("normal", plate)
	return label


func _inner_width() -> float:
	return size.x - _margin.get_theme_constant("margin_left") - _margin.get_theme_constant("margin_right")


func _layout() -> void:
	var insets := JogosSafeArea.insets(get_viewport())
	var side := maxi(12, int((size.x - 1800) / 2))
	_margin.add_theme_constant_override("margin_left", side + ceili(insets.x))
	_margin.add_theme_constant_override("margin_right", side + ceili(insets.z))
	_margin.add_theme_constant_override("margin_top", 12 + ceili(insets.y))
	_margin.add_theme_constant_override("margin_bottom", 14 + ceili(insets.w))
	var min_width := 960 if game_id in ["caca_niqueis", "roda_da_fortuna"] else 1160
	var wide := size.x - insets.x - insets.z >= min_width and size.x > size.y
	if wide != _wide:
		_wide = wide
		_tray.custom_minimum_size.x = TRAY_WIDTH if wide else 0.0
		_tray.reparent(_layout_row if wide else _column, false)
		var target := _tray if wide else _column
		_recent.reparent(target, false)
		target.move_child(_recent, 0)
		_actions.vertical = wide
		_status.custom_minimum_size.y = 124 if wide else 88
	# Em telas largas as fichas ocupam duas fileiras ao lado da mesa.
	_chips.columns = 5 if wide else _chips.get_child_count()
	_history.text = tr("ROULETTE_HISTORY") if wide else ""
	_show_balance()
	_fit_title()
	show_status()
	_arrange_room.call_deferred()


## O salão ocupa a mesa inteira, até a borda da tela. O couro fica atrás da placa.
func _arrange_room() -> void:
	if not is_inside_tree() or size.x < 1.0:
		return
	var origin := get_global_rect().position
	var top := _header.get_global_rect().end.y - origin.y + 8.0
	var bottom := size.y if _wide else _status.get_global_rect().end.y - origin.y + 5.0
	# Deitado, a mesa segue por baixo das fichas e dos botões.
	var area := Rect2(0, top, size.x, maxf(0.0, bottom - top))
	_room.arrange(area)
	if not board.has_method("set_frame") or area.size.y < 1.0:
		return
	# Mesma conta da pintura: o alto do latão e o começo do feltro, no centro.
	var paint := TableRoom.PAINTING.get_size()
	var room := area.size.y * _room.room_share
	var zoom := maxf(room / (TableRoom.RIM * paint.y), area.size.x / paint.x)
	var rim := room - 0.075 * paint.y * zoom
	var felt := room - 0.030 * paint.y * zoom
	var at := board.get_global_rect().position.y - origin.y - top
	var floor_y := area.size.y * 0.92 - 4.0 if _wide else board.size.y - 2.0 + at
	board.set_frame((rim - at) / 1.0075, felt - at, floor_y - at)


func _fit_title() -> void:
	var room := _title.size.x - 10.0
	if room < 40.0:
		return
	var font := _title.get_theme_font("font")
	var longest := ""
	for word in _title.text.split(" "):
		if word.length() > longest.length():
			longest = word
	var px := 34
	while px > 22 and (font.get_string_size(longest, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > room \
			or font.get_multiline_string_size(_title.text, HORIZONTAL_ALIGNMENT_CENTER, room, px).y > 86.0):
		px -= 1
	# Trocar a fonte pode mudar o tamanho do rótulo e chamar este ajuste de novo.
	if _title.get_theme_font_size("font_size") != px:
		_title.add_theme_font_size_override("font_size", px)


## Uma placa por vez: o aviso ou resultado e, na falta dele, a instrução da mesa.
func show_status() -> void:
	if not _low:
		return
	_hint.text = board.hint() if board.has_method("hint") else ""
	_hint.visible = not _message.visible and not _hint.text.is_empty() and not _low.visible
	var room := TRAY_WIDTH if _wide else _inner_width()
	for label: Label in [_message, _hint]:
		if not label.visible:
			continue
		var widest := 0.0
		for line in label.text.split("\n"):
			widest = maxf(widest, label.get_theme_font("font").get_string_size(line,
				HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size")).x)
		var wraps := widest + label.get_theme_stylebox("normal").get_minimum_size().x > room
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if wraps else TextServer.AUTOWRAP_OFF
		label.custom_minimum_size.x = room if wraps else 0.0


func button(id: String, label: String, action: Callable) -> Button:
	var b := UIKit.botao(label)
	b.name = id
	TableStyle.style_button(b)
	b.add_theme_font_size_override("font_size", 27)
	UI.connect_action(b, func() -> void:
		if not has_node("CasinoPanel") and not b.disabled:
			action.call())
	return b


func _icon(id: String, label: String, key: String, action: Callable) -> Button:
	var b := button(id, label, action)
	b.add_theme_font_size_override("font_size", 36)
	b.accessibility_name = tr(key)
	b.tooltip_text = tr(key)
	return b


func _build_header() -> HBoxContainer:
	var row := UIKit.hbox(6)
	row.add_child(_icon("Back", "‹", "CASINO_BACK", _leave))
	_title = UIKit.paragrafo(GameCatalog.bar_title(game_id), 32, UIKit.OURO)
	_title.name = "Title"
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_title.resized.connect(_fit_title)
	row.add_child(_title)
	_balance = button("Balance", "", WalletService.show_transactions.bind(self))
	for state in ["font_color", "font_focus_color", "font_hover_color", "font_pressed_color"]:
		_balance.add_theme_color_override(state, UIKit.OURO)
	row.add_child(_balance)
	_history = _icon("History", "", "ROULETTE_HISTORY", WalletService.show_history.bind(self))
	_history.add_theme_font_size_override("font_size", 27)
	_history.draw.connect(_draw_clock)
	row.add_child(_history)
	row.add_child(_icon("Help", "?", "CASINO_RULES", WalletService.show_rules.bind(self)))
	var gear := _icon("Settings", "", "CASINO_SETTINGS_LABEL", WalletService.show_settings.bind(self))
	gear.draw.connect(_draw_gear.bind(gear))
	row.add_child(gear)
	return row


func _draw_clock() -> void:
	if not _history.text.is_empty():
		return
	var ink := _history.get_theme_color("font_disabled_color" if _history.disabled else "font_color")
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


func _build_controls(column: VBoxContainer) -> void:
	_strip = UIKit.rolagem(false, true)
	_strip.follow_focus = true
	_strip.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	column.add_child(_strip)
	_strip.add_child(_chips)
	_drag.tapped.connect(_choose)
	_drag.dropped.connect(_drop_chip)
	for amount: int in Chip.Table.CHIP_COLORS:
		var chip := Chip.new(amount)
		chip.custom_minimum_size = Vector2.ONE * UIKit.TOQUE_MIN
		UI.connect_action(chip, _choose.bind(amount))
		_drag.bind_source(chip, amount, _strip)
		_chips.add_child(UIKit.rolavel(chip))
	_actions = BoxContainer.new()
	_actions.mouse_filter = MOUSE_FILTER_PASS
	_actions.add_theme_constant_override("separation", 8)
	column.add_child(_actions)
	if _cards:
		var edit := UIKit.hbox(8)
		_actions.add_child(edit)
		_undo = button("Undo", tr("BTN_UNDO"), undo)
		_clear = button("Clear", tr("ROULETTE_CLEAR"), clear)
		_repeat = button("Repeat", tr("ROULETTE_REPEAT"), _repeat_pressed)
		for b: Button in [_undo, _clear, _repeat]:
			b.custom_minimum_size.x = 136
			b.add_theme_font_size_override("font_size", 26)
			edit.add_child(UIKit.expandir(b))
	var actions := UIKit.hbox(8)
	_actions.add_child(UIKit.expandir(actions))
	if not _cards:
		_minus = _icon("Minus", "−", "CASINO_MINUS", _adjust.bind(-1))
		_plus = _icon("Plus", "+", "CASINO_PLUS", _adjust.bind(1))
		actions.add_child(_minus)
	_total = UIKit.rotulo("", 30, UIKit.OURO)
	_total.name = "Stake"
	_total.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_total.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	actions.add_child(UIKit.expandir(_total))
	if not _cards:
		actions.add_child(_plus)
	_build_primary(actions)
	_other = button("OtherGames", tr("CASINO_EXIT"), SceneManager.goto_scene.bind("res://core/telas/MainMenu.tscn"))
	actions.add_child(UIKit.expandir(_other))


func _build_primary(actions: HBoxContainer) -> void:
	_submit = button("Submit", tr(action_key), _play)
	(_submit as JogosTapButton).tap_group = self
	TableStyle.style_button(_submit, true)
	actions.add_child(UIKit.expandir(_submit))


func _stake() -> int:
	var total := 0
	for amount: int in bets.values():
		total += amount
	return total


func _picks() -> Array:
	return board.picks() if board.has_method("picks") else []


func _valid() -> bool:
	var total := _stake()
	if locked or not WalletService.can_play() or total < _config.minimum or total > WalletService.balance():
		return false
	return not board.has_method("picks") or not _picks().is_empty()


func _drop_chip(amount: int, point: Vector2) -> void:
	if locked or has_node("CasinoPanel") or not WalletService.can_play() or amount > WalletService.balance():
		return
	if not board.get_parent().get_global_rect().has_point(point):
		return
	if _cards:
		var key: String = board.bet_at(point)
		if not key.is_empty() and _accepts_chip(amount):
			_chip = amount
			place(key, false)
	elif board.get_global_rect().has_point(point):
		_choose(amount)


func _choose(amount: int) -> void:
	if locked or has_node("CasinoPanel"):
		return
	_chip = amount
	if not _cards:
		bets["stake"] = amount
	selection_changed()


func _adjust(direction: int) -> void:
	if locked:
		return
	var next: int = bets.stake + direction * WalletService.MIN_CHIP
	if next >= _config.minimum and next <= WalletService.balance():
		bets["stake"] = next
		_chip = next
		selection_changed()


func _can_edit() -> bool:
	return not locked


func _accepts_chip(amount: int) -> bool:
	var remaining := WalletService.balance() - _stake()
	if amount <= remaining:
		return true
	if game_id == "baccarat":
		_message.text = tr("CASINO_SMALLER_CHIP") % WalletService.format_coins(remaining) if remaining > 0 else tr("CASINO_UNDO_CHIP")
		_message.show()
		show_status()
	return false


## `thrown` diz que a ficha ainda precisa ir da pilha até a mesa. Quem arrastou
## já a levou.
func place(key: String, thrown := true) -> void:
	if not _can_edit() or not _accepts_chip(_chip):
		return
	var before := bets.duplicate()
	_placements.append(before)
	bets[key] = bets.get(key, 0) + _chip
	_edited(before, thrown)


func undo() -> void:
	if _can_edit() and not _placements.is_empty():
		var before := bets
		bets = _placements.pop_back()
		_edited(before)


func clear() -> void:
	if _can_edit():
		var before := bets
		bets = {}
		_placements.clear()
		_cleared_ms = Time.get_ticks_msec()
		_edited(before)


func can_repeat() -> bool:
	return _can_edit() and bets.is_empty() and not _last.is_empty() and _last.stake <= WalletService.balance()


func repeat() -> void:
	if can_repeat():
		_placements.append({})
		bets = _last.bets.duplicate()
		_edited({})


## Repetir ocupa o lugar de Limpar. Um segundo toque no mesmo ponto não pode
## recolocar as fichas que a pessoa acabou de tirar.
func _repeat_pressed() -> void:
	if Time.get_ticks_msec() - _cleared_ms >= 400:
		repeat()


func _edited(before: Dictionary, thrown := true) -> void:
	selection_changed()
	if board.has_method("chips_moved"):
		board.chips_moved(before, thrown)


## De onde a ficha sai e para onde o retorno volta, em coordenadas globais.
func chip_point() -> Vector2:
	var strip := _strip.get_global_rect()
	for chip: Control in _chips.get_children():
		var center := chip.get_global_rect().get_center()
		if chip.visible and chip.value == _chip and strip.has_point(center):
			return center
	return strip.get_center()


func selection_changed() -> void:
	if game_id == "baccarat" and not bets.is_empty():
		board.begin_selection()
	_message.text = ""
	WalletService.play_effect("piece_place")
	_refresh()


func _lost() -> void:
	if locked:
		_message.text = tr("CASINO_RECONNECT")
		show_status()


func _wallet_changed() -> void:
	if locked:
		return
	var past := WalletService.recent(game_id)
	var recent := PackedStringArray()
	for receipt: Dictionary in past.slice(0, 4):
		recent.append(UI.summary(receipt))
	if not past.is_empty():
		_last = past.front()
	else:
		_last = {}
	_recent.visible = not recent.is_empty()
	_recent.text = tr("CASINO_RECENT") % "   ·   ".join(recent)
	if board.has_method("format_results"):
		board.format_results(_recent, _message, recent, _last)
	_refresh()


func _conceal_result() -> bool:
	return locked


func _refresh() -> void:
	var balance := WalletService.balance()
	var total := _stake()
	var healthy := WalletService.is_healthy()
	var empty: bool = healthy and balance < _config.minimum and not locked
	var hidden := _conceal_result()
	if not hidden:
		_known_balance = WalletService.format_balance()
	_show_balance()
	if not healthy:
		_message.text = tr("CASINO_INTEGRITY")
	_balance.disabled = not healthy or hidden
	_history.disabled = hidden
	_total.text = "PT  " + WalletService.format_coins(total)
	_total.accessibility_name = tr("ROULETTE_TOTAL") % WalletService.format_coins(total)
	if _submit:
		_submit.disabled = not _valid()
		_submit.visible = not empty
	_other.visible = empty
	_strip.visible = not empty and healthy
	_message.visible = not _message.text.is_empty()
	_low.visible = empty
	if _plus:
		_plus.visible = not empty
		_minus.visible = not empty
		_plus.disabled = locked or total + WalletService.MIN_CHIP > balance
		_minus.disabled = locked or total <= _config.minimum
	if _cards:
		_undo.disabled = locked or bets.is_empty()
		_clear.disabled = _undo.disabled
		_repeat.disabled = locked or not can_repeat()
		_clear.visible = not bets.is_empty()
		_repeat.visible = bets.is_empty()
		_undo.get_parent().visible = not empty
	for chip in _chips.get_children():
		# Ficha acima do saldo não serve para nada nesta rodada.
		chip.visible = chip.value <= maxi(balance, WalletService.MIN_CHIP)
		chip.update_state(_chip, 0 if locked else balance - (total if _cards else 0))
	board.refresh()
	show_status()


## O saldo mostrado espera o resultado aparecer na mesa.
func _show_balance() -> void:
	if WalletService.is_healthy():
		_balance.text = ("PT  %s" if _wide else "%s\nPT") % _known_balance
		_balance.accessibility_name = tr("CASINO_HISTORY") % _known_balance
	else:
		_balance.text = tr("CASINO_UNAVAILABLE").replace(" ", "\n")
		_balance.accessibility_name = tr("CASINO_UNAVAILABLE")


func _play() -> void:
	var now := Time.get_ticks_msec()
	if now < _next_submit_ms or not _submit or not _valid() or has_node("CasinoPanel"):
		return
	# O mesmo comando pode chegar por toque, teclado e mouse emulado.
	_next_submit_ms = now + 350
	locked = true
	_drag.cancel()
	_message.text = tr("CASINO_PROCESSING")
	_refresh()
	var receipt := await WalletService.play_round(game_id, bets, _picks())
	if not is_inside_tree():
		return
	if receipt.has("error"):
		var reason := str(receipt.error)
		if reason == "Invalid":
			_message.text = tr("CASINO_REJECTED")
		elif WalletService.network:
			_message.text = tr("CASINO_RECONNECT")
		else:
			_message.text = tr("CASINO_NOT_STARTED")
	else:
		_message.text = ""
		_message.visible = false
		await board.present(receipt, WalletService.animations_enabled())
		if not is_inside_tree():
			return
		_last = receipt
		_message.text = UI.round_result(receipt)
		if _cards:
			_placements.clear()
			bets = {}
		if _chip > WalletService.balance():
			_chip = WalletService.MIN_CHIP
			if not _cards:
				bets["stake"] = _chip
		WalletService.vibrate()
	locked = false
	_wallet_changed()


func rules() -> Array[String]:
	return board.rules()


func _leave() -> void:
	SceneManager.goto_scene(MENU)


func voltar_do_aparelho() -> bool:
	if not UI.dismiss_panel(self):
		_leave()
	return true


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		voltar_do_aparelho()
