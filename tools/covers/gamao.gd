extends "res://tools/covers/cover_recipe.gd"

## Meio de partida: brancas fechando a casa, uma preta na barra e os dados no
## couro, com o salão ao fundo.

const PONTAS := {
	6: 5, 5: 3, 8: 3, 13: 2, 21: 1, 1: -2, 12: -3, 17: -3, 19: -4, 20: -2, 10: 1,
}


func compose() -> void:
	await open("res://games/gamao/BackgammonGame.tscn")
	game.assento.hide()
	var board: Array = game.game_state["board"]
	board.fill(0)
	for pt: int in PONTAS:
		board[pt] = PONTAS[pt]
	game.game_state["bar_black"] = 1
	game._sync_all_checkers_3d()
	game._clear_all_highlights()
	for text in game.find_children("*", "Label3D", true, false):
		text.hide()
	var values := [6, 5]
	var spots := [Vector3(1.15, 0.262, 0.10), Vector3(1.95, 0.262, -0.18)]
	for i in 2:
		var die: Dice3D = game.dice_nodes[i]
		die.mesh_instance.material_override = MaterialFactory3D.get_ivory()
		die.set_value_immediate(values[i])
		die.position = spots[i]
		die.rotate(Vector3.UP, 0.35 - i * 0.8)
		die.show()
	await wait(4)
	full_room(0.30)
	shoot_from(Vector3(1.2, 3.9, 5.4), Vector3(0.12, 0.0, 0.10), 36.0)
