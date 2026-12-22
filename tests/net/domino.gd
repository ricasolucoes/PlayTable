extends "res://tests/net/pilot.gd"


func my_turn() -> bool:
	return not table.game_over and table.em_rede and table.is_player_turn


func play() -> void:
	var options := DominoRules.get_playable_indices(table.player_hand, table.left_end, table.right_end)
	if options.is_empty():
		if table.boneyard.is_empty():
			table._on_btn_pass_pressed()
		else:
			table._on_btn_draw_pressed()
		return
	table._on_player_tile_selected(pick(options))
	if table.btn_play_left.visible and (not table.btn_play_right.visible or rng.randf() < 0.5):
		table._on_btn_play_left_pressed()
	else:
		table._on_btn_play_right_pressed()


func describe() -> Variant:
	return {"hands": table.mesa.hands.map(tiles), "boneyard": tiles(table.mesa.boneyard),
		"chain": tiles(table.mesa.chain), "ends": [table.mesa.left_end, table.mesa.right_end],
		"turn": table.mesa.turn, "passes": table.mesa.passes, "winners": table.mesa.winners,
		"blocked": table.mesa.blocked}


func tiles(list: Array) -> Array:
	return list.map(func(t: Dictionary) -> String: return "%d-%d" % [t["a"], t["b"]])
