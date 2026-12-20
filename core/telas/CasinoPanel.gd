extends CanvasLayer

## Painel compartilhado. Apenas a página visível possui nós de histórico.
const UI := preload("res://core/telas/CasinoUI.gd")
const Odds := preload("res://shared/casino/CasinoOdds.gd")
const PAGE := 20
const TITLES := {"transactions": "WALLET_LEDGER", "rounds": "WALLET_ROUNDS",
	"settings": "CASINO_SETTINGS_LABEL", "bets": "ROULETTE_BETS", "rules": "ROULETTE_RULES",
	"tables": "ROULETTE_ROOMS"}
const TYPES := Odds.ROULETTE_TYPES
var _body: VBoxContainer
var _margin: MarginContainer
var _scroll: ScrollContainer
var _title: Label
var _close: Button
var _help_tabs: HBoxContainer
var _previous: Control
var _offset := 0
var _mode: String
var _focusables: Array[Control] = []


func open(mode: String) -> void:
	layer = 120
	_previous = get_viewport().gui_get_focus_owner()
	for c: Control in get_parent().find_children("*", "Control", true, false):
		if c.focus_mode == Control.FOCUS_ALL:
			_focusables.append(c)
			c.focus_mode = Control.FOCUS_NONE
	var shade := ColorRect.new()
	shade.color = Color(0.008, 0.024, 0.039, 0.86)
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_margin = MarginContainer.new()
	shade.add_child(_margin)
	_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	get_viewport().size_changed.connect(_resize)
	_resize()
	var card := UIKit.cartao()
	_margin.add_child(card)
	var col := UIKit.vbox(16)
	card.add_child(col)
	var header := UIKit.hbox()
	col.add_child(header)
	_title = UIKit.paragrafo("", UIKit.FONTE_SECAO, UIKit.OURO)
	header.add_child(_title)
	_close = _button("ClosePanel", tr("FILTER_CLOSE"), dismiss)
	_close.custom_minimum_size.x = 142
	header.add_child(_close)
	_help_tabs = UIKit.hbox()
	col.add_child(_help_tabs)
	_scroll = UIKit.rolagem()
	_scroll.follow_focus = true
	col.add_child(_scroll)
	_body = UIKit.vbox(16)
	_scroll.add_child(UIKit.expandir(_body))
	if WalletService.network:
		WalletService.network.page_loaded.connect(_page_arrived)
		WalletService.network.room_changed.connect(_refresh_tables)
	_show(mode)
	_close.grab_focus()


func _resize() -> void:
	var screen := get_viewport()
	var safe := JogosSafeArea.insets(screen)
	var edge := maxi(16, int((screen.get_visible_rect().size.x - 820) / 2.0))
	_margin.add_theme_constant_override("margin_left", edge + ceili(safe.x))
	_margin.add_theme_constant_override("margin_right", edge + ceili(safe.z))
	_margin.add_theme_constant_override("margin_top", 32 + ceili(safe.y))
	_margin.add_theme_constant_override("margin_bottom", 32 + ceili(safe.w))


func dismiss() -> void:
	if is_queued_for_deletion():
		return
	for c in _focusables:
		if is_instance_valid(c):
			c.focus_mode = Control.FOCUS_ALL
	if is_instance_valid(_previous) and _previous.is_visible_in_tree():
		_previous.grab_focus()
	queue_free()


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		dismiss()


func _button(id: String, text: String, action: Callable) -> Button:
	var button := UIKit.chip(text)
	button.name = id
	UI.connect_action(button, action)
	return button


func _show(mode: String, offset: int = 0) -> void:
	_mode = mode
	_offset = offset
	for item in _body.get_children():
		_body.remove_child(item)
		item.queue_free()
	_title.text = tr(TITLES[mode])
	_help_tabs.visible = mode == "rules"
	_scroll.scroll_vertical = 0
	match mode:
		"transactions", "rounds": _history()
		"settings": _settings()
		"rules": _help()
		"bets": _bets()
		"tables": _tables()


func _help() -> void:
	var game := get_parent()
	var id := GameCatalog.id_from_scene_path(game.scene_file_path)
	_title.text = GameCatalog.bar_title(id)
	var chances := UIKit.vbox(16)
	var rules := UIKit.vbox(16)
	_body.add_child(chances)
	_body.add_child(rules)
	rules.hide()
	var tabs := ButtonGroup.new()
	for page in [chances, rules]:
		var first: bool = page == chances
		var tab := UIKit.chip(tr("CASINO_ODDS_TITLE" if first else "CASINO_HOW_TO"))
		tab.name = "Chances" if first else "HowTo"
		tab.toggle_mode = true
		tab.button_group = tabs
		tab.button_pressed = first
		tab.add_theme_color_override("font_pressed_color", UIKit.OURO)
		_help_tabs.add_child(UIKit.expandir(tab))
		UI.connect_action(tab, func() -> void:
			tab.button_pressed = true
			chances.visible = first
			rules.visible = not first
			_scroll.scroll_vertical = 0)

	# A mesa continua rodando por trás da ajuda. Os exemplos refletem a
	# seleção no instante em que o painel foi aberto.
	var bets: Dictionary = game.bets.duplicate()
	var stake: int = bets.values().front() if bets.size() == 1 else 1
	chances.add_child(UIKit.paragrafo(Odds.intro(stake)))
	var sections := Odds.sections(id, stake, bets)
	var preferred := ""
	if id == "keno":
		preferred = str(game.board.picks().size())
	elif bets.size() == 1:
		preferred = bets.keys().front()
		if id == "roleta_americana":
			preferred = str(WalletService.bet_options()[preferred])
	for i in sections.size():
		if sections[i].id == preferred:
			sections.push_front(sections.pop_at(i))
			break
	for i in sections.size():
		_odds_section(chances, sections[i], i, id == "keno")
	chances.add_child(UIKit.paragrafo(tr("CASINO_PAST")))

	var config := WalletService.game_config(id)
	if game.has_method("rules"):
		for paragraph: String in game.rules():
			rules.add_child(UIKit.paragrafo(paragraph, 27, UIKit.TEXTO))
	else:
		for key in ["WALLET_RULES_MORE", "WALLET_RULES", "ROULETTE_KEYS"]:
			rules.add_child(UIKit.paragrafo(tr(key), 27, UIKit.TEXTO))
	rules.add_child(UIKit.paragrafo(tr("CASINO_VERSIONS") % [config.rules_version, config.paytable_version]))


func _odds_section(parent: VBoxContainer, section: Dictionary, index: int, collapsible: bool) -> void:
	var card := UIKit.cartao(false)
	card.name = "Odds%d" % index
	parent.add_child(card)
	var column := UIKit.vbox(10)
	card.add_child(column)
	var details := UIKit.vbox(8)
	if collapsible:
		var toggle := UIKit.chip("")
		toggle.name = "Expand%d" % index
		var update := func(expanded: bool) -> void:
			details.visible = expanded
			toggle.text = ("−  " if expanded else "+  ") + section.title
		update.call(index == 0)
		UI.connect_action(toggle, func() -> void: update.call(not details.visible))
		column.add_child(toggle)
	else:
		column.add_child(UIKit.paragrafo(section.title, 30, UIKit.OURO))
	var summary := UIKit.hbox(8)
	summary.name = "Summary"
	column.add_child(summary)
	var keys := ["CASINO_ODDS_WIN", "CASINO_ODDS_LOSS", "CASINO_ODDS_EVEN"]
	for i in keys.size():
		var metric := UIKit.vbox(0)
		summary.add_child(UIKit.expandir(metric))
		var label := UIKit.paragrafo(tr(keys[i]), 25)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		metric.add_child(label)
		var value := UIKit.paragrafo(section.metrics[i], 31, UIKit.TEXTO)
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		metric.add_child(value)
	var average := UIKit.paragrafo(section.average, 26, UIKit.TEXTO)
	average.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(average)
	column.add_child(HSeparator.new())
	details.name = "Details"
	column.add_child(details)
	for line: String in section.details:
		details.add_child(UIKit.paragrafo(line, 26))


var _choices := []
var _can_move := false


func _refresh_tables() -> void:
	if _mode == "tables" and (_choices != WalletService.network.room.get("tables", []) or _can_move != _can_switch()):
		_show("tables")


func _can_switch() -> bool:
	var net := WalletService.network
	return not net.pending and (net.room.bets.is_empty() or not net.room.pocket.is_empty() \
		or net.room.get("deal") != null)


func _tables() -> void:
	var dragon := GameCatalog.id_from_scene_path(get_parent().scene_file_path) == "dragon_tiger"
	if dragon:
		_title.text = tr("DRAGON_TABLES")
	var net := WalletService.network
	if net == null:
		_body.add_child(UIKit.paragrafo(tr("WALLET_LOCAL")))
		_body.add_child(UIKit.paragrafo(tr("DRAGON_TABLE_RULE" if dragon else "WALLET_RULES_MORE")))
		return
	_body.add_child(UIKit.paragrafo(tr("ROULETTE_CAPACITY")))
	_choices = net.room.get("tables", [])
	_can_move = _can_switch()
	for row in _choices:
		var label := tr("ROULETTE_ROOM") % row
		var current: bool = row[0] == net.room.id
		var button := _button("Room%d" % row[0], ("✓ " if current else "") + label, _join.bind(row[0]))
		button.disabled = current or row[1] >= 6 or not _can_move
		_body.add_child(button)


func _join(id: int) -> void:
	dismiss()
	get_parent()._lost()
	WalletService.network.join(id, GameCatalog.id_from_scene_path(get_parent().scene_file_path))


func _page_arrived(offset: int) -> void:
	if _mode in ["transactions", "rounds"] and offset == _offset:
		_show(_mode, offset)


func _bets() -> void:
	var options := WalletService.bet_options()
	var filters := GridContainer.new()
	filters.columns = 2
	_body.add_child(filters)
	for k in TYPES:
		var b := _button("Type%d" % k, tr("ROULETTE_" + TYPES[k]), _list_bets.bind(options, k))
		filters.add_child(UIKit.expandir(b))
	_body.add_child(UIKit.paragrafo(tr("ROULETTE_KEYS")))


func _list_bets(options: Dictionary, multiplier: int) -> void:
	for item in _body.get_children():
		_body.remove_child(item)
		item.queue_free()
	_body.add_child(_button("ChooseType", tr("BTN_BACK") + " · " + tr("ROULETTE_BETS"), _show.bind("bets")))
	_body.add_child(UIKit.linha_valor(tr("ROULETTE_" + TYPES[multiplier]), tr("ROULETTE_ODDS") % (multiplier - 1)))
	_scroll.scroll_vertical = 0
	var grid := GridContainer.new()
	grid.columns = 3 if multiplier == 36 else 2 if multiplier in [2, 9, 12, 18] else 1
	_body.add_child(grid)
	var ids := options.keys()
	ids.sort_custom(func(a: String, b: String) -> bool: return a.naturalnocasecmp_to(b) < 0)
	for id: String in ids:
		if options[id] != multiplier:
			continue
		var label: String = get_parent().table.description(id)
		var b := _button("Position" + id, label, _select.bind(id))
		b.accessibility_name = "%s · %d:1" % [label, multiplier - 1]
		grid.add_child(UIKit.expandir(b))
	grid.get_child(0).grab_focus.call_deferred()


func _select(id: String) -> void:
	dismiss()
	get_parent().place(id)


func _settings() -> void:
	var slider := HSlider.new()
	slider.name = "Volume"
	slider.accessibility_name = tr("WALLET_VOLUME")
	slider.custom_minimum_size.y = UIKit.TOQUE_MIN
	slider.value = WalletService.preference("volume")
	var label := UIKit.rotulo("%s · %d%%" % [tr("WALLET_VOLUME"), slider.value])
	_body.add_child(label)
	_body.add_child(slider)
	slider.value_changed.connect(func(value: float) -> void:
		WalletService.set_preference("volume", int(value))
		label.text = "%s · %d%%" % [tr("WALLET_VOLUME"), value])
	for key: String in ["sound", "animations", "reduced_motion", "colors", "vibration"]:
		if key == "vibration" and not OS.has_feature("mobile"):
			continue
		var toggle := CheckButton.new()
		toggle.name = key
		toggle.text = tr("WALLET_" + key.to_upper())
		toggle.add_theme_font_size_override("font_size", 27)
		toggle.custom_minimum_size.y = UIKit.TOQUE_MIN
		toggle.button_pressed = WalletService.preference(key)
		toggle.toggled.connect(func(on: bool) -> void: WalletService.set_preference(key, on))
		_body.add_child(UIKit.rolavel(toggle))
	_body.add_child(_button("BtnAviso", tr("WALLET_NOTICE"), _review))
	if get_parent().has_method("rules") or get_parent().has_method("place"):
		_body.add_child(_button("BtnRules", tr("CASINO_RULES"), _show.bind("rules")))
	_body.add_child(UIKit.paragrafo(_wallet_description()))


func _wallet_description() -> String:
	if not WalletService.network:
		return tr("WALLET_LOCAL")
	var id := GameCatalog.id_from_scene_path(get_parent().scene_file_path)
	return tr("WALLET_SHARED" if id in ["roleta_americana", "dragon_tiger"] else "CASINO_SERVER")


func _review() -> void:
	if get_parent().has_method("show_notice"):
		dismiss()
		get_parent().show_notice()
	else:
		_title.text = tr("CASINO_NOTICE_TITLE")
		for child in _body.get_children():
			child.queue_free()
		for key in ["CASINO_NOTICE_COINS", "CASINO_NOTICE_SIMULATION"]:
			_body.add_child(UIKit.paragrafo(tr(key), 27, UIKit.TEXTO))
		_close.grab_focus()


func refresh_roulette_history() -> void:
	refresh_history()


func refresh_history() -> void:
	if _mode in ["rounds", "transactions"]:
		_show(_mode, _offset)


func _history() -> void:
	var game := get_parent()
	if (game.has_method("roulette_result_pending") and game.roulette_result_pending()) \
			or (game.has_method("result_pending") and game.result_pending()):
		_body.add_child(UIKit.paragrafo(tr("ROULETTE_CLOSED")))
		return
	if WalletService.network and not WalletService.network.pages.has(_offset):
		WalletService.network.fetch(_offset)
		_body.add_child(UIKit.paragrafo(tr("ROULETTE_SYNC")))
		return
	var rounds := _mode == "rounds"
	var stats := WalletService.statistics()
	var fraction: int = stats.get("fraction", 0)
	var entries := WalletService.history(_offset) if rounds else WalletService.transactions(_offset)
	var total: int = stats.rounds if rounds else stats.entries
	if rounds:
		_body.add_child(UIKit.paragrafo(tr("CASINO_PAST")))
		_body.add_child(UIKit.linha_valor(tr("WALLET_ROUNDS_COUNT"), WalletService.format_coins(stats.rounds)))
		_body.add_child(UIKit.linha_valor(tr("WALLET_STAKED"), WalletService.format_coins(stats.spent)))
		_body.add_child(UIKit.linha_valor(tr("WALLET_PAID"), WalletService.format_cents(stats.paid * 100 + fraction)))
		_body.add_child(UIKit.linha_valor(tr("WALLET_NET"), WalletService.format_cents((stats.paid - stats.spent) * 100 + fraction)))
	else:
		_body.add_child(UIKit.linha_valor(tr("CASINO_COINS"), WalletService.format_balance()))
		if fraction:
			_body.add_child(UIKit.paragrafo(tr("CASINO_FRACTION") % [
				WalletService.format_coins(stats.balance), WalletService.format_cents(fraction),
				WalletService.format_cents(100 - fraction)]))
		_body.add_child(UIKit.paragrafo(_wallet_description()))
	if entries.is_empty():
		_body.add_child(UIKit.paragrafo(tr("WALLET_NO_ROUNDS" if rounds else "WALLET_NO_ENTRIES")))
	for entry in entries:
		var delta: int
		var caption: String
		var detail: String
		if rounds:
			var payout := UI.payout_cents(entry)
			delta = payout - entry.stake * 100
			caption = "%s · %s" % [GameCatalog.bar_title(entry.game), UI.summary(entry)]
			detail = tr("WALLET_RESULT") % [WalletService.format_coins(entry.stake),
				WalletService.format_cents(payout), WalletService.format_cents(entry.balance * 100 + entry.get("fraction_after", 0))]
			var selection := UI.selection(entry)
			if not selection.is_empty():
				detail += "\n" + selection
			detail += "\n" + tr("CASINO_VERSIONS") % [entry.rules_version, entry.paytable_version]
		else:
			caption = _source(entry)
			var before: int = entry.before * 100 + entry.get("fraction_before", 0)
			var after: int = entry.after * 100 + entry.get("fraction_after", 0)
			delta = after - before
			detail = tr("WALLET_BALANCE_CHANGE") % [WalletService.format_cents(before), WalletService.format_cents(after)]
		var card := UIKit.cartao(false)
		var column := UIKit.vbox(6)
		_body.add_child(card)
		card.add_child(column)
		var line := UIKit.hbox()
		line.add_child(UIKit.paragrafo(caption, 27, UIKit.TEXTO))
		line.add_child(UIKit.rotulo(("+" if delta > 0 else "") + WalletService.format_cents(delta),
			27, UIKit.VERDE if delta > 0 else UIKit.OURO))
		column.add_child(line)
		column.add_child(UIKit.paragrafo(detail))
		var local_time: int = entry.timestamp + int(Time.get_time_zone_from_system().bias) * 60
		column.add_child(UIKit.rotulo("#%d  ·  %s" % [entry.id,
			Time.get_datetime_string_from_unix_time(local_time, true)], 26, UIKit.TEXTO_FRACO))
	if total > PAGE:
		var navigation := UIKit.hbox()
		_body.add_child(navigation)
		if _offset > 0:
			navigation.add_child(UIKit.expandir(_button("Newer", tr("WALLET_PREV"), _show.bind(_mode, _offset - PAGE))))
		if _offset + PAGE < total:
			navigation.add_child(UIKit.expandir(_button("Older", tr("WALLET_NEXT"), _show.bind(_mode, _offset + PAGE))))


func _source(tx: Dictionary) -> String:
	var id: String = tx.source
	match tx.kind:
		"game_reward": return GameCatalog.bar_title(id)
		"achievement_reward": return tr(id + "_NAME")
		"objective_reward": return tr("QUEST_" + id.get_slice(":", 2).to_upper())
		"casino_debit", "casino_payout":
			var label := tr("WALLET_DEBIT" if tx.kind == "casino_debit" else "WALLET_PAYOUT")
			return "%s · %s" % [GameCatalog.bar_title(id.get_slice(":", 0)), label % int(id.get_slice(":", 1))]
	return tr("CASINO_COINS")
