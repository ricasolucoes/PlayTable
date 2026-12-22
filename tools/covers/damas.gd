extends "res://tools/covers/cover_recipe.gd"

## Meio de partida: a dama de marfim coroada no centro, com o ébano em volta.

const POSICAO := {
	"01": -1, "03": -1, "05": -1, "07": -1, "10": -1, "12": -1, "16": -1, "23": -1, "27": -1,
	"30": -1, "36": -1, "34": 2, "45": -2, "41": 1, "52": 1, "54": 1, "50": 1, "56": 1, "61": 1, "67": 1,
}


func compose() -> void:
	await open("res://games/damas/CheckersGame.tscn")
	game.assento.hide()
	for i in 64:
		game.grid_data.cells[i] = 0
	for casa: String in POSICAO:
		game.grid_data.set_cell(int(casa[0]), int(casa[1]), POSICAO[casa])
	game._sync_pieces_3d()
	await wait(4)
	full_room(0.34)
	shoot_from(Vector3(1.00, 2.40, 3.25), Vector3(0.72, 0.12, -0.30), 31.0)
