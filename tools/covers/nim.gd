extends "res://tools/covers/cover_recipe.gd"

## A bandeja no meio da partida: três palitos escolhidos na fileira de baixo e
## os já retirados dos dois lados.


func compose() -> void:
	await open("res://games/nim/NimGame.tscn")
	game._geracao += 1
	game.move_history.assign([{"heap": 0, "take": 1, "player": 2}, {"heap": 1, "take": 1, "player": 1},
		{"heap": 0, "take": 1, "player": 2}, {"heap": 1, "take": 1, "player": 1}])
	game.heaps.assign([1, 2, 5])
	game._build_3d_heaps_and_tokens()
	game._update_hud_stats()
	game.selected_heap = 2
	game.selected_take_count = 3
	game._lift_selected_pieces()
	await wait(40)
	hide_interface()
	game.seat.hide()
	full_room(0.27)
	shoot_from(Vector3(0.0, 6.2, 5.9), Vector3(0.0, 0.0, 0.12), 37.0)
