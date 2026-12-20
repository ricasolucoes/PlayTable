extends SubViewportContainer

## Um copo por assento. Antes da conferência o cliente sequer cria os dados
## ocultos. A projeção ortogonal conserva o tamanho de cada face legível.
const DIE := preload("res://shared/3d/Dice3D.tscn")
var _cup := Node3D.new()
var _stage := SubViewport.new()
var _shown := false
var _motion: Tween
var _camera := Camera3D.new()


func _ready() -> void:
	stretch = true
	mouse_filter = MOUSE_FILTER_IGNORE
	_stage.transparent_bg = true
	_stage.own_world_3d = true
	if RenderingServer.get_current_rendering_method() != "gl_compatibility":
		_stage.msaa_3d = Viewport.MSAA_2X
	_stage.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_stage)
	_stage.add_child(_camera)
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.position = Vector3(0, 7.6, 5.8)
	_camera.look_at(Vector3(0, 0.58, 0))
	resized.connect(_fit)
	_fit()
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-57, -28, -12)
	key.light_energy = 1.55
	_stage.add_child(key)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-35, 135, 0)
	fill.light_energy = 0.65
	_stage.add_child(fill)
	_stage.add_child(_cup)
	_band(0.58, 0.82, 1.22, 0.65, Color("963b22"), 0.13)
	_band(0.60, 0.62, 0.09, 1.24, Color("f7c05b"), 0.53)
	_band(0.51, 0.51, 0.025, 1.30, Color("582519"), 0.15)
	_band(0.685, 0.71, 0.09, 0.71, Color("e99b36"), 0.46)
	_band(0.81, 0.85, 0.11, 0.09, Color("ffc764"), 0.52)
	_band(0.77, 0.78, 0.035, 0.26, Color("f4ac41"), 0.50)


func _fit() -> void:
	_camera.size = maxf(2.44, 4.65 * size.y / maxf(size.x, 1.0))
	if _stage.render_target_update_mode != SubViewport.UPDATE_ALWAYS:
		_still()


func _still() -> void:
	_stage.render_target_update_mode = SubViewport.UPDATE_ONCE


func _band(top: float, bottom: float, height: float, y: float, color: Color, metal: float) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	mesh.radial_segments = 36
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.metallic = metal
	mat.roughness = 0.4
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = mat
	part.position.y = y
	_cup.add_child(part)


func shake() -> void:
	if not WalletService.animations_enabled():
		_still()
		return
	_stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_motion = create_tween()
	for i in 6:
		var side := 1.0 if i % 2 == 0 else -1.0
		_motion.tween_property(_cup, "rotation:z", 0.19 * side, 0.085)
		_motion.parallel().tween_property(_cup, "position:x", 0.34 * side, 0.085)
	_motion.tween_property(_cup, "rotation:z", 0, 0.11)
	_motion.parallel().tween_property(_cup, "position:x", 0, 0.11)
	_motion.tween_callback(_still)


func reveal(values: Array, animate: bool) -> void:
	if _shown:
		return
	_shown = true
	accessibility_name = str(values)
	var move := animate and WalletService.animations_enabled()
	if _motion:
		_motion.kill()
	if move:
		_stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		_motion = create_tween().set_parallel()
		_motion.tween_property(_cup, "position", Vector3(0.7, 3.8, -1.5), 0.44).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		_motion.tween_property(_cup, "rotation:z", -0.5, 0.44)
		_motion.chain().tween_callback(_cup.hide)
		_motion.chain().tween_interval(0.65)
		_motion.chain().tween_callback(_still)
	else:
		_cup.hide()
		_still()
	for i in values.size():
		var die := DIE.instantiate() as Dice3D
		die.dice_size = 0.71
		_stage.add_child(die)
		var pos := Vector3((i - (values.size() - 1) * 0.5) * 0.86, 0.42, 0)
		if move:
			die.position = Vector3(pos.x * 0.27, 0.42, 0)
			die.scale = Vector3.ONE * 0.25
			var spread := create_tween().set_parallel()
			spread.tween_property(die, "position:x", pos.x, 0.47).set_delay(0.17)
			spread.tween_property(die, "scale", Vector3.ONE, 0.40).set_delay(0.17)
			spread.tween_callback(die.roll.bind(values[i], 0.54 + 0.04 * i)).set_delay(0.17)
		else:
			die.position = pos
			die.set_value_immediate(values[i])
