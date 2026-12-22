extends "res://tools/covers/cover_recipe.gd"

## Três colunas em escada, alternando vermelho e preto, e o ás de copas a
## caminho da fundação.

const CARD := preload("res://shared/3d/Card3D.tscn")
const W := Tokens3D.CARD_WIDTH
const L := Tokens3D.CARD_LENGTH


func compose() -> void:
	await open("res://games/paciencia/KlondikeGame.tscn")
	game._picker.settle()
	game._picker.hide()
	game._picker._niches.hide()
	game.cards_root.hide()
	_column(-2, 3, [["7", "D"], ["6", "S"]])
	_column(-1, 2, [["10", "S"], ["9", "H"], ["8", "C"]])
	_column(0, 0, [["K", "S"], ["Q", "H"], ["J", "S"], ["10", "D"]])
	_column(1, 1, [["Q", "S"], ["J", "D"], ["10", "C"]])
	_column(2, 3, [["5", "H"], ["4", "C"]])
	_card("A", "S", true, Vector3(-0.60 * W, 0.03, -1.66 * L))
	var ace := _card("A", "H", true, Vector3(0.60 * W, 0.30, -1.48 * L))
	ace.rotation_degrees = Vector3(16, -10, -8)
	full_room(0.20)
	shoot_from(Vector3(0, 6.2 * W, 3.8 * W), Vector3(0, 0, -0.62 * W), 35.0)
	await wait(20)


func _column(slot: int, backs: int, run: Array) -> void:
	var at := Vector3(slot * W * 1.12, 0.03, -0.62 * L)
	for i in backs:
		_card("2", "S", false, at)
		at += Vector3(0, 0.03, L * 0.13)
	for face in run:
		_card(face[0], face[1], true, at)
		at += Vector3(0, 0.03, L * 0.36)


func _card(rank: String, suit: String, up: bool, at: Vector3) -> Card3D:
	var card: Card3D = CARD.instantiate()
	add_child(card)
	card.setup(rank, CardArt2D.suit_symbol(suit), up)
	card.position = at
	return card
