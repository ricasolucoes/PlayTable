extends Node3D

## O que cerca as 64 casas: moldura, linhas do pano e os dois suportes de discos.
## Cada lado começa com 30 discos no suporte e a jogada sai dele, como na caixa
## de Othello; o que resta ali é quanto falta para a partida acabar.

const Disc := preload("res://games/reversi/ReversiDisc.gd")

## Quanto cada suporte ocupa além da moldura.
const RACK := 0.68
const LIP := 0.05
const PER_SIDE := 30
const PITCH := Disc.HEIGHT + 0.004
const FRAME := Tokens3D.BOARD_FRAME_WIDTH
const RIM_TOP := 0.10

## Anel das casas possíveis: claro o bastante para ler pela luz, não pela cor.
const MOVE_COLOR := Color(0.74, 1.0, 0.82)

static var _wood: StandardMaterial3D

var _racks: Array[Node3D] = []
var _discs: Array[MultiMeshInstance3D] = []
var _half := 3.3
var _near_side := 1
var _stock := {1: PER_SIDE, 2: PER_SIDE}

var _moves := MultiMeshInstance3D.new()
var _last := MeshInstance3D.new()
var _moves_tween: Tween
var _last_tween: Tween


## `extent` é o lado do tabuleiro com moldura; `cell`, o da casa.
func build(extent: float, cell: float) -> void:
	_half = extent * 0.5
	_build_frame(extent)
	_build_lines(cell)
	for i in 2:
		_build_rack(extent)
	_build_marks()
	_hang_lamp()
	arrange(false, true)


## Suporte próximo para quem joga aqui, distante para o rival. Em tela larga os
## dois passam para as laterais, onde não custam altura ao tabuleiro.
func arrange(sideways: bool, racks: bool) -> void:
	for i in 2:
		var way := 1.0 if i == 0 else -1.0
		var reach := way * (_half + RACK * 0.5)
		_racks[i].visible = racks
		_racks[i].position = Vector3(reach, 0.0, 0.0) if sideways else Vector3(0.0, 0.0, reach)
		_racks[i].rotation.y = PI * 0.5 if sideways else 0.0


func has_racks() -> bool:
	return _racks[0].visible


## Acende os anéis das jogadas possíveis depois de `delay`.
func show_moves(spots: Array[Vector3], delay: float) -> void:
	hide_moves()
	var flat := Basis.IDENTITY.scaled(Vector3(1.0, 0.4, 1.0))
	for i in spots.size():
		_moves.multimesh.set_instance_transform(i, Transform3D(flat, spots[i] + Vector3.UP * 0.012))
	_moves.multimesh.visible_instance_count = spots.size()
	_fade_moves(0.0)
	_moves_tween = create_tween()
	_moves_tween.tween_method(_fade_moves, 0.0, 0.88, Tokens3D.DUR_FAST).set_delay(delay)


func hide_moves() -> void:
	if _moves_tween:
		_moves_tween.kill()
	_moves.multimesh.visible_instance_count = 0


func move_count() -> int:
	return _moves.multimesh.visible_instance_count


func _fade_moves(alpha: float) -> void:
	for i in move_count():
		_moves.multimesh.set_instance_color(i, Color(MOVE_COLOR, alpha))


## Filete dourado sobre o último disco jogado.
func mark_last(at: Vector3, delay: float) -> void:
	clear_last()
	_last.position = at + Vector3.UP * 0.002
	_last_tween = create_tween()
	_last_tween.tween_callback(_last.show).set_delay(delay)


func clear_last() -> void:
	if _last_tween:
		_last_tween.kill()
	_last.hide()


func set_stock(black: int, white: int, near_side: int) -> void:
	_near_side = near_side
	_stock = {1: black, 2: white}
	_show_stock()


func stock(side: int) -> int:
	return _stock[side]


## Tira o próximo disco do suporte e devolve onde ele estava. Quem fica sem
## discos usa os do outro, que é a regra da mesa quando alguém passa a vez.
func take(side: int) -> Transform3D:
	var from: int = side if _stock[side] > 0 else 3 - side
	_stock[from] = maxi(0, _stock[from] - 1)
	var index := 0 if from == _near_side else 1
	var rack := _racks[index]
	var at := rack.transform * _slot(_stock[from])
	_show_stock()
	if not rack.visible:
		at.origin = Vector3(0.0, 0.3, (_half + 0.6) * (1.0 if index == 0 else -1.0))
	return at


func _show_stock() -> void:
	for i in 2:
		_discs[i].multimesh.visible_instance_count = _stock[_near_side if i == 0 else 3 - _near_side]


func _slot(index: int) -> Transform3D:
	return Transform3D(Basis(Vector3.BACK, PI * 0.5),
		Vector3((index - (PER_SIDE - 1) * 0.5) * PITCH, -0.05, 0.0))


func _build_frame(extent: float) -> void:
	var inner := extent - FRAME * 2.0
	var reach := _half - FRAME * 0.5
	for way: float in [-1.0, 1.0]:
		_bar(self, Vector3(extent, 0.20, FRAME), Vector3(0.0, RIM_TOP - 0.10, way * reach))
		_bar(self, Vector3(FRAME, 0.198, inner + 0.04), Vector3(way * reach, RIM_TOP - 0.10, 0.0))
		# O filete separa o pano da madeira sem depender da sombra.
		_box(self, Vector3(inner + 0.05, 0.02, 0.028), Vector3(0.0, 0.055, way * (inner * 0.5 + 0.012)),
			MaterialFactory3D.get_bronze())
		_box(self, Vector3(0.028, 0.02, inner + 0.05), Vector3(way * (inner * 0.5 + 0.012), 0.055, 0.0),
			MaterialFactory3D.get_bronze())


func _build_lines(cell: float) -> void:
	var ink := MaterialFactory3D.get_felt_casino(Color(0.012, 0.085, 0.05))
	var side := cell * 8.0
	for i in range(1, 8):
		var at := i * cell - side * 0.5
		_box(self, Vector3(side, 0.006, 0.022), Vector3(0.0, 0.0455, at), ink)
		_box(self, Vector3(0.022, 0.006, side), Vector3(at, 0.0455, 0.0), ink)
	var dot := CylinderMesh.new()
	dot.top_radius = 0.058
	dot.bottom_radius = 0.058
	dot.height = 0.008
	for x: float in [-2.0, 2.0]:
		for z: float in [-2.0, 2.0]:
			_mesh(self, dot, Vector3(x * cell, 0.047, z * cell), ink)


func _build_rack(extent: float) -> void:
	var rack := Node3D.new()
	add_child(rack)
	_racks.append(rack)
	_box(rack, Vector3(extent - 0.1, 0.05, RACK), Vector3(0.0, 0.0, 0.0), MaterialFactory3D.get_wood_ebony())
	var cap := (extent - PER_SIDE * PITCH) * 0.5 - 0.02
	for way: float in [-1.0, 1.0]:
		# Desce além do tampo: o pé dos discos passa dali e apareceria por baixo.
		_bar(rack, Vector3(extent, 0.235, LIP), Vector3(0.0, -0.0325, way * (RACK - LIP) * 0.5))
		_bar(rack, Vector3(cap, 0.168, RACK - 0.02), Vector3(way * (extent - cap) * 0.5, 0.0, 0.0))
	var discs := MultiMeshInstance3D.new()
	discs.multimesh = MultiMesh.new()
	discs.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	discs.multimesh.mesh = Disc.disc_mesh()
	discs.multimesh.instance_count = PER_SIDE
	discs.material_override = Disc.lacquer()
	for i in PER_SIDE:
		discs.multimesh.set_instance_transform(i, _slot(i))
	rack.add_child(discs)
	_discs.append(discs)


func _build_marks() -> void:
	_moves.multimesh = MultiMesh.new()
	_moves.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_moves.multimesh.use_colors = true
	_moves.multimesh.mesh = _ring(0.150, 0.192)
	_moves.multimesh.instance_count = 64
	_moves.multimesh.visible_instance_count = 0
	_moves.material_override = StateShader3D.marker()
	_moves.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_moves)
	_last.mesh = _ring(0.072, 0.108)
	_last.scale.y = 0.3
	_last.material_override = MaterialFactory3D.get_gold()
	_last.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_last.hide()
	add_child(_last)


func _ring(inner: float, outer: float) -> TorusMesh:
	var ring := TorusMesh.new()
	ring.inner_radius = inner
	ring.outer_radius = outer
	ring.rings = Quality3D.radial_segments(32)
	ring.ring_segments = 6
	return ring


## O lustre do salão visto na laca: quase só brilho, para o disco escuro ter
## volume sem o feltro clarear.
func _hang_lamp() -> void:
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(-1.6, 5.0, -4.2)
	lamp.omni_range = 18.0
	lamp.light_color = Color(1.0, 0.86, 0.64)
	lamp.light_energy = 1.1
	lamp.light_specular = 2.0
	add_child(lamp)


func _bar(parent: Node3D, size: Vector3, at: Vector3) -> void:
	_mesh(parent, MeshBuilder3D.rounded_box(size, 0.035, 5), at, _frame_wood())


func _box(parent: Node3D, size: Vector3, at: Vector3, material: Material) -> void:
	var box := BoxMesh.new()
	box.size = size
	_mesh(parent, box, at, material)


func _mesh(parent: Node3D, mesh: Mesh, at: Vector3, material: Material) -> void:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = at
	node.material_override = material
	parent.add_child(node)


## A textura do mogno não emenda: na escala padrão a costura cai no meio da
## moldura. Aqui ela se repete menos e a emenda fica fora do tabuleiro.
static func _frame_wood() -> StandardMaterial3D:
	if _wood == null:
		_wood = MaterialFactory3D.get_wood_mahogany().duplicate()
		_wood.uv1_scale = Vector3.ONE * 0.115
		_wood.uv1_offset = Vector3.ONE * 0.5
	return _wood
