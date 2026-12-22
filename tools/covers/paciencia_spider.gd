extends "res://tools/covers/cover_recipe.gd"

## A sequência completa de espadas, do rei ao ás, aberta em arco no feltro vinho.

const CARD := preload("res://shared/3d/Card3D.tscn")
const W := Tokens3D.CARD_WIDTH
const L := Tokens3D.CARD_LENGTH
const RANKS := ["K", "Q", "J", "10", "9", "8", "7", "6", "5", "4", "3", "2", "A"]


func compose() -> void:
	await open("res://games/paciencia_spider/SpiderGame.tscn")
	game._picker.settle()
	game._picker.hide()
	game._picker._niches.hide()
	game.cards_root.hide()
	# O arco gira em torno de um ponto abaixo do quadro, como cartas na mão.
	var pivot := Vector3(0, 0, 2.9 * L)
	for i in RANKS.size():
		var angle := lerpf(43.0, -43.0, i / 12.0)
		var arm := Vector3(0, 0.03 + i * 0.03, -2.75 * L).rotated(Vector3.UP, deg_to_rad(angle))
		_card(RANKS[i], "S", true, pivot + arm, angle)
	for i in 5:
		_card("2", "S", false, Vector3((i - 2) * 0.10 * W, 0.03 + i * 0.03, 1.28 * L), (2 - i) * 5.0)
	full_room(0.26)
	shoot_from(Vector3(0, 5.6 * W, 4.6 * W), Vector3(0, 0, 0.30 * W), 36.0)
	await wait(20)


func _card(rank: String, suit: String, up: bool, at: Vector3, angle: float) -> void:
	var card: Card3D = CARD.instantiate()
	add_child(card)
	card.setup(rank, CardArt2D.suit_symbol(suit), up)
	card.position = at
	card.rotation_degrees.y = angle
