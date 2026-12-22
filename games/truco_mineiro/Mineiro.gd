extends "res://shared/social/TrucoScreen.gd"

## A mesma mesa do Paulista com outro feltro. As manilhas fixas ficam à vista
## porque o motor as informa no lugar da vira.

## Vinho mais terroso que o da sala: sob a luz do centro o outro vira rosa.
const FELT := Color("5c1b1e")


func _start() -> void:
	room.set_felt(FELT)
	super._start()
