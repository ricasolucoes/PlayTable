extends Node3D

## A bandeja do Campo Minado: moldura de madeira com filete de latão, fundo
## claro e uma tecla de madeira por casa. Abrir é a tecla afundar até o fundo
## aparecer, com o algarismo que já estava lá. O `Board3D` continua dono do
## toque e dos estados; aqui fica só o que se vê.

const FRAME := Tokens3D.BOARD_FRAME_WIDTH
const RIM_TOP := 0.20
const FLOOR := 0.030
const KEY_HEIGHT := 0.15

## Topo da tecla em repouso, presa sob o dedo e aberta (abaixo do fundo).
const TOP := 0.165
const PRESSED := 0.115
const SUNK := 0.010

const SINK_TIME := 0.20
const PRESS_TIME := 0.07

## Atraso por casa de distância do toque, e o teto da onda inteira.
const RIPPLE := 0.045
const WAVE_MAX := 0.50

const DROP := 0.70
const KEY_LIGHT := Color(0.80, 0.54, 0.33)
const KEY_DARK := Color(0.68, 0.44, 0.26)
const FLOOR_COLOR := Color(0.72, 0.63, 0.48)

## Fundo sob a tecla fechada: escuro, para o vão entre as teclas ser sombra.
const GAP_COLOR := Color(0.10, 0.06, 0.04)
const HIT_COLOR := Color(0.86, 0.24, 0.17)
const FLAG_RED := Color(0.80, 0.07, 0.08)

static var _wood: StandardMaterial3D
static var _brass: StandardMaterial3D
static var _flag_mesh: ArrayMesh
static var _mine_mesh: ArrayMesh

var _board: Board3D
var _keys: MultiMeshInstance3D
var _plates: MultiMeshInstance3D

## Altura do topo de cada tecla e o caminho que ela ainda tem a fazer.
var _tops := PackedFloat32Array()
var _hit := -1
var _moves: Dictionary = {}   # índice -> {from, to, wait, time, span}


func build(board: Board3D) -> void:
	_board = board
	for child in get_children():
		child.queue_free()
	_moves.clear()
	set_process(false)
	# Os blocos e a moldura genéricos saem de cena; o Picker continua valendo.
	board.cells_root.hide()
	board.frame_mesh.hide()
	board.inlay_mesh.hide()
	# O dedo mira o topo da tecla, mais alto que a casa do tabuleiro comum.
	board.picker_shape.position.y = TOP - 0.06

	var cell := board.cell_size
	var inner := Vector2(board.cols, board.rows) * cell
	_build_frame(inner)
	_box(Vector3(inner.x + 0.04, 0.04, inner.y + 0.04), Vector3(0.0, 0.002, 0.0), MaterialFactory3D.get_wood_ebony())

	var plate := BoxMesh.new()
	plate.size = Vector3(cell * 0.965, 0.02, cell * 0.965)
	_plates = _multimesh(plate, MaterialFactory3D.get_paper(Color.WHITE))
	_plates.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_keys = _multimesh(MeshBuilder3D.rounded_box(Vector3(cell * 0.93, KEY_HEIGHT, cell * 0.93), 0.045, 5),
		MaterialFactory3D.get_wood_maple())
	_tops.resize(board.rows * board.cols)
	reset()


## Todas as teclas de volta ao alto. `raised` encena a subida; sem ela o campo
## nasce pronto.
func reset(raised := false) -> void:
	_hit = -1
	for r in _board.rows:
		for c in _board.cols:
			var i := r * _board.cols + c
			_plates.multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY,
				_board.get_cell_position_3d(r, c, FLOOR - 0.01)))
			_plates.multimesh.set_instance_color(i, GAP_COLOR)
			_keys.multimesh.set_instance_color(i, KEY_DARK if (r + c) % 2 else KEY_LIGHT)
			if raised and _tops[i] < TOP:
				_move(i, TOP, (_board.rows - 1 - r) * 0.018, SINK_TIME)
			else:
				_moves.erase(i)
				_set_top(i, TOP)


func is_open(r: int, c: int) -> bool:
	var i := r * _board.cols + c
	return is_equal_approx(_moves[i]["to"] if _moves.has(i) else _tops[i], SUNK)


func open(r: int, c: int, wait := 0.0) -> void:
	if not is_open(r, c):
		_move(r * _board.cols + c, SUNK, wait, SINK_TIME)


func press(r: int, c: int, down: bool) -> void:
	if not is_open(r, c):
		_move(r * _board.cols + c, PRESSED if down else TOP, 0.0, PRESS_TIME)


## Quanto a onda demora para chegar de `from` a `to`.
func ripple(from: Vector2i, to: Vector2i) -> float:
	return minf(Vector2(to - from).length() * RIPPLE, WAVE_MAX)


func mark_hit(r: int, c: int) -> void:
	_hit = r * _board.cols + c


# ------------------------------------------------------------------- teclas

func _move(i: int, to: float, wait: float, span: float) -> void:
	span = Quality3D.duration(span)
	if span <= 0.02 or Quality3D.reduced_motion():
		_moves.erase(i)
		_set_top(i, to)
		return
	_moves[i] = {"from": _tops[i], "to": to, "wait": wait, "time": 0.0, "span": span}
	set_process(true)


func _process(delta: float) -> void:
	for i: int in _moves.keys():
		var move: Dictionary = _moves[i]
		move["time"] += delta
		var t: float = (move["time"] - move["wait"]) / move["span"]
		if t < 0.0:
			continue
		_set_top(i, lerpf(move["from"], move["to"], ease(minf(t, 1.0), 0.45)))
		if t >= 1.0:
			_moves.erase(i)
	if _moves.is_empty():
		set_process(false)


func _set_top(i: int, top: float) -> void:
	_tops[i] = top
	var shade := GAP_COLOR if top >= PRESSED else HIT_COLOR if i == _hit else FLOOR_COLOR
	_plates.multimesh.set_instance_color(i, shade)
	_keys.multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY,
		_board.get_cell_position_3d(i / _board.cols, i % _board.cols, top - KEY_HEIGHT * 0.5)))


# --------------------------------------------------------- bandeira e mina

## Bandeira inclinada para longe de quem joga: em pé, vista quase de cima, o
## pano viraria um risco.
func plant_flag(parent: Node3D, r: int, c: int, wait := 0.0) -> Node3D:
	var flag := MeshInstance3D.new()
	flag.mesh = _get_flag_mesh()
	flag.scale = Vector3.ONE * (_board.cell_size / 0.75)
	var ground := _board.get_cell_position_3d(r, c, TOP) + Vector3(-0.13, 0.0, 0.25) * _board.cell_size / 0.75
	flag.position = ground
	flag.rotation.x = deg_to_rad(-48.0)
	parent.add_child(flag)
	if Quality3D.reduced_motion():
		return flag
	flag.position = ground + Vector3.UP * DROP
	flag.visible = wait <= 0.0
	var tween := flag.create_tween()
	if wait > 0.0:
		tween.tween_interval(wait)
		tween.tween_callback(flag.show)
	tween.tween_property(flag, "position", ground, 0.15).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	# A haste crava e balança antes de parar.
	tween.tween_property(flag, "rotation:z", -0.16, 0.06)
	tween.tween_property(flag, "rotation:z", 0.0, 0.26).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_ELASTIC)
	return flag


func pull_flag(flag: Node3D) -> void:
	if Quality3D.reduced_motion():
		flag.queue_free()
		return
	var tween := flag.create_tween()
	tween.tween_property(flag, "position:y", TOP + DROP * 0.6, 0.15).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tween.parallel().tween_property(flag, "scale", Vector3.ONE * 0.01, 0.15).set_ease(Tween.EASE_IN)
	tween.tween_callback(flag.queue_free)


func show_mine(parent: Node3D, r: int, c: int, wait := 0.0) -> void:
	var mine := MeshInstance3D.new()
	mine.mesh = _get_mine_mesh()
	mine.position = _board.get_cell_position_3d(r, c, FLOOR + 0.10)
	mine.rotation.y = 0.35
	parent.add_child(mine)
	var full := Vector3.ONE * (_board.cell_size / 0.75)
	mine.scale = full
	if Quality3D.reduced_motion():
		return
	mine.scale = full * 0.01
	var tween := mine.create_tween()
	tween.tween_property(mine, "scale", full, 0.22).set_delay(wait + SINK_TIME * 0.4) \
		.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)


static func _get_flag_mesh() -> ArrayMesh:
	if _flag_mesh == null:
		var pole := CylinderMesh.new()
		pole.top_radius = 0.026
		pole.bottom_radius = 0.026
		pole.height = 0.56
		pole.radial_segments = 10
		var knob := SphereMesh.new()
		knob.radius = 0.038
		knob.height = 0.076
		knob.radial_segments = 12
		knob.rings = 6
		var foot := CylinderMesh.new()
		foot.top_radius = 0.07
		foot.bottom_radius = 0.095
		foot.height = 0.03
		foot.radial_segments = 18
		var metal := SurfaceTool.new()
		metal.append_from(pole, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.28, 0.0)))
		metal.append_from(knob, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.57, 0.0)))
		metal.append_from(foot, 0, Transform3D(Basis(Vector3.RIGHT, deg_to_rad(48.0)), Vector3(0.0, 0.01, 0.0)))
		metal.set_material(_get_brass())
		_flag_mesh = metal.commit()
		_cloth().commit(_flag_mesh)
	return _flag_mesh


## Flâmula com uma ondulação, em faixas verticais.
static func _cloth() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps := 8
	var at := func(i: int, up: float) -> Vector3:
		var t := float(i) / steps
		return Vector3(0.015 + t * 0.42, 0.355 + up * 0.20 * (1.0 - t), sin(t * 5.2) * 0.028)
	for i in steps:
		for corner: Array in [[i, 1.0], [i + 1, 1.0], [i, -1.0], [i + 1, 1.0], [i + 1, -1.0], [i, -1.0]]:
			st.add_vertex(at.call(corner[0], corner[1]))
	st.generate_normals()
	var cloth := StandardMaterial3D.new()
	cloth.albedo_color = FLAG_RED
	cloth.roughness = 0.75
	cloth.cull_mode = BaseMaterial3D.CULL_DISABLED
	st.set_material(cloth)
	return st


static func _get_mine_mesh() -> ArrayMesh:
	if _mine_mesh == null:
		var body := SphereMesh.new()
		body.radius = 0.185
		body.height = 0.37
		body.radial_segments = 28
		body.rings = 14
		var horn := CylinderMesh.new()
		horn.top_radius = 0.026
		horn.bottom_radius = 0.042
		horn.height = 0.10
		horn.radial_segments = 10
		var cap := SphereMesh.new()
		cap.radius = 0.055
		cap.height = 0.11
		cap.radial_segments = 14
		cap.rings = 7
		var iron := SurfaceTool.new()
		iron.append_from(body, 0, Transform3D.IDENTITY)
		for i in 8:
			var turn := Basis(Vector3.UP, TAU * i / 8.0) * Basis(Vector3.BACK, -PI * 0.5)
			iron.append_from(horn, 0, Transform3D(turn, turn * Vector3(0.0, 0.215, 0.0)))
		var steel := StandardMaterial3D.new()
		steel.albedo_color = Color(0.085, 0.09, 0.11)
		steel.metallic = 0.35
		steel.roughness = 0.34
		iron.set_material(steel)
		_mine_mesh = iron.commit()
		var brass := SurfaceTool.new()
		brass.append_from(cap, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.175, 0.0)))
		brass.set_material(_get_brass())
		brass.commit(_mine_mesh)
	return _mine_mesh


# ------------------------------------------------------------------ moldura

func _build_frame(inner: Vector2) -> void:
	var width := FRAME - 0.02
	var reach := inner * 0.5 + Vector2.ONE * (0.02 + width * 0.5)
	for way: float in [-1.0, 1.0]:
		_bar(Vector3(inner.x + FRAME * 2.0, 0.26, width), Vector3(0.0, RIM_TOP - 0.13, way * reach.y))
		_bar(Vector3(width, 0.258, inner.y + 0.08), Vector3(way * reach.x, RIM_TOP - 0.13, 0.0))
		var edge := inner * 0.5 + Vector2.ONE * 0.034
		_box(Vector3(edge.x * 2.0 + 0.028, 0.02, 0.028), Vector3(0.0, RIM_TOP - 0.004, way * edge.y), _get_brass())
		_box(Vector3(0.028, 0.02, edge.y * 2.0), Vector3(way * edge.x, RIM_TOP - 0.004, 0.0), _get_brass())
	# Cantoneiras de latão: a bandeja é um objeto montado, não uma borda.
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			var stud := CylinderMesh.new()
			stud.top_radius = 0.045
			stud.bottom_radius = 0.055
			stud.height = 0.03
			stud.radial_segments = 20
			_mesh(stud, Vector3(x * reach.x, RIM_TOP + 0.008, z * reach.y), _get_brass())


func _bar(size: Vector3, at: Vector3) -> void:
	_mesh(MeshBuilder3D.rounded_box(size, 0.04, 5), at, _frame_wood())


func _box(size: Vector3, at: Vector3, material: Material) -> void:
	var box := BoxMesh.new()
	box.size = size
	_mesh(box, at, material)


func _mesh(mesh: Mesh, at: Vector3, material: Material) -> void:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = at
	node.material_override = material
	add_child(node)


func _multimesh(mesh: Mesh, material: StandardMaterial3D) -> MultiMeshInstance3D:
	var node := MultiMeshInstance3D.new()
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = true
	multi.mesh = mesh
	multi.instance_count = _board.rows * _board.cols
	node.multimesh = multi
	var tinted := material.duplicate() as StandardMaterial3D
	tinted.vertex_color_use_as_albedo = true
	node.material_override = tinted
	add_child(node)
	return node


## Na escala padrão a costura da textura do mogno cai no meio da moldura.
static func _frame_wood() -> StandardMaterial3D:
	if _wood == null:
		_wood = MaterialFactory3D.get_wood_mahogany().duplicate()
		_wood.uv1_scale = Vector3.ONE * 0.09
		_wood.uv1_offset = Vector3.ONE * 0.5
	return _wood


## O ouro da fábrica é todo reflexo e, sem céu para refletir, escurece.
static func _get_brass() -> StandardMaterial3D:
	if _brass == null:
		_brass = StandardMaterial3D.new()
		_brass.albedo_color = Color(0.86, 0.64, 0.31)
		_brass.metallic = 0.30
		_brass.roughness = 0.36
	return _brass
