extends "res://tools/covers/cover_recipe.gd"

## O turn de uma mão disputada, com os quatro adversários à mesa.


## A mesma mesa sem placas nem nomes: a capa não leva texto.
class QuietFelt extends "res://games/poker/HoldemFelt.gd":
	func _text(_value: String, _center: Vector2, _width: float, _px: float, _color := IVORY) -> void:
		pass

	func _plate(center: Vector2, extent: Vector2, border: Color, fill := NIGHT) -> void:
		if extent.y > extent.x:
			super._plate(center, extent, border, fill)


func compose() -> void:
	seed(48)
	await open("res://games/poker/PokerGame.tscn")
	var table = game.holdem
	table.bot._rng.seed = 761
	table._start()
	for i in 900:
		if table._can_act():
			if table.game.board.size() >= 4:
				break
			table._play("call")
		table._process(0.04)
		table.felt._process(0.04)
	var felt := QuietFelt.new()
	add_child(felt)
	felt.game = table.game
	felt.visible_board = table.felt.visible_board
	felt.visible_hands = table.felt.visible_hands
	felt.gestures = table.felt.gestures
	felt.size = Vector2(get_tree().root.size)
	felt.set_process(false)
	game.hide()
