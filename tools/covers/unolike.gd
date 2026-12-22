extends "res://tools/covers/cover_recipe.gd"

## Um +2 vermelho acaba de cair torto no descarte e o adversário vê a conta
## chegar. O leque na frente traz as quatro cores.
const Carta := preload("res://games/unolike/UnoCarta.gd")
const Vista := preload("res://games/unolike/UnoMesaVista.gd")
const Gesture := preload("res://games/poker/HoldemGesture.gd")


func compose() -> void:
	var extent := Vector2(get_tree().root.size)
	get_viewport().msaa_2d = Viewport.MSAA_4X
	var room := TableRoom.new()
	add_child(room)
	room.size = extent
	room.set_felt(TableRoom.FELT_PLUM)
	room.room_share = 0.56
	room.arrange(Rect2(0, -20, extent.x, extent.y + 90))
	_player(TableSeat.Persona.LEO, 13, Rect2(70, 50, 420, 420))
	_player(TableSeat.Persona.CLARA, 3, Rect2(790, 54, 416, 416))
	for i in 6:
		_lay("?", 176, Vector2(330 - i, 470 - i * 4), 0.0)
	var marker := Vista.Marcador.new()
	marker.cor = UnoCardArt2D.RED
	marker.size = Vector2.ONE * 150
	marker.position = Vector2(900, 400)
	add_child(marker)
	_lay("7|green", 214, Vector2(700, 352), 0.30)
	_lay("7|red", 214, Vector2(576, 360), -0.24)
	_lay("draw2|red", 252, Vector2(640, 372), 0.09)
	var hand := ["4|yellow", "reverse|blue", "wild|wild", "skip|green", "9|red"]
	for i in hand.size():
		var side := i - 2.0
		_lay(hand[i], 176, Vector2(640 + side * 142, 672 + side * side * 9), side * 0.09)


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
	var card := Carta.new(face, width)
	add_child(card)
	card.place(Transform2D(angle, center))
