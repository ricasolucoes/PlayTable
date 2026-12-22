extends "res://tools/covers/cover_recipe.gd"

## Um salto no ar sobre a esfera que vai sair, com capturas já na canaleta.

const EMPTY := [Vector2i(3, 3), Vector2i(3, 4), Vector2i(4, 4), Vector2i(2, 5), Vector2i(5, 3),
	Vector2i(4, 2), Vector2i(1, 2), Vector2i(3, 1), Vector2i(6, 4), Vector2i(2, 2)]


func compose() -> void:
	seed(7)
	await open("res://games/solitario/PegSolitaireGame.tscn")
	for cell: Vector2i in EMPTY:
		if game.marbles_3d.has(cell):
			game.grid_data.set_cell(cell.x, cell.y, 0)
			game._retire(game.marbles_3d[cell], 0.0)
			game.marbles_3d.erase(cell)
	await get_tree().create_timer(1.6).timeout
	var jumper: Node3D = game.marbles_3d[Vector2i(3, 5)]
	jumper.position = game._get_cell_pos_3d(3, 4) + Vector3(0.05, 0.78, 0.0)
	full_room(0.30)
	shoot_from(Vector3(-1.5, 4.6, 6.6), Vector3(0.05, 0.0, 0.35), 36.0)
