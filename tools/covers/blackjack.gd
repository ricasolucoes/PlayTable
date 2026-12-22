extends "res://tools/covers/cover_recipe.gd"

## Um natural de ás e valete na frente da crupiê, com a casa ainda de carta
## fechada e as fichas nos cantos.
const Art := preload("res://shared/casino/TableArt.gd")
const Stage := preload("res://shared/casino/CardStage.gd")


func compose() -> void:
	var extent := Vector2(get_tree().root.size)
	get_viewport().msaa_2d = Viewport.MSAA_4X
	var room := TableRoom.new()
	add_child(room)
	room.size = extent
	room.set_felt(TableRoom.FELT_GREEN)
	room.room_share = 0.54
	room.arrange(Rect2(0, -20, extent.x, extent.y + 100))
	var table := Control.new()
	add_child(table)
	table.draw.connect(func() -> void:
		Art.draw_dealer(table, Vector2(640, 20), 430.0, 4)
		for pile in [[Vector2(120, 500), 10000], [Vector2(222, 590), 2500], [Vector2(74, 628), 50000],
				[Vector2(1160, 500), 2500], [Vector2(1058, 590), 10000], [Vector2(1206, 628), 500]]:
			Art.draw_pile(table, pile[0], 58.0, pile[1]))
	_lay({}, 132, Vector2(330, 420), -0.10)
	_lay({"rank": 9, "suit": "D"}, 132, Vector2(950, 420), 0.10)
	_lay({"rank": 1, "suit": "S"}, 226, Vector2(538, 540), -0.09)
	_lay({"rank": 11, "suit": "H"}, 226, Vector2(748, 540), 0.09)


func _lay(card: Dictionary, width: float, center: Vector2, angle: float) -> void:
	var face := Stage.Face.new()
	face.card = card
	face.revealed = not card.is_empty()
	add_child(face)
	face.size = Vector2(width, width * 1.42)
	face.pivot_offset = face.size * 0.5
	face.position = center - face.pivot_offset
	face.rotation = angle
