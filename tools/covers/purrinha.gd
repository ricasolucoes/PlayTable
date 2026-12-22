extends "res://tools/covers/dados_blefe.gd"

## As mãos se abrem: três palitos na sua, um na da Yumi, e o Léo ainda fechado.
const HAND := preload("res://games/purrinha/Hand.gd")
const PURRINHA := preload("res://games/purrinha/Game.gd")


func compose() -> void:
	var extent := Vector2(get_tree().root.size)
	set_table(extent, TableRoom.FELT_GREEN, 0.46)
	_lay(1, -1.0, 1.0, 1, Rect2(70, 300, 400, 400))
	_lay(2, -1.0, 0.0, 0, Rect2(810, 300, 400, 400))
	player(TableSeat.Persona.YUMI, 12, Rect2(75, -10, 380, 380))
	player(TableSeat.Persona.LEO, 1, Rect2(825, -10, 380, 380))
	_lay(0, 1.0, 1.0, 3, Rect2(370, 130, 540, 600))
	await wait(8)


func _lay(look: int, facing: float, open: float, sticks: int, rect: Rect2) -> void:
	var hand := HAND.new(facing, PURRINHA.LOOKS[look][0], PURRINHA.LOOKS[look][1])
	add_child(hand)
	hand.position = rect.position
	hand.size = rect.size
	hand.turn_to(open, sticks, false)
