extends Control

## O lugar de uma carta na sua mão. O alvo de toque é reto e ocupa a coluna
## inteira; a face, dentro dele, inclina no leque e sobe quando pode ser jogada.

const CARTA := preload("res://games/unolike/UnoCarta.gd")

var playable := false
var face: Control


func _init(carta: Card) -> void:
	# `PASS` para o arrasto de lado continuar rolando a mão cheia.
	mouse_filter = MOUSE_FILTER_PASS
	face = CARTA.new(CARTA.valor_de(carta), 100.0)
	add_child(face)


## `lado` vai de -1 a 1, da ponta esquerda à direita do leque.
func acomodar(largura: float, folga: float, lado: float, apagada: bool) -> void:
	face.size = CARTA.extent(largura)
	face.pivot_offset = face.size * 0.5
	face.marked = playable
	face.self_modulate = Color(0.72, 0.70, 0.76) if apagada else Color.WHITE
	var queda := folga * 0.45 * lado * lado
	var subida := 0.0 if playable else folga * 0.55
	face.place(Transform2D(lado * 0.15, Vector2(largura * 0.5, face.size.y * 0.5 + subida + queda)))


## A carta comprada só aparece quando a que voa do monte chega.
func surgir(espera: float) -> void:
	face.modulate.a = 0.0
	var entrada := create_tween()
	entrada.tween_property(face, "modulate:a", 1.0, 0.08).set_delay(espera)


func drag_preview() -> Control:
	var copia: Control = CARTA.new(face.value, face.size.x)
	copia.marked = true
	return copia
