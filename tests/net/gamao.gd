extends "res://tests/net/pilot.gd"

## Quase sempre corre com a peça mais atrasada e evita capturar: ao acaso puro
## a partida passa de mil lances. O resto do tempo sorteia, para a barra e a vez
## sem jogada também aparecerem.


func my_turn() -> bool:
	return not table.game_over and table._minha_vez()


func play() -> void:
	if not table.has_rolled_dice:
		table.btn_roll_dice.pressed.emit()
		return
	var move: Dictionary = _choose()
	table._on_position_touched(move["from"])
	table._on_position_touched(move["to"])


func _choose() -> Dictionary:
	var moves: Array[Dictionary] = BackgammonRules.get_all_legal_single_moves(
		table.game_state, table.current_player, table.available_moves)
	if rng.randf() < 0.25:
		return pick(moves)
	var best: Dictionary = moves[0]
	for move in moves:
		if _worth(move) > _worth(best):
			best = move
	return best


func _worth(move: Dictionary) -> int:
	var from: int = move["from"]
	var left := from if from != BackgammonRules.BAR_POS and table.current_player == 1 else 25 - from
	return left - (100 if move["is_hit"] else 0)


func describe() -> Variant:
	return {"state": table.game_state, "player": table.current_player, "dice": table.available_moves,
		"rolled": table.has_rolled_dice, "turns": table.turn_count}
