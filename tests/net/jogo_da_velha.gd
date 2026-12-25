extends "res://tests/net/pilot.gd"


func my_turn() -> bool:
	return table._lado_da_vez() == net.local_side()


func play() -> void:
	table._on_cell_pressed(pick(range(9).filter(func(i: int) -> bool: return table.board.cells[i] == 0)))


func describe() -> Variant:
	return {"cells": table.board.cells, "x": table.score_x, "o": table.score_o}
