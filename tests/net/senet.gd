extends "res://tests/net/pilot.gd"


func my_turn() -> bool:
	return not table.game_over and table._vez_humana()


func play() -> void:
	if table.can_throw:
		table.btn_cast_sticks.pressed.emit()
		return
	# Quem pode sair sai: ao acaso puro a partida passa de quinhentos lances.
	var leaving: Array = table.valid_moves.filter(func(move: Dictionary) -> bool: return move["to"] == 31)
	table._picker.target_tapped.emit(pick(table.valid_moves if leaving.is_empty() else leaving)["from"])


func describe() -> Variant:
	return {"board": range(1, 31).map(func(square: int) -> int: return table.board[square]),
		"off": [table.player_borne_off, table.ai_borne_off], "side": table._lado(),
		"throw": [table.current_throw, table.has_extra_throw, table.can_throw]}
