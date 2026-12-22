extends "res://tools/covers/cover_recipe.gd"

## A frota no tanque sob fogo: um navio em chamas, um tiro na água e um
## cruzador já adernado.

const Shot := preload("res://games/batalha_naval/NavalShot.gd")

## Navio de SHIP_DEFS, primeira casa e direção.
const FLEET := [
	[0, Vector2i(4, 2), false], [1, Vector2i(6, 4), false], [2, Vector2i(2, 1), false],
	[3, Vector2i(2, 6), false], [4, Vector2i(8, 2), false],
]
const SUNK := 2
const HITS := [Vector2i(2, 1), Vector2i(2, 2), Vector2i(2, 3)]
const MISSES := [Vector2i(3, 5), Vector2i(1, 4), Vector2i(7, 1), Vector2i(5, 8)]


func compose() -> void:
	await open("res://games/batalha_naval/BattleshipGame.tscn")
	game._seat.hide()
	game._placa.hide()
	game.setup_bar.hide()
	for item: Array in FLEET:
		var def: Dictionary = BattleshipRules.SHIP_DEFS[item[0]]
		var cells := BattleshipRules.cells_for(item[1].x, item[1].y, int(def.size), item[2])
		var ship := {"name": def.name, "size": def.size, "cells": cells, "hits": 0, "sunk": false}
		game.player_ships.append(ship)
		game._render_player_hull(ship, item[0])
	game._player_hull_nodes[SUNK].impact(true)
	for cell: Vector2i in HITS:
		_shell(cell, true)
	for cell: Vector2i in MISSES:
		_shell(cell, false)
	# A coluna só some no fim do voo mais a queda; sobra a marca física.
	await get_tree().create_timer(3.4).timeout
	game.fleet_board.position = Vector3.ZERO
	game.fleet_board.align_water()
	full_room(0.34)
	shoot_from(Vector3(0.0, 4.1, 4.2), Vector3(0.0, 0.0, -0.08), 30.0)
	# Câmera lenta: com a máquina ocupada um quadro longo pularia o impacto.
	Engine.time_scale = 0.1
	_shell(Vector2i(4, 5), true)
	_shell(Vector2i(6, 2), false)
	await get_tree().create_timer(Shot.FLIGHT + 0.19).timeout
	Engine.time_scale = 0.0


func _shell(cell: Vector2i, hit: bool) -> void:
	var shot := Shot.new()
	game._fleet_marks.add_child(shot)
	shot.fire(game.fleet_board, cell, hit, Vector3(4, 0, -4), func() -> void: pass)
