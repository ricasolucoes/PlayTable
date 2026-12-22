extends "res://tests/net/pilot.gd"


func my_turn() -> bool:
	return table.is_player_turn and not _moves().is_empty()


func play() -> void:
	var move: Vector2i = pick(_moves())
	table._on_cell_clicked(move.x, move.y)


func _moves() -> Array:
	return ReversiRules.get_valid_moves(table.grid_data, table._meu())


func describe() -> Variant:
	return {"cells": table.grid_data.cells}
