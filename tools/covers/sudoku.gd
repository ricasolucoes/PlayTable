extends "res://tools/covers/cover_recipe.gd"

## A prancha inclinada sobre o feltro, com o centro da grade em jogo. A semente
## é fixa para a capa sair igual toda vez.

const SCALE := 1.88


func compose() -> void:
	seed(20)
	await open("res://games/sudoku/SudokuGame.tscn")
	var left := 22
	var last: SudokuCell
	for r in [1, 3, 4, 5, 2, 6, 7]:
		for c in 9:
			var cell: SudokuCell = game.cells_2d[r][c]
			if cell.is_fixed or left <= 0 or (r + c) % 3 == 0:
				continue
			game._on_cell_clicked(r, c)
			game._on_numpad_pressed(game.solution_grid[r][c])
			left -= 1
			if r == 4 and (last == null or absi(c - 4) < absi(last.col - 4)):
				last = cell
	game._on_cell_clicked(last.row, last.col)
	await wait(60)
	hide_interface()
	game.plate.hide()
	# As casas são botões e a interface escondida as leva junto.
	for row in game.cells_2d:
		for cell: SudokuCell in row:
			cell.show()
	full_room(0.12)
	var board: Control = game.get_node("BoardContainer")
	var middle: Vector2 = game.paper.position + game.paper.size * 0.5
	board.pivot_offset = middle
	board.scale = Vector2.ONE * SCALE
	board.rotation = deg_to_rad(-9.0)
	board.position = Vector2(get_tree().root.size) * 0.5 - middle
