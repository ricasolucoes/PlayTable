@tool
extends Control

## O fundo do painel do Quatro em Linha: a chapa de trás, com o salão escurecido
## pelos furos, e a sombra dos pés no tampo. As fichas passam na frente dele.

const AREA := Rect2(-90, -34, 796, 664)


func _init() -> void:
	material = ConnectFourLayout.rack_paint(false, AREA)


func _draw() -> void:
	draw_rect(AREA, Color.WHITE)
