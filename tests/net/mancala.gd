extends "res://tests/net/pilot.gd"


func my_turn() -> bool:
	return not table.game_over and table.is_player_turn


func play() -> void:
	var first: int = 7 * (net.local_seat - 1)
	var options := range(first, first + 6).filter(func(pit: int) -> bool: return table.pits[pit] > 0)
	table.picker.target_tapped.emit(pick(options))


func describe() -> Variant:
	return {"pits": table.pits, "side": table._lado_local, "last": table._last_move}
