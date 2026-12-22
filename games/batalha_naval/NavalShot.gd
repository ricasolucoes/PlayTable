extends Node3D

## Um nó por tiro. A trajetória, as gotas e as ondas são temporárias.
## Só o marcador permanece na coordenada até o fim da partida.
const SeaBoard := preload("res://games/batalha_naval/SeaBoard.gd")
const FLIGHT := 0.34
const FOAM := Color("adf3ff")
const FIRE := Color("ff542a")
const SHADE := Color("06202f")
const COLUMN := 0.52

var _mark: MeshInstance3D


func fire(board: Board3D, cell: Vector2i, hit: bool, origin: Vector3, on_impact: Callable) -> void:
	position = board.get_cell_position_3d(cell.x, cell.y, Tokens3D.TILE_THICKNESS + board.cell_size * 0.23)
	scale = Vector3.ONE * board.cell_size
	_mark = _hit_mark() if hit else _miss_mark()
	if Quality3D.reduced_motion():
		on_impact.call()
		return

	_mark.hide()
	var shell := _mesh(self, _ball(0.18), Color("fff1ad"))
	var tail := BoxMesh.new()
	tail.size = Vector3(0.065, 0.065, 0.92)
	var streak := _mesh(shell, tail, Color("ffac40"))
	streak.position.z = 0.48
	var under := _mesh(self, _disc(0.15, 0.01), SHADE)
	var start := to_local(origin)
	var flight := create_tween()
	flight.tween_method(func(t: float) -> void:
		shell.position = start.lerp(Vector3.ZERO, t) + Vector3.UP * (8.0 * t * (1.0 - t))
		# Vista de cima, a altura só aparece no tamanho e na sombra que se afasta.
		var height := 4.0 * t * (1.0 - t)
		shell.scale = Vector3.ONE * (1.0 + 1.3 * height)
		under.position = start.lerp(Vector3.ZERO, t) + Vector3(0.7, 0.0, 0.9) * height
		shell.look_at(to_global(shell.position - start + Vector3.UP * (8.0 - 16.0 * t)))
	, 0.0, 1.0, FLIGHT)
	flight.tween_callback(shell.queue_free)
	flight.tween_callback(under.queue_free)
	flight.tween_callback(func() -> void:
		_mark.show()
		_impact(hit)
		on_impact.call()
	)


func _hit_mark() -> MeshInstance3D:
	var button := _mesh(self, _disc(0.25, 0.16), FIRE)
	button.material_override = MaterialFactory3D.get_plastic(Color("d8301c"))
	_mesh(button, _disc(0.32, 0.03), Color("2a1512")).position.y = -0.09
	_mesh(button, _disc(0.275, 0.02), Color("ff9a3d")).position.y = -0.07
	var bar := BoxMesh.new()
	bar.size = Vector3(0.075, 0.04, 0.34)
	for angle in [PI / 4.0, -PI / 4.0]:
		var arm := _mesh(button, bar, Color("fff4d9"))
		arm.rotation.y = angle
		arm.position.y = 0.09
	return button


## Boia de marfim: um aro com furo, para não depender da cor.
func _miss_mark() -> MeshInstance3D:
	var buoy := _ring(0.10, 0.25, Color.WHITE)
	buoy.material_override = MaterialFactory3D.get_plastic(Color("e8f2ee"))
	var shadow := _mesh(buoy, _disc(0.28, 0.02), SHADE)
	shadow.position = Vector3(0.05, -0.09, 0.07)
	return buoy


func _disc(radius: float, height: float) -> CylinderMesh:
	var disk := CylinderMesh.new()
	disk.top_radius = radius
	disk.bottom_radius = radius * 1.06
	disk.height = height
	disk.radial_segments = Quality3D.radial_segments(24)
	return disk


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
	if hit:
		_blaze()
	else:
		_column()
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


## A coluna nasce na casa e tomba para o fundo da mesa: em pé, a câmera quase
## vertical só veria a ponta.
func _column() -> void:
	var root := _plume()
	for i in 9:
		var spread := (i - 4) / 4.0
		var jet := CylinderMesh.new()
		jet.bottom_radius = 0.10
		jet.top_radius = 0.0
		jet.height = 1.0 - 0.45 * absf(spread) - 0.12 * (i % 2)
		jet.radial_segments = 8
		var pivot := Node3D.new()
		pivot.rotation.z = -spread * 0.62
		pivot.position = Vector3(spread * 0.16, 0, 0.03 * (i % 3))
		root.add_child(pivot)
		_mesh(pivot, jet, Color.WHITE if i % 2 else FOAM).position.y = jet.height * 0.5
	root.scale = Vector3(1, 0.05, 1)
	var tw := root.create_tween()
	tw.tween_property(root, "scale", Vector3(1, 1.75, 1), COLUMN * 0.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(root, "scale", Vector3(1.35, 0.05, 1.35), COLUMN * 0.6).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(root.queue_free)


func _blaze() -> void:
	var root := _plume()
	var tw := root.create_tween().set_parallel()
	for i in 7:
		var smoke := i < 3
		var puff := _mesh(root, _ball(0.62 if smoke else 0.50), Color("3b2a28") if smoke else [FIRE, Color("ff8a2e"), Color("ffd56b")][i % 3])
		puff.position = Vector3(0.16 * sin(i * 2.3), 0.1, 0.12 * cos(i * 1.7))
		puff.scale = Vector3.ONE * 0.2
		var delay := 0.10 if smoke else 0.025 * (i - 3)
		var life := COLUMN + 0.20 if smoke else COLUMN
		tw.tween_property(puff, "position:y", 1.9 if smoke else 0.7 + 0.24 * (i - 3), life).set_delay(delay).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		tw.tween_property(puff, "scale", Vector3.ONE * (1.0 if smoke else 1.25), life * 0.35).set_delay(delay)
		tw.tween_property(puff, "scale", Vector3.ONE * 0.02, life * 0.6).set_delay(delay + life * 0.4)
	tw.chain().tween_callback(root.queue_free)


func _plume() -> Node3D:
	var root := Node3D.new()
	root.rotation.x = -0.95
	add_child(root)
	return root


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
