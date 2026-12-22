extends Token3D

## Disco do Reversi: uma metade preta e uma branca na mesma peça. Virar é girar
## de verdade, então a cor nova é a que já estava embaixo.

const RADIUS := 0.325
const HEIGHT := 0.20

## Do suporte até tocar a casa, e o balanço depois do toque.
const FLIGHT := 0.26
const FALL := 0.13
const ROCK := 0.18
const TURN := 0.32

const BLACK := Color(0.030, 0.032, 0.042)
const WHITE := Color(0.84, 0.81, 0.74)

static var _mesh: ArrayMesh
static var _mesh_tier := -1
static var _lacquer: StandardMaterial3D

## Lado voltado para cima: 1 preto, 2 branco.
var face := 1

var _turn_tween: Tween
var _start := Transform3D.IDENTITY


func _init() -> void:
	super()
	token_radius = RADIUS


func _apply_shape_and_material() -> void:
	mesh_instance.mesh = disc_mesh()
	mesh_instance.material_override = lacquer()
	_rest()
	_setup_contact_shadow()


func _mesh_base_y() -> float:
	return HEIGHT * 0.5


func get_visual_material() -> Material:
	return MaterialFactory3D.reversi_piece(face, "")


## O material chega de quem trata a peça como `Token3D`; aqui a outra cor já
## está na face de baixo.
func flip_180_visual(_material: Material, duration: float = TURN) -> void:
	turn_to(3 - face, Vector3.BACK, 0.0, duration)


## Vira para `side`, tombando no sentido de `away`: visto da jogada, cada disco
## cai para longe do que acabou de pousar.
func turn_to(side: int, away: Vector3, delay := 0.0, duration := TURN) -> void:
	_kill(_turn_tween)
	_rest()
	face = side
	var seconds := Quality3D.duration(duration)
	if seconds <= 0.0:
		_rest()
		return
	var from := mesh_instance.basis
	var axis := Vector3.UP.cross(away).normalized()
	_turn_tween = create_tween()
	_turn_tween.tween_method(_turn_step.bind(axis, from), 0.0, 1.0, seconds) \
		.set_delay(delay).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_turn_tween.tween_callback(_rest)


func _turn_step(t: float, axis: Vector3, from: Basis) -> void:
	mesh_instance.basis = Basis(axis, PI * t) * from
	# De pé, o disco precisa do raio inteiro acima da casa.
	mesh_instance.position.y = _mesh_base_y() + sin(PI * t) * (RADIUS + 0.10)


## Sai do suporte, chega sobre a casa, cai e balança até assentar. Devolve em
## quantos segundos ele toca o tabuleiro.
func arrive(from: Transform3D, target: Vector3, on_land: Callable) -> float:
	_kill(_move_tween)
	if Quality3D.reduced_motion():
		position = target
		on_land.call()
		return 0.0
	_start = from
	contact_shadow.hide()
	_flight_step(0.0, target)
	_move_tween = create_tween()
	_move_tween.tween_method(_flight_step.bind(target), 0.0, 1.0, FLIGHT) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_move_tween.tween_property(self, "position:y", target.y, FALL) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_move_tween.tween_callback(contact_shadow.show)
	_move_tween.tween_callback(on_land)
	_move_tween.tween_method(_rock_step, 0.0, 1.0, ROCK)
	_move_tween.tween_callback(_rest)
	return FLIGHT + FALL


func _flight_step(t: float, target: Vector3) -> void:
	var origin := _start.origin - Vector3.UP * _mesh_base_y()
	position = origin.lerp(target + Vector3.UP * 0.6, t) + Vector3.UP * sin(PI * t) * 0.5
	mesh_instance.basis = Basis(_start.basis.get_rotation_quaternion().slerp(
		_resting(face).get_rotation_quaternion(), smoothstep(0.0, 0.9, t)))


## Moeda assentando: a borda que toca a casa gira enquanto o ângulo morre.
func _rock_step(t: float) -> void:
	var tilt := 0.16 * (1.0 - t) * (1.0 - t)
	var around := t * TAU * 0.9
	mesh_instance.basis = Basis(Vector3(cos(around), 0.0, sin(around)), tilt) * _resting(face)
	mesh_instance.position.y = _mesh_base_y() + sin(tilt) * RADIUS


## Desliza até outra casa com um salto baixo. Usado na contagem final.
func glide_to(target: Vector3, delay: float, duration: float, height := 0.35) -> void:
	_kill(_turn_tween)
	_rest()
	if delay <= 0.0 or Quality3D.reduced_motion():
		jump_to(target, height, duration)
		return
	_turn_tween = create_tween()
	_turn_tween.tween_callback(jump_to.bind(target, height, duration)).set_delay(delay)


func _rest() -> void:
	mesh_instance.basis = _resting(face)
	mesh_instance.position.y = _mesh_base_y() + _lift


static func _resting(side: int) -> Basis:
	return Basis.IDENTITY if side == 1 else Basis(Vector3.RIGHT, PI)


## Uma laca só para as duas cores: quem pinta é o vértice, e cada disco custa
## uma chamada de desenho.
static func lacquer() -> StandardMaterial3D:
	if _lacquer == null:
		_lacquer = MaterialFactory3D.reversi_piece(2, "").duplicate()
		_lacquer.albedo_color = Color.WHITE
		_lacquer.vertex_color_use_as_albedo = true
		_lacquer.vertex_color_is_srgb = true
		_lacquer.roughness = 0.30
		_lacquer.rim = 0.10
		_lacquer.clearcoat_enabled = true
		_lacquer.clearcoat = 0.7
		_lacquer.clearcoat_roughness = 0.12
	return _lacquer


static func disc_mesh() -> ArrayMesh:
	if _mesh != null and _mesh_tier == Quality3D.tier():
		return _mesh
	_mesh_tier = Quality3D.tier()
	# Metade de cima, do centro à borda: raio, altura e inclinação da normal. O
	# topo é levemente abaulado para a luz correr por ele em vez de apagar.
	var bevel := 0.042
	var crown := 0.014
	var shoulder := HEIGHT * 0.5 - crown - bevel
	var ring: Array[Vector3] = [Vector3(0.0, HEIGHT * 0.5, 0.0)]
	for step in 3:
		var u := (step + 1) / 3.0
		ring.append(Vector3((RADIUS - bevel) * u, HEIGHT * 0.5 - crown * u * u, 0.10 * u))
	for step in 6:
		var angle := lerpf(0.10, PI * 0.5, (step + 1) / 6.0)
		ring.append(Vector3(RADIUS - bevel + bevel * sin(angle), shoulder + bevel * cos(angle), angle))
	ring.append(Vector3(RADIUS, 0.0, PI * 0.5))

	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var segments := Quality3D.radial_segments(44)
	for side in 2:
		var up := 1.0 if side == 0 else -1.0
		var base := vertices.size()
		for point in ring:
			for s in segments + 1:
				var a := TAU * s / segments
				vertices.append(Vector3(point.x * cos(a), point.y * up, point.x * sin(a)))
				normals.append(Vector3(sin(point.z) * cos(a), cos(point.z) * up, sin(point.z) * sin(a)))
				colors.append(BLACK if side == 0 else WHITE)
		for row in ring.size() - 1:
			for s in segments:
				var a := base + row * (segments + 1) + s
				var b := a + segments + 1
				var quad := [a, b, a + 1, a + 1, b, b + 1] if side == 0 else [a, a + 1, b, a + 1, b + 1, b]
				for i in quad:
					indices.append(i)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	_mesh = ArrayMesh.new()
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return _mesh
