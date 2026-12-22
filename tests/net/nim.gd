extends "res://tests/net/pilot.gd"


func my_turn() -> bool:
	return not table.game_over and table._vez_daqui()


func play() -> void:
	var move: Dictionary = pick(NimRules.get_all_valid_moves(table.heaps))
	table._on_heap_selected(move["heap"])
	table._set_take_count(move["take"])
	table.btn_confirm_move.pressed.emit()


func describe() -> Variant:
	return {"heaps": table.heaps, "turn": table.current_turn, "history": table.move_history,
		"rule": [table.preset_name, table.is_misere]}
