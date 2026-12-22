extends "res://tools/covers/cover_recipe.gd"

## A crupiê no meio de uma troca, com o ás virado para quem olha.


func compose() -> void:
	await open("res://games/onde_esta_as/Game.tscn")
	game._track.hide()
	for box in game._plate_boxes + [game._prompt_box]:
		box.hide()
	full_room(0.58)
	var stage: Control = game._stage
	var origin := stage.global_position
	var rim: float = game.room.table_top() - origin.y
	var middle := 640.0 - origin.x
	var side := 330.0
	game._dealer.size = Vector2.ONE * side
	game._dealer.position = Vector2(middle - side * 0.5, rim - 24 - side * 0.955)
	game._set_pose(4)
	var spots := [Vector2(-235, 128), Vector2(0, 142), Vector2(212, 118)]
	var tilt := [-0.10, 0.0, 0.11]
	for i in 3:
		var card: Control = game._cards[i]
		card.show()
		card.face = [1, 0, 2][i]
		card.up = i == 1
		card.size = Vector2(200, 290)
		card.pivot_offset = card.size * 0.5
		card.position = Vector2(middle, rim) + spots[i] - card.size * 0.5
		card.rotation = tilt[i]
		card.z_index = 3 if i == 1 else 1
		card.lift = 0.8 if i == 1 else 0.1
		card.scale = Vector2.ONE * (1.06 if i == 1 else 1.0)
	stage.draw.disconnect(game._draw_mats)
	stage.queue_redraw()
