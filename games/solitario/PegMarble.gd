extends Token3D

## Esfera de vidro que gira de verdade quando anda.

const Board := preload("res://games/solitario/PegBoard.gd")

const HOP := 0.26
const ROLL_SPEED := 7.5

static var _ball: SphereMesh

var _spin: Tween
var _travel: Tween


func _ready() -> void:
	super._ready()
	var radius := ball_radius()
	if _ball == null:
		_ball = SphereMesh.new()
		_ball.radius = radius
		_ball.height = radius * 2.0
		_ball.radial_segments = 40
		_ball.rings = 20
	mesh_instance.mesh = _ball


func ball_radius() -> float:
	return token_radius * 0.86


## Salta até a casa girando no sentido do movimento.
func leap(target: Vector3, height: float, duration: float) -> void:
	var way := target - position
	way.y = 0.0
	jump_to(target, height, duration)
	_turn(way, duration)


## Sai do furo por cima das vizinhas, cai na canaleta e rola até encostar na
## última capturada daquele lado.
func retire(from_angle: float, to_angle: float, wait: float) -> void:
	var rest := Board.gutter_point(to_angle)
	if Quality3D.reduced_motion():
		position = rest
		return
	var entry := Board.gutter_point(from_angle)
	var way := entry - position
	way.y = 0.0
	var roll := absf(to_angle - from_angle) * Board.GUTTER / ROLL_SPEED
	_travel = create_tween()
	_travel.tween_interval(wait)
	_travel.tween_callback(func() -> void:
		jump_to(entry, 0.55, HOP)
		_turn(way, HOP))
	_travel.tween_interval(HOP)
	if roll > 0.0:
		var start := {"angle": from_angle}
		_travel.tween_method(func(angle: float) -> void:
			position = Board.gutter_point(angle)
			var axis := Vector3(sin(angle), 0.0, cos(angle))
			var step: float = (angle - float(start.angle)) * Board.GUTTER / ball_radius()
			start.angle = angle
			mesh_instance.basis = Basis(axis, -step) * mesh_instance.basis,
			from_angle, to_angle, maxf(0.12, roll)).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


## Pulo no lugar com uma volta completa, para o fim da partida. Vista de cima, a
## altura quase não aparece: quem mostra o pulo são as fitas girando.
func hop(height: float) -> void:
	var duration := 0.30 + height * 0.25
	jump_to(position, height, duration)
	_turn(Vector3.BACK * TAU * ball_radius(), duration)


func _turn(way: Vector3, duration: float) -> void:
	if way.length() < 0.01 or Quality3D.reduced_motion():
		return
	if _spin != null:
		_spin.kill()
	var axis := Vector3.UP.cross(way.normalized())
	var from := mesh_instance.basis
	_spin = create_tween()
	_spin.tween_method(func(angle: float) -> void:
		mesh_instance.basis = (Basis(axis, angle) * from).orthonormalized(),
		0.0, way.length() / ball_radius(), duration)
