extends Node3D

## A prancha talhada, as sementes de vidro e as placas de contagem. Não conhece
## regra: recebe de onde sai, por onde passa e o que foi capturado. A partida
## anda na hora; aqui só se mostra, e `settle_left` diz quanto falta.

signal settled()

const TOP := 0.45
const PIT := Vector2(0.66, 0.40)
const STORE := Vector2(1.34, 0.43)
const FIELD := Vector2(1.72, 3.87)
const HALF := Vector2(2.36, 4.12)
const CORNER := 0.55
const SEED := 0.118
const FLAT := 0.74
const HAND := 0.62
const LIFT := 0.24
const DROP := 0.15

## Corte da cova: fração do raio e profundidade abaixo do tampo.
const BOWL := [Vector2(1.05, 0.0), Vector2(1.0, 0.014), Vector2(0.96, 0.05), Vector2(0.90, 0.13),
	Vector2(0.80, 0.22), Vector2(0.62, 0.29), Vector2(0.36, 0.325), Vector2(0.0, 0.335)]

const GLASS := [Color("e8962a"), Color("1f9e8f"), Color("c8323a"), Color("2f62c4"), Color("efe6d0")]
const RING_IDLE := Color("8a6233")
const RING_OPEN := Color("ffc14a")
const RING_FROM := Color("fff6db")
const RING_TO := Color("74ffbc")

var count_labels: Array[Label3D] = []
var plaques: Array[MeshInstance3D] = []

var _spots: Dictionary = {}
var _seeds: Array = []
var _home: Dictionary = {}
var _shown: Array[int] = []
var _final: Array[int] = []
var _rings: Array[StandardMaterial3D] = []
var _tweens: Array[Tween] = []
var _seed_mesh: SphereMesh
var _glass: Array[StandardMaterial3D] = []
var _float: Label3D
var _clock := 0.0
var _busy_until := 0.0
var _moving := false
var _rng := RandomNumberGenerator.new()


func build(spots: Dictionary) -> void:
	_spots = spots
	_rng.seed = 7
	_seed_mesh = SphereMesh.new()
	_seed_mesh.radius = SEED
	_seed_mesh.height = SEED * 2.0 * FLAT
	_seed_mesh.radial_segments = 20
	_seed_mesh.rings = 10
	for color: Color in GLASS:
		var glass := MaterialFactory3D.get_gemstone(color).duplicate() as StandardMaterial3D
		# Um pouco de luz própria faz o vidro não apagar no fundo da cova.
		glass.emission_enabled = true
		glass.emission = color
		glass.emission_energy_multiplier = 0.16
		_glass.append(glass)
	_carve()
	for i in 14:
		_seeds.append([])
		_shown.append(0)
		_final.append(0)
		_add_ring(i)
		_add_plaque(i)
	_float = _label(170)
	_float.modulate = TableStyle.GOLD
	_float.outline_size = 40
	_float.outline_modulate = TableStyle.DARK
	_float.no_depth_test = true
	_float.render_priority = 4
	_float.outline_render_priority = 3
	_float.hide()
	add_child(_float)


func _process(delta: float) -> void:
	_clock += delta
	if _moving and _clock >= _busy_until:
		snap()
		settled.emit()


func settle_left() -> float:
	return maxf(0.0, _busy_until - _clock) if _moving else 0.0


# ---------------------------------------------------------------- madeira

func _axes(i: int) -> Vector2:
	return STORE if i == 6 or i == 13 else PIT


func _depth(u: float) -> float:
	for i in range(1, BOWL.size()):
		if u >= BOWL[i].x:
			return remap(u, BOWL[i].x, BOWL[i - 1].x, BOWL[i].y, BOWL[i - 1].y)
	return BOWL[-1].y


func _carve() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in _spots:
		_carve_pit(st, i)
	_carve_rim(st)
	st.generate_normals()
	var board := MeshInstance3D.new()
	board.mesh = st.commit()
	var wood := MaterialFactory3D.get_wood_mahogany().duplicate() as StandardMaterial3D
	wood.vertex_color_use_as_albedo = true
	wood.clearcoat_enabled = false
	wood.metallic_specular = 0.25
	wood.roughness = 0.62
	# Uma só tábua: a textura cobre a prancha inteira, sem emenda no meio.
	wood.uv1_triplanar = false
	wood.uv1_scale = Vector3.ONE
	board.material_override = wood
	add_child(board)


func _carve_pit(st: SurfaceTool, i: int) -> void:
	var c := Vector2(_spots[i].x, _spots[i].z)
	var axes := _axes(i)
	var cell := Rect2(0.0 if c.x > 0.0 else -FIELD.x, c.y - 0.46, FIELD.x, 0.92)
	if axes == STORE:
		cell = Rect2(-FIELD.x, 2.76 if c.y > 0.0 else -FIELD.y, FIELD.x * 2.0, FIELD.y - 2.76)
	var edge: Array[Vector2] = []
	var corners := [cell.position, Vector2(cell.end.x, cell.position.y), cell.end, Vector2(cell.position.x, cell.end.y)]
	for side in 4:
		for k in 16:
			edge.append((corners[side] as Vector2).lerp(corners[(side + 1) % 4], k / 16.0))
	for k in edge.size():
		var a := edge[k]
		var b := edge[(k + 1) % edge.size()]
		var da := ((a - c) / axes).normalized() * axes
		var db := ((b - c) / axes).normalized() * axes
		var lip: float = BOWL[0].x
		st.set_smooth_group(1)
		_quad(st, _at(a, 0.0), _at(b, 0.0), _at(c + da * lip, 0.0), _at(c + db * lip, 0.0), Vector3.UP, 1.0, 1.0)
		st.set_smooth_group(0)
		for r in range(1, BOWL.size()):
			var out: Vector2 = BOWL[r - 1]
			var into: Vector2 = BOWL[r]
			var hint := Vector3(-da.x, 0.5, -da.y)
			_quad(st, _at(c + da * out.x, out.y), _at(c + db * out.x, out.y),
				_at(c + da * into.x, into.y), _at(c + db * into.x, into.y), hint,
				1.0 - out.y * 2.3, 1.0 - into.y * 2.3)


func _carve_rim(st: SurfaceTool) -> void:
	var line: Array[Vector2] = []
	for q in 4:
		var mid := Vector2(HALF.x - CORNER, HALF.y - CORNER) * Vector2([1, -1, -1, 1][q], [1, 1, -1, -1][q])
		for k in 9:
			line.append(mid + Vector2.from_angle(PI * 0.5 * (q + k / 8.0)) * CORNER)
	for k in line.size():
		var a := line[k]
		var b := line[(k + 1) % line.size()]
		var ia := a.clamp(-FIELD, FIELD)
		var ib := b.clamp(-FIELD, FIELD)
		st.set_smooth_group(1)
		_quad(st, _at(a, 0.0), _at(b, 0.0), _at(ia, 0.0), _at(ib, 0.0), Vector3.UP, 1.0, 1.0)
		st.set_smooth_group(2)
		var out := ((a + b) * 0.5).normalized()
		var steps := [Vector2(0, 0), Vector2(0.035, 0.014), Vector2(0.06, 0.05), Vector2(0.07, 0.10), Vector2(0.03, TOP)]
		for s in range(1, steps.size()):
			var p: Vector2 = steps[s - 1]
			var q2: Vector2 = steps[s]
			var na := (a - a.clamp(-HALF + Vector2.ONE * CORNER, HALF - Vector2.ONE * CORNER)).normalized()
			var nb := (b - b.clamp(-HALF + Vector2.ONE * CORNER, HALF - Vector2.ONE * CORNER)).normalized()
			_quad(st, _at(a + na * p.x, p.y), _at(b + nb * p.x, p.y), _at(a + na * q2.x, q2.y),
				_at(b + nb * q2.x, q2.y), Vector3(out.x, 0.4, out.y), 1.0, 1.0 if s < 4 else 0.6)


func _at(p: Vector2, down: float) -> Vector3:
	return Vector3(p.x, TOP - down, p.y)


func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, hint: Vector3, near: float, far: float) -> void:
	_tri(st, [a, b, c], [near, near, far], hint)
	_tri(st, [b, d, c], [near, far, far], hint)


func _tri(st: SurfaceTool, p: Array, shade: Array, hint: Vector3) -> void:
	var normal: Vector3 = (p[0] - p[2]).cross(p[0] - p[1])
	if normal.length_squared() < 1e-12:
		return
	for i: int in ([0, 1, 2] if normal.dot(hint) > 0.0 else [0, 2, 1]):
		st.set_color(Color(shade[i], shade[i], shade[i]))
		st.set_uv(Vector2(p[i].x * 0.2 + 0.5, p[i].z * 0.115 + 0.5))
		st.add_vertex(p[i])


func _add_ring(i: int) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var axes := _axes(i)
	for k in 64:
		var a := Vector2.from_angle(TAU * k / 64.0)
		var b := Vector2.from_angle(TAU * (k + 1) / 64.0)
		_quad(st, _at(a * (axes + Vector2.ONE * 0.052), -0.004), _at(b * (axes + Vector2.ONE * 0.052), -0.004),
			_at(a * (axes + Vector2.ONE * 0.018), -0.004), _at(b * (axes + Vector2.ONE * 0.018), -0.004), Vector3.UP, 1.0, 1.0)
	st.generate_normals()
	var ring := MeshInstance3D.new()
	ring.mesh = st.commit()
	ring.position = Vector3(_spots[i].x, 0.0, _spots[i].z)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var brass := StandardMaterial3D.new()
	brass.roughness = 0.42
	brass.metallic = 0.35
	brass.emission_enabled = true
	ring.material_override = brass
	_rings.append(brass)
	add_child(ring)
	paint_ring(i, RING_IDLE)


func paint_ring(i: int, color: Color) -> void:
	_rings[i].albedo_color = color
	_rings[i].emission = color
	_rings[i].emission_energy_multiplier = 0.0 if color == RING_IDLE else 0.75


# ----------------------------------------------------------------- placas

func _label(px: int) -> Label3D:
	var label := Label3D.new()
	label.font_size = px
	label.pixel_size = 0.0042
	label.outline_size = 0
	label.shaded = false
	label.rotation_degrees.x = -90.0
	return label


func _add_plaque(i: int) -> void:
	var at := Vector3(1.99 * (-1.0 if i <= 6 else 1.0), TOP + 0.03, _spots[i].z)
	var plaque := MeshInstance3D.new()
	var slab := BoxMesh.new()
	slab.size = Vector3(0.46, 0.06, 0.40)
	plaque.mesh = slab
	plaque.position = at - Vector3.UP * 0.01
	add_child(plaque)
	plaques.append(plaque)
	var label := _label(76)
	label.position = at + Vector3.UP * 0.025
	add_child(label)
	count_labels.append(label)


## Marfim para o lado `near`, ébano para o outro: a cor da placa diz de quem é
## a cova sem precisar de legenda.
func own_side(near: int) -> void:
	for i in 14:
		var mine := (0 if i <= 6 else 1) == near
		plaques[i].material_override = MaterialFactory3D.get_ivory() if mine else MaterialFactory3D.get_wood_ebony()
		count_labels[i].modulate = Color("2a1710") if mine else TableStyle.CREAM


func face_viewer(turn: float) -> void:
	for label: Label3D in count_labels + [_float]:
		label.rotation = Vector3(-PI * 0.5, -turn, 0.0)
	for plaque in plaques:
		plaque.rotation.y = -turn


func _show_count(i: int, value: int) -> void:
	_shown[i] = value
	count_labels[i].text = str(value)


# --------------------------------------------------------------- sementes

func set_seeds(pits: Array) -> void:
	_stop()
	for i in 14:
		var pile: Array = _seeds[i]
		while pile.size() > int(pits[i]):
			var extra: Node3D = pile.pop_back()
			_home.erase(extra)
			extra.queue_free()
		while pile.size() < int(pits[i]):
			var glass := MeshInstance3D.new()
			glass.mesh = _seed_mesh
			glass.material_override = _glass[(_home.size() * 3 + i) % _glass.size()]
			glass.rotation = Vector3(_rng.randf_range(-0.3, 0.3), _rng.randf() * TAU, _rng.randf_range(-0.3, 0.3))
			add_child(glass)
			_settle_in(glass, i)
			glass.position = _home[glass]
		_final[i] = int(pits[i])
		_show_count(i, _final[i])


## Assenta a semente no ponto mais baixo que achar entre as que já estão lá: o
## monte cresce do fundo para cima, sem grade e sem atravessar.
func _settle_in(glass: Node3D, i: int) -> void:
	var axes := _axes(i)
	var room := Vector2(1.0 - SEED * 0.95 / axes.x, 1.0 - SEED * 0.95 / axes.y)
	var best := Vector3(0.0, INF, 0.0)
	for attempt in 26:
		var u := Vector2.from_angle(_rng.randf() * TAU) * sqrt(_rng.randf()) * room
		var flat := u * axes
		var y := TOP - _depth(u.length()) + SEED * FLAT
		for other: Node3D in _seeds[i]:
			var at: Vector3 = _home[other]
			var gap := Vector2(at.x - _spots[i].x, at.z - _spots[i].z).distance_to(flat)
			if gap < SEED * 2.0:
				y = maxf(y, at.y + sqrt(4.0 * SEED * SEED - gap * gap) * FLAT)
		if y < best.y:
			best = Vector3(_spots[i].x + flat.x, y, _spots[i].z + flat.y)
	_home[glass] = best
	_seeds[i].append(glass)


func snap() -> void:
	_stop()
	for i in 14:
		_show_count(i, _final[i])


func _stop() -> void:
	for tween in _tweens:
		if tween.is_valid():
			tween.kill()
	_tweens.clear()
	_float.hide()
	_moving = false
	for glass: Node3D in _home:
		glass.position = _home[glass]


func _track() -> Tween:
	var tween := create_tween()
	_tweens.append(tween)
	return tween


## `stops` são as covas em que cada semente cai, na ordem. `taken` são as covas
## levadas pela captura ao fim, para o depósito `store`.
func sow(before: Array, after: Array, origin: int, stops: Array, taken: Array, store: int) -> void:
	snap()
	for i in 14:
		if _seeds[i].size() != int(before[i]):
			set_seeds(before)
			break
	var hand: Array = _seeds[origin]
	_seeds[origin] = []
	var pace := clampf(2.2 / stops.size(), 0.09, 0.21)
	_busy_until = _clock
	_moving = true
	_show_count(origin, 0)
	for k in hand.size():
		var glass: Node3D = hand[k]
		var off := Vector3.UP * HAND + _cluster(k)
		_settle_in(glass, stops[k])
		var tween := _track()
		tween.tween_property(glass, "position", _spots[origin] + off, LIFT).set_trans(Tween.TRANS_SINE)
		for j in k + 1:
			tween.tween_property(glass, "position", _spots[stops[j]] + off, pace).set_trans(Tween.TRANS_SINE)
		tween.tween_property(glass, "position", _home[glass], DROP).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tween.tween_callback(_land.bind(stops[k], k))
	_busy_until += LIFT + pace * stops.size() + DROP + 0.05
	if not taken.is_empty():
		_gather(taken, store, true)
	for i in 14:
		_final[i] = int(after[i])


## O que sobrou nas covas vai para os depósitos no fim da partida.
func sweep(after: Array) -> void:
	if not _moving:
		_busy_until = _clock
		_moving = true
	_gather([0, 1, 2, 3, 4, 5], 6, false)
	_gather([7, 8, 9, 10, 11, 12], 13, false)
	for i in 14:
		_final[i] = int(after[i])


func _gather(from: Array, store: int, prize: bool) -> void:
	var wait := _busy_until - _clock + 0.22
	var total := 0
	for i: int in from:
		for glass: Node3D in _seeds[i]:
			var start: Vector3 = _home[glass]
			_settle_in(glass, store)
			var tween := _track()
			tween.tween_interval(wait + total * 0.045)
			tween.tween_method(_arc.bind(glass, start, _home[glass]), 0.0, 1.0, 0.42)
			tween.tween_callback(_land.bind(store, total))
			total += 1
		_seeds[i] = []
	if total == 0:
		return
	var note := _track()
	note.tween_interval(wait)
	note.tween_callback(func() -> void:
		for i: int in from:
			_show_count(i, 0)
		if prize:
			AudioManager.play_capture()
			_flash(store)
			_announce(store, total))
	_busy_until += 0.22 + total * 0.045 + 0.45
	if prize:
		_busy_until += 0.35


func _arc(t: float, glass: Node3D, start: Vector3, end: Vector3) -> void:
	glass.position = start.lerp(end, t) + Vector3.UP * sin(t * PI) * 0.8


func _cluster(k: int) -> Vector3:
	return Vector3(cos(k * 2.4), 0.0, sin(k * 2.4)) * SEED * 0.95 * sqrt(k) \
		+ Vector3.UP * SEED * 0.7 * (k % 2)


func _land(i: int, k: int) -> void:
	_show_count(i, _shown[i] + 1)
	AudioManager.play_sound("chip_drop", -9.0, 1.15 + minf(k, 12) * 0.035)


func _announce(store: int, total: int) -> void:
	_float.text = "+%d" % total
	_float.position = _spots[store] + Vector3.UP * 0.5
	_float.show()
	var rise := _track()
	rise.tween_property(_float, "position:y", TOP + 1.1, 0.95).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)


## O aro do depósito pisca duas vezes: captura e jogada extra terminam ali.
func _flash(store: int) -> void:
	paint_ring(store, RING_OPEN)
	var pulse := _track().set_loops(2)
	pulse.tween_property(_rings[store], "emission_energy_multiplier", 2.4, 0.16)
	pulse.tween_property(_rings[store], "emission_energy_multiplier", 0.4, 0.22)


func cheer(store: int) -> void:
	var pulse := _track()
	pulse.tween_interval(settle_left())
	pulse.tween_callback(_flash.bind(store))
	_busy_until += 0.5
