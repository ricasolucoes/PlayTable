extends "res://tools/covers/cover_recipe.gd"

## A corrente dobrando em S em volta da bucha de seis, e a próxima pedra descendo.

const CHAIN := [[1, 5], [5, 5], [5, 3], [3, 6], [6, 6], [6, 2], [2, 4], [4, 4], [4, 1]]
const OPENER := 4
const COMING := {"a": 6, "b": 1}
## Dobra mais cedo que na mesa: a capa é cortada nas bordas.
const LIMIT := 1.5


func compose() -> void:
	await open("res://games/domino/DominoGame.tscn")
	game._round += 1
	game.get_node("UI").hide()
	game._props.hide()
	game.end_halos.clear()
	for old in game.table_tiles_root.get_children():
		old.free()
	var chain: Array[Dictionary] = []
	for pair in CHAIN:
		chain.append({"a": pair[0], "b": pair[1]})
	var plan: Dictionary = game.Chain.layout(chain, OPENER, LIMIT)
	for i in chain.size():
		var tile: Node3D = game.Piece.build(chain[i], plan["spots"][i]["yaw"])
		tile.position = plan["spots"][i]["pos"]
		tile.rotation.y = plan["spots"][i]["yaw"]
		game.table_tiles_root.add_child(tile)
	var falling: Node3D = game.Piece.build(COMING, PI * 0.5)
	falling.position = plan["ends"][1] + Vector3(-0.26, 0.30, 0.02)
	falling.rotation = Vector3(0.0, PI * 0.5 - 0.16, -0.20)
	add_child(falling)
	full_room(0.26)
	shoot_from(Vector3(-0.35, 3.0, 2.95), Vector3(-0.05, 0.0, 0.0), 34.0)
