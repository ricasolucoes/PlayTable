extends RefCounted

## A pedra: marfim colado em nogueira, vinco, pino de latão e pontos escavados.
## Só a camada de baixo faz sombra: a de cima riscava a própria face.
## Nasce comprida em Z, com `a` em -Z, e a origem na base.

const LEN := 0.82
const WID := 0.41
const BACK := 0.09
const FACE := 0.13
const THICK := BACK + FACE - 0.03

static var _ivory: StandardMaterial3D
static var _fresh: StandardMaterial3D
static var _walnut: StandardMaterial3D
static var _brass: StandardMaterial3D
static var _hole: StandardMaterial3D
static var _ink: StandardMaterial3D


## `yaw` é o giro que a pedra terá na mesa: a luz dos pontos vem sempre do alto.
static func build(tile: Dictionary, yaw := 0.0, fresh := false) -> Node3D:
	_prepare()
	var root := Node3D.new()
	_part(root, MeshBuilder3D.create_domino_tile(LEN, WID, BACK), _walnut, Vector3(0, BACK * 0.5, 0))
	_part(root, MeshBuilder3D.create_domino_tile(LEN, WID, FACE), _fresh if fresh else _ivory,
		Vector3(0, THICK - FACE * 0.5, 0)).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var groove := BoxMesh.new()
	groove.size = Vector3(WID * 0.80, 0.004, 0.018)
	_part(root, groove, _ink, Vector3(0, THICK, 0)).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pin := SphereMesh.new()
	pin.radius = 0.038
	pin.height = 0.038
	pin.radial_segments = 14
	pin.rings = 6
	_part(root, pin, _brass, Vector3(0, THICK, 0))
	root.add_child(_pips(tile["a"], tile["b"], yaw))
	return root


## Só o verso, para o monte e para as pedras em pé dos adversários.
static func build_back() -> Node3D:
	_prepare()
	var root := Node3D.new()
	_part(root, MeshBuilder3D.create_domino_tile(LEN, WID, FACE), _ivory, Vector3(0, FACE * 0.5, 0))
	_part(root, MeshBuilder3D.create_domino_tile(LEN, WID, BACK), _walnut, Vector3(0, THICK - BACK * 0.5, 0)) \
		.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return root


static func _part(root: Node3D, mesh: Mesh, material: Material, at: Vector3) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = material
	part.position = at
	root.add_child(part)
	return part


static func _pips(a: int, b: int, yaw: float) -> MultiMeshInstance3D:
	var spots: Array[Vector3] = []
	for half in [[a, -LEN * 0.25], [b, LEN * 0.25]]:
		for slot: Vector2 in DominoTile2D.LAYOUT[clampi(half[0], 0, 6)]:
			spots.append(Vector3(slot.x * 0.108, THICK + 0.003, half[1] + slot.y * 0.108))
	var quad := PlaneMesh.new()
	quad.size = Vector2.ONE * 0.104
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = quad
	many.instance_count = spots.size()
	for i in spots.size():
		many.set_instance_transform(i, Transform3D(Basis(Vector3.UP, -yaw), spots[i]))
	var pips := MultiMeshInstance3D.new()
	pips.multimesh = many
	pips.material_override = _hole
	pips.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return pips


static func _prepare() -> void:
	if _ivory != null:
		return
	_ivory = _polished(Color("eee2c6"), 0.34)
	_fresh = _polished(Color("fbe3a4"), 0.34)
	_walnut = _polished(Color("54301d"), 0.42)
	# Metal puro reflete o salão escuro e vira um ponto preto deste tamanho.
	_brass = _polished(Color("dca43f"), 0.28)
	_brass.metallic = 0.25
	_ink = _polished(Color("3a2a20"), 0.8)
	_hole = StandardMaterial3D.new()
	_hole.albedo_texture = ImageTexture.create_from_image(_drilled())
	_hole.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_hole.roughness = 0.7
	_hole.metallic_specular = 0.2


static func _polished(color: Color, roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	material.metallic_specular = 0.45
	return material


## Um furo visto de cima: a parede do alto fica na sombra e a de baixo pega luz.
static func _drilled() -> Image:
	const SIDE := 64
	var image := Image.create(SIDE, SIDE, false, Image.FORMAT_RGBA8)
	for y in SIDE:
		for x in SIDE:
			var p := (Vector2(x, y) + Vector2(0.5, 0.5)) / SIDE * 2.0 - Vector2.ONE
			var low := smoothstep(-0.5, 0.9, p.y / maxf(p.length(), 0.01))
			var wall := smoothstep(0.62, 0.80, p.length())
			var color := Color("17100e").lerp(Color("4a352a"), smoothstep(0.1, 0.9, p.y))
			color = color.lerp(Color("0d0807").lerp(Color("fff8e4"), low), wall)
			color.a = 1.0 - smoothstep(0.84, 0.98, p.length())
			image.set_pixel(x, y, color)
	image.generate_mipmaps()
	return image
