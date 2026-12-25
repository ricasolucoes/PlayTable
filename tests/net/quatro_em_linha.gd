extends "res://tests/net/pilot.gd"


func my_turn() -> bool:
	return not table.is_animating and table._lado_da_vez() == net.local_side()


func play() -> void:
	table._on_col_pressed(pick(ConnectFourRules.get_valid_cols(table.board)))


func describe() -> Variant:
	return {"cells": table.board.cells}
