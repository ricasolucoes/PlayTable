extends Node3D

## Tabuleiro torneado do Resta Um: disco de mogno com 33 cavidades, canaleta em
## volta para as esferas capturadas e aros de latão.

const WOOD := preload("res://games/solitario/peg_board.gdshader")
const GLASS := preload("res://games/solitario/peg_marble.gdshader")

const TOP := 0.22
const FIELD := 2.72
const GUTTER := 3.02
const OUTER := 3.50
const GUTTER_DEPTH := 0.15
const HOLE := 0.30
const HOLE_DEPTH := 0.14

## Lugares na canaleta, metade de cada lado da borda de perto.
const SLOTS := 32

var glass := ShaderMaterial.new()


func build(cell: float, to_light: Vector3) -> void:
	glass.shader = GLASS
	glass.set_shader_parameter("to_light", to_light)

	var wood := ShaderMaterial.new()
	wood.shader = WOOD
	wood.set_shader_parameter("wood", MaterialFactory3D.get_wood_mahogany().albedo_texture)
	wood.set_shader_parameter("cell", cell)
	wood.set_shader_parameter("hole", HOLE)
	wood.set_shader_parameter("depth", HOLE_DEPTH)
	wood.set_shader_parameter("top", TOP)
	wood.set_shader_parameter("to_light", to_light)

	var profile := PackedVector2Array([Vector2(OUTER - 0.14, 0.0), Vector2(OUTER - 0.02, 0.07),
		Vector2(OUTER, 0.14), Vector2(OUTER - 0.04, TOP + 0.01), Vector2(GUTTER + 0.31, TOP + 0.01)])
	for i in range(1, 12):
		var a := PI * i / 12.0
		profile.append(Vector2(GUTTER + cos(a) * 0.29, TOP - sin(a) * GUTTER_DEPTH))
	profile.append(Vector2(FIELD, TOP))
	_add(MeshBuilder3D.revolve(profile, 96), wood)

	var brass := StandardMaterial3D.new()
	brass.albedo_color = Color(0.80, 0.58, 0.24)
	brass.metallic = 0.55
	brass.roughness = 0.30
	_ring(OUTER - 0.15, OUTER - 0.03, brass)
	_ring(FIELD - 0.035, FIELD + 0.015, brass)


func _ring(inner: float, outer: float, material: Material) -> void:
	var torus := TorusMesh.new()
	torus.inner_radius = inner
	torus.outer_radius = outer
	torus.rings = 96
	torus.ring_segments = 12
	_add(torus, material).position.y = TOP


func _add(mesh: Mesh, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	add_child(node)
	return node


## Ponto da canaleta a `angle` da borda de perto, positivo para a direita.
static func gutter_point(angle: float) -> Vector3:
	return Vector3(sin(angle) * GUTTER, TOP - GUTTER_DEPTH + 0.005, cos(angle) * GUTTER)


static func slot_angle(side: int, index: int) -> float:
	return side * (index + 0.5) * TAU / SLOTS
