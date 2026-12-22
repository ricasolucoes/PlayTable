extends "res://tools/covers/cover_recipe.gd"

## Meio de partida: o latão ameaça a diagonal e o marfim ainda não respondeu.

const X := 1
const O := 2


func compose() -> void:
	await open("res://games/jogo_da_velha/TicTacToeGame.tscn")
	game.vs_ai = false
	game.seat.hide()
	for move in [[4, X], [0, O], [6, X], [3, O], [8, X]]:
		game._place_move(move[0], move[1])
	await wait(60)
	hide_interface()
	full_room(0.24)
	shoot_from(Vector3(0.0, 4.9, 4.3), Vector3(0.0, 0.0, -0.12), 38.0)
