extends Token3D

## A peça na mão de quem joga: sai da casa, atravessa o tabuleiro no alto e
## assenta. A sombra de contato fica embaixo dela o tempo todo, que é o que faz
## a altura ser lida como altura.

const DURACAO := 0.42
const POUSO := 0.24

var _viajando := false
var _destino := Vector3.ZERO
var _ao_pousar := Callable()
var _queda: Tween


## Leva a peça até `destino`. `ao_pousar` roda no toque com a madeira.
func viajar(destino: Vector3, altura: float, duracao := DURACAO, ao_pousar := Callable()) -> void:
	_parar()
	_lift = 0.0
	_destino = destino
	_ao_pousar = ao_pousar
	var d := Quality3D.duration(duracao)
	if d <= 0.0:
		_viajando = true
		concluir()
		return
	_viajando = true
	var chao := mesh_instance.position.y
	_move_tween = create_tween().set_parallel(true)
	_move_tween.tween_property(self, "position", destino, d * 0.70).set_delay(d * 0.12) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_move_tween.tween_method(_erguer, chao, altura, d * 0.34) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_move_tween.tween_method(_erguer, altura, 0.0, d * POUSO).set_delay(d * (1.0 - POUSO)) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_move_tween.chain().tween_callback(concluir)


## Capturada: descreve um arco mais alto e vai para a fila ao lado do tabuleiro.
func recolher(destino: Vector3, escala: float) -> void:
	# A escala tem animação própria: presa à do voo, ela era encerrada junto com
	# o pouso e a peça ficava em tamanho cheio na fila.
	var final := Vector3.ONE * escala
	viajar(destino, 0.62, 0.56, func() -> void: scale = final)
	if _viajando:
		create_tween().tween_property(self, "scale", final, Quality3D.duration(0.5))


## Entra em cena descendo sobre a casa.
func assentar(atraso: float) -> void:
	if Quality3D.duration(1.0, false) <= 0.0:
		return
	_parar()
	_viajando = true
	_destino = position
	_erguer(0.5)
	mesh_instance.transparency = 1.0
	_move_tween = create_tween().set_parallel(true)
	_move_tween.tween_property(mesh_instance, "transparency", 0.0, 0.12).set_delay(atraso)
	_move_tween.tween_method(_erguer, 0.5, 0.0, 0.26).set_delay(atraso) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_move_tween.chain().tween_callback(concluir)


## A peça promovida cresce no lugar do peão.
func nascer() -> void:
	var d := Quality3D.duration(0.30, false)
	if d <= 0.0:
		return
	scale = Vector3.ONE * 0.45
	create_tween().tween_property(self, "scale", Vector3.ONE, d) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## O rei vencido deita sobre a borda do próprio pé, na direção `rumo`.
func tombar(rumo: Vector3, atraso: float) -> void:
	concluir()
	var eixo := Vector3.UP.cross(rumo).normalized()
	var apoio := rumo.normalized() * token_radius
	var deitar := func(angulo: float) -> void:
		var giro := Basis(eixo, angulo)
		mesh_instance.transform = Transform3D(giro, apoio - giro * apoio)
		contact_shadow.transparency = clampf(angulo, 0.0, 1.0)
	var deitado := deg_to_rad(97.0)
	var d := Quality3D.duration(0.62)
	_queda = create_tween()
	_queda.tween_interval(maxf(Quality3D.duration(atraso), 0.001))
	_queda.tween_method(deitar, 0.0, deitado, maxf(d, 0.001)) \
		.set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)


## Encerra o movimento no destino. Quem toca a peça no meio do lance a pega já
## na casa certa.
func concluir() -> void:
	if not _viajando:
		return
	_viajando = false
	_kill(_move_tween)
	position = _destino
	mesh_instance.transparency = 0.0
	_erguer(0.0)
	var aviso := _ao_pousar
	_ao_pousar = Callable()
	if aviso.is_valid():
		aviso.call()


func set_lift(amount: float, duration: float = Tokens3D.DUR_FAST) -> void:
	if is_equal_approx(_lift, amount):
		return
	concluir()
	super(amount, duration)


func slide_to(target: Vector3, duration: float = Tokens3D.DUR_NORMAL) -> void:
	concluir()
	super(target, duration)


func _parar() -> void:
	_ao_pousar = Callable()
	_kill(_move_tween)
	_kill(_lift_tween)
	_kill(_queda)
	mesh_instance.transparency = 0.0


func _erguer(altura: float) -> void:
	mesh_instance.position.y = altura
	_apply_shadow(1.0 + altura * 1.1, clampf(1.0 - altura * 1.3, 0.3, 1.0))
