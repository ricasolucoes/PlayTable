extends Node3D

## Peça torneada do gamão. O nó fica na casa que a peça ocupa; quem sobe com o
## toque é o corpo, para a posição continuar dizendo de que pilha ela é.

const RADIUS := 0.235
const HEIGHT := 0.13
const LIFT := 0.26

static var _mesh: ArrayMesh
static var _ring: TorusMesh
static var _materials: Dictionary = {}

var player := 1
var body := MeshInstance3D.new()
var _lift: Tween


static func make(owner_player: int) -> Node3D:
	var piece: Node3D = load("res://games/gamao/Checker.gd").new()
	piece.player = owner_player
	return piece


func _init() -> void:
	if _mesh == null:
		_build_shared()
	body.mesh = _mesh
	add_child(body)
	var inlay := MeshInstance3D.new()
	inlay.mesh = _ring
	inlay.position.y = HEIGHT * 0.86
	inlay.scale.y = 0.5
	inlay.name = "Filete"
	body.add_child(inlay)


func _ready() -> void:
	body.material_override = _materials[player]
	(body.get_node("Filete") as MeshInstance3D).material_override = _materials[player + 2]


static func _build_shared() -> void:
	var profile := PackedVector2Array()
	for p: Vector2 in [
		Vector2(0.90, 0.0), Vector2(0.97, 0.08), Vector2(1.0, 0.28), Vector2(1.0, 0.68),
		Vector2(0.97, 0.90), Vector2(0.90, 1.0), Vector2(0.80, 1.0), Vector2(0.74, 0.86),
		Vector2(0.66, 0.80), Vector2(0.60, 0.88), Vector2(0.46, 0.92), Vector2(0.38, 0.78),
		Vector2(0.20, 0.70), Vector2(0.04, 0.68),
	]:
		profile.append(Vector2(p.x * RADIUS, p.y * HEIGHT))
	_mesh = MeshBuilder3D.revolve(profile, 40)
	_ring = TorusMesh.new()
	_ring.inner_radius = RADIUS * 0.63
	_ring.outer_radius = RADIUS * 0.73
	_ring.rings = 32
	_ring.ring_segments = 6
	_materials[1] = _varnish(Color("f0dfbd"), 0.30)
	_materials[2] = _varnish(Color("1d1614"), 0.24)
	_materials[3] = _varnish(Color("8a5a30"), 0.40)
	_materials[4] = _varnish(Color("c79a55"), 0.34)


static func _varnish(color: Color, roughness: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	mat.clearcoat_enabled = true
	mat.clearcoat = 0.4
	mat.clearcoat_roughness = 0.2
	return mat


## Quantas peças há na pilha, gravado na de cima.
func engrave(amount: int) -> void:
	var label := Label3D.new()
	label.text = str(amount)
	label.font_size = 64
	label.pixel_size = 0.0050
	label.outline_size = 14
	label.modulate = Color("2a1710") if player == 1 else Color("fff0cf")
	label.outline_modulate = Color("f0dfbd") if player == 1 else Color("1d1614")
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.position.y = HEIGHT + 0.03
	body.add_child(label)


func set_lift(up: bool) -> void:
	if _lift != null and _lift.is_valid():
		_lift.kill()
	var goal := LIFT if up else 0.0
	if not is_inside_tree() or not WalletService.animations_enabled():
		body.position.y = goal
		return
	_lift = create_tween()
	_lift.tween_property(body, "position:y", goal, 0.14).set_trans(Tween.TRANS_BACK if up else Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


## Voo em arco de onde a peça estava até onde este nó deve ficar.
func fly(from: Vector3, to: Vector3, tilt_from: float, tilt_to: float, height: float, seconds: float, delay := 0.0) -> void:
	position = from
	rotation.x = tilt_from
	var step := func(t: float) -> void:
		position = from.lerp(to, t) + Vector3.UP * (4.0 * height * t * (1.0 - t))
		rotation.x = lerpf(tilt_from, tilt_to, t)
	var flight := create_tween()
	if delay > 0.0:
		flight.tween_interval(delay)
	flight.tween_method(step, 0.0, 1.0, Quality3D.duration(seconds)).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	flight.tween_property(body, "scale", Vector3(1.05, 0.82, 1.05), 0.05)
	flight.tween_property(body, "scale", Vector3.ONE, 0.09)
