extends "res://tools/covers/cover_recipe.gd"

## Uma mão cheia de sementes no meio da semeadura.


func compose() -> void:
	await open("res://games/mancala/MancalaGame.tscn")
	game.rival_seat.hide()
	game.state_box.hide()
	game.vs_ai = false
	game.pits = [2, 8, 3, 4, 1, 4, 9, 3, 6, 2, 5, 4, 3, 6]
	game.table.set_seeds(game.pits)
	game._on_player_pit_clicked(1)
	# Pelo relógio da mesa: numa máquina carregada o de parede corre à frente.
	while game.table.settle_left() > 1.35:
		await get_tree().process_frame
	game.table.process_mode = Node.PROCESS_MODE_DISABLED
	for i in 14:
		game.table.paint_ring(i, game.Table.RING_IDLE)
		game.table.plaques[i].hide()
		game.table.count_labels[i].hide()
	full_room(0.30)
	shoot_from(Vector3(-1.4, 5.2, 6.4), Vector3(0.0, 0.3, 0.2), 38.0)
