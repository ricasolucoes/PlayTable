class_name ChessPieces3D
extends RefCounted

## As seis peças do xadrez, no desenho Staunton, em marfim e ébano.
##
## A meio metro do rosto, num telefone, a peça tem uns 60 px de altura: o que
## separa uma da outra é a FORMA GRANDE, não o detalhe. Vista de cima, cada
## tipo se lê pelo topo: ameias na torre, coroa de bolas na dama, cruz no rei,
## mitra talhada no bispo, perfil no cavalo e bola no peão. O cavalo fica de
## lado, como no diagrama, porque de costas ele some.
##
## O token continua dono do movimento, da elevação, da sombra de contato e do
## material: aqui só se troca a malha depois de ele entrar na árvore.

const TOKEN_SCENE := preload("res://shared/3d/tabuleiro/ChessPiece3D.tscn")
const Carver := preload("res://shared/3d/tabuleiro/ChessCarver.gd")
const SYMBOLS := preload("res://shared/assets/fonts/NotoSansSymbols2-Regular.ttf")

## Raio da base e altura do corpo torneado, por tipo (indice = codigo da peca).
static var RAIO := PackedFloat32Array([0.0, 0.205, 0.245, 0.235, 0.245, 0.26, 0.265])
static var ALTURA := PackedFloat32Array([0.0, 0.57, 0.86, 0.88, 0.68, 1.02, 1.17])

static var _malhas: Dictionary = {}
static var _materiais: Dictionary = {}


## O token da peca, ainda fora da arvore. Quem chama posiciona e pendura.
static func criar(tipo: int, side: int) -> Token3D:
	var tok: Token3D = TOKEN_SCENE.instantiate()
	tok.token_radius = RAIO[tipo]
	tok.material_name = "ivory" if side > 0 else "obsidian"
	return tok


## Troca o disco do Token3D pela silhueta do tipo. So depois de `add_child`:
## e o `_ready` do token que cria o MeshInstance3D e aplica o material.
static func vestir(tok: Token3D, tipo: int, classic := false) -> void:
	if classic:
		_simbolo(tok, tipo)
		return
	tok.mesh_instance.mesh = malha(tipo)
	tok.apply_visual_material(material(tok.material_name == "ivory"))


## Marfim polido e ébano. A cor do vértice traz os vãos escuros da malha.
static func material(branco: bool) -> StandardMaterial3D:
	if _materiais.has(branco):
		return _materiais[branco]
	var base := MaterialFactory3D.get_ivory() if branco else MaterialFactory3D.get_wood_ebony()
	var mat := base.duplicate() as StandardMaterial3D
	mat.vertex_color_use_as_albedo = true
	# O veio acompanha a peça: projetado no mundo ele escorregaria no lance.
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = false
	mat.uv1_scale = Vector3.ONE * (1.1 if branco else 2.6)
	mat.clearcoat_enabled = true
	if branco:
		# Liso: o veio do marfim gerado vira risca quando a peça chega perto.
		mat.albedo_texture = null
		mat.normal_enabled = false
		mat.roughness_texture = null
		mat.roughness = 0.38
		mat.albedo_color = Color(0.89, 0.80, 0.65)
		mat.clearcoat = 0.5
		mat.clearcoat_roughness = 0.2
	else:
		mat.albedo_color = Color(1.9, 1.55, 1.40)
		mat.normal_scale = 0.2
		mat.roughness_texture = null
		mat.roughness = 0.42
		mat.metallic_specular = 0.7
		mat.clearcoat = 1.0
		mat.clearcoat_roughness = 0.1
		# Ébano sobre nogueira: é o contorno claro que solta a peça da casa.
		mat.rim_enabled = true
		mat.rim = 0.8
		mat.rim_tint = 0.2
	_materiais[branco] = mat
	return mat


## Na câmera quase vertical, os perfis de rei, dama e bispo se confundem.
## A vista clássica usa a fonte já embarcada, com contorno nas duas cores.
## Preserva a posição, a sombra e todas as animações do Token3D.
static func _simbolo(tok: Token3D, tipo: int) -> void:
	var branco := tok.material_name == "ivory"
	var claro := Color("#fff2cf")
	var escuro := Color("#171a22")
	var mi := tok.mesh_instance
	mi.mesh = null
	var figura := Label3D.new()
	figura.font = SYMBOLS
	figura.text = " ♟♞♝♜♛♚"[tipo]
	figura.font_size = 128
	figura.pixel_size = 0.0048
	figura.outline_size = 14
	figura.modulate = claro if branco else escuro
	figura.outline_modulate = escuro if branco else claro
	figura.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	figura.position.y = 0.15
	mi.add_child(figura)


static func malha(tipo: int) -> ArrayMesh:
	var chave := tipo * 10 + Quality3D.tier()
	if _malhas.has(chave):
		return _malhas[chave]
	var t := Carver.new()
	var lados := Quality3D.radial_segments(32)
	var r: float = RAIO[tipo]
	var h: float = ALTURA[tipo]
	_pe(t, r, lados)
	match tipo:
		ChessRules.PAWN: _peao(t, r, h, lados)
		ChessRules.ROOK: _torre(t, r, h, lados)
		ChessRules.KNIGHT: _cavalo(t, r, h, lados)
		ChessRules.BISHOP: _bispo(t, r, h, lados)
		ChessRules.QUEEN: _dama(t, r, h, lados)
		_: _rei(t, r, h, lados)
	var mesh := t.malha()
	_malhas[chave] = mesh
	return mesh


## Pé comum às seis: disco largo, degrau e toro. Termina em 0,66 r a 0,125.
static func _pe(t: Carver, r: float, lados: int) -> void:
	t.tornear([Vector3(r * 0.95, 0, 0.45), Vector3(r, 0.014, 0.8), Vector3(r, 0.042, 1), Vector3(r * 0.95, 0.056, 1)], lados, 2)
	t.tornear([Vector3(r * 0.95, 0.056, 0.9), Vector3(r * 0.87, 0.060, 0.55)], lados)
	t.tornear([Vector3(r * 0.87, 0.060, 0.6), Vector3(r * 0.90, 0.076, 0.95), Vector3(r * 0.83, 0.102, 1), Vector3(r * 0.66, 0.125, 0.75)], lados, 3)


## Colar: dois degraus com o fio saliente no meio.
static func _colar(t: Carver, y: float, dentro: float, fora: float, alto: float, lados: int) -> void:
	t.tornear([Vector3(dentro, y, 0.6), Vector3(fora * 0.93, y + alto * 0.22, 0.75)], lados)
	t.tornear([Vector3(fora * 0.93, y + alto * 0.22, 0.85), Vector3(fora, y + alto * 0.5, 1), Vector3(fora * 0.93, y + alto * 0.78, 1)], lados, 2)
	t.tornear([Vector3(fora * 0.93, y + alto * 0.78, 1), Vector3(dentro, y + alto, 0.55)], lados)


static func _peao(t: Carver, r: float, h: float, lados: int) -> void:
	var bola := r * 0.56
	var gola := h - bola * 1.78
	t.tornear([Vector3(r * 0.66, 0.125, 0.6), Vector3(r * 0.46, 0.165, 0.9), Vector3(r * 0.34, 0.24, 1), Vector3(r * 0.30, gola - 0.035, 0.8)], lados, 3)
	_colar(t, gola - 0.035, r * 0.30, r * 0.62, 0.05, lados)
	t.esfera(bola, h - bola, lados, -58.0)


static func _torre(t: Carver, r: float, h: float, lados: int) -> void:
	var colo := h - 0.24
	t.tornear([Vector3(r * 0.70, 0.125, 0.6), Vector3(r * 0.60, 0.17, 0.92), Vector3(r * 0.54, 0.27, 1), Vector3(r * 0.56, colo, 0.8)], lados, 3)
	t.tornear([Vector3(r * 0.56, colo, 0.65), Vector3(r * 0.74, colo + 0.035, 0.85), Vector3(r * 0.82, colo + 0.055, 1)], lados, 2)
	t.tornear([Vector3(r * 0.82, colo + 0.055, 1), Vector3(r * 0.82, h - 0.085, 1)], lados)
	t.tornear([Vector3(r * 0.82, h - 0.085, 1), Vector3(r * 0.52, h - 0.085, 0.8)], lados)
	t.tornear([Vector3(r * 0.52, h - 0.085, 0.4), Vector3(r * 0.50, h - 0.13, 0.25)], lados)
	t.tornear([Vector3(r * 0.50, h - 0.13, 0.25), Vector3(0, h - 0.13, 0.4)], lados)
	for k in 6:
		t.dente(r * 0.52, r * 0.82, h - 0.085, h, TAU * (k + 0.5) / 6.0, TAU * 0.060)


static func _bispo(t: Carver, r: float, h: float, lados: int) -> void:
	var gola := h * 0.52
	t.tornear([Vector3(r * 0.66, 0.125, 0.6), Vector3(r * 0.44, 0.175, 0.9), Vector3(r * 0.32, 0.29, 1), Vector3(r * 0.29, gola, 0.75)], lados, 3)
	_colar(t, gola, r * 0.30, r * 0.62, 0.045, lados)
	_colar(t, gola + 0.045, r * 0.30, r * 0.46, 0.035, lados)
	var m := gola + 0.08
	t.tornear([Vector3(r * 0.32, m, 0.6), Vector3(r * 0.53, m + 0.065, 0.95), Vector3(r * 0.57, m + 0.12, 1), Vector3(r * 0.45, m + 0.20, 1),
		Vector3(r * 0.22, h - 0.055, 1), Vector3(r * 0.10, h - 0.045, 0.8)], lados, 3)
	t.bola(Vector3(0, h - 0.028, 0), Vector3.ONE * 0.034, 12)
	# O talho da mitra, virado para quem joga.
	t.bola(Vector3(r * 0.20, m + 0.170, r * 0.10), Vector3(0.011, 0.078, r * 0.52), 20, 0.10, Basis(Vector3.BACK, -0.75))


static func _dama(t: Carver, r: float, h: float, lados: int) -> void:
	var gola := h * 0.60
	var aba := h - 0.13
	t.tornear([Vector3(r * 0.66, 0.125, 0.6), Vector3(r * 0.45, 0.18, 0.9), Vector3(r * 0.32, 0.32, 1), Vector3(r * 0.28, gola, 0.75)], lados, 4)
	_colar(t, gola, r * 0.29, r * 0.62, 0.045, lados)
	_colar(t, gola + 0.045, r * 0.29, r * 0.45, 0.032, lados)
	t.tornear([Vector3(r * 0.32, gola + 0.077, 0.6), Vector3(r * 0.38, gola + 0.12, 0.95), Vector3(r * 0.52, aba - 0.05, 1), Vector3(r * 0.70, aba, 1)], lados, 3)
	t.tornear([Vector3(r * 0.70, aba, 1), Vector3(r * 0.66, aba + 0.014, 1)], lados)
	t.tornear([Vector3(r * 0.66, aba + 0.014, 0.9), Vector3(r * 0.46, aba - 0.005, 0.45)], lados)
	for k in 9:
		var a := TAU * (k + 0.25) / 9.0
		t.bola(Vector3(cos(a) * r * 0.62, aba + 0.030, sin(a) * r * 0.62), Vector3(0.034, 0.040, 0.034), 8)
	t.tornear([Vector3(r * 0.46, aba - 0.005, 0.5), Vector3(r * 0.38, aba + 0.045, 0.95), Vector3(r * 0.16, aba + 0.072, 1), Vector3(r * 0.10, aba + 0.078, 0.7)], lados, 3)
	t.bola(Vector3(0, h - 0.028, 0), Vector3.ONE * 0.042, 12)


static func _rei(t: Carver, r: float, h: float, lados: int) -> void:
	var gola := h * 0.56
	var aba := h - 0.245
	t.tornear([Vector3(r * 0.66, 0.125, 0.6), Vector3(r * 0.46, 0.185, 0.9), Vector3(r * 0.33, 0.34, 1), Vector3(r * 0.30, gola, 0.75)], lados, 4)
	_colar(t, gola, r * 0.31, r * 0.66, 0.05, lados)
	_colar(t, gola + 0.05, r * 0.31, r * 0.48, 0.035, lados)
	t.tornear([Vector3(r * 0.34, gola + 0.085, 0.6), Vector3(r * 0.42, gola + 0.13, 0.95), Vector3(r * 0.60, aba, 1)], lados, 4)
	t.tornear([Vector3(r * 0.60, aba, 1), Vector3(r * 0.64, aba + 0.012, 1), Vector3(r * 0.58, aba + 0.026, 1)], lados, 2)
	t.tornear([Vector3(r * 0.52, aba + 0.026, 0.55), Vector3(r * 0.42, aba + 0.065, 0.95), Vector3(r * 0.18, aba + 0.086, 1), Vector3(r * 0.12, aba + 0.10, 0.7)], lados, 3)
	# A cruz deita um pouco para trás: vista de cima, em pé ela vira um risco.
	var pende := Basis(Vector3.RIGHT, -0.5)
	var c := Vector3(0, aba + 0.182, -0.02)
	for braco: float in [0.0, PI * 0.5, PI, -PI * 0.5]:
		var gira := pende * Basis(Vector3.BACK, braco)
		t.barra(c + gira * Vector3(0, 0.056, 0), Vector3(0.030, 0.112, 0.046), gira, 1.0, 0.020)


## O perfil do cavalo, olhando para a esquerda como no diagrama. Pontos em
## frações da altura útil, no sentido anti-horário; os cantos vivos são a
## garganta, a orelha e os recortes da crina.
static func _cavalo(t: Carver, r: float, h: float, lados: int) -> void:
	t.tornear([Vector3(r * 0.66, 0.125, 0.6), Vector3(r * 0.74, 0.140, 0.9), Vector3(r * 0.70, 0.160, 1)], lados, 2)
	t.tornear([Vector3(r * 0.70, 0.160, 1), Vector3(0, 0.162, 0.6)], lados)
	var pontos := PackedVector2Array([
		Vector2(-0.135, 0.150), Vector2(0.150, 0.150), Vector2(0.168, 0.260), Vector2(0.182, 0.380),
		Vector2(0.176, 0.490), Vector2(0.150, 0.492), Vector2(0.158, 0.590), Vector2(0.128, 0.592),
		Vector2(0.122, 0.680), Vector2(0.088, 0.678), Vector2(0.066, 0.752), Vector2(0.030, 0.756),
		Vector2(-0.006, 0.860), Vector2(-0.052, 0.772), Vector2(-0.092, 0.735), Vector2(-0.138, 0.665),
		Vector2(-0.196, 0.578), Vector2(-0.236, 0.520), Vector2(-0.238, 0.462), Vector2(-0.205, 0.430),
		Vector2(-0.150, 0.440), Vector2(-0.095, 0.468), Vector2(-0.058, 0.450), Vector2(-0.098, 0.360),
		Vector2(-0.134, 0.265)])
	var contorno := Carver.suave(pontos, 4, [0, 1, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 22])
	var escala := h / 0.86
	for k in contorno.size():
		contorno[k] = Vector2(contorno[k].x, 0.150 + (contorno[k].y - 0.150) * escala)
	var espessura := func(p: Vector2) -> float:
		# Largo no peito, estreito no focinho e na orelha.
		var corpo := lerpf(0.150, 0.088, clampf((p.y - 0.15) / 0.55, 0.0, 1.0))
		return corpo * lerpf(1.0, 0.60, smoothstep(-0.08, -0.24, p.x)) * lerpf(1.0, 0.45, smoothstep(0.74, 0.86, p.y))
	t.esculpir(contorno, espessura, 0.10)
	for lado: float in [1.0, -1.0]:
		t.bola(Vector3(-0.040, 0.590, 0.046 * lado), Vector3(0.090, 0.086, 0.058), 16)
		t.bola(Vector3(-0.118, 0.664, 0.050 * lado), Vector3(0.020, 0.015, 0.016), 8, 0.08)
		t.bola(Vector3(-0.214, 0.512, 0.036 * lado), Vector3(0.012, 0.010, 0.012), 6, 0.12)
		t.barra(Vector3(-0.200, 0.468, 0.030 * lado), Vector3(0.080, 0.009, 0.030), Basis(Vector3.BACK, 0.10), 0.15)
		# Sulcos da crina, um a partir de cada recorte.
		for k in 4:
			var raiz: Vector2 = [Vector2(0.146, 0.485), Vector2(0.122, 0.585), Vector2(0.082, 0.672), Vector2(0.026, 0.748)][k]
			var giro := Basis(Vector3.BACK, [0.10, 0.30, 0.55, 0.95][k])
			t.bola(Vector3(raiz.x, 0.150 + (raiz.y - 0.150) * escala, 0.052 * lado) - giro * Vector3(0.030, 0, 0),
				Vector3(0.050, 0.0065, 0.034), 10, 0.30, giro)
