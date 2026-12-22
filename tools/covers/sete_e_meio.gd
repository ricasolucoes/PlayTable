extends "res://tools/covers/cover_recipe.gd"

## O sete e a figura que fecham sete e meio, com a crupiê lançando a carta.
const Card := preload("res://shared/social/truco/TrucoCard.gd")
const Screen := preload("res://games/sete_e_meio/Seven.gd")
const DEALER := preload("res://shared/assets/poker/crupie.png")


func compose() -> void:
	var extent := Vector2(get_tree().root.size)
	get_viewport().msaa_2d = Viewport.MSAA_4X
	var room := TableRoom.new()
	add_child(room)
	room.size = extent
	room.set_felt(Screen.FELT)
	room.room_share = 0.60
	room.arrange(Rect2(0, -20, extent.x, extent.y + 90))
	var region := AtlasTexture.new()
	region.atlas = DEALER
	var cell := DEALER.get_size() / Vector2(3, 2)
	region.region = Rect2(Vector2(0, 1) * cell, cell)
	var dealer := TextureRect.new()
	dealer.texture = region
	dealer.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	dealer.position = Vector2(366, 16)
	dealer.size = Vector2(540, 540)
	add_child(dealer)
	_lay("?", 176, Vector2(262, 474), -0.16)
	_lay("4♣", 176, Vector2(1034, 474), 0.14)
	_lay("7♥", 250, Vector2(530, 520), -0.07)
	_lay("J♠", 250, Vector2(768, 520), 0.07)


func _lay(face: String, width: float, center: Vector2, angle: float) -> void:
	var card := Card.new(face, width)
	add_child(card)
	card.place(Transform2D(angle, center))
