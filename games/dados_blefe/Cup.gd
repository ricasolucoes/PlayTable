extends SubViewportContainer

## Um copo de couro por assento. Antes da conferência o cliente sequer cria os
## dados ocultos. A projeção ortogonal conserva o tamanho de cada face, e a
## câmera sobe para olhar os dados quase de cima quando o copo sai.
const DIE := preload("res://shared/3d/Dice3D.tscn")
const SCREEN := preload("res://shared/social/party/PartyScreen.gd")
const SIDE := 0.78
const PITCH := 0.98

## Seu copo descansa tombado ao lado dos dados em vez de sair de cena.
var resting := false
## Folga em volta do copo; a tela de entrada o mostra menor que a área.
var margin := 1.0
var dice: Array[Dice3D] = []

var _cup := Node3D.new()
var _stage := SubViewport.new()
var _shown := false
var _motion: Tween
var _camera := Camera3D.new()
var _marks := Node3D.new()
## 0 olha o copo de frente, 1 olha os dados de cima.
var _over := 0.0:
	set(value):
		_over = value
		_aim()


func _ready() -> void:
	stretch = true
	mouse_filter = MOUSE_FILTER_IGNORE
	_stage.transparent_bg = true
	_stage.own_world_3d = true
	if RenderingServer.get_current_rendering_method() != "gl_compatibility":
		_stage.msaa_3d = Viewport.MSAA_4X
	_stage.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_stage)
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	light(_stage, _camera)
	_stage.add_child(_cup)
	_stage.add_child(_marks)
	build(_cup)
	resized.connect(_fit)
	_fit()


## Luz quente de cima e um preenchimento frio, iguais nas cenas de dados.
static func light(stage: Node, camera: Camera3D, cast := false) -> void:
	var air := Environment.new()
	air.background_mode = Environment.BG_CLEAR_COLOR
	air.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	air.ambient_light_color = Color("fff0dc")
	air.ambient_light_energy = 0.34
	camera.environment = air
	stage.add_child(camera)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-58, -32, 0)
	key.light_color = Color("fff1d8")
	key.light_energy = 0.92
	key.shadow_enabled = cast
	key.directional_shadow_max_distance = 30.0
	stage.add_child(key)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-30, 135, 0)
	fill.light_color = Color("c9d6ff")
	fill.light_energy = 0.22
	stage.add_child(fill)


## O copo emborcado: couro em gomo largo, costura clara e dois aros de latão.
static func build(cup: Node3D) -> void:
	var hide := MaterialFactory3D.get_leather(Color("8a3f22"))
	var dark := MaterialFactory3D.get_leather(Color("4c2115"))
	var brass := StandardMaterial3D.new()
	brass.albedo_color = Color("d9a24c")
	brass.metallic = 0.45
	brass.roughness = 0.34
	var thread := StandardMaterial3D.new()
	thread.albedo_color = Color("ecd2a0")
	thread.roughness = 0.9
	_tube(cup, 0.60, 0.80, 1.34, 0.70, hide)
	_ring(cup, 0.80, 0.085, 0.085, dark)
	_ring(cup, 0.572, 0.075, 1.365, dark)
	_tube(cup, 0.54, 0.56, 0.05, 1.375, dark)
	_ring(cup, 0.782, 0.034, 0.235, brass)
	_ring(cup, 0.632, 0.030, 1.16, brass)
	for row in [[0.768, 0.325], [0.648, 1.07]]:
		for i in 26:
			var stitch := MeshInstance3D.new()
			var bead := CapsuleMesh.new()
			bead.radius = 0.014
			bead.height = 0.085
			bead.radial_segments = 6
			bead.rings = 2
			stitch.mesh = bead
			stitch.material_override = thread
			var turn := TAU * i / 26.0
			stitch.position = Vector3(cos(turn) * row[0], row[1], sin(turn) * row[0])
			stitch.rotation = Vector3(0, -turn, 0)
			stitch.rotate_object_local(Vector3.RIGHT, PI * 0.5)
			cup.add_child(stitch)
	shadow(cup, Vector3(0.10, 0.012, 0.10), 2.9)


static func _tube(to: Node, top: float, bottom: float, height: float, y: float, mat: Material) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	mesh.radial_segments = 48
	_part(to, mesh, y, mat)


static func _ring(to: Node, radius: float, thick: float, y: float, mat: Material) -> void:
	var mesh := TorusMesh.new()
	mesh.inner_radius = radius - thick
	mesh.outer_radius = radius + thick
	mesh.rings = 48
	mesh.ring_segments = 12
	_part(to, mesh, y, mat)


static func _part(to: Node, mesh: Mesh, y: float, mat: Material) -> void:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = mat
	part.position.y = y
	to.add_child(part)


## Mais densa que a sombra comum: aqui o tampo é pintura e não recebe luz.
static func _shade() -> StandardMaterial3D:
	var fall := Gradient.new()
	fall.offsets = PackedFloat32Array([0.0, 0.38, 0.58, 0.78, 1.0])
	fall.colors = PackedColorArray([Color(0, 0, 0, 0.74), Color(0, 0, 0, 0.60),
		Color(0, 0, 0, 0.24), Color(0, 0, 0, 0.06), Color(0, 0, 0, 0)])
	var disc := GradientTexture2D.new()
	disc.gradient = fall
	disc.fill = GradientTexture2D.FILL_RADIAL
	disc.fill_from = Vector2(0.5, 0.5)
	disc.fill_to = Vector2(1.0, 0.5)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_texture = disc
	return mat


static func shadow(to: Node, at: Vector3, side: float) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	var mesh := PlaneMesh.new()
	mesh.size = Vector2.ONE * side
	part.mesh = mesh
	part.material_override = _shade()
	part.position = at
	to.add_child(part)
	return part


# ------------------------------------------------------------------ câmera

func _aspect() -> float:
	return size.x / maxf(size.y, 1.0)


func _single_row() -> bool:
	return _aspect() > 2.3 or dice.size() < 4


func _has_room_for_cup() -> bool:
	return resting and _aspect() > 3.4


func _slot(i: int) -> Vector3:
	var n := dice.size()
	if _single_row():
		var shift := -1.35 if _has_room_for_cup() else 0.0
		return Vector3((i - (n - 1) * 0.5) * PITCH + shift, SIDE * 0.5, 0)
	var back := ceili(n / 2.0)
	var row := int(i >= back)
	var count := back if row == 0 else n - back
	return Vector3((i - row * back - (count - 1) * 0.5) * PITCH, SIDE * 0.5, (row - 0.5) * PITCH)


func _aim() -> void:
	var aspect := _aspect()
	var cup_size := maxf(1.98, 2.15 / aspect) * margin
	var columns := float(dice.size()) if _single_row() else ceilf(dice.size() / 2.0)
	var wide := maxf(columns, 2.0) * PITCH + 0.30 + (2.4 if _has_room_for_cup() else 0.0)
	var deep := 1.42 if _single_row() else 2.35
	var tilt := deg_to_rad(lerpf(33, 70, _over))
	var target := Vector3(0, lerpf(0.68, 0.30, _over), 0)
	_camera.position = target + Vector3(0, sin(tilt), cos(tilt)) * 9.0
	_camera.look_at_from_position(_camera.position, target)
	_camera.size = lerpf(cup_size, maxf(deep, wide / aspect), _over)


func _fit() -> void:
	_aim()
	if _motion == null or not _motion.is_running():
		_settle()
		_still()


func _still() -> void:
	_stage.render_target_update_mode = SubViewport.UPDATE_ONCE


func _live() -> void:
	_stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS


func _moves(animate := true) -> bool:
	return animate and WalletService.animations_enabled() and not Quality3D.reduced_motion()


# --------------------------------------------------------------- movimento

func shake() -> void:
	if not _moves():
		_still()
		return
	_live()
	_motion = create_tween()
	for i in 7:
		var side := 1.0 if i % 2 == 0 else -1.0
		_motion.tween_property(_cup, "rotation:z", 0.20 * side, 0.08)
		_motion.parallel().tween_property(_cup, "position", Vector3(0.16 * side, 0.16, 0), 0.08)
	_motion.tween_property(_cup, "rotation:z", 0.0, 0.10)
	_motion.parallel().tween_property(_cup, "position", Vector3.ZERO, 0.12).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	_motion.tween_callback(_still)


## Ergue o copo. `delay` encadeia a conferência em volta da mesa.
func reveal(values: Array, animate: bool, delay := 0.0) -> void:
	if _shown:
		return
	_shown = true
	accessibility_name = str(values)
	if _motion:
		_motion.kill()
	_cup.position = Vector3.ZERO
	_cup.rotation = Vector3.ZERO
	for value in values:
		var die := DIE.instantiate() as Dice3D
		die.dice_size = SIDE
		_stage.add_child(die)
		die.mesh_instance.material_override = SCREEN.smooth_ivory()
		die.set_value_immediate(int(value))
		dice.append(die)
	if not _moves(animate):
		_settle()
		_over = 1.0
		_still()
		return
	_live()
	for i in dice.size():
		var spot := _slot(i)
		dice[i].position = Vector3(spot.x * 0.25, spot.y, spot.z * 0.25)
		dice[i].hide()
	_motion = create_tween().set_parallel()
	var away := _rest_pose() if _has_room_for_cup() else Transform3D(Basis(Vector3.BACK, -0.6), Vector3(0.5, 3.4, -1.2))
	_motion.tween_property(_cup, "position:y", 1.1, 0.16).set_delay(delay).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_motion.tween_property(_cup, "transform", away, 0.30).set_delay(delay + 0.16).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_motion.tween_property(self, "_over", 1.0, 0.40).set_delay(delay + 0.08).set_trans(Tween.TRANS_SINE)
	for i in dice.size():
		var die := dice[i]
		_motion.tween_callback(die.show).set_delay(delay + 0.05)
		_motion.tween_property(die, "position", _slot(i), 0.34).set_delay(delay + 0.10 + i * 0.02).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_motion.chain().tween_callback(func() -> void:
		_settle()
		_still())


func _rest_pose() -> Transform3D:
	var x := (dice.size() * 0.5) * PITCH - 1.35 + 0.62
	return Transform3D(Basis.from_euler(Vector3(0.0, -0.35, -PI * 0.5 + 0.12)), Vector3(x, 0.76, 0.12))


func _settle() -> void:
	if not _shown:
		return
	for child in _marks.get_children():
		_marks.remove_child(child)
		child.queue_free()
	for i in dice.size():
		dice[i].position = _slot(i)
		dice[i].show()
		shadow(_marks, _slot(i) * Vector3(1, 0, 1) + Vector3(0.05, 0.01, 0.07), SIDE * 1.75)
	_cup.visible = _has_room_for_cup()
	if _cup.visible:
		_cup.transform = _rest_pose()
	_over = 1.0


## Conferência: os dados que contam crescem em âmbar, os outros recuam.
func tell(face: int, animate: bool, delay := 0.0) -> void:
	if dice.is_empty():
		return
	if not _moves(animate):
		_light(face)
		_still()
		return
	var wait := create_tween()
	wait.tween_interval(delay)
	wait.tween_callback(func() -> void:
		_light(face)
		_live())
	wait.tween_interval(0.30)
	wait.tween_callback(_still)


func _light(face: int) -> void:
	for die in dice:
		var counts := die.current_value == face
		die.mesh_instance.material_override = SCREEN.enamel(Color("ffb52e") if counts else Color("85796a"))
		var goal := Vector3.ONE * (1.16 if counts else 0.88)
		if _moves():
			die.create_tween().tween_property(die, "scale", goal, 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		else:
			die.scale = goal
