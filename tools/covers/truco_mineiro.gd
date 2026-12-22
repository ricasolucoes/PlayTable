extends "res://tools/covers/cover_recipe.gd"

## As quatro manilhas fixas do Mineiro abertas em leque, da maior para a menor,
## no feltro da mesa do jogo.
const Card := preload("res://shared/social/truco/TrucoCard.gd")
const Mineiro := preload("res://games/truco_mineiro/Mineiro.gd")
const TRUMPS := ["4♣", "7♥", "A♠", "7♦"]


func compose() -> void:
	var extent := Vector2(get_tree().root.size)
	get_viewport().msaa_2d = Viewport.MSAA_4X
	var room := TableRoom.new()
	add_child(room)
	room.size = extent
	room.set_felt(Mineiro.FELT)
	room.room_share = 0.34
	room.arrange(Rect2(0, -20, extent.x, extent.y + 90))
	for spot in [Vector2(108, 452), Vector2(1172, 452)]:
		for i in 6:
			_lay("?", 150, spot + Vector2(-i * 2, -i * 4), 0.10 if spot.x > 640 else -0.08)
	for i in 4:
		var side := i - 1.5
		_lay(TRUMPS[i], 262, Vector2(640 + side * 212, 366 + side * side * 18), side * 0.11)


func _lay(face: String, width: float, center: Vector2, angle: float) -> void:
	var card := Card.new(face, width)
	add_child(card)
	card.place(Transform2D(angle, center))
