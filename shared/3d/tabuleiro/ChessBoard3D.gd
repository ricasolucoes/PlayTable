extends Board3D

## O tabuleiro do Xadrez: bordo e nogueira clara, moldura boleada com filete de
## latão e as coordenadas gravadas nela. A nogueira escura do estilo comum
## engolia o ébano; aqui a casa escura fica dois tons acima da peça.
##
## As marcas são tinta sobre a casa, não desenho por cima da tela: a peça passa
## na frente delas e o deslocamento curto da câmera não as descola.

const LATAO := Color("d8a95a")
const ALTURA_MARCA := Tokens3D.TILE_THICKNESS + 0.004

## Diz se há peça na casa (índice 0..63): o destino vazio é um ponto, a captura
## é um anel em volta da peça.
var ocupada := Callable()
## Destino sob o dedo durante o arrasto, ou -1.
var alvo := -1:
	set(value):
		if value != alvo:
			alvo = value
			_pintar_marcas()

var _marcas := MeshInstance3D.new()
var _ameaca := MeshInstance3D.new()
var _extras := Node3D.new()
var _ameaca_tween: Tween


func _init() -> void:
	for no: MeshInstance3D in [_marcas, _ameaca]:
		no.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		no.material_override = _tinta()
		add_child(no)
	add_child(_extras)


## A luz da mesa comum estoura o marfim no salão, que não tem curva de tons.
## Chave mais forte que o preenchimento devolve o volume às peças.
func setup_walnut_table(environment: TabletopEnvironment3D) -> void:
	super(environment)
	var luz := environment.theme
	luz.key_color = Color(1.0, 0.91, 0.78)
	luz.key_energy = 1.35
	luz.key_angle_deg = Vector2(-50.0, -42.0)
	luz.fill_color = Color(0.72, 0.76, 0.92)
	luz.fill_energy = 0.20
	luz.rim_color = Color(1.0, 0.80, 0.55)
	luz.rim_energy = 0.55
	luz.ambient_color = Color(0.62, 0.54, 0.48)
	luz.ambient_energy = 0.48
	environment.apply_theme(luz)


func setup_board(p_rows: int, p_cols: int, p_cell_size := 0.8, p_style := "wood_checkered") -> void:
	super(p_rows, p_cols, p_cell_size, p_style)
	_mm_marker.hide()


## Gira só as letras: as casas e a moldura são iguais dos dois lados.
func gravar_coordenadas(invertido: bool) -> void:
	for velha in _extras.get_children():
		if velha is Label3D:
			velha.queue_free()
	var meio := cols * cell_size * 0.5
	var faixa := meio + Tokens3D.BOARD_FRAME_WIDTH * 0.56
	for i in 8:
		var casa := (i - 3.5) * cell_size
		var n := 7 - i if invertido else i
		_gravar("abcdefgh"[n], Vector3(casa, 0.0, faixa), invertido)
		_gravar(str(8 - n), Vector3(-faixa, 0.0, casa), invertido)


func _gravar(texto: String, pos: Vector3, invertido: bool) -> void:
	var letra := Label3D.new()
	letra.text = texto
	letra.font_size = 56
	letra.pixel_size = 0.0042
	letra.modulate = Color("ffdf9c")
	letra.outline_size = 10
	letra.outline_modulate = Color(0.10, 0.04, 0.02, 0.9)
	# O tabuleiro gira meia volta para as pretas; a letra continua de pé.
	letra.position = (pos if not invertido else Vector3(-pos.x, 0.0, -pos.z)) + Vector3.UP * 0.028
	letra.rotation = Vector3(-PI * 0.5, PI if invertido else 0.0, 0.0)
	_extras.add_child(letra)


# ------------------------------------------------------------------ madeira

func _style_materials() -> Array[StandardMaterial3D]:
	var clara := MaterialFactory3D.get_wood_maple().duplicate() as StandardMaterial3D
	clara.albedo_color = Color(0.94, 0.86, 0.74)
	# A textura não emenda: o período é múltiplo da casa para a costura cair na
	# divisa entre duas.
	clara.uv1_scale = Vector3.ONE / (cell_size * 4.0)
	# A mesma tábua tingida: poupa gerar outra textura no telefone.
	var escura := MaterialFactory3D.get_wood_maple().duplicate() as StandardMaterial3D
	escura.albedo_color = Color(0.50, 0.345, 0.27)
	escura.uv1_scale = Vector3.ONE / (cell_size * 3.0)
	escura.uv1_offset = Vector3(1.0 / 3.0, 0.0, 2.0 / 3.0)
	return [clara, escura]


## O estado aparece na tinta sobre a casa; tingir a madeira a deixava turva.
func _state_tint(_state: int) -> Color:
	return Color.WHITE


func _build_frame() -> void:
	super()
	for velho in _extras.get_children():
		velho.queue_free()
	var dentro := cols * cell_size * 0.5
	var fora := dentro + Tokens3D.BOARD_FRAME_WIDTH
	var fundo := -Tokens3D.BOARD_SLAB_THICKNESS
	frame_mesh.position = Vector3.ZERO
	frame_mesh.mesh = _moldura([Vector2(fora - 0.02, fundo), Vector2(fora, fundo + 0.03), Vector2(fora, -0.015),
		Vector2(fora - 0.008, 0.008), Vector2(fora - 0.028, 0.020), Vector2(fora - 0.06, 0.024),
		Vector2(dentro + 0.062, 0.024), Vector2(dentro + 0.05, 0.010), Vector2(dentro + 0.05, -0.03)])
	var filete := MeshInstance3D.new()
	filete.mesh = _moldura([Vector2(dentro + 0.046, 0.0), Vector2(dentro + 0.044, 0.026), Vector2(dentro + 0.036, 0.034),
		Vector2(dentro + 0.018, 0.034), Vector2(dentro + 0.010, 0.026), Vector2(dentro + 0.008, 0.0)])
	filete.material_override = _latao()
	_extras.add_child(filete)
	_extras.add_child(_sombra_de_apoio(fora, fundo + 0.004))


## Penumbra em volta da moldura. O renderizador móvel não tem oclusão de
## ambiente, e sem ela o tabuleiro flutua sobre o tampo.
static func _sombra_de_apoio(fora: float, y: float) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var degraus := [Vector2(-0.05, 0.62), Vector2(0.06, 0.42), Vector2(0.18, 0.16), Vector2(0.36, 0.0)]
	for k in degraus.size() - 1:
		for lado in 4:
			var giro := Basis(Vector3.UP, PI * 0.5 * lado)
			var a: float = fora + degraus[k].x
			var b: float = fora + degraus[k + 1].x
			for v: Vector3 in [Vector3(-a, a, 0), Vector3(a, a, 0), Vector3(b, b, 1), Vector3(-a, a, 0), Vector3(b, b, 1), Vector3(-b, b, 1)]:
				st.set_color(Color(0.02, 0.01, 0.005, degraus[k + int(v.z)].y))
				st.add_vertex(giro * Vector3(v.x, y, v.y))
	var sombra := MeshInstance3D.new()
	sombra.mesh = st.commit()
	sombra.material_override = _tinta()
	sombra.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return sombra


static func _latao() -> StandardMaterial3D:
	var mat := MaterialFactory3D.get_gold().duplicate() as StandardMaterial3D
	# Metal puro só mostra o reflexo, e de cima o reflexo é o teto escuro.
	mat.albedo_color = LATAO
	mat.metallic = 0.55
	mat.roughness = 0.3
	return mat


## Corre um perfil (distância do centro, altura) pelos quatro lados, com os
## cantos em meia-esquadria.
static func _moldura(perfil: Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for lado in 4:
		var giro := Basis(Vector3.UP, PI * 0.5 * lado)
		for k in perfil.size() - 1:
			var p: Vector2 = perfil[k]
			var q: Vector2 = perfil[k + 1]
			var normal := giro * Vector3(0.0, p.x - q.x, q.y - p.y).normalized()
			var a := giro * Vector3(-p.x, p.y, p.x)
			var b := giro * Vector3(p.x, p.y, p.x)
			var c := giro * Vector3(q.x, q.y, q.x)
			var d := giro * Vector3(-q.x, q.y, q.x)
			for v: Vector3 in [a, c, b, a, d, c]:
				st.set_normal(normal)
				st.set_uv(Vector2(v.x, v.z))
				st.add_vertex(v)
	st.generate_tangents()
	return st.commit()


# ------------------------------------------------------------------- marcas

static func _tinta() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat


func _refresh_all_instances() -> void:
	super()
	_pintar_marcas()


## Cada estado tem forma própria, além da cor: moldura cheia na peça escolhida,
## cantoneiras no último lance, ponto ou anel no destino e casa inteira no rei
## em xeque.
func _pintar_marcas() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var m := cell_size * 0.5
	for i in _states.size():
		var state := _states[i]
		if state == CellState.NORMAL:
			continue
		var o := get_cell_position_3d(i / cols, i % cols, ALTURA_MARCA)
		match state:
			CellState.SELECTED:
				_quadro(st, o, m * 0.97, 0.0, Color(TableStyle.AMBER, 0.42))
				_quadro(st, o, m * 0.97, m * 0.84, TableStyle.GOLD)
			CellState.LAST_MOVE:
				_quadro(st, o, m * 0.97, 0.0, Color(TableStyle.AMBER, 0.30))
				_cantos(st, o, m * 0.95, Color("fff0c4"))
			CellState.INVALID:
				_quadro(st, o, m * 0.97, 0.0, Color(0.80, 0.08, 0.05, 0.62))
				_quadro(st, o, m * 0.97, m * 0.80, Color("ff6a55"))
			CellState.VALID:
				if i == alvo:
					_quadro(st, o, m * 0.97, 0.0, Color(TableStyle.GREEN, 0.45))
				if ocupada.is_valid() and ocupada.call(i):
					_anel(st, o, m * 0.94, m * 0.70, Color(0.03, 0.12, 0.09, 0.8))
					_anel(st, o, m * 0.90, m * 0.74, TableStyle.GREEN)
				else:
					_anel(st, o, m * 0.35, 0.0, Color(0.03, 0.12, 0.09, 0.8))
					_anel(st, o + Vector3.UP * 0.001, m * 0.27, 0.0, TableStyle.GREEN)
	_marcas.mesh = st.commit()


static func _quadro(st: SurfaceTool, o: Vector3, fora: float, dentro: float, cor: Color) -> void:
	st.set_color(cor)
	var cantos := [Vector3(-1, 0, -1), Vector3(1, 0, -1), Vector3(1, 0, 1), Vector3(-1, 0, 1)]
	for k in 4:
		var a: Vector3 = cantos[k]
		var b: Vector3 = cantos[(k + 1) % 4]
		for v: Vector3 in [a * fora, b * fora, b * dentro, a * fora, b * dentro, a * dentro]:
			st.add_vertex(o + v)


static func _cantos(st: SurfaceTool, o: Vector3, fora: float, cor: Color) -> void:
	st.set_color(cor)
	var perna := fora * 0.52
	var largo := fora * 0.13
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			var c := Vector3(x * fora, 0, z * fora)
			for braco: Vector2 in [Vector2(perna, largo), Vector2(largo, perna)]:
				var dx := Vector3(-x * braco.x, 0, 0)
				var dz := Vector3(0, 0, -z * braco.y)
				for v: Vector3 in [c, c + dx, c + dx + dz, c, c + dx + dz, c + dz]:
					st.add_vertex(o + v)


static func _anel(st: SurfaceTool, o: Vector3, fora: float, dentro: float, cor: Color) -> void:
	st.set_color(cor)
	for k in 28:
		var a := Vector3(cos(TAU * k / 28.0), 0, sin(TAU * k / 28.0))
		var b := Vector3(cos(TAU * (k + 1) / 28.0), 0, sin(TAU * (k + 1) / 28.0))
		for v: Vector3 in [a * fora, b * fora, b * dentro, a * fora, b * dentro, a * dentro]:
			st.add_vertex(o + v)


## Risca de quem dá o xeque até o rei. Some sozinha: a casa vermelha fica.
func mostrar_ameaca(de: int, para: int) -> void:
	var a := get_cell_position_3d(de / cols, de % cols, ALTURA_MARCA + 0.002)
	var b := get_cell_position_3d(para / cols, para % cols, ALTURA_MARCA + 0.002)
	var rumo := (b - a).normalized()
	var lado := rumo.cross(Vector3.UP) * cell_size
	var ponta := b - rumo * cell_size * 0.42
	var pescoco := ponta - rumo * cell_size * 0.34
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_color(Color("ff5a45"))
	for v: Vector3 in [a - lado * 0.05, a + lado * 0.05, pescoco + lado * 0.09, a - lado * 0.05, pescoco + lado * 0.09,
			pescoco - lado * 0.09, pescoco - lado * 0.24, pescoco + lado * 0.24, ponta]:
		st.add_vertex(v)
	_ameaca.mesh = st.commit()
	if _ameaca_tween:
		_ameaca_tween.kill()
	_ameaca.show()
	_ameaca.transparency = 0.0
	_ameaca_tween = create_tween()
	_ameaca_tween.tween_interval(0.7)
	_ameaca_tween.tween_property(_ameaca, "transparency", 1.0, 0.3)
	_ameaca_tween.tween_callback(_ameaca.hide)


func limpar_ameaca() -> void:
	if _ameaca_tween:
		_ameaca_tween.kill()
	_ameaca.hide()
