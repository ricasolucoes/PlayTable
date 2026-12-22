extends "res://tools/covers/cover_recipe.gd"

## Campo aberto no meio da partida: números, bandeiras e uma tecla afundando.

const FIELD := [
	".........",
	".*....*..",
	".........",
	"...*.....",
	"......*..",
	"..*......",
	".......*.",
	".*..*....",
	".........",
]
const CLOSED := [
	Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0),
	Vector2i(0, 7), Vector2i(0, 8), Vector2i(1, 7), Vector2i(1, 8), Vector2i(2, 8), Vector2i(3, 8),
	Vector2i(6, 8), Vector2i(7, 7), Vector2i(7, 8), Vector2i(8, 7), Vector2i(8, 8), Vector2i(5, 8),
	Vector2i(8, 0), Vector2i(8, 1), Vector2i(7, 0), Vector2i(8, 2), Vector2i(6, 0),
]
const SINKING := Vector2i(5, 3)


func compose() -> void:
	await open("res://games/campo_minado/MinesweeperGame.tscn")
	get_tree().paused = false
	var level := DifficultyManager.get_level("campo_minado")
	DifficultyManager.set_level("campo_minado", 3)
	game.restart_game()
	DifficultyManager.set_level("campo_minado", level)
	hide_interface()
	var grid: Grid2D = game.grid_data
	for r in 9:
		for c in 9:
			grid.get_cell(r, c)["is_mine"] = FIELD[r][c] == "*"
	for r in 9:
		for c in 9:
			var cell: Dictionary = grid.get_cell(r, c)
			for n in grid.get_all_neighbors(r, c):
				cell["adjacent_mines"] += int(grid.get_cell(n.x, n.y)["is_mine"])
			cell["is_revealed"] = not cell["is_mine"] and not CLOSED.has(Vector2i(r, c))
			if cell["is_mine"]:
				cell["is_flagged"] = true
				game._update_flag_3d(r, c, true)
	game._sync_revealed_3d()
	await get_tree().create_timer(0.8).timeout
	# A onda da captura pode ficar pela metade: assenta tudo de uma vez.
	game.tray.set_process(false)
	for i in 81:
		if grid.get_cell(i / 9, i % 9)["is_revealed"]:
			game.tray._set_top(i, game.tray.SUNK)
	game.tray._set_top(SINKING.x * 9 + SINKING.y, 0.10)
	full_room(0.30)
	hide_interface()
	shoot_from(Vector3(-1.3, 5.0, 5.7), Vector3(0.0, 0.0, 0.35), 40.0)
