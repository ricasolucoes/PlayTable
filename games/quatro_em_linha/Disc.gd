extends Node2D

## Uma ficha do Quatro em Linha. Cai como peso solto: acelera até o fundo da
## coluna, bate e quica uma vez.

const DISC_SHADER := preload("res://games/quatro_em_linha/disc.gdshader")

## Unidades do desenho por segundo ao quadrado.
const GRAVITY := 5200.0

## Quanto da velocidade sobra depois da batida.
const REBOUND := 0.2

## Vermelha com seis encaixes e estrela; amarela com quatro, escuros, e argola.
const LOOKS := {
	1: {"body": Color("c4202d"), "inlay": Color("fff0d2"), "inserts": 6.0, "insert_half": 0.16, "star": true},
	2: {"body": Color("f7b928"), "inlay": Color("5c2608"), "inserts": 4.0, "insert_half": 0.2, "star": false},
}

static var _paints := {}

var player := 1:
	set(value):
		player = value
		material = _paint(value)

var radius := ConnectFourLayout.DISC_RADIUS:
	set(value):
		radius = value
		queue_redraw()

var _motion: Tween


static func _paint(side: int) -> ShaderMaterial:
	if not _paints.has(side):
		var paint := ShaderMaterial.new()
		paint.shader = DISC_SHADER
		for key in LOOKS[side]:
			paint.set_shader_parameter(key, LOOKS[side][key])
		_paints[side] = paint
	return _paints[side]


func _init(side := 1, size := ConnectFourLayout.DISC_RADIUS) -> void:
	player = side
	radius = size


func _draw() -> void:
	var half := radius * 1.04
	draw_rect(Rect2(-half, -half, half * 2.0, half * 2.0), Color.WHITE)


func _fresh_motion() -> Tween:
	if _motion != null:
		_motion.kill()
	_motion = create_tween()
	return _motion


func drop_to(target_y: float, landed: Callable) -> void:
	var fall := sqrt(2.0 * maxf(target_y - position.y, 1.0) / GRAVITY)
	var hop := fall * REBOUND
	var peak := target_y - 0.5 * GRAVITY * hop * hop
	var tween := _fresh_motion().set_trans(Tween.TRANS_QUAD)
	tween.tween_property(self, "position:y", target_y, fall).set_ease(Tween.EASE_IN)
	tween.tween_callback(AudioManager.play_chip_drop)
	tween.tween_property(self, "position:y", peak, hop).set_ease(Tween.EASE_OUT)
	tween.tween_property(self, "position:y", target_y, hop).set_ease(Tween.EASE_IN)
	tween.tween_callback(landed)


## A partida acabou: a trava de baixo abre e a ficha escorre para fora.
func fall_out(floor_y: float, delay: float) -> void:
	var tween := _fresh_motion()
	tween.tween_property(self, "position:y", floor_y, sqrt(2.0 * maxf(floor_y - position.y, 1.0) / GRAVITY)) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN).set_delay(delay)
	tween.tween_callback(queue_free)


## A que não venceu recua para a linha aparecer.
func fade_back(seconds: float) -> void:
	if seconds <= 0.0:
		modulate = Color(0.5, 0.5, 0.56)
		return
	_fresh_motion().tween_property(self, "modulate", Color(0.5, 0.5, 0.56), seconds)
