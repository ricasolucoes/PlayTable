extends Board3D

## O material é local a cada mapa. As duas malhas instanciadas e o picker
## continuam sendo os do Board3D, inclusive durante a mira e o arrasto.
const WATER := preload("res://games/batalha_naval/sea.gdshader")
const OFF := Vector2i(-1, -1)
## A borda do tanque passa da lâmina d'água: é ela que faz sombra na mesa.
const RIM_TOP := 0.13
const ENGRAVING := Color("e9c583")

static var _wood: StandardMaterial3D
static var _metal: StandardMaterial3D

var _sea: ShaderMaterial
var _axes: Array[Label3D] = []
var _scan: Tween
var _rim: Node3D


func _build_tiles() -> void:
	super._build_tiles()
	if board_style != "ocean_radar":
		return
	_sea = ShaderMaterial.new()
	_sea.shader = WATER
	_sea.set_shader_parameter("motion", not Quality3D.reduced_motion() and Quality3D.tier() > Quality3D.Tier.LOW)
	_sea.set_shader_parameter("allied", name == "FleetBoard")
	for tiles in [_mm_light, _mm_dark]:
		tiles.material_override = _sea
		tiles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# A água cobre a face inteira. A grade é suavizada pelo shader.
	(_mm_light.multimesh.mesh as BoxMesh).size.x = cell_size
	(_mm_light.multimesh.mesh as BoxMesh).size.z = cell_size
	_build_axes()


func _build_frame() -> void:
	super._build_frame()
	if board_style == "ocean_radar":
		frame_mesh.material_override = _mahogany()
		inlay_mesh.material_override = _brass()
		_build_rim()


## Quatro réguas de mogno, filete de latão junto da água e cantoneiras com
## parafuso, como as caixas de carta náutica.
func _build_rim() -> void:
	if _rim:
		_rim.queue_free()
	_rim = Node3D.new()
	add_child(_rim)
	var side := Tokens3D.BOARD_FRAME_WIDTH
	var sea := Vector2(cols, rows) * cell_size
	var tall := RIM_TOP + 0.10
	var y := RIM_TOP - tall * 0.5
	for way: float in [-1.0, 1.0]:
		_part(MeshBuilder3D.rounded_box(Vector3(sea.x + side * 2.0, tall, side), 0.045, 4),
			Vector3(0, y, way * (sea.y + side) * 0.5), _mahogany())
		_part(MeshBuilder3D.rounded_box(Vector3(side, tall, sea.y + 0.02), 0.045, 4),
			Vector3(way * (sea.x + side) * 0.5, y, 0), _mahogany())
		_part(_slab(Vector3(sea.x + 0.07, 0.03, 0.035)), Vector3(0, RIM_TOP - 0.004, way * (sea.y + 0.035) * 0.5), _brass())
		_part(_slab(Vector3(0.035, 0.03, sea.y)), Vector3(way * (sea.x + 0.035) * 0.5, RIM_TOP - 0.004, 0), _brass())
	var screw := SphereMesh.new()
	screw.radius = side * 0.13
	screw.height = side * 0.12
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			var corner := Vector3(x * (sea.x + side) * 0.5, RIM_TOP, z * (sea.y + side) * 0.5)
			_part(MeshBuilder3D.rounded_box(Vector3(side * 0.78, 0.024, side * 0.78), 0.011, 3), corner, _brass())
			_part(screw, corner + Vector3.UP * 0.014, _mahogany())


func _slab(size: Vector3) -> BoxMesh:
	var box := BoxMesh.new()
	box.size = size
	return box


func _part(mesh: Mesh, at: Vector3, material: Material) -> void:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = at
	node.material_override = material
	_rim.add_child(node)


static func _mahogany() -> StandardMaterial3D:
	if _wood == null:
		# A textura não emenda: repetida menos vezes, a costura sai da moldura.
		_wood = MaterialFactory3D.get_wood_mahogany().duplicate()
		_wood.uv1_scale = Vector3.ONE * 0.115
		_wood.uv1_offset = Vector3.ONE * 0.5
		# Verniz fosco: o reflexo da luz apagava a letra gravada.
		_wood.metallic_specular = 0.12
		_wood.roughness = 0.8
		_wood.clearcoat_enabled = false
	return _wood


## Sem reflexo do cenário o metal puro sai preto; meio metálico guarda a cor.
static func _brass() -> StandardMaterial3D:
	if _metal == null:
		_metal = StandardMaterial3D.new()
		_metal.albedo_color = Color("c4954a")
		_metal.metallic = 0.45
		_metal.roughness = 0.34
	return _metal


static func flat_material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	return mat


func _build_axes() -> void:
	for label in _axes:
		label.queue_free()
	_axes.clear()
	var rim := Tokens3D.BOARD_FRAME_WIDTH
	for i in rows + cols:
		var row := i >= cols
		var label := Label3D.new()
		label.text = String.chr(65 + i - cols) if row else str(i + 1)
		label.font_size = 64
		label.pixel_size = rim * 0.74 / label.font_size
		label.outline_size = 10
		label.outline_modulate = Color("1f0d08")
		label.shaded = false
		label.modulate = ENGRAVING
		label.rotation.x = -PI * 0.5
		label.position = get_cell_position_3d(i - cols, 0) if row else get_cell_position_3d(0, i)
		if row:
			label.position.x = -(cols * cell_size + rim) * 0.5
		else:
			label.position.z = -(rows * cell_size + rim) * 0.5
		label.position.y = RIM_TOP + 0.006
		add_child(label)
		_axes.append(label)


func align_water() -> void:
	_sea.set_shader_parameter("origin", Vector2(global_position.x, global_position.z))
	_sea.set_shader_parameter("pitch", cell_size * scale.x)


func aim(cell: Vector2i, blocked: bool = false) -> void:
	_sea.set_shader_parameter("target", Vector2(cell.y, cell.x))
	_sea.set_shader_parameter("blocked", blocked)
	for i in _axes.size():
		var active := cell != OFF and (i == cell.y or i == cols + cell.x)
		_axes[i].modulate = Color.WHITE if active else ENGRAVING


func mark_last(cell: Vector2i) -> void:
	_sea.set_shader_parameter("last", Vector2(cell.y, cell.x))


func sweep() -> void:
	if _scan:
		_scan.kill()
	_sea.set_shader_parameter("scan", -1.0)
	if Quality3D.reduced_motion():
		return
	_scan = create_tween()
	_scan.tween_method(func(radius: float) -> void:
		_sea.set_shader_parameter("scan", radius)
	, 0.0, 13.0, 0.62)
	_scan.tween_callback(_sea.set_shader_parameter.bind("scan", -1.0))


## Usa o plano das casas, sem deslocar a seleção pela altura do navio.
func screen_cell(camera: Camera3D, point: Vector2) -> Vector2i:
	var plane := Plane(Vector3.UP, to_global(Vector3.UP * Tokens3D.TILE_THICKNESS).y)
	var hit = plane.intersects_ray(camera.project_ray_origin(point), camera.project_ray_normal(point))
	return world_to_cell(hit) if hit != null else OFF
