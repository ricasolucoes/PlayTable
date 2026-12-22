extends Node3D

## A bandeja do Nim: moldura de mogno, uma fileira de encaixes por pilha e a
## plaqueta com a letra e quantos palitos restam nela.

const STICK_RADIUS := 0.17
const LIFT := Vector3(0.0, 0.5, 0.26)
const FLOOR := 0.05
const PLAQUE := 0.72
const PAD := 0.24
const WALL := 0.2

## Profundidade reservada ao monte de cada lado da bandeja.
const PILE := 0.78

var rows: Array[Node3D] = []
var stick_length := 1.1
var row_size := Vector2.ZERO
var spacing := 0.9

var _outer := Vector2.ZERO
var _labels: Array[Label3D] = []


func build(initial: Array[int]) -> void:
	var most: int = maxi(initial.max(), 5)
	spacing = clampf(4.6 / most, 0.68, 0.92)
	var depth := clampf(5.6 / initial.size(), 1.16, 1.42)
	stick_length = depth - 0.3
	row_size = Vector2(PLAQUE + most * spacing + 0.3, depth - 0.08)
	_outer = Vector2(row_size.x + PAD, depth * initial.size() + PAD) + Vector2.ONE * WALL * 2.0
	_box(Vector3(_outer.x, 0.16, _outer.y), Vector3(0, -0.09, 0), MaterialFactory3D.get_wood_walnut(), 0.06)
	for side in [-1.0, 1.0]:
		_box(Vector3(_outer.x, 0.34, WALL), Vector3(0, 0.05, side * (_outer.y - WALL) * 0.5),
			MaterialFactory3D.get_wood_mahogany(), 0.07)
		_box(Vector3(WALL, 0.34, _outer.y), Vector3(side * (_outer.x - WALL) * 0.5, 0.05, 0),
			MaterialFactory3D.get_wood_mahogany(), 0.07)
	for h in initial.size():
		var row := Node3D.new()
		row.name = "Heap_%d" % h
		row.position.z = (h - (initial.size() - 1) * 0.5) * depth
		add_child(row)
		rows.append(row)
		_box(Vector3(row_size.x, 0.05, row_size.y), Vector3(0, 0.005, 0), _matte(Color("8a5a34"), MaterialFactory3D.get_wood_maple().albedo_texture), 0.02, row)
		for i in initial[h]:
			var place := slot(i)
			_box(Vector3(STICK_RADIUS * 2.1, 0.02, stick_length + 0.06), Vector3(place.x, 0.03, 0),
				_matte(Color("1d100a")), 0.009, row)
		_plaque(row, h)


func _plaque(row: Node3D, h: int) -> void:
	var x := -row_size.x * 0.5 + PLAQUE * 0.5 + 0.06
	_box(Vector3(PLAQUE - 0.12, 0.06, row_size.y - 0.2), Vector3(x, 0.05, 0), _matte(Color("1d100a")), 0.025, row)
	for line in 2:
		var label := Label3D.new()
		label.text = String.chr(65 + h)
		label.font_size = 96 if line else 60
		label.pixel_size = 0.0052
		label.outline_size = 0
		label.modulate = Color("fff6db") if line else Color("ffda88")
		label.rotation.x = -PI * 0.5
		label.position = Vector3(x, 0.09, 0.17 if line else -0.27)
		row.add_child(label)
		if line:
			_labels.append(label)


func show_counts(heaps: Array[int]) -> void:
	for h in mini(heaps.size(), _labels.size()):
		_labels[h].text = str(heaps[h])


## Onde o palito `i` repousa, no espaço da fileira.
func slot(i: int) -> Vector3:
	return Vector3(-row_size.x * 0.5 + PLAQUE + 0.12 + (i + 0.5) * spacing, FLOOR + STICK_RADIUS, 0.0)


func nearest(x: float, count: int) -> int:
	return clampi(roundi((x - slot(0).x) / spacing), 0, count - 1)


func row_has(point: Vector3) -> bool:
	return absf(point.x) <= row_size.x * 0.5 and absf(point.z) <= row_size.y * 0.5 + 0.04


## Palito deitado no monte, em camadas de doze, com um leve desalinho.
func rest(i: int, mine: bool) -> Transform3D:
	var side := 1.0 if mine else -1.0
	var turn := deg_to_rad(62.0 + fposmod(i * 37.0, 20.0)) * side
	# Cresce do meio para as pontas.
	var step := ((i % 12) + 1) / 2 * (1 if i % 2 else -1)
	var x := step * (_outer.x - 1.5) / 12.0
	return Transform3D(Basis(Vector3.UP, turn),
		Vector3(x, STICK_RADIUS - 0.17 + (i % 2) * 0.12 + (i / 12) * 0.34, side * (_outer.y + PILE) * 0.5))


func footprint() -> Vector2:
	return Vector2(_outer.x * 0.92, _outer.y + PILE * 2.0)


static func make_stick(length: float) -> Node3D:
	var stick := Node3D.new()
	_turned(stick, STICK_RADIUS, length - 0.16, 0.0, _bamboo(Color("e3bd78")))
	for z in [-0.17, 0.2]:
		_turned(stick, STICK_RADIUS * 1.05, 0.035, z * length, _bamboo(Color("a87838")))
	for side in [-1.0, 1.0]:
		_turned(stick, STICK_RADIUS * 1.08, 0.13, side * (length * 0.5 - 0.075), _brass())
	return stick


## Palito escolhido fica dourado por inteiro: a altura sozinha some de cima.
static func mark(stick: Node3D, on: bool) -> void:
	for part: MeshInstance3D in stick.get_children():
		part.material_overlay = _picked() if on else null


static func _picked() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(1.0, 0.72, 0.16, 0.42)
	return material


## O latão metálico reflete o salão escuro e sai preto visto de cima.
static func _brass() -> StandardMaterial3D:
	var material := _bamboo(Color("b97a24"))
	material.metallic = 0.25
	material.roughness = 0.3
	return material


static func _matte(tint: Color, texture: Texture2D = null) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = tint
	material.albedo_texture = texture
	material.roughness = 1.0
	material.metallic_specular = 0.1
	return material


static func _turned(parent: Node3D, radius: float, length: float, z: float, material: Material) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = length
	mesh.radial_segments = 20
	mesh.rings = 1
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = material
	part.rotation.x = PI * 0.5
	part.position.z = z
	parent.add_child(part)


static func _bamboo(tint: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = tint
	material.roughness = 0.38
	return material


func _box(size: Vector3, at: Vector3, material: Material, radius: float, parent: Node3D = self) -> void:
	var part := MeshInstance3D.new()
	part.mesh = MeshBuilder3D.rounded_box(size, radius)
	part.material_override = material
	part.position = at
	parent.add_child(part)
