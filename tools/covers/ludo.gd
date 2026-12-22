extends "res://tools/covers/cover_recipe.gd"

## O peão vermelho no ar, saltando para a casa do azul, com o dado no pátio.


func compose() -> void:
	await open("res://games/ludo/LudoGame.tscn")
	game.players_pawns = [[2, 13, 30, 32], [4, 29, -1, -1], [9, 16, 32, -1], [3, 15, -1, -1]]
	game._sync_pawns_positions(true)
	for badge in game._badges:
		badge.hide()
	game.get_node("UI").hide()
	var hero: Node3D = game.pawns_3d[0][0]
	hero.position += Vector3(-0.10, 0.62, -0.30)
	game.dice_3d.set_value_immediate(6)
	game.dice_3d.rotation.y += 0.5
	# No pátio vazio de quem jogou, para o dado caber no recorte do menu.
	game.dice_3d.position = game._yard_center(0) + Vector3.UP * (0.17 + game.DICE_SIZE * 0.5)
	game._follow_dice()
	game._dice_shadow.position.y = 0.185
	full_room(0.30)
	shoot_from(Vector3(-2.6, 4.7, 7.6), Vector3(-0.15, 0.0, 0.35), 36.0)
