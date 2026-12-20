extends VBoxContainer

## A grade edita o cartão. A única origem das bolas reveladas é o recibo.
const UI := preload("res://core/telas/CasinoUI.gd")
const STATES := ["KENO_FREE", "KENO_PICK", "KENO_DRAWN", "KENO_HIT"]
const MARKS := ["", "◇", "•", "✓"]
const GAP := 5
var _host: Control
var _multipliers: Array
var _selected: Array[int] = []
var _quantity := 5
var _drawn: Array[int] = []
var _hits := 0
var _counts: Label
var _sequence: Label
var _random: Button
var _edit: Button
var _previous_end := 0
var _clear: Button
var _less: Button
var _more: Button
var _amount: Label
var _scroll: ScrollContainer
var _grid := GridContainer.new()
var _cells: Array[Button] = []
var _styles: Array[StyleBoxFlat] = []
var _states: Array[int] = []
var _colors := true


func setup(host: Control, config: Dictionary) -> void:
	_host = host
	_multipliers = config.multipliers_tenths
	size_flags_vertical = SIZE_EXPAND_FILL
	mouse_filter = MOUSE_FILTER_PASS
	add_theme_constant_override("separation", 8)
	var row := UIKit.hbox(8)
	add_child(row)
	_less = _host.button("RandomLess", "−", _adjust.bind(-1))
	_more = _host.button("RandomMore", "+", _adjust.bind(1))
	_less.accessibility_name = tr("KENO_LESS")
	_more.accessibility_name = tr("KENO_MORE")
	_amount = UIKit.rotulo(str(_quantity), UIKit.FONTE_SECAO, UIKit.OURO)
	_amount.custom_minimum_size.x = 44
	_amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_random = _host.button("RandomPicks", tr("KENO_RANDOM"), _quick_pick)
	_clear = _host.button("ClearPicks", tr("ROULETTE_CLEAR"), _clear_picks)
	row.add_child(_less)
	row.add_child(_amount)
	row.add_child(_more)
	row.add_child(UIKit.expandir(_random))
	row.add_child(UIKit.expandir(_clear))
	_counts = UIKit.paragrafo("", UIKit.FONTE_MIUDA, UIKit.TEXTO)
	_counts.name = "KenoCounts"
	_counts.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_counts)
	_sequence = UIKit.paragrafo("", UIKit.FONTE_MIUDA, UIKit.OURO)
	_sequence.name = "KenoSequence"
	_sequence.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_sequence)
	_build_grid()
	refresh()


func _palette() -> void:
	_colors = WalletService.show_colors()
	_styles = [
		_style(UIKit.COLOR_SURFACE, UIKit.COLOR_BORDER, 1),
		_style(Color("#143962"), UIKit.COLOR_ACCENT, 4),
		_style(Color("#096049"), UIKit.VERDE, 2),
		_style(Color("#805009"), UIKit.OURO, 4),
	]
	if not _colors:
		for i in range(1, 4):
			_styles[i].bg_color = UIKit.COLOR_SURFACE.lightened(0.09 * i)
			_styles[i].border_color = Color.WHITE
	_states.fill(-1)


func _build_grid() -> void:
	var focus := _style(Color.TRANSPARENT, Color.WHITE, 3)
	focus.expand_margin_left = 2
	focus.expand_margin_right = 2
	focus.expand_margin_top = 2
	focus.expand_margin_bottom = 2
	_scroll = UIKit.rolagem()
	_scroll.custom_minimum_size.y = 3 * UIKit.TOQUE_MIN + 2 * GAP
	_scroll.follow_focus = true
	# Ao voltar ao retrato, o mínimo das dez colunas antigas não pode
	# impedir o contêiner de encolher antes do recálculo da grade.
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_RESERVE
	add_child(_scroll)
	_grid.name = "KenoGrid"
	_grid.mouse_filter = MOUSE_FILTER_PASS
	_grid.size_flags_vertical = SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", GAP)
	_grid.add_theme_constant_override("v_separation", GAP)
	_scroll.add_child(UIKit.expandir(_grid))
	for n in range(1, 81):
		var cell: Button = _host.button("Number%d" % n, str(n), _toggle.bind(n))
		cell.size_flags_vertical = SIZE_EXPAND_FILL
		cell.custom_minimum_size = Vector2.ONE * UIKit.TOQUE_MIN
		cell.add_theme_font_size_override("font_size", UIKit.FONTE_MIUDA)
		cell.add_theme_color_override("font_disabled_color", UIKit.TEXTO)
		cell.add_theme_stylebox_override("focus", focus)
		_grid.add_child(UIKit.expandir(cell))
		_cells.append(cell)
		_states.append(-1)
	_scroll.resized.connect(_layout)
	_scroll.get_v_scroll_bar().changed.connect(_keep_last_row)
	_layout()


func _keep_last_row() -> void:
	var bar := _scroll.get_v_scroll_bar()
	var at_end := _previous_end > 0 and _scroll.scroll_vertical >= _previous_end - 1
	_previous_end = maxi(0, roundi(bar.max_value - bar.page))
	if at_end:
		_scroll.scroll_vertical = _previous_end


func _layout() -> void:
	var width := _scroll.size.x - _scroll.get_v_scroll_bar().get_combined_minimum_size().x
	_grid.columns = clampi(floori((width + GAP) / (UIKit.TOQUE_MIN + GAP)), 1, 10)


func _style(bg: Color, border: Color, thickness: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.set_border_width_all(thickness)
	box.set_corner_radius_all(14)
	return box


func picks() -> Array:
	return _selected.duplicate()


func _toggle(n: int) -> void:
	if _host.locked:
		return
	if n in _selected:
		_selected.erase(n)
	elif _selected.size() < _multipliers.size():
		_selected.append(n)
	else:
		return
	_changed()


func _adjust(delta: int) -> void:
	if not _host.locked:
		_quantity = clampi(_quantity + delta, 1, _multipliers.size())
		_refresh_controls()


func _quick_pick() -> void:
	if _host.locked:
		return
	# Apenas uma sugestão editável. O sorteio efetivo acontece no motor nativo.
	var pool := range(1, 81)
	pool.shuffle()
	_selected.assign(pool.slice(0, _quantity))
	_changed()


func _clear_picks() -> void:
	if not _host.locked:
		_selected.clear()
		_changed()


func _changed() -> void:
	_selected.sort()
	_drawn.clear()
	_hits = 0
	_host.selection_changed()


func refresh() -> void:
	if _styles.is_empty() or _colors != WalletService.show_colors():
		_palette()
	_refresh_controls()
	for n in range(1, 81):
		_paint(n)
	_update_counts()


func _refresh_controls() -> void:
	# O rodapé é criado pelo cassino depois de setup().
	if _host._submit:
		if not _edit:
			_edit = _host.button("EditPicks", tr("KENO_EDIT"), _changed)
			var actions: HBoxContainer = _host._submit.get_parent()
			actions.add_child(_edit)
			actions.move_child(_edit, 0)
		var result := not _drawn.is_empty()
		_edit.visible = result
		_edit.disabled = _host.locked
		_random.get_parent().visible = not result
		_host._recent.visible = not result and not _host._last.is_empty()
		_host._submit.text = tr("ROULETTE_REPEAT" if result else "CASINO_DRAW")
	_clear.disabled = _host.locked or _selected.is_empty()
	_less.disabled = _host.locked or _quantity == 1
	_more.disabled = _host.locked or _quantity == _multipliers.size()
	_random.disabled = _host.locked
	_random.accessibility_name = "%s · %d" % [tr("KENO_RANDOM"), _quantity]
	_amount.text = str(_quantity)


func _paint(n: int) -> void:
	var cell := _cells[n - 1]
	var chosen := n in _selected
	var state := int(chosen) + 2 * int(n in _drawn)
	cell.disabled = _host.locked or (not chosen and _selected.size() == _multipliers.size())
	if state == _states[n - 1]:
		return
	_states[n - 1] = state
	cell.text = MARKS[state] + str(n)
	cell.accessibility_name = "%d · %s" % [n, tr(STATES[state])]
	cell.tooltip_text = cell.accessibility_name
	for style in ["normal", "disabled", "hover", "pressed", "hover_pressed"]:
		cell.add_theme_stylebox_override(style, _styles[state])


func _update_counts() -> void:
	_counts.text = tr("KENO_COUNTS") % [_selected.size(), _drawn.size(), _hits]
	var labels := PackedStringArray()
	if _drawn.is_empty() and _selected.is_empty():
		for state in range(1, 4):
			labels.append(MARKS[state] + " " + tr(STATES[state]))
	elif _drawn.is_empty():
		labels.append(MARKS[1])
		for n in _selected:
			labels.append(str(n))
	else:
		for n in _drawn:
			labels.append(("✓" if n in _selected else "") + str(n))
	_sequence.text = "  ".join(labels)


func present(receipt: Dictionary, motion: bool) -> void:
	# A troca instantânea pode zerar a barra durante o recálculo do mínimo.
	if _previous_end > 0 and _scroll.scroll_vertical >= _previous_end - 1:
		get_tree().process_frame.connect(_restore_end, CONNECT_ONE_SHOT)
	_selected.assign(receipt.picks)
	_drawn.clear()
	_hits = 0
	refresh()
	if not motion:
		_drawn.assign(receipt.result.drawn)
		_hits = receipt.result.hits
		refresh()
		return
	# O Tween acompanha o ciclo de vida da cena. Ao sair, o recibo já está salvo.
	var reveal := create_tween()
	for n: int in receipt.result.drawn:
		reveal.tween_callback(_reveal.bind(n)).set_delay(0.12)
	await reveal.finished


func _restore_end() -> void:
	_scroll.scroll_vertical = int(_scroll.get_v_scroll_bar().max_value)


func _reveal(n: int) -> void:
	_drawn.append(n)
	if _drawn.size() == 1:
		_refresh_controls()
	if n in _selected:
		_hits += 1
		WalletService.play_effect("chip_drop")
	_paint(n)
	_update_counts()


func rules() -> Array[String]:
	var lines: Array[String] = [tr("KENO_RULES"), tr("KENO_TABLE")]
	for i in _multipliers.size():
		var row: Array = _multipliers[i]
		var payouts := PackedStringArray()
		for hits in row.size():
			if row[hits] > 0:
				payouts.append("%d → %s×" % [hits, UI.keno_factor(row[hits])])
		lines.append("%d  |  %s" % [i + 1, "   ·   ".join(payouts)])
	return lines
