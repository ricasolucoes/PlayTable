extends "res://tools/covers/cover_recipe.gd"

## Um par de coroas aberto no centro, um rubi virando ao lado e o salão ao fundo.


func compose() -> void:
	await open("res://games/memoria/MemoryGame.tscn")
	for pile in game._piles.values():
		pile.hide()
	game.get_node("GameShell").hide()
	var screen := Vector2(get_tree().root.size)
	var width := screen.x * 0.155
	var tall := width * 1.25
	var grid: GridContainer = game.grid_container
	grid.columns = 5
	for card: Control in game.cards:
		card.set_card_size(Vector2(width, tall))
	for i in range(10, game.cards.size()):
		game.cards[i].hide()
	var faces := {2: 0, 7: 0, 3: 1, 5: 6}
	for i: int in faces:
		game.cards[i].symbol_type = faces[i]
		game.cards[i].is_face_up = true
	game.cards[3].turn = 0.68
	game.cards[9].away = true
	var area: Control = game.get_node("VBoxContainer")
	area.position = Vector2(0, screen.y * 0.27)
	area.size = Vector2(screen.x, screen.y * 0.71)
	full_room(0.25)
	await wait(6)
	for card: Control in game.cards:
		card.set_card_size(Vector2(width, tall))
