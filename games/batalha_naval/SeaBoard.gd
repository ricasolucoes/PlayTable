extends Board3D

## O material é local a cada mapa. As duas malhas instanciadas e o picker
## continuam sendo os do Board3D, inclusive durante a mira e o arrasto.
const WATER := preload("res://games/batalha_naval/sea.gdshader")
const OFF := Vector2i(-1, -1)

var _sea: ShaderMaterial
var _axes: Array[Label3D] = []
var _scan: Tween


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
		frame_mesh.material_override = flat_material(Color("153852"))
		inlay_mesh.material_override = flat_material(Color("58acc0"))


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
		label.pixel_size = rim * 0.66 / label.font_size
		label.outline_size = 0
		label.shaded = false
		label.modulate = Color("c8edf5")
		label.rotation.x = -PI * 0.5
		label.position = get_cell_position_3d(i - cols, 0) if row else get_cell_position_3d(0, i)
		if row:
			label.position.x = -(cols * cell_size + rim) * 0.5
		else:
			label.position.z = -(rows * cell_size + rim) * 0.5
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
		_axes[i].modulate = UIKit.OURO if active else Color("c8edf5")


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
