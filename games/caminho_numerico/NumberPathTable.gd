extends Node3D

## A prancha do Caminho Numérico: casas de bordo numa moldura de nogueira, pinos
## de latão com os números esmaltados e o cordão que liga um ao outro. Só mostra
## o que o `NumberPathModel` diz; o toque entra pela projeção da câmera.

const Craft := preload("res://games/jogo_da_velha/TicTacToeBoardVisual.gd")

const TOP := 0.16
const FRAME := 0.26
const LIP := 0.03
const CORD := 0.085
const CORD_Y := TOP + CORD * 0.8
const BEND := 0.30
const DECK := 0.30
const NOWHERE := Vector2i(-1, -1)

const TILE := Color(1.0, 0.88, 0.70)
const TILE_WALKED := Color(0.62, 0.33, 0.17)
const TILE_WON := Color(1.0, 0.70, 0.26)
const IVORY := Color("dccba4")
const INK := Color("2a1a14")
const NEXT := Color("a3141d")
const LIT := Color("e2911a")
const GILT := Color("f2b32e")
const PORTALS := [Color("138a96"), Color("7a3aa6")]

## Casas por segundo que o cordão corre quando o dedo pára.
const PACE := 9.0
const VICTORY := 0.95

var model: NumberPathModel

var _parts := Node3D.new()
var _tiles: MultiMeshInstance3D
var _tile_mix := PackedFloat32Array()
var _tile_goal := PackedFloat32Array()
var _tile_won := PackedFloat32Array()
var _pins := {}
var _stars := {}
var _gates: Array[Node3D] = []
var _cord := MeshInstance3D.new()
var _bead := MeshInstance3D.new()
var _ring := MeshInstance3D.new()
var _mark := MeshInstance3D.new()
var _mark_paint := StandardMaterial3D.new()
var _font := FontVariation.new()

# O cordão desenhado: casas, pontos do traçado e quanto dele já apareceu.
var _cells: Array[Vector2i] = []
var _after: Array[Vector2i] = []
var _points := PackedVector3Array()
var _lengths := PackedFloat32Array()
var _strands := PackedInt32Array()
var _cell_len := PackedFloat32Array()
var _reach := 0.0
var _goal := 0.0
var _pull := Vector3.ZERO
var _pull_goal := Vector3.ZERO
var _passed := -1
var _drawn := Vector2(-1, -1)
var _clock := 0.0
var _wave := -1.0
var _shake: Tween
var _mark_tween: Tween


func _ready() -> void:
	_font.base_font = ThemeDB.fallback_font
	_font.variation_embolden = 0.7
	add_child(_parts)
	_cord.mesh = ArrayMesh.new()
	_cord.material_override = _cord_material()
	add_child(_cord)
	var bead := SphereMesh.new()
	bead.radius = 0.135
	bead.height = 0.23
	bead.material = Craft.brass()
	_bead.mesh = bead
	add_child(_bead)
	var ring := TorusMesh.new()
	ring.inner_radius = 0.40
	ring.outer_radius = 0.455
	ring.rings = 48
	ring.ring_segments = 10
	ring.material = _paint(NEXT, 0.3)
	_ring.mesh = ring
	add_child(_ring)
	_mark_paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mark.mesh = _loft(Vector2(0.43, 0.43), [[0.0, 0.0], [0.0, 0.035], [0.055, 0.035], [0.055, 0.0]])
	_mark.material_override = _mark_paint
	_mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mark.hide()
	add_child(_mark)


static func span(w: int, h: int) -> Vector2:
	return Vector2(w, h) + Vector2.ONE * (LIP + FRAME) * 2.0


func cell_center(cell: Vector2i, y := TOP) -> Vector3:
	return Vector3(cell.x - (model.grid_w - 1) * 0.5, y, cell.y - (model.grid_h - 1) * 0.5)


## A casa sob o ponto da tela. A moldura responde pela casa da beirada.
func cell_at(point: Vector2) -> Vector2i:
	var hit: Variant = _on_board(point)
	if hit == null or model == null or model.grid_w <= 0:
		return NOWHERE
	var at := Vector2(hit.x + model.grid_w * 0.5, hit.z + model.grid_h * 0.5)
	if not Rect2(0, 0, model.grid_w, model.grid_h).grow(FRAME).has_point(at):
		return NOWHERE
	return Vector2i(clampi(floori(at.x), 0, model.grid_w - 1), clampi(floori(at.y), 0, model.grid_h - 1))


func _on_board(point: Vector2) -> Variant:
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	if camera == null:
		return null
	return Plane(Vector3.UP, TOP).intersects_ray(camera.project_ray_origin(point), camera.project_ray_normal(point))


## A ponta do cordão se estica na direção do dedo, sem sair da casa.
func pull_to(point: Vector2) -> void:
	var hit: Variant = _on_board(point)
	_pull_goal = Vector3.ZERO
	if hit == null or model == null or model.player_path.is_empty() or model.is_completed:
		return
	var away: Vector3 = hit - cell_center(model.player_path.back())
	away = Vector3(away.x, 0, 0) if absf(away.x) > absf(away.z) else Vector3(0, 0, away.z)
	var reach := maxf(away.length() - 0.12, 0.0)
	_pull_goal = away.normalized() * minf(reach, 0.42)


func release() -> void:
	_pull_goal = Vector3.ZERO


# ------------------------------------------------------------------- montagem

func build(new_model: NumberPathModel) -> void:
	model = new_model
	for child in _parts.get_children():
		child.queue_free()
	_pins.clear()
	_stars.clear()
	_gates.clear()
	_wave = -1.0
	_pull = Vector3.ZERO
	_pull_goal = Vector3.ZERO
	position = Vector3.ZERO
	mark(NOWHERE, Color.WHITE)
	if model.grid_w <= 0 or model.grid_h <= 0:
		return
	_build_case()
	for cell in model.obstacles:
		_build_block(cell)
	for cell in model.bridges:
		_build_bridge(cell)
	var pair := 0
	var paired := {}
	for cell: Vector2i in model.portals:
		var other: Vector2i = model.portals[cell]
		if not paired.has(other):
			paired[cell] = pair
			pair += 1
		else:
			paired[cell] = paired[other]
		_build_gate(cell, paired[cell])
	for cell: Vector2i in model.directional:
		var arrow := _place(_arrow_mesh(), _paint(INK, 0.4), cell_center(cell))
		var dir: Vector2i = model.directional[cell]
		arrow.rotation.y = -atan2(dir.y, dir.x)
	for cell: Vector2i in model.clues:
		_build_pin(cell, int(model.clues[cell]))
	var gilt := _paint(GILT, 0.3)
	gilt.metallic = 0.3
	for cell in model.stars:
		var star := _place(_star_mesh(), gilt, cell_center(cell))
		_stars[cell] = {"node": star, "at": 0.0}
	_cells = model.player_path.duplicate()
	_after.clear()
	_trace()
	_reach = _goal
	_passed = -1
	_drawn = Vector2(-1, -1)
	_refresh()
	for i in _tile_mix.size():
		_tile_mix[i] = _tile_goal[i]
	_paint_tiles(true)


func _place(mesh: Mesh, material: Material, at: Vector3, parent: Node3D = null) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	if material:
		node.material_override = material
	node.position = at
	(parent if parent else _parts).add_child(node)
	return node


func _build_case() -> void:
	var half := Vector2(model.grid_w, model.grid_h) * 0.5 + Vector2.ONE * LIP
	var bed := BoxMesh.new()
	bed.size = Vector3(half.x * 2.0, 0.09, half.y * 2.0)
	_place(bed, _paint(Color(0.12, 0.066, 0.042), 0.8), Vector3(0, 0.045, 0))
	_place(_loft(half, [[0.0, 0.08], [0.0, TOP + 0.02], [0.012, TOP + 0.045], [0.05, TOP + 0.05],
		[0.05, TOP + 0.04], [0.085, TOP + 0.04], [0.085, TOP + 0.05], [0.12, TOP + 0.062], [0.17, TOP + 0.062],
		[0.21, TOP + 0.04], [0.235, TOP], [0.24, 0.06], [FRAME, 0.03], [FRAME, 0.0]]),
		Craft._wood(Color(0.36, 0.17, 0.10), Vector2(0.9, 0.12), 0.6), Vector3.ZERO)
	_place(_loft(half, [[0.051, TOP + 0.038], [0.055, TOP + 0.054], [0.080, TOP + 0.054], [0.084, TOP + 0.038]]),
		Craft.brass(), Vector3.ZERO)
	var wood := MaterialFactory3D.get_wood_maple().duplicate() as StandardMaterial3D
	wood.albedo_color = Color.WHITE
	wood.uv1_triplanar = true
	wood.uv1_world_triplanar = true
	# Uma volta da textura cobre a maior prancha: a emenda não cai numa casa.
	wood.uv1_scale = Vector3.ONE * 0.142
	wood.uv1_offset = Vector3.ONE * 0.5
	wood.vertex_color_use_as_albedo = true
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_colors = true
	many.mesh = MeshBuilder3D.rounded_box(Vector3(0.95, 0.12, 0.95), 0.035)
	many.instance_count = model.grid_w * model.grid_h
	for i in many.instance_count:
		var cell := Vector2i(i % model.grid_w, floori(float(i) / model.grid_w))
		many.set_instance_transform(i, Transform3D(Basis.IDENTITY, cell_center(cell, TOP - 0.06)))
	_tiles = MultiMeshInstance3D.new()
	_tiles.multimesh = many
	_tiles.material_override = wood
	_parts.add_child(_tiles)
	for list: PackedFloat32Array in [_tile_mix, _tile_goal, _tile_won]:
		list.resize(many.instance_count)
	_tile_mix.resize(many.instance_count)
	_tile_goal.resize(many.instance_count)
	_tile_won.resize(many.instance_count)
	_tile_mix.fill(0.0)
	_tile_goal.fill(0.0)
	_tile_won.fill(0.0)


## Bloco de ébano cintado de latão: ocupa a casa e faz sombra na vizinha.
func _build_block(cell: Vector2i) -> void:
	var at := cell_center(cell)
	_place(MeshBuilder3D.rounded_box(Vector3(0.86, 0.34, 0.86), 0.07), _paint(Color(0.105, 0.085, 0.085), 0.38), at + Vector3(0, 0.15, 0))
	for turn in 2:
		var band := _place(MeshBuilder3D.rounded_box(Vector3(0.88, 0.36, 0.11), 0.03), Craft.brass(), at + Vector3(0, 0.15, 0))
		band.rotation.y = PI * 0.25 + PI * 0.5 * turn
		band.scale.x = 1.04
	_place(MeshBuilder3D.disc_token(0.15, 0.09), Craft.brass(), at + Vector3(0, 0.31, 0))


static func _hump(x: float) -> float:
	return DECK * (1.0 - smoothstep(0.16, 0.5, absf(x)))


func _build_bridge(cell: Vector2i) -> void:
	var at := cell_center(cell)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps := 14
	for i in steps:
		var a := float(i) / steps - 0.5
		var b := float(i + 1) / steps - 0.5
		var normal := Vector3(_hump(a) - _hump(b), b - a, 0).normalized()
		var z := 0.27
		# Cada tábua do estrado fica um fio mais baixa que a vizinha.
		var low := 0.012 if i % 2 else 0.0
		var pa := Vector3(a, _hump(a) + 0.03 - low, 0)
		var pb := Vector3(b, _hump(b) + 0.03 - low, 0)
		var side := Vector3(0, 0, z)
		_quad(st, pa - side, pb - side, pb + side, pa + side, normal)
		for s in [-1.0, 1.0]:
			_quad(st, pa + side * s, pb + side * s, pb + side * s - Vector3(0, 0.05, 0), pa + side * s - Vector3(0, 0.05, 0), Vector3(0, 0, s))
	_place(st.commit(), _paint(Color(0.33, 0.165, 0.085), 0.5), at)
	for s in [-1.0, 1.0]:
		var rail := PackedVector3Array()
		var ids := PackedInt32Array()
		for i in 17:
			var x := i / 16.0 - 0.5
			rail.append(Vector3(x * 0.96, _hump(x) + 0.075, 0.29 * s))
			ids.append(0)
		var mesh := ArrayMesh.new()
		_tube(mesh, rail, ids, 0.032)
		_place(mesh, Craft.brass(), at)


## Os dois lados de um portal têm a mesma cor e o mesmo número de cravos.
func _build_gate(cell: Vector2i, pair: int) -> void:
	var gate := Node3D.new()
	gate.position = cell_center(cell)
	_parts.add_child(gate)
	var hole := CylinderMesh.new()
	hole.top_radius = 0.31
	hole.bottom_radius = 0.31
	hole.height = 0.012
	_place(hole, _paint(Color(0.03, 0.02, 0.03), 1.0), Vector3(0, 0.004, 0), gate)
	var color: Color = PORTALS[pair % PORTALS.size()]
	for band in [[0.29, 0.40, _paint(color, 0.22)], [0.26, 0.30, Craft.brass()]]:
		var ring := TorusMesh.new()
		ring.inner_radius = band[0]
		ring.outer_radius = band[1]
		ring.rings = 40
		ring.ring_segments = 12
		_place(ring, band[2], Vector3(0, 0.02, 0), gate)
	var studs := (pair + 1) * 3
	for i in studs:
		var angle := TAU * i / studs
		_place(MeshBuilder3D.disc_token(0.035, 0.04), Craft.brass(), Vector3(cos(angle) * 0.345, 0.055, sin(angle) * 0.345), gate)
	_gates.append(gate)


func _build_pin(cell: Vector2i, number: int) -> void:
	var pin := Node3D.new()
	pin.position = cell_center(cell)
	_parts.add_child(pin)
	_place(MeshBuilder3D.revolve(PackedVector2Array([Vector2(0.355, 0.0), Vector2(0.375, 0.02), Vector2(0.375, 0.15),
		Vector2(0.355, 0.185), Vector2(0.325, 0.19), Vector2(0.305, 0.17)]), 48), Craft.brass(), Vector3.ZERO, pin)
	var enamel := _paint(IVORY, 0.24)
	_place(MeshBuilder3D.revolve(PackedVector2Array([Vector2(0.31, 0.15), Vector2(0.31, 0.176), Vector2(0.27, 0.184),
		Vector2(0.14, 0.188)]), 48), enamel, Vector3.ZERO, pin)
	var text := Label3D.new()
	text.text = str(number)
	text.font = _font
	text.font_size = 128
	text.outline_size = 0
	text.pixel_size = 0.0034 if number < 10 else 0.0027
	text.modulate = INK
	text.position.y = 0.196
	text.rotation.x = -PI * 0.5
	pin.add_child(text)
	_pins[cell] = {"node": pin, "enamel": enamel, "text": text, "number": number, "state": -1}


static func _paint(color: Color, roughness: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	return mat


## Trança: o fio corre em diagonal e o relevo vem do mesmo desenho.
static func _cord_material() -> StandardMaterial3D:
	var side := 64
	var color := Image.create(side, side, false, Image.FORMAT_RGB8)
	var height := Image.create(side, side, false, Image.FORMAT_RGB8)
	for y in side:
		for x in side:
			var strand := absf(sin(PI * (2.0 * x + 2.0 * y) / side))
			var tone := lerpf(0.42, 1.0, sqrt(strand))
			color.set_pixel(x, y, Color(tone, tone, tone))
			height.set_pixel(x, y, Color(strand, strand, strand))
	height.bump_map_to_normal_map(5.0)
	color.generate_mipmaps()
	height.generate_mipmaps()
	var mat := _paint(Color(0.80, 0.10, 0.11), 0.62)
	mat.albedo_texture = ImageTexture.create_from_image(color)
	mat.normal_enabled = true
	mat.normal_texture = ImageTexture.create_from_image(height)
	mat.normal_scale = 0.8
	mat.texture_filter = Quality3D.texture_filter()
	return mat


# ---------------------------------------------------------------------- malhas

## O Godot tem a frente no sentido horário; a ordem sai da normal pedida.
static func _tri(st: SurfaceTool, points: Array, normals: Array, uvs := []) -> void:
	var facing: Vector3 = (points[1] - points[0]).cross(points[2] - points[0])
	for i in ([0, 1, 2] if facing.dot(normals[0] + normals[1] + normals[2]) < 0.0 else [0, 2, 1]):
		st.set_normal(normals[i])
		st.set_uv(uvs[i] if uvs else Vector2(points[i].x, points[i].z))
		st.add_vertex(points[i])


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, normal: Vector3) -> void:
	_tri(st, [a, b, c], [normal, normal, normal])
	_tri(st, [a, c, d], [normal, normal, normal])


## Corre um perfil [afastamento, altura] em volta de um retângulo, com meia-esquadria.
static func _loft(half: Vector2, profile: Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in 4:
		var out := Vector3(0, 0, 1).rotated(Vector3.UP, side * PI * 0.5).round()
		var along := Vector3(out.z, 0, -out.x)
		var deep := half.y if side % 2 == 0 else half.x
		var wide := half.x if side % 2 == 0 else half.y
		for i in profile.size() - 1:
			var p := Vector2(profile[i][0], profile[i][1])
			var q := Vector2(profile[i + 1][0], profile[i + 1][1])
			var normal := (out * (p.y - q.y) + Vector3.UP * (q.x - p.x)).normalized()
			var corners := []
			var uvs := []
			for spot in [[p, -1.0], [p, 1.0], [q, 1.0], [q, -1.0]]:
				var r: Vector2 = spot[0]
				var run: float = (wide + r.x) * spot[1]
				corners.append(out * (deep + r.x) + along * run + Vector3.UP * r.y)
				uvs.append(Vector2(r.x + r.y + side * 0.31, run))
			var flat := [normal, normal, normal]
			_tri(st, [corners[0], corners[1], corners[2]], flat, [uvs[0], uvs[1], uvs[2]])
			_tri(st, [corners[0], corners[2], corners[3]], flat, [uvs[0], uvs[2], uvs[3]])
	st.generate_tangents()
	return st.commit()


static func _star_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rim := PackedVector3Array()
	for i in 10:
		var angle := -PI * 0.5 + i * TAU / 10.0
		var radius := 0.33 if i % 2 == 0 else 0.145
		rim.append(Vector3(cos(angle) * radius, 0.05, sin(angle) * radius))
	for i in 10:
		var a := rim[i]
		var b := rim[(i + 1) % 10]
		var peak := Vector3(0, 0.17, 0)
		var normal := (b - a).cross(peak - a).normalized()
		normal *= signf(normal.y)
		_tri(st, [a, b, peak], [normal, normal, normal])
		var wall := Vector3(a.x + b.x, 0, a.z + b.z).normalized()
		_quad(st, a, b, Vector3(b.x, 0, b.z), Vector3(a.x, 0, a.z), wall)
	return st.commit()


static func _arrow_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rim := [Vector2(-0.36, -0.12), Vector2(0.02, -0.12), Vector2(0.02, -0.32), Vector2(0.39, 0.0),
		Vector2(0.02, 0.32), Vector2(0.02, 0.12), Vector2(-0.36, 0.12)]
	var lift := func(p: Vector2, y: float) -> Vector3: return Vector3(p.x, y, p.y)
	var up := Vector3.UP
	for face in [[0, 1, 5], [0, 5, 6], [2, 3, 4]]:
		_tri(st, [lift.call(rim[face[0]], 0.035), lift.call(rim[face[1]], 0.035), lift.call(rim[face[2]], 0.035)], [up, up, up])
	for i in rim.size():
		var a: Vector2 = rim[i]
		var b: Vector2 = rim[(i + 1) % rim.size()]
		var wall := Vector3(b.y - a.y, 0, a.x - b.x).normalized()
		_quad(st, lift.call(a, 0.035), lift.call(b, 0.035), lift.call(b, 0.0), lift.call(a, 0.0), wall)
	return st.commit()


static func _tube(mesh: ArrayMesh, points: PackedVector3Array, strands: PackedInt32Array, radius: float) -> void:
	mesh.clear_surfaces()
	var sides := 10
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var uvs := PackedVector2Array()
	var index := PackedInt32Array()
	var run := 0.0
	for i in points.size():
		var before := i > 0 and strands[i - 1] == strands[i]
		var after := i + 1 < points.size() and strands[i + 1] == strands[i]
		var way := (points[i + 1] if after else points[i]) - (points[i - 1] if before else points[i])
		way = way.normalized() if way.length_squared() > 1e-8 else Vector3.RIGHT
		if before:
			run += points[i].distance_to(points[i - 1])
		var side := way.cross(Vector3.UP).normalized()
		if side == Vector3.ZERO:
			side = Vector3.FORWARD
		var lift := side.cross(way)
		for j in sides + 1:
			var angle := TAU * j / sides
			var normal := side * cos(angle) + lift * sin(angle)
			verts.append(points[i] + normal * radius)
			normals.append(normal)
			tangents.append_array([way.x, way.y, way.z, 1.0])
			uvs.append(Vector2(run / 0.34, float(j) / sides))
			if before and j < sides:
				var b := i * (sides + 1) + j
				var a := b - sides - 1
				index.append_array([a, a + 1, b, b, a + 1, b + 1])
	if index.is_empty():
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TANGENT] = tangents
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = index
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)


# ---------------------------------------------------------------------- cordão

## O caminho mudou no modelo. Crescer refaz o traçado e corre até a ponta;
## desfazer recolhe o cordão antigo antes de trocar pelo novo.
func sync() -> void:
	var path := model.player_path
	var shared := 0
	while shared < mini(path.size(), _cells.size()) and path[shared] == _cells[shared]:
		shared += 1
	_pull = Vector3.ZERO
	if shared == path.size() and shared > 0:
		_after = path.duplicate()
		_goal = _cell_len[shared - 1]
	else:
		_after.clear()
		_cells = path.duplicate()
		var had := _cell_len[shared - 1] if shared > 0 else 0.0
		_trace()
		_reach = minf(_reach, had)
	if Quality3D.reduced_motion():
		_reach = _goal
	mark(NOWHERE, Color.WHITE)


func _trace() -> void:
	_points.clear()
	_lengths.clear()
	_strands.clear()
	_cell_len.clear()
	var strand := 0
	var last := _cells.size() - 1
	for i in _cells.size():
		var cell := _cells[i]
		var at := cell_center(cell, CORD_Y)
		var into := Vector3.ZERO
		var onto := Vector3.ZERO
		if i > 0 and model.is_adjacent(_cells[i - 1], cell):
			into = at - cell_center(_cells[i - 1], CORD_Y)
		if i < last and model.is_adjacent(cell, _cells[i + 1]):
			onto = cell_center(_cells[i + 1], CORD_Y) - at
		if i > 0 and into == Vector3.ZERO:
			strand += 1
		if model.bridges.has(cell) and absf(into.x if into else onto.x) > 0.5:
			var dir := into if into else onto
			var from := -7 if into else 0
			var to := 7 if onto else 0
			for step in range(from, to + 1):
				var x := step / 14.0
				_add(at + dir * x + Vector3.UP * _hump(x), strand)
				if step == 0:
					_cell_len.append(_lengths[-1])
		elif into and onto and not into.is_equal_approx(onto):
			for step in 7:
				var t := step / 6.0
				_add(at - into * BEND * (1.0 - t) * (1.0 - t) + onto * BEND * t * t, strand)
				if step == 3:
					_cell_len.append(_lengths[-1])
		else:
			var hole := model.portals.has(cell) and (into == Vector3.ZERO) != (onto == Vector3.ZERO)
			if hole and into == Vector3.ZERO:
				_add(at + Vector3.DOWN * 0.16, strand)
			elif hole:
				_add(at - into * 0.24, strand)
			_add(at + (Vector3.DOWN * 0.16 if hole and onto == Vector3.ZERO else Vector3.ZERO), strand)
			_cell_len.append(_lengths[-1])
	_goal = _cell_len[-1] if not _cell_len.is_empty() else 0.0


func _add(point: Vector3, strand: int) -> void:
	var run := 0.0
	if not _points.is_empty():
		run = _lengths[-1]
		if _strands[-1] == strand:
			run += point.distance_to(_points[-1])
	_points.append(point)
	_strands.append(strand)
	_lengths.append(run)


func _draw_cord() -> void:
	var points := PackedVector3Array()
	var strands := PackedInt32Array()
	for i in _points.size():
		if _lengths[i] <= _reach + 0.0001:
			points.append(_points[i])
			strands.append(_strands[i])
			continue
		var step := _lengths[i] - _lengths[i - 1]
		points.append(_points[i - 1].lerp(_points[i], (_reach - _lengths[i - 1]) / step))
		strands.append(_strands[i])
		break
	if _pull.length_squared() > 0.0004 and not points.is_empty():
		points.append(points[-1] + _pull)
		strands.append(strands[-1])
	_tube(_cord.mesh, points, strands, CORD)
	if not points.is_empty():
		_bead.position = points[-1] + Vector3.UP * 0.02
	var head := _cells[-1] if not _cells.is_empty() else NOWHERE
	# Parada num pino ou num portal, a ponta fica debaixo dele.
	var tucked := (model.portals.has(head) or model.clues.has(head)) and absf(_goal - _reach) < 0.3 and _pull.length() < 0.2
	_bead.visible = _wave < 0.0 and not tucked


# --------------------------------------------------------------------- quadros

func _process(delta: float) -> void:
	if model == null or _tiles == null:
		return
	_clock += delta
	if not is_equal_approx(_reach, _goal):
		var pace := maxf(PACE, absf(_goal - _reach) / 0.10)
		_reach = move_toward(_reach, _goal, pace * delta)
	elif not _after.is_empty():
		_cells = _after.duplicate()
		_after.clear()
		_trace()
		_reach = _goal
		_drawn.x = -1.0
	var free := is_equal_approx(_reach, _goal)
	_pull = _pull.lerp(_pull_goal if free else Vector3.ZERO, 1.0 - exp(-24.0 * delta))
	if not free or _pull.length() < 0.01 and _pull_goal == Vector3.ZERO:
		_pull = Vector3.ZERO
	var state := Vector2(_reach, _pull.x + _pull.z * 3.0)
	if not state.is_equal_approx(_drawn):
		_drawn = state
		_draw_cord()
	_refresh()
	if _wave >= 0.0 and _wave < 2.0:
		_advance_wave(delta)
	_paint_tiles(false, delta)
	var still := Quality3D.reduced_motion()
	var beat := 0.0 if still else 0.5 + 0.5 * sin(_clock * 4.2)
	_ring.scale = Vector3(1.0 + beat * 0.07, 1.0, 1.0 + beat * 0.07)
	if not still:
		for gate in _gates:
			gate.rotation.y += delta * 0.5
	for cell: Vector2i in _stars:
		_settle_star(cell, delta, still)


## Casa e pino mudam quando o cordão chega neles, não quando o dedo toca.
func _refresh() -> void:
	var passed := 0
	while passed < _cell_len.size() and _cell_len[passed] <= _reach + 0.06:
		passed += 1
	if passed == _passed:
		return
	_passed = passed
	_tile_goal.fill(0.0)
	var reached := {}
	for i in passed:
		var cell := _cells[i]
		reached[cell] = true
		_tile_goal[cell.y * model.grid_w + cell.x] = 1.0
	var target := 1
	for cell: Vector2i in _pins:
		if reached.has(cell):
			target = maxi(target, _pins[cell].number + 1)
	_ring.hide()
	for cell: Vector2i in _pins:
		var state := 2 if reached.has(cell) else (1 if _pins[cell].number == target else 0)
		if state == 1:
			_ring.position = cell_center(cell, TOP + 0.03)
			_ring.show()
		_set_pin(_pins[cell], state)
	for cell: Vector2i in _stars:
		_stars[cell]["taken"] = reached.has(cell)


func _set_pin(pin: Dictionary, state: int) -> void:
	if pin.state == state:
		return
	var first: bool = pin.state < 0
	pin.state = state
	var enamel: StandardMaterial3D = pin.enamel
	enamel.albedo_color = [IVORY, NEXT, LIT][state]
	enamel.emission_enabled = state == 2
	enamel.emission = LIT
	enamel.emission_energy_multiplier = 0.12
	(pin.text as Label3D).modulate = Color.WHITE if state == 1 else INK
	if state == 2 and not first:
		_hop(pin)


func _hop(pin: Dictionary) -> void:
	if Quality3D.reduced_motion():
		return
	var node: Node3D = pin.node
	var enamel: StandardMaterial3D = pin.enamel
	if pin.get("tween") is Tween:
		pin.tween.kill()
	var tween := create_tween().set_parallel()
	pin["tween"] = tween
	node.scale = Vector3(1.0, 0.7, 1.0)
	enamel.emission_energy_multiplier = 0.8
	tween.tween_property(node, "scale", Vector3.ONE, 0.32).from(Vector3(1.16, 1.5, 1.16)).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(enamel, "emission_energy_multiplier", 0.12, 0.45)


## A estrela colhida sai do caminho do cordão e pousa no canto da casa.
func _settle_star(cell: Vector2i, delta: float, still: bool) -> void:
	var star: Dictionary = _stars[cell]
	var corner: bool = star.get("taken", false) or _pins.has(cell) or model.bridges.has(cell)
	var goal := 1.0 if corner else 0.0
	var t: float = goal if still else move_toward(star.at, goal, delta / 0.34)
	star["at"] = t
	var ease := smoothstep(0.0, 1.0, t)
	var node: Node3D = star.node
	node.position = cell_center(cell) + Vector3(0.33, 0.0, -0.33) * ease + Vector3.UP * sin(PI * t) * 0.6
	node.rotation.y = TAU * ease
	node.scale = Vector3.ONE * lerpf(1.0, 0.46, ease)


func _paint_tiles(force: bool, delta := 0.0) -> void:
	for i in _tile_mix.size():
		var goal := _tile_goal[i]
		if not force and is_equal_approx(_tile_mix[i], goal) and _wave < 0.0:
			continue
		_tile_mix[i] = move_toward(_tile_mix[i], goal, delta / 0.16)
		var color := TILE.lerp(TILE_WALKED, _tile_mix[i]).lerp(TILE_WON, _tile_won[i])
		_tiles.multimesh.set_instance_color(i, color.srgb_to_linear())


# ------------------------------------------------------------- erro e vitória

## Contorno de uma casa: vermelho no lance recusado, creme na volta pedida.
func mark(cell: Vector2i, color: Color, seconds := 0.0) -> void:
	if _mark_tween:
		_mark_tween.kill()
	_mark.visible = cell != NOWHERE
	if cell == NOWHERE:
		return
	_mark.position = cell_center(cell, TOP + (0.18 if model.obstacles.has(cell) else 0.0))
	_mark_paint.albedo_color = color
	if seconds > 0.0:
		_mark_tween = create_tween()
		_mark_tween.tween_interval(seconds)
		_mark_tween.tween_callback(_mark.hide)


func refuse(cell: Vector2i) -> void:
	mark(cell, Color("d8232c"), 0.45)
	if _shake:
		_shake.kill()
	position.x = 0.0
	if Quality3D.reduced_motion():
		return
	_shake = create_tween()
	_shake.tween_method(func(t: float) -> void: position.x = sin(t * PI * 6.0) * 0.035 * (1.0 - t), 0.0, 1.0, 0.25)


## A vitória percorre o caminho do primeiro ao último número.
func celebrate() -> void:
	_wave = 0.0
	_ring.hide()
	_bead.hide()


func _advance_wave(delta: float) -> void:
	if not is_equal_approx(_reach, _goal):
		return
	var before := _wave
	_wave = 2.0 if Quality3D.reduced_motion() else _wave + delta / VICTORY
	var count := _cells.size()
	for i in count:
		var due := 0.8 * i / maxf(count - 1, 1)
		var cell := _cells[i]
		var slot := cell.y * model.grid_w + cell.x
		_tile_won[slot] = clampf((_wave - due) / 0.14, _tile_won[slot], 1.0)
		if before <= due and _wave > due and _pins.has(cell):
			_hop(_pins[cell])
