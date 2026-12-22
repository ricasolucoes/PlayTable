extends "res://tools/covers/cover_recipe.gd"

## O painel de frente, com o salão atrás e uma ficha vermelha caindo para fechar
## a diagonal.

const Disc := preload("res://games/quatro_em_linha/Disc.gd")
const Layout := preload("res://games/quatro_em_linha/ConnectFourLayout.gd")

const MOVES := [3, 3, 2, 4, 4, 2, 3, 1, 1, 5, 5, 5, 0, 3, 6, 2, 4, 6]


func compose() -> void:
	await open("res://games/quatro_em_linha/ConnectFourGame.tscn")
	for i in MOVES.size():
		var side := 1 + i % 2
		var row := ConnectFourRules.drop_piece(game.board, MOVES[i], side)
		var disc := Disc.new(side)
		disc.position = Layout.cell_center(row, MOVES[i])
		game.pieces_layer.add_child(disc)
	game.marks.set_scores(1, 1)
	game.get_node("StatusCard").hide()
	var screen := Vector2(get_tree().root.size)
	var rack: Control = game.get_node("BoardArea")
	var scale_px := screen.y * 0.93 / (Layout.RACK.size.y + 34.0)
	rack.scale = Vector2.ONE * scale_px
	rack.position = Vector2(screen.x * 0.5 - Layout.RACK.get_center().x * scale_px,
		screen.y * 0.985 - Layout.RACK.end.y * scale_px)
	game._held.player = 1
	game._held.show()
	game._held.modulate.a = 1.0
	game._held.position = game.pieces_layer.position + Vector2(5.5 * Layout.CELL_SIZE, Layout.MOUTH - 4.0)
	game.get_node("Rival").hide()
	full_room(0.34)
