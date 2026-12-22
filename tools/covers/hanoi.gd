extends "res://tools/covers/cover_recipe.gd"

## Meio da partida: a torre no pino do meio e o disco menor cruzando em arco para o pino da direita.


func compose() -> void:
	await open("res://games/hanoi/HanoiGame.tscn")
	# Direto no estado, sem passar pela escada: a receita não muda o nível salvo.
	game.disk_count = 6
	var middle: Array[Array] = [[2], [6, 5, 4, 3], [1]]
	game.pegs = middle
	# Proporção própria: na faixa larga do menu a torre precisa ler como torre.
	var kit: RefCounted = game._craft
	kit.spacing = 2.75
	kit.disk_radius = 1.28
	kit.peg_height = 3.0
	for root: Node3D in [game.board_root, game.pegs_root, game.halos_root]:
		for child in root.get_children():
			child.queue_free()
	kit.build_base(game.board_root)
	for i in 3:
		kit.build_peg(game.pegs_root, (i - 1) * kit.spacing)
	game._build_3d_disks()
	var disk: Node3D = game.disk_nodes[1]
	disk.position = Vector3(1.55, 3.55, 0)
	disk.rotation_degrees.z = -10.0
	full_room(0.34)
	shoot_from(Vector3(-1.3, 4.6, 11.4), Vector3(0.0, 1.75, 0), 26.0)
	await wait(6)
