extends "res://shared/social/CardScreen.gd"


func _available(command: String) -> bool:
	return state.buttons.any(func(entry): return entry.action == command)


func act(action: String) -> bool:
	if action == "hint" and _available("finish"):
		if _available("clear"):
			super.act("clear")
		_controls.get_node("Status").text = local_text(
			"3 + 3 + 4 cartas. Bata sem descartar!",
			"3 + 3 + 4 cards. Go out without discarding!",
			"3 + 3 + 4 cartas. ¡Cierra sin descartar!")
		return true
	return super.act(action)


func _text(value: String) -> String:
	var translated := super._text(value)
	if value == state.score:
		return translated + local_text(" • Meta 3", " • Goal 3", " • Meta 3")
	if value == state.status and state.rows.size() > 1:
		var count := 0
		for group in state.rows.slice(1):
			count += group.cards.size()
		var title := local_text("Fim da partida", "Game over", "Fin de partida") if state.over else local_text("Fim da mão", "Hand over", "Fin de mano")
		return "%s · +%d\n%s" % [title, 2 if count == 10 else 1, translated]
	return translated


func _table(parent: Container, width: float, moving: bool) -> void:
	if state.rows.size() == 1:
		super._table(parent, width, moving)
		if not _wide and size.y < 1080:
			_table_scroll.custom_minimum_size.y = 154
		return
	var frame := UIKit.cartao(false)
	frame.name = "Table"
	frame.size_flags_vertical = SIZE_EXPAND_FILL
	parent.add_child(frame)
	_table_scroll = UIKit.rolagem()
	frame.add_child(_table_scroll)
	var stack := UIKit.vbox(10)
	stack.size_flags_horizontal = SIZE_EXPAND_FILL
	stack.size_flags_vertical = SIZE_EXPAND_FILL
	stack.alignment = BoxContainer.ALIGNMENT_CENTER
	_table_scroll.add_child(stack)
	_meld_targets.clear()
	for group in state.rows.slice(1):
		_lineup(stack, group.cards, width - 50, 70 if size.y < 1080 else 104, false, false)
	if not state.message.is_empty():
		stack.add_child(label(_text(state.message), 24))


func _lineup(parent: VBoxContainer, cards: Array, width: float, limit: float, hand: bool, moving: bool) -> void:
	if not _wide and size.y < 1080:
		limit = minf(limit, 76)
	super._lineup(parent, cards, width, limit, hand, moving)


func _hand(width: float, moving: bool) -> void:
	if not state.over and not _available("next"):
		super._hand(width, moving)


func _actions(width: float) -> void:
	if not _available("finish"):
		super._actions(width)
		return
	var actions := UIKit.vbox(GAP)
	actions.name = "Actions"
	_controls.add_child(actions)
	var top := UIKit.hbox(GAP)
	var bottom := UIKit.hbox(GAP)
	actions.add_child(top)
	actions.add_child(bottom)
	for entry in state.buttons:
		var command: String = entry.action
		var caption := _text(entry.label)
		if command == "finish":
			caption += " · +2"
		elif command == "clear":
			caption = local_text("Limpar", "Clear", "Quitar")
		var b := button(caption, act.bind(command), command == "finish")
		b.name = "Action_" + command
		b.set_meta("action", command)
		if width < 600:
			b.add_theme_font_size_override("font_size", 22)
		var row := top if command in ["finish", "hint"] else bottom
		row.add_child(UIKit.expandir(b))
