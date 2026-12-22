extends Board3D

## Caixa de senet: madeira, trinta casas de faiança, as quatro varetas e as peças
## recolhidas ao lado. Em retrato a caixa fica de pé, com a saída perto de quem
## joga; a ordem das casas e a mesma. Não conhece regra.

signal settled()

## Casas mais largas que fundas: em retrato a caixa toma a largura da tela.
const CELL := Vector2(0.80, 1.62)
const TILE_TOP := 0.47
const BOX := Rect2(-4.24, -2.68, 8.98, 5.36)
## Fundo da saída, mais curta que uma casa.
const EXIT := 0.50
## Faixa das varetas. Em retrato corre ao lado da caixa, com as peças recolhidas
## nas pontas; em paisagem fica à esquerda, e as peças vão para a frente, porque
## atrás da caixa já é o salão.
const SIDE := 1.40
const FRONT := 0.85
const STEP := 0.17
const TOSS := 0.95

const SAND := Color("eadfc0")
const LAPIS := Color("1c3f86")
const OPEN := Color("ffc14a")
const TARGET := Color("74ffbc")
const WATER := Color("6fd0ff")
const LAST := Color("fff6db")

var upright := false
var _root := Node3D.new()
var _signs: Array[Node3D] = []
var _frames: Dictionary = {}
var _sticks: Array[MeshInstance3D] = []
var _stick_rest: Array[Transform3D] = []
var _faces := 5
var _skews: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _value: Label3D
var _value_disc: MeshInstance3D
var _homes: Dictionary = {}
var _tweens: Array[Tween] = []
var _clock := 0.0
var _busy_until := 0.0
var _moving := false
var _built := false


## A base chama isto com a grade padrão; a caixa tem sempre 3 por 10.
func setup_board(_rows: int = 3, _cols: int = 10, _size: float = 0.8, _style: String = "") -> void:
	if _built:
		return
	_built = true
	rows = 3
	cols = 10
	cell_size = CELL.x
	frame_mesh.hide()
	inlay_mesh.hide()
	add_child(_root)
	_build_box()
	for r in 3:
		for c in 10:
			_build_tile(r, c)
	_frames[31] = _frame(_flat(2, 10), Vector2(EXIT, CELL.y))
	_draw_signs()
	_build_sticks()


func content_size() -> Vector2:
	var size := Vector2(10.0 * CELL.x, 3.0 * CELL.y)
	return Vector2(size.y, size.x) if upright else size


## Caixa e faixa das varetas juntas, já na orientação da tela.
func table_rect() -> Rect2:
	if upright:
		return Rect2(-BOX.end.y, BOX.position.x, BOX.size.y + SIDE, BOX.size.x)
	return Rect2(BOX.position.x - SIDE, BOX.position.y, BOX.size.x + SIDE, BOX.size.y + FRONT)


## Ponto da faixa das varetas: ao longo dela e através dela.
func _strip(along: float, across: float, height: float) -> Vector3:
	if upright:
		return Vector3(along, height, BOX.position.y - SIDE * 0.5 + across)
	return Vector3(BOX.position.x - SIDE * 0.5 + across, height, along - 0.39)


func get_cell_position_3d(r: int, c: int, height_offset: float = 0.06) -> Vector3:
	var at := _flat(r, c)
	return turned(Vector3(at.x, TILE_TOP + height_offset, at.y))


func turned(at: Vector3) -> Vector3:
	return Vector3(-at.z, at.y, at.x) if upright else at


func set_upright(value: bool) -> void:
	upright = value
	_root.rotation.y = -PI * 0.5 if upright else 0.0
	for mark in _signs:
		mark.rotation.y = -_root.rotation.y
	_value.rotation = Vector3(-PI * 0.5, -_root.rotation.y, 0.0)
	_value.position = _strip(2.08, 0.0, 0.11)
	_value_disc.position = _strip(2.08, 0.0, 0.05)
	for i in 4:
		_stick_rest[i] = _stick_at(i, _faces & (1 << i) != 0, _skews[i])
		if not _moving:
			_sticks[i].transform = _stick_rest[i]


func _flat(r: int, c: int) -> Vector2:
	var x := (c - 4.5) * CELL.x if c < 10 else 5.0 * CELL.x + EXIT * 0.5
	return Vector2(x, (r - 1) * CELL.y)


# ----------------------------------------------------------------- caixa

func _block(size: Vector3, at: Vector3, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	node.mesh = box
	node.position = at
	node.material_override = material
	_root.add_child(node)
	return node


func _build_box() -> void:
	var wood := MaterialFactory3D.get_wood_walnut()
	var trim := MaterialFactory3D.get_wood_ebony()
	var mid := BOX.get_center()
	_block(Vector3(BOX.size.x, 0.42, BOX.size.y), Vector3(mid.x, 0.21, mid.y), wood)
	_block(Vector3(BOX.size.x + 0.10, 0.08, BOX.size.y + 0.10), Vector3(mid.x, 0.04, mid.y), trim)
	for side: float in [-1.0, 1.0]:
		_block(Vector3(BOX.size.x, 0.10, 0.22), Vector3(mid.x, 0.47, mid.y + side * (BOX.size.y - 0.22) * 0.5), wood)
		_block(Vector3(0.22, 0.10, BOX.size.y), Vector3(mid.x + side * (BOX.size.x - 0.22) * 0.5, 0.471, mid.y), wood)
	# Junto da saída, as duas primeiras fileiras acabam em madeira cheia.
	_block(Vector3(EXIT - 0.04, 0.05, CELL.y * 2.0 - 0.06), Vector3(5.0 * CELL.x + EXIT * 0.5, 0.445, -CELL.y * 0.5), trim)


func _build_tile(r: int, c: int) -> void:
	var at := _flat(r, c)
	var square := square_at(r, c)
	var color := Color("2f9c97") if (r + c) % 2 == 0 else Color("48b3a6")
	if square == 27:
		color = LAPIS
	elif square == 15 or square >= 26:
		color = SAND
	_block(Vector3(CELL.x - 0.05, 0.06, CELL.y - 0.06), Vector3(at.x, TILE_TOP - 0.03, at.y),
		MaterialFactory3D.get_ceramic(color))
	_frames[square] = _frame(at)


static func square_at(r: int, c: int) -> int:
	return [c + 1, 20 - c, 21 + c][r]


func _frame(at: Vector2, size := CELL) -> MeshInstance3D:
	var half := size * 0.5 - Vector2.ONE * 0.075
	var node := _strokes([[Vector2(-half.x, -half.y), Vector2(half.x, -half.y), half, Vector2(-half.x, half.y),
		Vector2(-half.x, -half.y), Vector2(half.x, -half.y)]], 0.075, OPEN, true)
	node.position = Vector3(at.x, TILE_TOP + 0.008, at.y)
	node.hide()
	_root.add_child(node)
	return node


## Acende só as casas dadas: casa -> cor.
func light(cells: Dictionary) -> void:
	for square: int in _frames:
		var frame: MeshInstance3D = _frames[square]
		frame.visible = cells.has(square)
		if frame.visible:
			(frame.material_override as StandardMaterial3D).albedo_color = cells[square]


## Traços chatos, em unidades da mesa. O desenho é visto de cima, com y para baixo.
func _strokes(lines: Array, width: float, color: Color, own := false) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	for line: Array in lines:
		for i in range(1, line.size()):
			var a: Vector2 = line[i - 1]
			var b: Vector2 = line[i]
			var way := (b - a).normalized() * width * 0.5
			var side := way.orthogonal()
			for p: Vector2 in [a - way + side, b + way + side, b + way - side, a - way + side, b + way - side, a - way - side]:
				st.add_vertex(Vector3(p.x, 0.0, p.y))
	var node := MeshInstance3D.new()
	node.mesh = st.commit()
	var ink := StandardMaterial3D.new()
	ink.albedo_color = color
	ink.roughness = 0.4
	ink.cull_mode = BaseMaterial3D.CULL_DISABLED
	if own:
		ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	node.material_override = ink
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


func _arc_points(center: Vector2, radius: Vector2, from := 0.0, to := TAU, count := 20) -> Array:
	var points: Array = []
	for i in count + 1:
		points.append(center + Vector2.from_angle(lerpf(from, to, i / float(count))) * radius)
	return points


func _sign(at: Vector2, lines: Array, color: Color, follow := true) -> void:
	var node := _strokes(lines, 0.055, color)
	node.position = Vector3(at.x, TILE_TOP + 0.005, at.y)
	_root.add_child(node)
	if follow:
		_signs.append(node)


func _draw_signs() -> void:
	# 15, renascimento: ankh.
	_sign(_flat(1, 5), [_arc_points(Vector2(0, -0.14), Vector2(0.10, 0.14)),
		[Vector2(0, 0.0), Vector2(0, 0.30)], [Vector2(-0.18, 0.05), Vector2(0.18, 0.05)]], LAPIS)
	# 26, beleza: nefer.
	_sign(_flat(2, 5), [_arc_points(Vector2(0, 0.16), Vector2(0.13, 0.13)),
		[Vector2(0, 0.03), Vector2(0, -0.30)], [Vector2(-0.13, -0.20), Vector2(0.13, -0.20)],
		[Vector2(-0.08, -0.29), Vector2(0.08, -0.29)]], LAPIS)
	# 27, água.
	var waves: Array = []
	for y: float in [-0.16, 0.0, 0.16]:
		var line: Array = []
		for i in 9:
			line.append(Vector2(-0.28 + i * 0.07, y + (0.045 if i % 2 else -0.045)))
		waves.append(line)
	_sign(_flat(2, 6), waves, Color("a8e4ff"))
	# 28, três juízes: três penas.
	var plumes: Array = []
	for x: float in [-0.18, 0.0, 0.18]:
		plumes.append([Vector2(x, 0.27), Vector2(x, -0.06)])
		plumes.append(_arc_points(Vector2(x, -0.15), Vector2(0.05, 0.12), 0.0, TAU, 14))
	_sign(_flat(2, 7), plumes, LAPIS)
	# 29, olho de Hórus.
	_sign(_flat(2, 8), [_arc_points(Vector2(0, 0.10), Vector2(0.27, 0.23), PI * 1.12, PI * 1.88, 14),
		_arc_points(Vector2(0, -0.12), Vector2(0.27, 0.18), PI * 0.08, PI * 0.92, 14),
		_arc_points(Vector2(0, -0.01), Vector2(0.05, 0.05), 0.0, TAU, 12),
		_arc_points(Vector2(0, 0.0), Vector2(0.28, 0.30), PI * 1.15, PI * 1.85, 14),
		[Vector2(-0.04, 0.09), Vector2(-0.07, 0.28)], [Vector2(0.08, 0.08), Vector2(0.22, 0.24)]], LAPIS)
	# 30, sol de Rá.
	_sign(_flat(2, 9), [_arc_points(Vector2.ZERO, Vector2(0.21, 0.21), 0.0, TAU, 28),
		_arc_points(Vector2.ZERO, Vector2(0.035, 0.035), 0.0, TAU, 10)], LAPIS)
	# O caminho: a volta no fim de cada fileira e a saída.
	for turn: Vector2 in [_flat(0, 9), _flat(1, 0)]:
		_sign(turn + Vector2(0, 0.66), [[Vector2(-0.12, -0.06), Vector2(0, 0.06), Vector2(0.12, -0.06)]], Color("0c4a4c"), false)
	for shift: float in [-0.10, 0.07]:
		_sign(_flat(2, 10) + Vector2(shift, 0), [[Vector2(-0.06, -0.18), Vector2(0.09, 0), Vector2(-0.06, 0.18)]], OPEN, false)


# ----------------------------------------------------------------- peças

## Cone para o primeiro lado, carretel para o segundo.
static func piece_mesh(side: int, radius: float) -> ArrayMesh:
	var cone := [Vector2(0.94, 0.0), Vector2(1.0, 0.06), Vector2(1.0, 0.22), Vector2(0.90, 0.32),
		Vector2(0.84, 0.38), Vector2(0.24, 2.36), Vector2(0.15, 2.53), Vector2(0.0, 2.6)]
	var spool := [Vector2(0.94, 0.0), Vector2(1.0, 0.06), Vector2(1.0, 0.34), Vector2(0.90, 0.44),
		Vector2(0.62, 0.56), Vector2(0.52, 0.80), Vector2(0.62, 1.04), Vector2(0.90, 1.16),
		Vector2(1.0, 1.26), Vector2(1.0, 1.52), Vector2(0.92, 1.60), Vector2(0.60, 1.60),
		Vector2(0.52, 1.50), Vector2(0.0, 1.48)]
	var profile: Array = cone if side == 1 else spool
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(1, profile.size()):
		for k in 32:
			var a := Vector2.from_angle(TAU * k / 32.0)
			var b := Vector2.from_angle(TAU * (k + 1) / 32.0)
			var low: Vector2 = profile[i - 1] * radius
			var high: Vector2 = profile[i] * radius
			var p := [Vector3(a.x * low.x, low.y, a.y * low.x), Vector3(b.x * low.x, low.y, b.y * low.x),
				Vector3(b.x * high.x, high.y, b.y * high.x), Vector3(a.x * high.x, high.y, a.y * high.x)]
			for j: int in ([0, 1, 2, 0, 2, 3] if high.x > 0.0 else [0, 1, 2]):
				st.add_vertex(p[j])
	st.generate_normals()
	return st.commit()


static func piece_material(side: int) -> StandardMaterial3D:
	return MaterialFactory3D.get_ivory() if side == 1 else MaterialFactory3D.get_ceramic(Color("8c2418"))


## Lugar da peça recolhida: as do primeiro lado ficam na ponta da saída.
func tray(side: int, index: int) -> Vector3:
	if not upright:
		return Vector3(4.30 - index * 0.72 if side == 1 else -3.85 + index * 0.72, 0.0, BOX.end.y + FRONT * 0.5)
	var along := (3.0 if side == 1 else -3.85) + floorf(index * 0.5) * 0.70
	return turned(_strip(along, 0.34 if index % 2 == 0 else -0.34, 0.0))


func home(piece: Node3D, at: Vector3) -> void:
	_homes[piece] = at


func forget_pieces() -> void:
	snap()
	_homes.clear()


# --------------------------------------------------------------- varetas

func _build_sticks() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r := 0.17
	var half := 0.78
	var line: Array[Vector2] = [Vector2(-r, 0)]
	for i in range(1, 9):
		line.append(Vector2(-cos(PI * i / 8.0), -sin(PI * i / 8.0)) * r)
	for i in line.size():
		var a := line[i]
		var b := line[(i + 1) % line.size()]
		var flat := i == line.size() - 1
		st.set_smooth_group(1 if flat else 0)
		st.set_color(Color("f4e2b4") if flat else Color("4c2114"))
		var p := [Vector3(a.x, a.y, -half), Vector3(b.x, b.y, -half), Vector3(b.x, b.y, half), Vector3(a.x, a.y, half)]
		for j: int in [0, 1, 2, 0, 2, 3]:
			st.add_vertex(p[j])
		for z: float in [-half, half]:
			st.set_smooth_group(2)
			var cap := [Vector3(0, 0, z), Vector3(a.x, a.y, z), Vector3(b.x, b.y, z)]
			for v: Vector3 in cap:
				st.add_vertex(v)
	st.generate_normals()
	var mesh := st.commit()
	var wood := StandardMaterial3D.new()
	wood.vertex_color_use_as_albedo = true
	wood.vertex_color_is_srgb = true
	wood.roughness = 0.5
	wood.cull_mode = BaseMaterial3D.CULL_DISABLED
	for i in 4:
		var stick := MeshInstance3D.new()
		stick.mesh = mesh
		stick.material_override = wood
		var marks: Array = []
		for z: float in [-0.48, -0.38, 0.38, 0.48]:
			marks.append([Vector2(-0.11, z), Vector2(0.11, z)])
		var burn := _strokes(marks, 0.035, Color("5a2a18"))
		burn.position.y = 0.004
		stick.add_child(burn)
		_root.add_child(stick)
		_sticks.append(stick)
		_stick_rest.append(_stick_at(i, _faces & (1 << i) != 0, 0.0))
		stick.transform = _stick_rest[i]
	_value_disc = MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 0.40
	disc.bottom_radius = 0.43
	disc.height = 0.09
	_value_disc.mesh = disc
	_value_disc.material_override = MaterialFactory3D.get_ceramic(LAPIS)
	_root.add_child(_value_disc)
	_value = Label3D.new()
	_value.font_size = 120
	_value.pixel_size = 0.0045
	_value.outline_size = 0
	_value.shaded = false
	_value.modulate = TableStyle.CREAM
	_root.add_child(_value)
	clear_throw()


func _stick_at(i: int, pale: bool, skew: float) -> Transform3D:
	var turn := Basis(Vector3.UP, (PI * 0.5 if upright else 0.0) + skew) * Basis(Vector3.BACK, 0.0 if pale else PI)
	return Transform3D(turn, _strip(-0.95 + (i % 2) * 1.68, 0.32 if i < 2 else -0.32, 0.18 if pale else 0.01))


func clear_throw() -> void:
	_value.hide()
	_value_disc.hide()


## Um bit por vareta: aceso é face clara para cima.
func throw_sticks(faces: int, value: int) -> void:
	snap()
	clear_throw()
	_start(TOSS + 0.15)
	_value.text = str(value)
	_faces = faces
	for i in 4:
		_skews[i] = randf_range(-0.13, 0.13)
		_stick_rest[i] = _stick_at(i, faces & (1 << i) != 0, _skews[i])
		var spin := (2 + i % 2) * TAU * (1.0 if i % 2 else -1.0)
		var tween := _track()
		tween.tween_method(_fly.bind(i, spin, randf_range(0.7, 1.4)), 0.0, 1.0, TOSS - 0.05 * (3 - i))
		var knock := _track()
		knock.tween_interval((TOSS - 0.05 * (3 - i)) * 0.68)
		knock.tween_callback(AudioManager.play_sound.bind("piece_place", -5.0, 1.3 + i * 0.09))
	var show := _track()
	show.tween_interval(TOSS)
	show.tween_callback(func() -> void:
		_value.show()
		_value_disc.show())


func _fly(t: float, i: int, spin: float, yaw: float) -> void:
	var rest := _stick_rest[i]
	var air := minf(t / 0.68, 1.0)
	var left := 1.0 - air
	var hop := sin(clampf((t - 0.68) / 0.32, 0.0, 1.0) * PI) * 0.16
	var from := _strip(0.0, -0.4, 0.5)
	var at := from.lerp(rest.origin, air) + Vector3.UP * (sin(air * PI) * 1.9 + hop)
	var tilt := hop * 1.2 * (1.0 if i % 2 else -1.0)
	_sticks[i].transform = Transform3D(Basis(Vector3.UP, yaw * left) * Basis(Vector3.RIGHT, tilt)
		* rest.basis * Basis(Vector3.BACK, spin * left), at)


# ------------------------------------------------------------- movimento

func _process(delta: float) -> void:
	_clock += delta
	if _moving and _clock >= _busy_until:
		snap()
		settled.emit()


func settle_left() -> float:
	return maxf(0.0, _busy_until - _clock) if _moving else 0.0


func _start(length: float) -> void:
	_busy_until = (_busy_until if _moving else _clock) + length
	_moving = true


func _track() -> Tween:
	var tween := create_tween()
	_tweens.append(tween)
	return tween


## Encerra o que estiver no ar e põe tudo no lugar final.
func snap() -> void:
	for tween in _tweens:
		if tween.is_valid():
			tween.kill()
	_tweens.clear()
	if _moving:
		_value.show()
		_value_disc.show()
	_moving = false
	for i in 4:
		_sticks[i].transform = _stick_rest[i]
	for piece: Node3D in _homes:
		if is_instance_valid(piece):
			piece.position = _homes[piece]
			piece.scale = Vector3.ONE


## A peça anda casa a casa por `path`. `swapped` volta para `back`; quem cai na
## água afunda e reaparece no lugar final.
func walk(piece: Node3D, path: Array, drowned: bool, swapped: Node3D, back: Vector3) -> void:
	var goal: Vector3 = _homes[piece]
	var tween := _track()
	for i in path.size():
		var from: Vector3 = piece.position if i == 0 else path[i - 1]
		tween.tween_method(_hop.bind(piece, from, path[i], 0.34), 0.0, 1.0, STEP)
		tween.tween_callback(AudioManager.play_sound.bind("piece_place", -8.0, 1.0 + i * 0.05))
	var length := STEP * path.size()
	if swapped:
		var slide := _track()
		slide.tween_interval(maxf(0.0, length - STEP))
		slide.tween_method(_hop.bind(swapped, swapped.position, back, 1.0), 0.0, 1.0, 0.45)
		slide.tween_callback(AudioManager.play_capture)
		length += 0.30
	if drowned:
		var bottom: Vector3 = path[-1] + Vector3.DOWN * 0.9
		tween.tween_callback(AudioManager.play_splash)
		tween.tween_property(piece, "position", bottom, 0.38).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		tween.tween_callback(func() -> void:
			piece.scale = Vector3.ONE * 0.05
			piece.position = goal)
		tween.tween_property(piece, "scale", Vector3.ONE, 0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		length += 0.72
	elif not goal.is_equal_approx(path[-1]):
		tween.tween_method(_hop.bind(piece, path[-1], goal, 1.3), 0.0, 1.0, 0.5)
		tween.tween_callback(AudioManager.play_card_match)
		length += 0.5
	_start(length + 0.05)


func _hop(t: float, piece: Node3D, from: Vector3, to: Vector3, height: float) -> void:
	piece.position = from.lerp(to, t) + Vector3.UP * sin(t * PI) * height
