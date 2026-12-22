extends Node3D

## A caixa do Jogo da Velha: moldura de mogno com filete de latão e nove casas
## entalhadas com fundo de ébano. As medidas daqui valem para as peças, o toque
## e a câmera.

const PITCH := 1.0
const WELL := 0.88
const TOP := 0.30
const FLOOR := 0.17
const FRAME := 0.29
const SPAN := 3.0 * PITCH + 2.0 * FRAME

## Altura em que a vareta da vitória pousa, sobre as peças.
const ROD_Y := FLOOR + 0.215
const ROD_RADIUS := 0.045
const ROD_OVERHANG := 0.40

static var _mesh: ArrayMesh
static var _grain: Array[ImageTexture] = []

var _rod := Node3D.new()
var _shaft := MeshInstance3D.new()
var _tip := MeshInstance3D.new()
var _length := 0.0
var _stroke: Tween


func _ready() -> void:
	if _mesh == null:
		_mesh = _build()
	var box := MeshInstance3D.new()
	box.mesh = _mesh
	add_child(box)
	_build_rod()


static func cell_center(idx: int) -> Vector3:
	return Vector3((idx % 3 - 1) * PITCH, FLOOR, (floori(idx / 3.0) - 1) * PITCH)


## Os quatro cantos da caixa, em volta, para o toque saber onde ela termina.
static func corners() -> PackedVector3Array:
	var half := SPAN * 0.5
	return PackedVector3Array([Vector3(-half, TOP, -half), Vector3(half, TOP, -half),
		Vector3(half, TOP, half), Vector3(-half, TOP, half)])


# ------------------------------------------------------------ vareta da vitória

## A vareta corre da primeira à última casa da trinca.
func strike(from_idx: int, to_idx: int, delay := 0.0) -> void:
	var from := cell_center(from_idx)
	var along := cell_center(to_idx) - from
	var dir := along.normalized()
	_length = along.length() + ROD_OVERHANG * 2.0
	_rod.position = Vector3(from.x, ROD_Y, from.z) - dir * ROD_OVERHANG
	_rod.rotation = Vector3(0, -atan2(dir.z, dir.x), 0)
	_stop()
	if Quality3D.reduced_motion():
		_extend(1.0)
		return
	_stroke = create_tween()
	_stroke.tween_interval(delay)
	_stroke.tween_method(_extend, 0.0, 1.0, 0.42).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)


func clear_strike() -> void:
	_stop()
	_rod.hide()


func strike_visible() -> bool:
	return _rod.visible


func _stop() -> void:
	if _stroke:
		_stroke.kill()
	_stroke = null


func _extend(t: float) -> void:
	_rod.show()
	var reach := maxf(_length * t, 0.001)
	_shaft.scale = Vector3(1, reach, 1)
	_shaft.position.x = reach * 0.5
	_tip.position.x = reach


func _build_rod() -> void:
	var lacquer := StandardMaterial3D.new()
	lacquer.albedo_color = Color("a3121c")
	lacquer.roughness = 0.28
	lacquer.clearcoat_enabled = true
	lacquer.clearcoat = 0.8
	lacquer.clearcoat_roughness = 0.12
	var shaft := CylinderMesh.new()
	shaft.top_radius = ROD_RADIUS
	shaft.bottom_radius = ROD_RADIUS
	shaft.height = 1.0
	shaft.radial_segments = 20
	shaft.material = lacquer
	_shaft.mesh = shaft
	_shaft.rotation.z = PI * 0.5
	var knob := SphereMesh.new()
	knob.radius = ROD_RADIUS * 1.45
	knob.height = knob.radius * 2.0
	knob.radial_segments = 24
	knob.rings = 12
	knob.material = brass()
	var base := MeshInstance3D.new()
	base.mesh = knob
	_tip.mesh = knob
	for part in [_shaft, base, _tip]:
		_rod.add_child(part)
	_rod.hide()
	add_child(_rod)


# ------------------------------------------------------------------- materiais

static func brass() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("e0a84a")
	mat.metallic = 0.92
	mat.metallic_specular = 0.6
	mat.roughness = 0.30
	return mat


## Madeira encerada. O veio é ruído contínuo esticado na direção V, sem emenda:
## a caixa tem uma peça só e a textura comum das mesas se partia no meio dela.
static func _wood(tint: Color, grain: Vector2, shift := 0.0) -> StandardMaterial3D:
	if _grain.is_empty():
		var noise := FastNoiseLite.new()
		noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		noise.seed = 41
		noise.frequency = 0.011
		noise.fractal_octaves = 5
		noise.fractal_gain = 0.62
		noise.domain_warp_enabled = true
		noise.domain_warp_amplitude = 24.0
		noise.domain_warp_frequency = 0.006
		var veins := noise.get_seamless_image(512, 512)
		var relief := veins.duplicate() as Image
		relief.bump_map_to_normal_map(1.6)
		veins.convert(Image.FORMAT_RGB8)
		veins.adjust_bcs(1.35, 0.55, 1.0)
		for image: Image in [veins, relief]:
			image.generate_mipmaps()
			_grain.append(ImageTexture.create_from_image(image))
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.albedo_texture = _grain[0]
	mat.normal_enabled = true
	mat.normal_texture = _grain[1]
	mat.normal_scale = 0.35
	mat.roughness = 0.5
	mat.clearcoat_enabled = true
	mat.clearcoat = 0.3
	mat.clearcoat_roughness = 0.38
	mat.texture_filter = Quality3D.texture_filter()
	mat.uv1_scale = Vector3(grain.x, grain.y, 1.0)
	mat.uv1_offset = Vector3(shift, shift * 0.6, 0.0)
	return mat


## O que o latão reflete: três janelas de luz quente num salão escuro. O céu
## padrão da mesa é quase preto e deixaria o metal sem brilho.
static func studio_sky() -> Sky:
	var width := 128
	var height := 64
	# Cada luz: azimute e altura em fração da panorâmica, meia-largura e meia-altura.
	var lamps := [
		[Vector2(0.50, 0.16), Vector2(0.13, 0.085), Color(5.2, 4.3, 3.0)],
		[Vector2(0.20, 0.24), Vector2(0.06, 0.10), Color(3.2, 2.5, 1.6)],
		[Vector2(0.82, 0.22), Vector2(0.05, 0.12), Color(2.6, 2.1, 1.5)],
	]
	var image := Image.create(width, height, false, Image.FORMAT_RGBF)
	for y in height:
		for x in width:
			var at := Vector2((x + 0.5) / width, (y + 0.5) / height)
			var color := Color(0.42, 0.36, 0.33).lerp(Color(0.10, 0.07, 0.06), smoothstep(0.30, 0.62, at.y))
			for lamp in lamps:
				var gap: Vector2 = at - lamp[0]
				gap.x = absf(gap.x)
				gap.x = minf(gap.x, 1.0 - gap.x)
				var extent: Vector2 = lamp[1]
				var level := (1.0 - smoothstep(0.7, 1.3, gap.x / extent.x)) \
					* (1.0 - smoothstep(0.7, 1.3, absf(gap.y) / extent.y))
				color += (lamp[2] as Color) * level
			image.set_pixel(x, y, color)
	var panorama := PanoramaSkyMaterial.new()
	panorama.panorama = ImageTexture.create_from_image(image)
	var sky := Sky.new()
	sky.sky_material = panorama
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	return sky


# ------------------------------------------------------------------- geometria

static func _build() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var lattice := surface()
	var floors := surface()
	for idx in 9:
		var center := cell_center(idx) * Vector3(1, 0, 1)
		var rim := _square(WELL * 0.5, 0.11, 8)
		var edge := PackedVector2Array()
		for p in rim:
			edge.append(p / maxf(absf(p.x), absf(p.y)) * PITCH * 0.5)
		var rings: Array[PackedVector3Array] = [_raise(edge, TOP, center), _raise(rim, TOP, center)]
		for step in [[0.004, 0.0], [0.012, 0.004], [0.020, 0.014], [0.024, 0.026], [0.032, 0.118], [0.036, 0.126]]:
			rings.append(_raise(_square(WELL * 0.5 - step[0], 0.11 - step[0], 8), TOP - step[1], center))
		loft(lattice, rings)
		var bed := _square(WELL * 0.5 - 0.034, 0.076, 8)
		loft(floors, [_raise(bed, FLOOR, center), _raise(_square(WELL * 0.5 - 0.06, 0.05, 8), FLOOR, center),
			_raise(_square(0.0, 0.0, 8), FLOOR, center)])
	_finish(mesh, lattice, _wood(Color(0.60, 0.345, 0.20), Vector2(0.62, 0.075)))
	_finish(mesh, floors, _wood(Color(0.215, 0.135, 0.10), Vector2(0.62, 0.075), 0.37))

	var frame := surface()
	_loft_along(frame, _frame([[-0.03, TOP - 0.03], [0.0, TOP - 0.03], [0.012, TOP - 0.028], [0.022, TOP - 0.004],
		[0.026, TOP], [0.045, TOP], [0.046, TOP - 0.01], [0.067, TOP - 0.01], [0.068, TOP], [0.09, TOP],
		[0.095, TOP + 0.001], [0.11, TOP + 0.022], [0.135, TOP + 0.036], [0.17, TOP + 0.042],
		[0.205, TOP + 0.036], [0.232, TOP + 0.018], [0.245, TOP - 0.006], [0.249, TOP - 0.03],
		[0.252, 0.10], [0.254, 0.085], [0.27, 0.07], [0.284, 0.05], [0.288, 0.03], [FRAME, 0.0]]))
	_finish(mesh, frame, _wood(Color(0.42, 0.175, 0.105), Vector2(0.9, 1.0), 0.6))

	var inlay := surface()
	loft(inlay, _frame([[0.046, TOP - 0.008], [0.050, TOP + 0.003], [0.064, TOP + 0.003], [0.067, TOP - 0.008]]))
	_finish(mesh, inlay, brass())
	_finish(mesh, _ground_shadow(), _shadow_material(), false)
	return mesh


static func surface() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


static func _finish(mesh: ArrayMesh, st: SurfaceTool, material: Material, lit := true) -> void:
	if lit:
		st.generate_normals()
		st.generate_tangents()
	st.commit(mesh)
	mesh.surface_set_material(mesh.get_surface_count() - 1, material)


## Costura anéis com o mesmo número de pontos. Toda face olha para cima, porque
## nada aqui tem a borda virada para dentro.
static func loft(st: SurfaceTool, rings: Array[PackedVector3Array], colors := PackedColorArray()) -> void:
	for r in rings.size() - 1:
		var outer := rings[r]
		var inner := rings[r + 1]
		var count := outer.size()
		for i in count:
			var j := (i + 1) % count
			for tri: Array in [[outer[i], outer[j], inner[j]], [outer[i], inner[j], inner[i]]]:
				var a: Vector3 = tri[0]
				var b: Vector3 = tri[1]
				var c: Vector3 = tri[2]
				var normal := (a - c).cross(a - b)
				if normal.length_squared() < 1e-14:
					continue
				for v: Vector3 in ([a, b, c] if normal.y > 0.0 else [a, c, b]):
					if not colors.is_empty():
						st.set_color(colors[r] if v in outer else colors[r + 1])
					st.set_uv(Vector2(v.x, v.z))
					st.add_vertex(v)


## Como `loft`, com o veio correndo ao longo da moldura e virando com ela.
static func _loft_along(st: SurfaceTool, rings: Array[PackedVector3Array]) -> void:
	var count := rings[0].size()
	var middle := rings[floori(rings.size() / 2.0)]
	var run := PackedFloat32Array([0.0])
	for i in count:
		run.append(run[i] + middle[i].distance_to(middle[(i + 1) % count]))
	var across := 0.0
	for r in rings.size() - 1:
		var width := rings[r][0].distance_to(rings[r + 1][0])
		for i in count:
			var j := (i + 1) % count
			var quad := [[rings[r][i], across, i], [rings[r][j], across, i + 1],
				[rings[r + 1][j], across + width, i + 1], [rings[r + 1][i], across + width, i]]
			for tri: Array in [[quad[0], quad[1], quad[2]], [quad[0], quad[2], quad[3]]]:
				var a: Vector3 = tri[0][0]
				var normal: Vector3 = (a - tri[2][0]).cross(a - tri[1][0])
				if normal.length_squared() < 1e-14:
					continue
				for corner: Array in (tri if normal.y > 0.0 else [tri[0], tri[2], tri[1]]):
					# Um número inteiro de repetições fecha a volta sem emenda.
					st.set_uv(Vector2(corner[1], run[corner[2]] / run[count]))
					st.add_vertex(corner[0])
		across += width


static func _frame(profile: Array) -> Array[PackedVector3Array]:
	var rings: Array[PackedVector3Array] = []
	for step in profile:
		rings.append(_raise(_square(PITCH * 1.5 + step[0], maxf(0.0, 0.05 + step[0]), 8), step[1]))
	return rings


static func _ground_shadow() -> SurfaceTool:
	var rings: Array[PackedVector3Array] = []
	var colors := PackedColorArray()
	for i in 7:
		var t := i / 6.0
		rings.append(_raise(_square(SPAN * 0.5 - 0.05 + 0.30 * t, 0.10 + 0.30 * t, 8), 0.004))
		colors.append(Color(0, 0, 0, 0.62 * (1.0 - t) * (1.0 - t)))
	var st := surface()
	loft(st, rings, colors)
	return st


static func _shadow_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	return mat


static func _raise(outline: PackedVector2Array, y: float, center := Vector3.ZERO) -> PackedVector3Array:
	var ring := PackedVector3Array()
	for p in outline:
		ring.append(center + Vector3(p.x, y, p.y))
	return ring


## Quadrado de cantos arredondados. O ponto do meio de cada arco cai na diagonal.
static func _square(half: float, radius: float, steps: int) -> PackedVector2Array:
	var points := PackedVector2Array()
	for k in 4:
		var turn := k * PI * 0.5
		var corner := Vector2(half - radius, half - radius).rotated(turn)
		for i in steps + 1:
			points.append(corner + Vector2.from_angle(turn + PI * 0.5 * i / steps) * radius)
	return points
