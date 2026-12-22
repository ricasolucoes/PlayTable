extends "res://tools/covers/cover_recipe.gd"

## Uma canastra limpa de espadas aberta no feltro, com o lixo e o monte ao
## fundo e o parceiro comemorando.
const Card := preload("res://shared/social/rummy/RummyCard.gd")
const Gesture := preload("res://games/poker/HoldemGesture.gd")
const RUN := ["4♠", "5♠", "6♠", "7♠", "8♠", "9♠", "10♠"]


func compose() -> void:
	var extent := Vector2(get_tree().root.size)
	get_viewport().msaa_2d = Viewport.MSAA_4X
	var room := TableRoom.new()
	add_child(room)
	room.size = extent
	room.set_felt(TableRoom.FELT_GREEN)
	room.room_share = 0.40
	room.arrange(Rect2(0, -20, extent.x, extent.y + 90))
	_player(TableSeat.Persona.LEO, 13, Rect2(430, 20, 420, 420))
	for i in 7:
		lay("?", 150, Vector2(170 - i * 2, 400 - i * 4), -0.06)
	for i in 4:
		lay(["K♦", "3♣", "J♥", "Q♦"][i], 150, Vector2(1010 + i * 52, 400 + i * 5), 0.03 + i * 0.05)
	for i in RUN.size():
		var side := i - 3.0
		lay(RUN[i], 250, Vector2(640 + side * 122, 500 + side * side * 7), side * 0.055)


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


func lay(face: String, width: float, center: Vector2, angle: float) -> Control:
	var card := Card.new(face, width)
	add_child(card)
	card.place(Transform2D(angle, center))
	return card
