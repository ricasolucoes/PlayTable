extends Node3D

## Um nó por tiro. A trajetória, as gotas e as ondas são temporárias.
## Só o marcador permanece na coordenada até o fim da partida.
const SeaBoard := preload("res://games/batalha_naval/SeaBoard.gd")
const FLIGHT := 0.18
const FOAM := Color("adf3ff")
const FIRE := Color("ff542a")

var _mark: MeshInstance3D


func fire(board: Board3D, cell: Vector2i, hit: bool, origin: Vector3, on_impact: Callable) -> void:
	position = board.get_cell_position_3d(cell.x, cell.y, Tokens3D.TILE_THICKNESS + board.cell_size * 0.23)
	scale = Vector3.ONE * board.cell_size
	_mark = _hit_mark() if hit else _ring(0.105, 0.176, FOAM)
	if Quality3D.reduced_motion():
		on_impact.call()
		return

	_mark.hide()
	var shell := _mesh(self, _ball(0.18), Color("fff1ad"))
	var tail := BoxMesh.new()
	tail.size = Vector3(0.065, 0.065, 0.92)
	var streak := _mesh(shell, tail, Color("ffac40"))
	streak.position.z = 0.48
	var start := to_local(origin)
	var flight := create_tween()
	flight.tween_method(func(t: float) -> void:
		shell.position = start.lerp(Vector3.ZERO, t) + Vector3.UP * (8.0 * t * (1.0 - t))
		shell.look_at(to_global(shell.position - start + Vector3.UP * (8.0 - 16.0 * t)))
	, 0.0, 1.0, FLIGHT)
	flight.tween_callback(shell.queue_free)
	flight.tween_callback(func() -> void:
		_mark.show()
		_impact(hit)
		on_impact.call()
	)


func _hit_mark() -> MeshInstance3D:
	var disk := CylinderMesh.new()
	disk.top_radius = 0.31
	disk.bottom_radius = 0.33
	disk.height = 0.07
	disk.radial_segments = Quality3D.radial_segments(24)
	var button := _mesh(self, disk, FIRE)
	var bar := BoxMesh.new()
	bar.size = Vector3(0.086, 0.04, 0.43)
	for angle in [PI / 4.0, -PI / 4.0]:
		var arm := _mesh(button, bar, Color("fff4d9"))
		arm.rotation.y = angle
		arm.position.y = 0.048
	return button


func _impact(hit: bool) -> void:
	var color := Color("ffbc55") if hit else FOAM
	var wave := _ring(0.32, 0.39, color)
	var tw := wave.create_tween().set_parallel()
	tw.tween_property(wave, "scale", Vector3(2.4, 0.4, 2.4), 0.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(wave, "transparency", 1.0, 0.4).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(wave.queue_free)
	var budget := Quality3D.particle_budget(14)
	if budget == 0:
		return
	var spray := Node3D.new()
	add_child(spray)
	var droplets := spray.create_tween().set_parallel()
	var bead := _ball(0.11)
	for i in budget:
		var drop := _mesh(spray, bead, color if i % 2 == 0 else Color.WHITE)
		var heading := Vector3.RIGHT.rotated(Vector3.UP, i * 2.4)
		var speed := 1.5 + (i % 5) * 0.36
		var v := heading * speed + Vector3.UP * (2.7 + (i % 3) * 0.69)
		droplets.tween_method(_move_drop.bind(drop, v), 0.0, 0.44, 0.44)
	droplets.chain().tween_callback(spray.queue_free)


func _move_drop(t: float, drop: MeshInstance3D, velocity: Vector3) -> void:
	drop.position = velocity * t + Vector3.DOWN * 10.0 * t * t
	drop.scale = Vector3.ONE * (1.0 - 2.2 * t)


func _ball(diameter: float) -> SphereMesh:
	var mesh := SphereMesh.new()
	mesh.radius = diameter * 0.5
	mesh.height = diameter
	mesh.radial_segments = 8
	mesh.rings = 4
	return mesh


func _ring(inner: float, outer: float, color: Color) -> MeshInstance3D:
	var ring := TorusMesh.new()
	ring.inner_radius = inner
	ring.outer_radius = outer
	ring.rings = Quality3D.radial_segments(28)
	ring.ring_segments = 5
	return _mesh(self, ring, color)


func _mesh(parent: Node3D, mesh: Mesh, color: Color) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = SeaBoard.flat_material(color)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node
