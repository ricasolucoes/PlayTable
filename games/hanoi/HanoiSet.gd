extends RefCounted

## Marcenaria da torre: base, pinos e discos. As medidas mudam com a orientação
## da tela, porque em retrato sobra altura e em paisagem sobra largura.

const BASE_Y := 0.52

## O nome do pino é a letra, igual em todos os idiomas.
const PEG_LETTERS := ["A", "B", "C"]

var spacing := 2.0
var disk_radius := 0.96
var peg_height := 5.3

static var _materials: Dictionary = {}


func measure(wide: bool) -> void:
	spacing = 3.7 if wide else 2.0
	disk_radius = 1.65 if wide else 0.96
	peg_height = 3.0 if wide else 5.3


func size() -> Vector2:
	return Vector2(spacing * 2.0 + disk_radius * 2.0 + 0.32, disk_radius * 2.0 + 0.42)


func disk_height(count: int) -> float:
	return minf(0.68, (peg_height - 0.55) / float(count))


func lift_y() -> float:
	return BASE_Y + peg_height + 0.12


func build_base(root: Node3D) -> void:
	var area := size()
	var shadow := PlaneMesh.new()
	shadow.size = area * Vector2(1.16, 1.45)
	_add(root, shadow, Vector3(0, -0.01, 0.1), MaterialFactory3D.get_contact_shadow())
	_add(root, MeshBuilder3D.rounded_box(Vector3(area.x, 0.16, area.y), 0.05, 5),
		Vector3(0, 0.08, 0), wood(MaterialFactory3D.get_wood_ebony()))
	_add(root, MeshBuilder3D.rounded_box(Vector3(area.x - 0.12, 0.38, area.y - 0.12), 0.07, 6),
		Vector3(0, 0.30, 0), wood(MaterialFactory3D.get_wood_mahogany(), 1.7))
	for i in 3:
		var plate := _lathe(0.0, disk_radius + 0.03, 0.03, 0.012)
		_add(root, plate, Vector3((i - 1) * spacing, 0.49, 0), brass())
		var letter := Label3D.new()
		letter.text = PEG_LETTERS[i]
		letter.font_size = 72
		letter.pixel_size = 0.0055
		letter.modulate = TableStyle.GOLD
		letter.outline_size = 0
		letter.position = Vector3((i - 1) * spacing, 0.30, area.y * 0.5 - 0.05)
		root.add_child(letter)


func build_peg(root: Node3D, x: float) -> void:
	var h := peg_height
	var profile := PackedVector2Array([
		Vector2(0.24, 0.0), Vector2(0.24, 0.03), Vector2(0.15, 0.09), Vector2(0.105, 0.14),
		Vector2(0.10, h - 0.30), Vector2(0.15, h - 0.27), Vector2(0.15, h - 0.23), Vector2(0.09, h - 0.20),
	])
	for step in 9:
		var angle := lerpf(-1.05, PI * 0.5, step / 8.0)
		profile.append(Vector2(cos(angle) * 0.135, h - 0.10 + sin(angle) * 0.11))
	_add(root, MeshBuilder3D.revolve(profile, Quality3D.radial_segments(28)), Vector3(x, BASE_Y, 0), brass())


func build_disk(size_index: int, count: int) -> Node3D:
	var root := Node3D.new()
	root.name = "Disk_%d" % size_index
	var radius := radius_of(size_index, count)
	var h := disk_height(count)
	_add(root, _lathe(0.13, radius, h * 0.97, minf(h * 0.26, 0.12)), Vector3.ZERO, _disk_material(size_index))
	# Bucha metálica do furo: disco de metal leva a de ébano, para não sumir.
	var ring := _lathe(0.115, 0.19, h * 0.97 + 0.012, 0.01)
	_add(root, ring, Vector3.ZERO, wood(MaterialFactory3D.get_wood_ebony()) if size_index in [3, 6] else brass())
	return root


## Silhueta do disco no lugar em que ele vai pousar.
func build_ghost() -> MeshInstance3D:
	var ghost := MeshInstance3D.new()
	var body := CylinderMesh.new()
	body.top_radius = 1.0
	body.bottom_radius = 1.0
	body.height = 1.0
	body.radial_segments = Quality3D.radial_segments(40)
	ghost.mesh = body
	ghost.material_override = _ghost_material()
	ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ghost.hide()
	return ghost


static func _ghost_material() -> Material:
	if not _materials.has("ghost"):
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(TableStyle.CREAM, 0.38)
		_materials["ghost"] = mat
	return _materials["ghost"]


func radius_of(size_index: int, count: int) -> float:
	return lerpf(disk_radius * 0.42, disk_radius, float(size_index - 1) / float(maxi(count - 1, 1)))


static func _lathe(hole: float, radius: float, h: float, bevel: float) -> ArrayMesh:
	var profile := PackedVector2Array()
	if hole > 0.0:
		profile.append(Vector2(hole, 0.02))
	profile.append(Vector2(maxf(hole, 0.001), 0.0))
	for step in 6:
		var a := -PI * 0.5 + PI * 0.5 * step / 5.0
		profile.append(Vector2(radius - bevel + cos(a) * bevel, bevel + sin(a) * bevel))
	for step in 6:
		var a := PI * 0.5 * step / 5.0
		profile.append(Vector2(radius - bevel + cos(a) * bevel, h - bevel + sin(a) * bevel))
	profile.append(Vector2(maxf(hole, 0.001), h))
	if hole > 0.0:
		profile.append(Vector2(hole, 0.02))
	return MeshBuilder3D.revolve(profile, Quality3D.radial_segments(56))


static func _add(root: Node3D, mesh: Mesh, at: Vector3, material: Material) -> void:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = at
	node.material_override = material
	root.add_child(node)


## Vizinhos na pilha alternam claro e escuro, madeira, metal e pedra: a ordem se
## lê pela largura e pelo material, sem depender da cor.
static func _disk_material(size_index: int) -> Material:
	match size_index:
		1: return wood(MaterialFactory3D.get_ivory())
		2: return wood(MaterialFactory3D.get_wood_ebony())
		3: return brass()
		4: return wood(MaterialFactory3D.get_wood_mahogany())
		5: return wood(MaterialFactory3D.get_marble_white())
		6: return _metal("bronze", Color(0.72, 0.36, 0.20))
		7: return wood(MaterialFactory3D.get_wood_maple())
		_: return wood(MaterialFactory3D.get_marble_black())


static func brass() -> Material:
	return _metal("brass", Color(1.0, 0.76, 0.34))


## Metal puro só reflete, e o ambiente desta mesa é escuro: o latão saía preto.
static func _metal(key: String, color: Color) -> Material:
	if not _materials.has(key):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.metallic = 0.72
		mat.metallic_specular = 0.7
		mat.roughness = 0.24
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = 0.10
		_materials[key] = mat
	return _materials[key]


## Triplanar local: no espaço do mundo o veio escorregava pelo disco em voo.
static func wood(source: StandardMaterial3D, light := 1.25) -> Material:
	var key := [source, light]
	if not _materials.has(key):
		var mat := source.duplicate() as StandardMaterial3D
		mat.uv1_triplanar = true
		mat.uv1_world_triplanar = false
		mat.albedo_color = Color(light, light, light)
		mat.normal_scale = 0.22
		_materials[key] = mat
	return _materials[key]
