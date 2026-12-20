extends "res://shared/social/CardScreen.gd"


func button(text: String, action: Callable, main: bool = false) -> Button:
	var result := super.button(text, action, main)
	if _wide and size.y <= 800 and text.length() > 1:
		result.add_theme_font_size_override("font_size", 23)
		result.clip_text = true
		result.custom_minimum_size.x = 200
	return result


func _lineup(parent: VBoxContainer, cards: Array, width: float, limit: float, hand: bool, moving: bool) -> void:
	if not _wide and size.y < 1180 and not state.over:
		limit = minf(limit, clampf((size.y - 715) / 2.8, 88, 124) if hand else 88)
	super._lineup(parent, cards, width, limit, hand, moving)


func _hand(width: float, moving: bool) -> void:
	if not state.over:
		super._hand(width, moving)


func _table(parent: Container, width: float, moving: bool) -> void:
	if not state.over or state.rows.size() <= 1:
		super._table(parent, width, moving)
		if not _wide and size.y < 1180:
			_table_scroll.custom_minimum_size.y = 160
		return
	_meld_targets.clear()
	var frame := UIKit.cartao(false)
	frame.name = "Table"
	frame.size_flags_vertical = SIZE_EXPAND_FILL
	parent.add_child(frame)
	_table_scroll = UIKit.rolagem()
	frame.add_child(_table_scroll)
	var groups := UIKit.vbox(12)
	groups.size_flags_horizontal = SIZE_EXPAND_FILL
	groups.size_flags_vertical = SIZE_EXPAND_FILL
	groups.alignment = BoxContainer.ALIGNMENT_CENTER
	_table_scroll.add_child(groups)
	var pile: Array = state.rows[0].cards
	if not pile.is_empty():
		var caption := local_text("Último descarte", "Last discard", "Último descarte")
		groups.add_child(label("%s  ·  %s" % [caption, pile.back().face], 27))
	var limit := clampf((size.y - 475.0) / 4.2, 72.0, 146.0)
	for group: Dictionary in state.rows.slice(1):
		var cards: Array = group.cards.duplicate()
		# O motor ordena o ás primeiro também na sequência alta.
		if cards[0].face.begins_with("A") and cards[1].face.begins_with("Q"):
			cards.append(cards.pop_front())
		_lineup(groups, cards, width - 50, limit, false, false)
	if not state.message.is_empty():
		groups.add_child(label(_text(state.message), 27))
