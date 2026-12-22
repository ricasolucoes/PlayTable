extends "res://tools/covers/cover_recipe.gd"

## O 4 de paus, a manilha mais alta, cai sobre a vaza logo depois do pedido de
## truco. A vira é um 3, então o 4 vale mais que tudo.
const Card := preload("res://shared/social/truco/TrucoCard.gd")
const Gesture := preload("res://games/poker/HoldemGesture.gd")


func compose() -> void:
	var extent := Vector2(get_tree().root.size)
	get_viewport().msaa_2d = Viewport.MSAA_4X
	var room := TableRoom.new()
	add_child(room)
	room.size = extent
	room.set_felt(TableRoom.FELT_GREEN)
	room.room_share = 0.56
	room.arrange(Rect2(0, -20, extent.x, extent.y + 90))
	_player(TableSeat.Persona.YUMI, 13, Rect2(96, 58, 420, 420))
	_player(TableSeat.Persona.CLARA, 3, Rect2(770, 62, 416, 416))
	for i in 5:
		_lay("?", 172, Vector2(300 - i * 2, 560 - i * 4), 0.0)
	_lay("3♦", 172, Vector2(438, 548), 0.10)
	_lay("Q♥", 196, Vector2(812, 470), 0.42)
	_lay("A♠", 196, Vector2(540, 356), -0.34)
	_lay("K♦", 196, Vector2(716, 322), 0.12)
	_lay("4♣", 262, Vector2(652, 442), -0.09).marked = true


func _player(who: int, frame: int, rect: Rect2) -> void:
	var sheet: Texture2D = Gesture.SHEETS[who]
	var cell := sheet.get_size() / 4.0
	var region := AtlasTexture.new()
	region.atlas = sheet
	region.region = Rect2(Vector2(frame % 4, floori(frame / 4.0)) * cell, cell).grow(-1.5)
	var portrait := TextureRect.new()
	portrait.texture = region
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.position = rect.position
	portrait.size = rect.size
	add_child(portrait)


func _lay(face: String, width: float, center: Vector2, angle: float) -> Control:
	var card := Card.new(face, width)
	add_child(card)
	card.place(Transform2D(angle, center))
	return card
