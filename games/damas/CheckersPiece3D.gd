extends "res://shared/3d/tabuleiro/ChessPiece3D.gd"

## A peça de damas: disco torneado com friso na lateral e ranhuras na face. A
## dama é o disco dobrado, como na mesa de verdade, com uma coroa de latão.

const Torno := preload("res://shared/3d/tabuleiro/ChessCarver.gd")

const RAIO := 0.325
const ALTURA := 0.155
const LADOS := 48

signal coroada

static var _discos: Dictionary = {}
static var _coroas: Dictionary = {}
static var _materiais: Dictionary = {}

var _coroar_ao_pousar := false
var _coroa_tween: Tween


func _init() -> void:
	super()
	token_radius = RAIO


func _ready() -> void:
	visual_material = material(_marfim())
	super()
	mesh_instance.mesh = disco(_marfim())
	crown_mesh.mesh = coroa(_marfim())
	crown_mesh.material_override = null
	crown_mesh.position = Vector3.UP * ALTURA


func _marfim() -> bool:
	return material_name == "ivory"


func _crown_base_y() -> float:
	return ALTURA


func _erguer(altura: float) -> void:
	super(altura)
	_kill(_coroa_tween)
	crown_mesh.position.y = ALTURA + altura


## Coroa sem cena, para montar uma posição pronta.
func vestir_coroa() -> void:
	is_queen = true
	crown_mesh.show()


## A coroa desce sobre a peça quando ela chega à última casa, não antes.
func promote_queen() -> void:
	is_queen = true
	if _viajando:
		_coroar_ao_pousar = true
	else:
		_coroar()


func concluir() -> void:
	super()
	if _coroar_ao_pousar and not _viajando:
		_coroar_ao_pousar = false
		_coroar()


func _coroar() -> void:
	crown_mesh.show()
	var d := Quality3D.duration(0.5, false)
	if d <= 0.0:
		coroada.emit()
		return
	crown_mesh.position.y = ALTURA + 1.0
	_kill(_coroa_tween)
	_coroa_tween = create_tween()
	_coroa_tween.tween_property(crown_mesh, "position:y", ALTURA, d) \
		.set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	_coroa_tween.parallel().tween_callback(coroada.emit).set_delay(d * 0.36)


## Capturada: espera a outra passar por cima e só então vai para a borda.
func sair(destino: Vector3, escala: float, atraso: float) -> void:
	viajar(destino, 0.62, 0.56)
	if not _viajando:
		scale = Vector3.ONE * escala
		return
	var viagem := _move_tween
	create_tween().tween_property(self, "scale", Vector3.ONE * escala, Quality3D.duration(0.4)).set_delay(atraso)
	viagem.pause()
	create_tween().tween_callback(func() -> void:
		if viagem.is_valid():
			viagem.play()).set_delay(atraso)


## Pulinho no lugar, na comemoração do lado que venceu.
func festejar(atraso: float) -> void:
	concluir()
	var d := Quality3D.duration(0.34, false)
	if d <= 0.0:
		return
	_parar()
	_viajando = true
	_destino = position
	_move_tween = create_tween()
	_move_tween.tween_interval(atraso)
	_move_tween.tween_method(_erguer, 0.0, 0.32, d * 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_move_tween.tween_method(_erguer, 0.32, 0.0, d * 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_move_tween.tween_callback(concluir)


# ------------------------------------------------------------------- malhas

## No marfim a ranhura escurece; no ébano ela clareia, como a madeira gasta no
## fundo do corte. Escura sobre escuro, sumiria no telefone.
static func disco(marfim: bool) -> ArrayMesh:
	if not _discos.has(marfim):
		var torno := Torno.new()
		_tornear_disco(torno, marfim, 1.0, 0.0)
		_discos[marfim] = torno.malha()
	return _discos[marfim]


static func _tornear_disco(torno: Torno, marfim: bool, escala: float, y: float) -> void:
	var cheio := 1.0 if marfim else 0.34
	var fundo := 0.30 if marfim else 1.0
	var trechos := [
		[[0.90, 0.0, 0], [0.98, 0.012, 0], [1.0, 0.034, 0], [0.97, 0.060, 0]],
		[[0.97, 0.060, 1], [0.91, 0.072, 1], [0.97, 0.084, 1]],
		[[0.97, 0.084, 0], [1.0, 0.108, 0], [0.97, 0.138, 0], [0.90, 0.152, 0], [0.82, 0.155, 0]],
		[[0.82, 0.155, 1], [0.78, 0.136, 1], [0.74, 0.146, 1]],
		[[0.74, 0.146, 0], [0.67, 0.153, 0], [0.60, 0.146, 0]],
		[[0.60, 0.146, 1], [0.56, 0.128, 1], [0.52, 0.138, 1]],
		[[0.52, 0.138, 0], [0.44, 0.146, 0], [0.36, 0.138, 0]],
		[[0.36, 0.138, 1], [0.32, 0.122, 1], [0.28, 0.132, 1]],
		[[0.28, 0.132, 0], [0.15, 0.147, 0], [0.0, 0.151, 0]],
	]
	for trecho: Array in trechos:
		var pontos := []
		for p: Array in trecho:
			pontos.append(Vector3(p[0] * RAIO * escala, p[1] + y, fundo if p[2] == 1 else cheio))
		torno.tornear(pontos, LADOS, 3)
	if marfim:
		# Ranhura de marfim velho é parda; o cinza do torno a deixava de plástico.
		for i in torno._c.size():
			torno._c[i] = Color(0.40, 0.20, 0.09).lerp(Color.WHITE, clampf((torno._c[i].r - fundo) / (1.0 - fundo), 0.0, 1.0))


## Segundo disco, coroa de latão e almofada, uma superfície para cada.
static func coroa(marfim: bool) -> ArrayMesh:
	if _coroas.has(marfim):
		return _coroas[marfim]
	var base := Torno.new()
	_tornear_disco(base, marfim, 0.96, 0.0)
	var mesh := base.malha()
	mesh.surface_set_material(0, material(marfim))

	var y := ALTURA - 0.006
	var latao := Torno.new()
	latao.tornear([Vector3(0.232, y, 0.6), Vector3(0.240, y + 0.018, 1.0), Vector3(0.232, y + 0.036, 0.8)], LADOS, 3)
	latao.tornear([Vector3(0.226, y + 0.036, 0.8), Vector3(0.232, y + 0.075, 1.0)], LADOS)
	latao.tornear([Vector3(0.232, y + 0.075, 1.0), Vector3(0.186, y + 0.075, 1.0)], LADOS)
	latao.tornear([Vector3(0.186, y + 0.075, 0.8), Vector3(0.186, y + 0.01, 0.4)], LADOS)
	for k in 6:
		var giro := Basis(Vector3.UP, TAU * k / 6.0) * Basis(Vector3.RIGHT, 0.30)
		latao.barra(Basis(Vector3.UP, TAU * k / 6.0) * Vector3(0, y + 0.115, 0.222), Vector3(0.150, 0.100, 0.034), giro, 1.0, -0.058)
		latao.bola(Basis(Vector3.UP, TAU * k / 6.0) * Vector3(0, y + 0.178, 0.240), Vector3.ONE * 0.036, 12)
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, latao.malha().surface_get_arrays(0))
	var metal := MaterialFactory3D.get_gold().duplicate() as StandardMaterial3D
	metal.albedo_color = Color("e0a63c")
	metal.metallic = 0.55
	metal.roughness = 0.3
	metal.vertex_color_use_as_albedo = true
	mesh.surface_set_material(1, metal)

	var pano := Torno.new()
	pano.tornear([Vector3(0.186, y + 0.045, 0.5), Vector3(0.13, y + 0.085, 0.9), Vector3(0.0, y + 0.105, 1.0)], 32)
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, pano.malha().surface_get_arrays(0))
	var veludo := StandardMaterial3D.new()
	veludo.albedo_color = Color("8c1f2b")
	veludo.roughness = 0.9
	veludo.vertex_color_use_as_albedo = true
	mesh.surface_set_material(2, veludo)
	_coroas[marfim] = mesh
	return mesh


static func material(marfim: bool) -> StandardMaterial3D:
	if _materiais.has(marfim):
		return _materiais[marfim]
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.clearcoat_enabled = true
	if marfim:
		mat.albedo_color = Color(0.88, 0.77, 0.58)
		mat.roughness = 0.38
		mat.clearcoat = 0.5
		mat.clearcoat_roughness = 0.2
	else:
		mat.albedo_color = Color(0.27, 0.165, 0.125)
		mat.roughness = 0.40
		mat.metallic_specular = 0.7
		mat.clearcoat = 1.0
		mat.clearcoat_roughness = 0.12
		# É o contorno claro que solta o ébano da casa escura.
		mat.rim_enabled = true
		mat.rim = 0.7
		mat.rim_tint = 0.2
	_materiais[marfim] = mat
	return mat
