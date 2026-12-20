extends "res://shared/social/CardScreen.gd"

var _highlighted: Control
var _history: Button
var _moves: Array[String] = []
var _show_moves := false


func _start() -> void:
	var header := _safe.get_child(0).get_child(0)
	_history = button(local_text("Histórico", "History", "Historial"), _open_moves)
	_history.name = "History"
	_history.add_theme_font_size_override("font_size", 23)
	_history.size_flags_horizontal = SIZE_EXPAND_FILL
	header.add_child(_history)
	header.move_child(_history, 2)
	_drag.preview_above = true
	_drag.moved.connect(_highlight)
	_drag.canceled.connect(_clear_highlight)
	_drag.dropped.connect(func(_id, _point): _clear_highlight())
	super._start()


func _open_moves() -> void:
	_show_moves = true
	_toggle_help()
	_show_moves = false


func rules() -> String:
	if _show_moves:
		return "\n\n".join(_moves)
	return super.rules()


func play(action: String) -> bool:
	var prior: Array = state.rows
	if not super.play(action):
		return false
	if action in ["draw", "take"]:
		_moves.clear()
	# The engine publishes all three CPU turns together. Only the partnership
	# is identifiable for rival melds, so never guess which rival played.
	var previous := {}
	for row: Dictionary in prior.slice(1):
		previous[row.title.get_slice(" •", 0)] = row.cards
	for row: Dictionary in state.rows.slice(1):
		var key: String = row.title.get_slice(" •", 0)
		if previous.get(key, []) == row.cards:
			continue
		var actor := local_text("Você", "You", "Tú")
		if action == "discard":
			actor = "Caio" if key.begins_with("Nós") else "Bia / Dani"
		_moves.append(actor + " → " + _text(row.title))
	return true


func _refresh(action: String) -> void:
	if not is_inside_tree() or not is_instance_valid(_history):
		return
	if action in ["deal", "restart"]:
		_moves.clear()
	super._refresh(action)
	# Em seleção, dois toques no mesmo ponto devem marcar e desmarcar.
	_drag.tap_group = null if _controls.find_child("Action_hint", true, false) else self
	_table_scroll.custom_minimum_size.y = 110
	if size.y <= 1000:
		body.add_theme_constant_override("separation", 4)
		if _wide:
			var status := _controls.get_node("Status")
			var overview := _table_scroll.get_parent().get_parent()
			status.reparent(overview, false)
			overview.move_child(status, 1)
		var actions := _controls.get_node_or_null("Actions") as VBoxContainer
		if actions and actions.custom_minimum_size.y > 0:
			actions.custom_minimum_size.y = 2 * UIKit.TOQUE_MIN + GAP
	else:
		body.add_theme_constant_override("separation", 14)
	if state.message.is_empty():
		_history.hide()
		return
	# Move the turn log out of the scrolling board.
	var labels := _table_scroll.find_children("*", "Label", true, false)
	(labels.back() as Label).hide()
	var last := ""
	for sentence in state.message.split(". ", false):
		last = _text(sentence.trim_suffix(".") + ".")
		if last not in _moves:
			_moves.append(last)
	_history.text = last + "  ›"
	_history.accessibility_name = local_text("Histórico", "History", "Historial") + " · " + last
	_history.show()


func button(text: String, action: Callable, main: bool = false) -> Button:
	var control := super.button(text, action, main)
	if size.y <= 1000:
		control.custom_minimum_size.y = UIKit.TOQUE_MIN
		control.add_theme_font_size_override("font_size", 22)
	return control


func label(text: String, font_size: int = 32) -> Label:
	return super.label(text, mini(font_size, 20) if size.y <= 1000 else font_size)


func _lineup(parent: VBoxContainer, cards: Array, width: float, limit: float, hand: bool, moving: bool) -> void:
	if hand and size.y <= 1000:
		limit = 88
	super._lineup(parent, cards, width, limit, hand, moving)


func _clear_highlight() -> void:
	if is_instance_valid(_highlighted):
		_highlighted.modulate = Color.WHITE
	_highlighted = null


func _highlight(id: String, point: Vector2) -> void:
	_clear_highlight()
	if not _table_scroll.get_global_rect().has_point(point):
		return
	for card: Dictionary in state.hand:
		if card.get("action", "") != id or not card.get("selected", false):
			continue
		for target: Control in _meld_targets:
			if target.get_global_rect().has_point(point):
				for command: Dictionary in state.buttons:
					if command.action == _meld_targets[target]:
						_highlighted = target
						target.modulate = Color("ffe58d")
						return
