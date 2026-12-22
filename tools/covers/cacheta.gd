extends "res://tools/covers/cover_recipe.gd"

## A vira sob o monte e o curinga erguido entre dois ases: o 8 vale qualquer
## carta porque a vira é um 7.
const Card := preload("res://shared/social/rummy/RummyCard.gd")


func compose() -> void:
	var extent := Vector2(get_tree().root.size)
	get_viewport().msaa_2d = Viewport.MSAA_4X
	var room := TableRoom.new()
	add_child(room)
	room.size = extent
	room.set_felt(TableRoom.FELT_NAVY)
	room.room_share = 0.26
	room.arrange(Rect2(0, -20, extent.x, extent.y + 90))
	_lay("7♦", 230, Vector2(186, 388), -0.20)
	for i in 8:
		_lay("?", 230, Vector2(344 - i * 2, 400 - i * 4), -0.02)
	_lay("A♣", 280, Vector2(640, 420), -0.16)
	_lay("A♥", 280, Vector2(1040, 420), 0.18)
	_lay("8♠", 300, Vector2(838, 352), 0.02).marked = true


func _lay(face: String, width: float, center: Vector2, angle: float) -> Control:
	var card := Card.new(face, width)
	add_child(card)
	card.place(Transform2D(angle, center))
	return card
