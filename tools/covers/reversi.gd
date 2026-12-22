extends "res://tools/covers/cover_recipe.gd"

## Uma jogada das pretas virando quatro brancas em cascata.

const POSITION := [
	"........",
	"...W.B..",
	"..WWBB..",
	".WBWBWW.",
	".BWWWW..",
	"..BBWB..",
	"..W.BW..",
	"........",
]
const PLAYED := Vector2i(4, 6)


func compose() -> void:
	await open("res://games/reversi/ReversiGame.tscn")
	game.rival_seat.hide()
	game.state_box.hide()
	for r in 8:
		for c in 8:
			game.grid_data.set_cell(r, c, ".BW".find(POSITION[r][c]))
	game.vs_ai = false
	game._sync_pieces_3d()
	var turned := ReversiRules.get_flipped_pieces(game.grid_data, PLAYED, 1)
	game._on_cell_clicked(PLAYED.x, PLAYED.y)
	await get_tree().create_timer(game._settle_left() + 0.3).timeout
	game.table.hide_moves()
	game.table.clear_last()
	# A cascata congelada: quanto mais longe da jogada, menos o disco virou.
	for cell in turned:
		var way := cell - PLAYED
		var step := maxi(absi(way.x), absi(way.y))
		var axis := Vector3.UP.cross(Vector3(way.y, 0.0, way.x)).normalized()
		game.pieces_3d[cell]._turn_step(1.0 - step * 0.20, axis, Basis(Vector3.RIGHT, PI))
	full_room(0.30)
	shoot_from(Vector3(-1.9, 4.5, 6.6), Vector3(0.15, 0.0, 0.25), 36.0)
