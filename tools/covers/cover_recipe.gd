extends Node

## Base das receitas de capa. A receita sobrescreve `compose()`: monta a cena,
## leva a partida a um momento bonito e aponta a câmera. O assunto fica no meio,
## porque o cartão do menu corta em cima e embaixo.

var game: Node


func compose() -> void:
	pass


## Abre o jogo e esconde tudo que é interface.
func open(path: String) -> Node:
	game = (load(path) as PackedScene).instantiate()
	add_child(game)
	for i in 12:
		await get_tree().process_frame
	hide_interface()
	return game


func hide_interface() -> void:
	for node in game.find_children("*", "Control", true, false):
		if node is GameTopBar or node is GameShell or node is Button or node is Label:
			node.hide()
	for panel in game.find_children("*", "RulesPanel", true, false):
		panel.close()


## Câmera livre sobre a mesa 3D. `at` é o ponto olhado, em unidades do mundo.
func shoot_from(position: Vector3, at: Vector3, fov := 32.0) -> void:
	var camera := Camera3D.new()
	camera.fov = fov
	add_child(camera)
	camera.look_at_from_position(position, at)
	camera.make_current()


## O salão pintado ocupa a tela inteira, sem as faixas de barra e botões.
func full_room(share := 0.30) -> void:
	var room: TableRoom = game.get("room")
	if room:
		room.room_share = share
		room.arrange(Rect2(Vector2.ZERO, Vector2(get_tree().root.size)))


func wait(frames: int) -> void:
	for i in frames:
		await get_tree().process_frame
