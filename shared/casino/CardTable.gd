extends VBoxContainer

## Duas mãos com posições independentes. A seleção pertence à tela compartilhada,
## inclusive ao desfazer ou repetir. A distribuição pode anteceder o resultado.
const Stage := preload("res://shared/casino/CardStage.gd")
const Chips := preload("res://games/roleta_americana/RouletteTable.gd")
const COLORS := {
	"player": Color("#164f86"), "banker": Color("#8c2438"), "tie": Color("#116344"),
	"dragon": Color("#8f2633"), "tiger": Color("#1b5180"),
}

var _host: Control
var _baccarat: bool
var _stage: Stage
var _positions := {}
var _config: Dictionary
var _undo: Button
var _clear: Button
var _repeat: Button
var _note: Label
var _winner := ""
var _target := ""


func setup(host: Control, config: Dictionary) -> void:
	_host = host
	_config = config
	_baccarat = host.game_id == "baccarat"
	name = "CardTable"
	size_flags_vertical = SIZE_EXPAND_FILL
	mouse_filter = MOUSE_FILTER_PASS
	add_theme_constant_override("separation", 10)
	if _baccarat:
		host._drag.preview_above = true
		host._drag.moved.connect(_drag_moved)
		host._drag.canceled.connect(_set_target.bind(""))
		host._drag.dropped.connect(_set_target.bind("").unbind(2))
	_note = UIKit.paragrafo(tr("BACCARAT_HINT" if _baccarat else "DRAGON_NOTE"), 26, UIKit.TEXTO)
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_note)
	_stage = Stage.new()
	_stage.name = "Hands"
	add_child(_stage)
	_stage.setup(_baccarat)

	var positions := UIKit.hbox(8)
	add_child(positions)
	for id: String in (["player", "tie", "banker"] if _baccarat else ["dragon", "tie", "tiger"]):
		var b: Button = host.button("Bet_" + id, "", host.place.bind(id))
		positions.add_child(UIKit.expandir(b))
		b.custom_minimum_size.y = 120
		b.draw.connect(_draw_bet.bind(b, id))
		_positions[id] = b

	var actions := UIKit.hbox(8)
	add_child(actions)
	_undo = host.button("Undo", tr("BTN_UNDO"), host.undo)
	_clear = host.button("Clear", tr("ROULETTE_CLEAR"), host.clear)
	_repeat = host.button("Repeat", tr("ROULETTE_REPEAT"), host.repeat)
	for b: Button in [_undo, _clear, _repeat]:
		actions.add_child(UIKit.expandir(b))


func begin_selection() -> void:
	if _winner != "":
		_winner = ""
		_note.text = tr("BACCARAT_LAST")


func _drag_moved(_amount: int, point: Vector2) -> void:
	_set_target(bet_at(point))
	if _target != "":
		var preview: Control = _host._drag._preview
		preview.global_position.y = _positions[_target].global_position.y - preview.size.y - 12


func _set_target(id: String) -> void:
	if _target != id:
		_target = id
		refresh()


func bet_at(point: Vector2) -> String:
	for id: String in _positions:
		var button: Button = _positions[id]
		if not button.disabled and button.get_global_rect().has_point(point):
			return id
	return ""


func _odds(id: String) -> String:
	var percent: int = _config.returns_percent[id] - 100
	var value := str(percent / 100)
	if percent % 100:
		var separator := "." if TranslationServer.get_locale().begins_with("en") else ","
		value += separator + "%02d" % (percent % 100)
	return value + ":1"


func _draw_bet(button: Button, id: String) -> void:
	var amount: int = _host.bets.get(id, 0)
	var width := button.size.x
	var text := tr("CARD_" + id.to_upper())
	if id == _winner:
		text = "✓ " + text
	var font := button.get_theme_default_font()
	var px := mini(30, floori(30.0 * (width - 8) / font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 30).x))
	button.draw_string(font, Vector2(0, 36), text, HORIZONTAL_ALIGNMENT_CENTER, width, px, Color.WHITE)
	button.draw_string(font, Vector2(0, 88), _odds(id), HORIZONTAL_ALIGNMENT_CENTER,
		width - (74 if amount else 0), 26, Color("#ffe8af"))
	if amount:
		Chips.draw_chip(button, Vector2(width - 42, 79), 37,
			Chips.CHIP_COLORS.get(amount, Color("#236e70")), str(amount), true)


func _style(color: Color, border: Color, thickness: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = border
	style.set_border_width_all(thickness)
	style.set_corner_radius_all(UIKit.RADIUS_BUTTON)
	return style


func refresh() -> void:
	_undo.disabled = _host.locked or _host.bets.is_empty()
	_clear.disabled = _undo.disabled
	_repeat.disabled = _host.locked or not _host.can_repeat()
	for id: String in _positions:
		var b: Button = _positions[id]
		b.disabled = _host.locked
		var amount: int = _host.bets.get(id, 0)
		var color: Color = COLORS[id] if WalletService.show_colors() else UIKit.COLOR_SURFACE_RAISED
		var frame := UIKit.OURO if _winner == id or amount else color.lightened(0.32)
		var style := _style(color, frame, 4 if id == _winner else 2)
		b.add_theme_stylebox_override("normal", style)
		b.add_theme_stylebox_override("disabled", style)
		b.add_theme_stylebox_override("hover", _style(color.lightened(0.10), frame, 2))
		b.add_theme_stylebox_override("pressed", _style(color.darkened(0.12), frame, 3))
		b.add_theme_stylebox_override("focus", _style(Color.TRANSPARENT, Color.WHITE, 3))
		if _target == id:
			for state in ["normal", "hover", "pressed"]:
				b.add_theme_stylebox_override(state, _style(color.lightened(0.20), Color.WHITE, 5))
		b.accessibility_name = "%s · %s · %s" % [tr("CARD_" + id.to_upper()), _odds(id),
			tr("ROULETTE_CHIP") % WalletService.format_coins(amount)]
		b.tooltip_text = b.accessibility_name
		b.queue_redraw()


func present(receipt: Dictionary, motion: bool) -> void:
	if _baccarat:
		_note.text = tr("BACCARAT_HINT")
	_winner = ""
	refresh()
	var scroll := get_parent() as ScrollContainer
	if scroll:
		scroll.ensure_control_visible(_stage)
	await _stage.present(receipt.result, motion)
	_winner = receipt.result.winner
	refresh()


func render_deal(result: Dictionary, progress: float, travel: float = 1.0) -> void:
	var winner: String = result.winner if progress >= 1.0 and not result.is_empty() else ""
	_stage.render_deal(result, progress, travel)
	if _winner != winner:
		_winner = winner
		refresh()


func rules() -> Array[String]:
	var lines: Array[String] = [tr("CARD_DECK")]
	if _baccarat:
		lines.append(tr("BACCARAT_HAND"))
		lines.append(tr("BACCARAT_DRAW"))
		lines.append("0–2  →  0–9\n3  →  0–7, 9\n4  →  2–7\n5  →  4–7\n6  →  6–7\n7  →  —")
		lines.append(tr("BACCARAT_PAID"))
	else:
		lines.append(tr("DRAGON_HAND"))
	lines.append(tr("BACCARAT_NOTE") if _baccarat else _note.text)
	return lines
