extends Node3D

## Uma casa com a sua peça: o X é de latão facetado e o O é um anel de marfim
## com filete de latão. A forma e o material dizem de quem ela é.

enum PieceType { EMPTY, X_PIECE, O_PIECE }

const Board := preload("res://games/jogo_da_velha/TicTacToeBoardVisual.gd")

## Do lançamento ao fim do assentamento. A peça toca a madeira em LAND.
const FLIGHT := 0.42
const LAND := 0.80
const EXIT := 0.22

static var _meshes := {}

var piece_type := PieceType.EMPTY:
	set(value):
		piece_type = value
		_show()

var is_winning := false

var _body := MeshInstance3D.new()
var _motions: Array[Tween] = []
var _from := Vector3.ZERO
var _landed := true


func _ready() -> void:
	add_child(_body)
	_show()


func _show() -> void:
	_halt()
	_body.visible = piece_type != PieceType.EMPTY
	if _body.visible:
		_body.mesh = _mesh_of(piece_type)


func _halt() -> void:
	for motion in _motions:
		motion.kill()
	_motions.clear()
	_landed = true
	_body.position = Vector3.ZERO
	_body.scale = Vector3.ONE
	# Ninguém pousa nove peças no mesmo ângulo.
	_body.rotation = Vector3(0, deg_to_rad((get_index() * 5 % 9 - 4) * 0.9), 0)


func _animate() -> Tween:
	var motion := create_tween()
	_motions.append(motion)
	return motion


## A peça sai da mão de quem jogou, em coordenadas do tabuleiro, e assenta.
func play_spawn_animation(from := Vector3(0, 0.9, 3.4), delay := 0.0) -> void:
	_halt()
	if Quality3D.reduced_motion() or not is_inside_tree():
		_thud()
		return
	_landed = false
	_from = from - position
	_body.visible = delay <= 0.0
	var motion := _animate()
	if delay > 0.0:
		motion.tween_interval(delay)
		motion.tween_callback(_body.show)
	motion.tween_method(_fly, 0.0, 1.0, FLIGHT)


func _fly(t: float) -> void:
	var rest := deg_to_rad((get_index() * 5 % 9 - 4) * 0.9)
	var travel := minf(t / LAND, 1.0)
	var eased := 1.0 - pow(1.0 - travel, 2.0)
	var at := _from.lerp(Vector3.ZERO, eased)
	at.y = _from.y * (1.0 - travel * travel) + sin(travel * PI) * 0.22
	if travel >= 1.0:
		if not _landed:
			_landed = true
			_thud()
		at.y = sin((t - LAND) / (1.0 - LAND) * PI) * 0.035
	_body.position = at
	_body.rotation = Vector3(-0.45 * (1.0 - eased), rest + 1.1 * (1.0 - eased), 0.18 * (1.0 - eased))


func _thud() -> void:
	if AudioManager:
		AudioManager.play_piece_place()


## A peça da trinca sobe quando a vareta passa por ela.
func set_winning(win: bool, delay := 0.0) -> void:
	is_winning = win
	if not win or Quality3D.reduced_motion() or not is_inside_tree():
		return
	var hop := _animate()
	hop.tween_interval(delay)
	hop.tween_property(_body, "position:y", 0.10, 0.11).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	hop.tween_property(_body, "position:y", 0.0, 0.17).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)


## Empate: a peça balança no lugar e para.
func rock(delay: float) -> void:
	if Quality3D.reduced_motion() or not is_inside_tree():
		return
	var motion := _animate()
	motion.tween_interval(delay)
	motion.tween_method(_sway, 0.0, 1.0, 0.5)


## Casa ocupada: a peça que já está ali se mexe para dizer que é dela.
func nudge() -> void:
	if _landed:
		rock(0.0)


func _sway(t: float) -> void:
	var swing := sin(t * TAU * 1.5) * (1.0 - t)
	_body.rotation.z = swing * 0.20
	_body.position.y = absf(swing) * 0.05


## Fim da rodada: a peça volta para a mão de quem a jogou.
func leave(to: Vector3) -> void:
	is_winning = false
	if piece_type == PieceType.EMPTY:
		return
	piece_type = PieceType.EMPTY
	if Quality3D.reduced_motion() or not is_inside_tree():
		return
	_body.show()
	_from = to - position
	var motion := _animate()
	motion.tween_method(_retreat, 0.0, 1.0, EXIT)
	motion.tween_callback(_body.hide)


func _retreat(t: float) -> void:
	_body.position = _from * t * t + Vector3.UP * sin(t * PI) * 0.35
	_body.scale = Vector3.ONE * (1.0 - 0.35 * t)


# ------------------------------------------------------------------- geometria

static func _mesh_of(type: PieceType) -> ArrayMesh:
	if not _meshes.has(type):
		_meshes[type] = _cross() if type == PieceType.X_PIECE else _ring()
	return _meshes[type]


## X de latão: chanfro embaixo e duas águas que sobem até a aresta do meio.
static func _cross() -> ArrayMesh:
	var rings: Array[PackedVector3Array] = []
	for step in [[0.0, 0.0], [0.003, 0.088], [0.004, 0.092], [0.006, 0.096], [0.016, 0.106], [0.020, 0.108],
			[0.030, 0.113], [0.100, 0.162], [0.110, 0.167], [0.114, 0.168]]:
		rings.append(Board._raise(_cross_outline(step[0]), step[1]))
	var center := PackedVector3Array()
	center.resize(rings[0].size())
	center.fill(Vector3(0, 0.168, 0))
	rings.append(center)
	var st := Board.surface()
	Board.loft(st, rings)
	var mesh := ArrayMesh.new()
	Board._finish(mesh, st, Board.brass())
	return mesh


## Contorno do X recuado de `inset`: braços de canto vivo e axilas arredondadas.
static func _cross_outline(inset: float) -> PackedVector2Array:
	const REACH := 0.435
	const HALF := 0.116
	const TIP := 0.030
	const PIT := 0.050
	var points := PackedVector2Array()
	var round_tip := maxf(TIP - inset, 0.0)
	var back := maxf(TIP, inset)
	for k in 4:
		var turn := PI * 0.25 + k * PI * 0.5
		for side: float in [-1.0, 1.0]:
			var corner := Vector2(REACH - back, side * (HALF - back))
			var start := -PI * 0.5 if side < 0.0 else 0.0
			for i in 5:
				points.append((corner + Vector2.from_angle(start + PI * 0.5 * i / 4.0) * round_tip).rotated(turn))
		for i in 7:
			var angle := PI * 1.5 - PI * 0.5 * i / 6.0
			points.append((Vector2.ONE * (HALF + PIT) + Vector2.from_angle(angle) * (PIT + inset)).rotated(turn))
	return points


## O anel de marfim torneado, com o filete de latão embutido no alto.
static func _ring() -> ArrayMesh:
	const MID := 0.281
	const BAND := 0.106
	var outside: Array[PackedVector3Array] = [_circle(MID + BAND, 0.0), _circle(MID + BAND - 0.001, 0.05)]
	var inside: Array[PackedVector3Array] = []
	for i in range(1, 9):
		var a := deg_to_rad(i * 10.0)
		outside.append(_circle(MID + cos(a) * BAND, 0.05 + sin(a) * 0.115))
		inside.push_front(_circle(MID - cos(a) * BAND, 0.05 + sin(a) * 0.115))
	outside.append(_circle(MID + 0.015, 0.1645))
	outside.append(_circle(MID + 0.013, 0.150))
	inside.push_front(_circle(MID - 0.015, 0.1645))
	inside.push_front(_circle(MID - 0.013, 0.150))
	inside.append(_circle(MID - BAND + 0.001, 0.05))
	inside.append(_circle(MID - BAND, 0.0))
	var ivory := Board.surface()
	Board.loft(ivory, outside)
	Board.loft(ivory, inside)
	var fillet := Board.surface()
	Board.loft(fillet, [_circle(MID + 0.0135, 0.155), _circle(MID + 0.008, 0.166),
		_circle(MID - 0.008, 0.166), _circle(MID - 0.0135, 0.155)] as Array[PackedVector3Array])
	var mesh := ArrayMesh.new()
	var bone := MaterialFactory3D.get_ivory().duplicate() as StandardMaterial3D
	bone.albedo_color = Color(0.92, 0.86, 0.74)
	Board._finish(mesh, ivory, bone)
	Board._finish(mesh, fillet, Board.brass())
	return mesh


static func _circle(radius: float, y: float) -> PackedVector3Array:
	var ring := PackedVector3Array()
	for i in 56:
		var dir := Vector2.from_angle(TAU * i / 56.0)
		ring.append(Vector3(dir.x * radius, y, dir.y * radius))
	return ring
