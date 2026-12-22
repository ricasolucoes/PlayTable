extends "res://tools/covers/cover_recipe.gd"

## Meio de partida, com as varetas na mesa e as casas sagradas à vista.

const POSITION := {6: 2, 9: 1, 12: 1, 14: 2, 17: 2, 19: 1, 23: 1, 25: 2, 28: 1, 29: 2}


func compose() -> void:
	await open("res://games/senet/SenetGame.tscn")
	game.rival_seat.hide()
	game.state_box.hide()
	for square in range(1, 31):
		game.board[square] = POSITION.get(square, 0)
	game._sync_pieces_3d()
	game.board_3d.throw_sticks(11, 3)
	while game.board_3d.settle_left() > 0.0:
		await get_tree().process_frame
	game.board_3d.clear_throw()
	game.board_3d.light({})
	full_room(0.30)
	shoot_from(Vector3(2.0, 5.8, 6.0), Vector3(0.4, 0.2, -0.9), 40.0)
