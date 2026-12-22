extends "res://tools/covers/cover_recipe.gd"

## Uma quadra de ases na frente da crupiê.


func compose() -> void:
	await open("res://games/video_poker/VideoPokerGame.tscn")
	game.hud.hide()
	var hand := [["A", "♠"], ["A", "♥"], ["A", "♦"], ["A", "♣"], ["K", "♠"]]
	for i in 5:
		game.cards_3d[i].setup(hand[i][0], CardArt2D.suit_code(hand[i][1]), true)
	game.salon.arrange(Rect2(Vector2.ZERO, Vector2(get_tree().root.size)))
	game.env_3d.set_safe_area(330, 20)
	game.env_3d.frame_content(Vector2(6.2, 1.2), game._card_slot(2), 77)
