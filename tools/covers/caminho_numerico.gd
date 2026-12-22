extends "res://tools/covers/cover_recipe.gd"

## O cordão a caminho do 4, com os três primeiros pinos já acesos.

const PATH := [Vector2i(0, 2), Vector2i(0, 1), Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(1, 2),
	Vector2i(2, 2), Vector2i(2, 1), Vector2i(2, 0), Vector2i(3, 0), Vector2i(4, 0), Vector2i(4, 1), Vector2i(3, 1),
	Vector2i(3, 2), Vector2i(4, 2)]


func compose() -> void:
	await open("res://games/caminho_numerico/NumberPathGame.tscn")
	# A janela sem foco pausa a árvore, e o cordão pararia no meio.
	game.process_mode = Node.PROCESS_MODE_ALWAYS
	game.is_timer_running = false
	game.num_board.setup_puzzle(5, 3, {"width": 5, "height": 3, "solution": PATH, "stars": [Vector2i(4, 0)],
		"clues": {PATH[0]: 1, PATH[4]: 2, PATH[7]: 3, PATH[12]: 4, PATH[14]: 5}})
	for i in range(1, 10):
		game.num_board.model.extend_to(PATH[i])
	full_room(0.30)
	shoot_from(Vector3(0, 5.6, 4.7), Vector3(0, 0, -0.22), 35.0)
	await wait(90)
