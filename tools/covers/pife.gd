extends "res://tools/covers/cover_recipe.gd"

## A batida: três jogos de três abertos na mesa e quem bateu comemorando.
const Card := preload("res://shared/social/rummy/RummyCard.gd")
const Gesture := preload("res://games/poker/HoldemGesture.gd")
const GROUPS := [["5♥", "6♥", "7♥"], ["K♠", "K♦", "K♣"], ["9♣", "10♣", "J♣"]]


func compose() -> void:
	var extent := Vector2(get_tree().root.size)
	get_viewport().msaa_2d = Viewport.MSAA_4X
	var room := TableRoom.new()
	add_child(room)
	room.size = extent
	room.set_felt(TableRoom.FELT_WINE)
	room.room_share = 0.52
	room.arrange(Rect2(0, -20, extent.x, extent.y + 90))
	_winner(Rect2(420, 12, 440, 440))
	for g in GROUPS.size():
		for i in 3:
			var side := i - 1.0
			var card := Card.new(GROUPS[g][i], 196)
			add_child(card)
			card.place(Transform2D((g - 1) * 0.05 + side * 0.10,
				Vector2(640 + (g - 1) * 400 + side * 88, 510 + side * side * 8 - (24 if g == 1 else 0))))


func _winner(rect: Rect2) -> void:
	var gesture := Gesture.new()
	gesture.play(Gesture.Kind.WIN)
	gesture.advance(0, true)
	var region := AtlasTexture.new()
	region.atlas = Gesture.SHEETS[TableSeat.Persona.CLARA]
	region.region = gesture.source(TableSeat.Persona.CLARA)
	var portrait := TextureRect.new()
	portrait.texture = region
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.position = rect.position
	portrait.size = rect.size
	add_child(portrait)
