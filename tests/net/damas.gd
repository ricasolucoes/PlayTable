extends "res://tests/net/pilot.gd"


func my_turn() -> bool:
	return not table.game_over and table.is_player_turn


func play() -> void:
	var from: Vector2i = table.continuing_capture_pos
	if from == Vector2i(-1, -1):
		from = pick(CheckersRules.get_all_valid_moves(table.grid_data, table._lado()))["from"]
		table._on_cell_clicked(from.x, from.y)
	var to: Vector2i = pick(table.valid_moves)["to"]
	table._on_cell_clicked(to.x, to.y)


func describe() -> Variant:
	return {"cells": table.grid_data.cells, "side": table._lado_local}
