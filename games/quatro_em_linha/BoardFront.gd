@tool
extends Control

## A frente do painel do Quatro em Linha: chapa laqueada com furos, montantes,
## travessa e pés. As fichas passam atrás dela.


func _init() -> void:
	material = ConnectFourLayout.rack_paint(true, ConnectFourLayout.RACK)


func _draw() -> void:
	draw_rect(ConnectFourLayout.RACK, Color.WHITE)
