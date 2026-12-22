extends "res://tools/covers/cover_recipe.gd"

## Meio de partida: o cavalo branco no centro, a dama e o rei pretos ao fundo.

const POSICAO := {
	"f5": 2, "d5": 3, "g1": 6, "f1": 4, "a2": 1, "b2": 1, "f2": 1, "g2": 1, "h2": 1,
	"g8": -6, "e7": -5, "f8": -4, "c8": -4, "c6": -2, "a7": -1, "b7": -1, "g7": -1, "h6": -1,
}


func compose() -> void:
	await open("res://games/xadrez/ChessGame.tscn")
	game.vs_ai = false
	game.assento.hide()
	game.classic_view = false
	game.estado = ChessRules.empty_state()
	for casa: String in POSICAO:
		game.estado.b[ChessRules.sq(casa)] = POSICAO[casa]
	game._sync_pieces()
	for letra in game.board_3d.find_children("*", "Label3D", true, false):
		letra.hide()
	await wait(4)
	full_room(0.34)
	shoot_from(Vector3(0.85, 1.95, 2.75), Vector3(0.86, 0.50, -0.80), 31.0)
