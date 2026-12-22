extends "res://tests/net/pilot.gd"


func my_turn() -> bool:
	return not table.game_over and table.em_rede and table.is_player_turn and not table._landing


func play() -> void:
	# A cor é outro toque: enquanto isso os outros aparelhos seguem esperando.
	if table.waiting_color_pick:
		(pick(table.color_picker_grid.get_children()) as Button).pressed.emit()
		return
	var options := UnoRules.get_playable_cards(table.player_hand.cards, table.active_color, table.discard_pile.peek())
	if options.is_empty():
		table._on_btn_draw_pressed()
	else:
		table._on_player_card_clicked(pick(options))


func describe() -> Variant:
	return {"hands": table.mesa.hands.map(cards), "draw": cards(table.mesa.draw_pile),
		"discard": cards(table.mesa.discard_pile), "color": table.mesa.active_color,
		"turn": table.mesa.turn, "way": table.mesa.direction, "winner": table.mesa.winner}


func cards(pile: CardCollection) -> Array:
	return pile.cards.map(func(c: Card) -> String: return "%s %d %d" % [c.card_type, c.value, c.color_type])
