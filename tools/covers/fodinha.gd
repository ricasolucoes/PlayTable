extends "res://tools/covers/cover_recipe.gd"

## A mão de cinco cartas aberta em leque diante de Léo e Yumi, com a vira ao
## lado do monte. A vira é um 6, então o 7 de paus é a carta mais forte.
const Card := preload("res://shared/social/truco/TrucoCard.gd")
const Gesture := preload("res://games/poker/HoldemGesture.gd")
const Screen := preload("res://games/fodinha/ForecastScreen.gd")
const HAND := ["4♥", "K♠", "7♣", "A♦", "3♠"]


func compose() -> void:
	var extent := Vector2(get_tree().root.size)
	get_viewport().msaa_2d = Viewport.MSAA_4X
	var room := TableRoom.new()
	add_child(room)
	room.size = extent
	room.set_felt(Screen.FELT)
	room.room_share = 0.54
	room.arrange(Rect2(0, -20, extent.x, extent.y + 90))
	_player(TableSeat.Persona.LEO, 13, Rect2(150, 40, 420, 420))
	_player(TableSeat.Persona.YUMI, 3, Rect2(716, 44, 416, 416))
	for i in 5:
		_lay("?", 150, Vector2(118 - i * 2, 520 - i * 4), 0.0)
	_lay("6♦", 150, Vector2(1160, 520), 0.12)
	for i in HAND.size():
		var side := i - 2
		var lift := 34.0 if side == 0 else 0.0
		_lay(HAND[i], 214, Vector2(640 + side * 148, 500 + side * side * 15 - lift), side * 0.13)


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


func _lay(face: String, width: float, center: Vector2, angle: float) -> void:
	var card := Card.new(face, width)
	add_child(card)
	card.place(Transform2D(angle, center))
