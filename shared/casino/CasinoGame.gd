extends Control

## O tabuleiro recebe uma configuração somente de leitura e o recibo final.
## A carteira é o único ponto de confirmação, inclusive após reconexões.
const UI := preload("res://core/telas/CasinoUI.gd")
const Chip := preload("res://games/roleta_americana/Chip.gd")
const MENU := "res://core/telas/MenuCassino.tscn"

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
var _margin: MarginContainer
var _chips: GridContainer
var _layout_row: HBoxContainer
var _column: VBoxContainer
var _tray: VBoxContainer
var _info: HBoxContainer
var _wide := false
var _low: Label
var _balance: Button
var _history: Button
var _recent: Label
var _message: Label
var _total: Label
var _submit: Button
var _next_submit_ms := 0
var _plus: Button
var _minus: Button
var _other: Button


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
	_chips.size_flags_horizontal = SIZE_SHRINK_CENTER
	if not _cards:
		bets["stake"] = _chip
	var background := ColorRect.new()
	background.color = Color("#062c2b") if game_id == "baccarat" else UIKit.COLOR_SURFACE
	add_child(background)
	background.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(_margin)
	_margin.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_layout_row = UIKit.hbox(20)
	_margin.add_child(_layout_row)
	_column = UIKit.vbox(8)
	_layout_row.add_child(UIKit.expandir(_column))
	_column.add_child(_header())
	_info = UIKit.hbox()
	_column.add_child(_info)
	_balance = button("Balance", "", WalletService.show_transactions.bind(self))
	_balance.add_theme_color_override("font_color", UIKit.OURO)
	_balance.clip_text = true
	_info.add_child(UIKit.expandir(_balance))
	_history = button("History", tr("ROULETTE_HISTORY"), WalletService.show_history.bind(self))
	_info.add_child(UIKit.expandir(_history))
	_recent = UIKit.rotulo("", 26, UIKit.TEXTO_FRACO)
	_recent.name = "Recent"
	_recent.clip_text = true
	_recent.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_recent.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_column.add_child(_recent)

	var scroll := UIKit.rolagem()
	scroll.follow_focus = true
	_column.add_child(scroll)
	board = board_script.new()
	board.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.add_child(UIKit.expandir(board))
	board.setup(self, _config)
	board.name = "Board"
	_message = UIKit.paragrafo("", 27, UIKit.OURO)
	_message.name = "Result"
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tray = UIKit.vbox(8)
	_tray.alignment = BoxContainer.ALIGNMENT_CENTER
	_column.add_child(_tray)
	_tray.add_child(_message)
	_low = UIKit.paragrafo(tr("CASINO_LOW"), 26, UIKit.TEXTO)
	_low.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tray.add_child(_low)
	_build_controls(_tray)
	resized.connect(_layout)
	_layout()
	WalletService.changed.connect(_wallet_changed)
	WalletService.settings_changed.connect(_refresh)
	if WalletService.network:
		WalletService.network.connection_lost.connect(_lost)
	_wallet_changed()


func _layout() -> void:
	var insets := JogosSafeArea.insets(get_viewport())
	var side := maxi(16, int((size.x - 1800) / 2))
	_margin.add_theme_constant_override("margin_left", side + ceili(insets.x))
	_margin.add_theme_constant_override("margin_right", side + ceili(insets.z))
	_margin.add_theme_constant_override("margin_top", 12 + ceili(insets.y))
	_margin.add_theme_constant_override("margin_bottom", 14 + ceili(insets.w))
	var min_width := 960 if game_id in ["caca_niqueis", "roda_da_fortuna"] else 1160
	var wide := size.x - insets.x - insets.z >= min_width and size.x > size.y
	if wide == _wide:
		return
	_wide = wide
	var count := _chips.get_child_count()
	_chips.columns = ceili(count / 2.0) if wide else count
	_tray.custom_minimum_size.x = 480 if wide else 0
	_tray.reparent(_layout_row if wide else _column, false)
	var target := _tray if wide else _column
	_info.reparent(target, false)
	_recent.reparent(target, false)
	target.move_child(_info, 0 if wide else 1)
	target.move_child(_recent, 1 if wide else 2)


func button(id: String, label: String, action: Callable) -> Button:
	var b := UIKit.chip(label, Color("#83cfbd"))
	b.name = id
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


func _header() -> HBoxContainer:
	var row := UIKit.hbox(8)
	row.add_child(_icon("Back", "‹", "CASINO_BACK", _leave))
	var title := UIKit.paragrafo(GameCatalog.bar_title(game_id), 32, UIKit.OURO)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(title)
	row.add_child(_icon("Help", "?", "CASINO_RULES", WalletService.show_rules.bind(self)))
	row.add_child(_icon("Settings", "⚙", "CASINO_SETTINGS_LABEL", WalletService.show_settings.bind(self)))
	return row


func _build_controls(column: VBoxContainer) -> void:
	var strip := UIKit.rolagem(false, true)
	strip.follow_focus = true
	column.add_child(strip)
	strip.add_child(_chips)
	_drag.tapped.connect(_choose)
	_drag.dropped.connect(_drop_chip)
	for amount: int in Chip.Table.CHIP_COLORS:
		var chip := Chip.new(amount)
		chip.custom_minimum_size = Vector2.ONE * UIKit.TOQUE_MIN
		UI.connect_action(chip, _choose.bind(amount))
		_drag.bind_source(chip, amount, strip)
		_chips.add_child(UIKit.rolavel(chip))
	var actions := UIKit.hbox(8)
	column.add_child(actions)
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
	var primary := StyleBoxFlat.new()
	primary.bg_color = UIKit.OURO
	primary.set_corner_radius_all(UIKit.RADIUS_BUTTON)
	_submit.add_theme_stylebox_override("normal", primary)
	_submit.add_theme_color_override("font_color", Color("#2b210a"))
	_submit.add_theme_color_override("font_hover_color", UIKit.OURO)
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
			place(key)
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
	return false


func place(key: String) -> void:
	if not _can_edit() or not _accepts_chip(_chip):
		return
	_placements.append(bets.duplicate())
	bets[key] = bets.get(key, 0) + _chip
	selection_changed()


func undo() -> void:
	if _can_edit() and not _placements.is_empty():
		bets = _placements.pop_back()
		selection_changed()


func clear() -> void:
	if _can_edit():
		bets = {}
		_placements.clear()
		selection_changed()


func can_repeat() -> bool:
	return _can_edit() and bets.is_empty() and not _last.is_empty() and _last.stake <= WalletService.balance()


func repeat() -> void:
	if can_repeat():
		_placements.append({})
		bets = _last.bets.duplicate()
		selection_changed()


func selection_changed() -> void:
	if game_id == "baccarat" and not bets.is_empty():
		board.begin_selection()
	_message.text = ""
	WalletService.play_effect("piece_place")
	_refresh()


func _lost() -> void:
	if locked:
		_message.text = tr("CASINO_RECONNECT")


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
		_balance.text = "PT   " + WalletService.format_balance()
		_balance.accessibility_name = tr("CASINO_HISTORY") % WalletService.format_balance()
	if not healthy:
		_balance.text = tr("CASINO_UNAVAILABLE")
		_balance.accessibility_name = _balance.text
		_message.text = tr("CASINO_INTEGRITY")
	_balance.disabled = not healthy or hidden
	_history.disabled = hidden
	_total.text = "PT  " + WalletService.format_coins(total)
	_total.accessibility_name = tr("ROULETTE_TOTAL") % WalletService.format_coins(total)
	if _submit:
		_submit.disabled = not _valid()
		_submit.visible = not empty
	_other.visible = empty
	_chips.get_parent().visible = not empty and healthy
	_message.visible = not _message.text.is_empty()
	_low.visible = empty
	if _plus:
		_plus.visible = not empty
		_minus.visible = not empty
		_plus.disabled = locked or total + WalletService.MIN_CHIP > balance
		_minus.disabled = locked or total <= _config.minimum
	for chip in _chips.get_children():
		chip.update_state(_chip, 0 if locked else balance - (total if _cards else 0))
	board.refresh()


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
