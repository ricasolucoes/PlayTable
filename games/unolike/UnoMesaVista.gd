extends Control

## A mesa que se vê: os adversários sentados com o leque de costas, o monte, o
## descarte e o marcador da cor que vale. Não conhece regra: recebe quantas
## cartas cada um tem e conta a jogada. O lugar 0 é o de quem joga aqui; os
## outros seguem a ordem das cadeiras, da esquerda para a direita.

signal monte_tocado

const CARTA := preload("res://games/unolike/UnoCarta.gd")
const Gesto := TableSeat.Kind

const VOO := 0.34
const PASSO := 0.09
const DESCARTE_A_VISTA := 6

## Medidas do desenho: x parte do centro, y do alto da área livre.
const RETRATO := {
	"altura": 770.0, "largura": 720.0, "centro": 540.0, "carta": 176.0, "monte": 152.0,
	"monte_x": -212.0, "descarte_x": 12.0, "marcador": Vector2(236, 520), "raio": 58.0,
	"assentos": {1: [Vector3(0, 284, 236)], 2: [Vector3(-172, 272, 206), Vector3(172, 272, 206)],
		3: [Vector3(-236, 262, 190), Vector3(0, 262, 190), Vector3(236, 262, 190)]},
}
const PAISAGEM := {
	"altura": 340.0, "largura": 1480.0, "centro": 166.0, "carta": 168.0, "monte": 150.0,
	"monte_x": -110.0, "descarte_x": 78.0, "marcador": Vector2(242, 140), "raio": 50.0, "botao_x": -300.0,
	"assentos": {1: [Vector3(-540, 250, 206)], 2: [Vector3(-540, 250, 206), Vector3(520, 250, 206)],
		3: [Vector3(-560, 246, 190), Vector3(412, 246, 190), Vector3(606, 246, 190)]},
}


## O leque de costas de um adversário, com a contagem na frente.
class Leque extends Control:
	var cartas := 0:
		set(valor):
			cartas = valor
			queue_redraw()
			_avisar(cartas == 1)
	## Compradas que ainda estão no ar.
	var chegando := 0:
		set(valor):
			chegando = maxi(0, valor)
			queue_redraw()
	var largura := 60.0
	## Quanto do aviso de última carta já apareceu, de 0 a 1.
	var aviso := 0.0:
		set(valor):
			aviso = valor
			queue_redraw()
	var ultima := false
	var _pulo: Tween

	func _init() -> void:
		mouse_filter = MOUSE_FILTER_IGNORE

	func _avisar(liga: bool) -> void:
		if liga == ultima:
			return
		ultima = liga
		if _pulo:
			_pulo.kill()
		aviso = 1.0 if liga else 0.0
		if liga and is_inside_tree() and not Quality3D.reduced_motion():
			aviso = 0.0
			_pulo = create_tween()
			_pulo.tween_property(self, "aviso", 1.0, 0.28).set_delay(VOO).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	## Placa logo acima do nome de quem está por uma carta, sem cobrir o rosto.
	func _pintar_aviso() -> void:
		if aviso <= 0.0:
			return
		var fonte := get_theme_default_font()
		var texto := tr("UNO_LAST_CARD")
		var placa := Vector2(fonte.get_string_size(texto, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x + 32, 42)
		draw_set_transform(Vector2(0, -largura * 0.78 - TableSeat.PLATE - 26), 0.0, Vector2.ONE * aviso)
		draw_style_box(TableStyle.plate(Color("7a1f22"), TableStyle.GOLD, 12), Rect2(placa * -0.5, placa))
		draw_string(fonte, Vector2(-placa.x * 0.5, (fonte.get_ascent(24) - fonte.get_descent(24)) * 0.5),
			texto, HORIZONTAL_ALIGNMENT_CENTER, placa.x, 24, TableStyle.CREAM)
		draw_set_transform(Vector2.ZERO)

	func _draw() -> void:
		var visiveis := maxi(0, cartas - chegando)
		if visiveis == 0:
			return
		var carta := CARTA.extent(largura)
		var raio := largura * 3.4
		var passo := minf(0.17, 1.05 / maxf(1.0, visiveis - 1.0))
		for i in visiveis:
			var angulo := (i - (visiveis - 1) * 0.5) * passo
			draw_set_transform(Vector2(sin(angulo), 1.0 - cos(angulo)) * raio, angulo)
			CARTA.pintar(self, Rect2(carta * -0.5, carta), "?")
		draw_set_transform(Vector2.ZERO)
		var px := clampi(roundi(largura * 0.46), 22, 34)
		var fonte := get_theme_default_font()
		var texto := str(visiveis)
		var placa := Vector2(maxf(px * 1.7, fonte.get_string_size(texto, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x + 22), px * 1.4)
		var caixa := Rect2(Vector2(-placa.x * 0.5, carta.y * 0.5 - placa.y * 0.55), placa)
		draw_style_box(TableStyle.plate(Color("7a1f22") if ultima else TableStyle.NIGHT,
			TableStyle.GOLD if ultima else TableStyle.BRASS, 12), caixa)
		draw_string(fonte, Vector2(caixa.position.x,
			caixa.get_center().y + (fonte.get_ascent(px) - fonte.get_descent(px)) * 0.5),
			texto, HORIZONTAL_ALIGNMENT_CENTER, placa.x, px, TableStyle.CREAM)
		_pintar_aviso()


## Peça redonda no feltro com a cor que vale e o símbolo dela.
class Marcador extends Control:
	var cor := "":
		set(valor):
			cor = valor
			queue_redraw()

	func _init() -> void:
		mouse_filter = MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var raio := size.x * 0.5
		var centro := size * 0.5
		var tinta := UnoCardArt2D.color_of(cor)
		draw_circle(centro + Vector2(0, raio * 0.13), raio * 1.02, Color(0, 0, 0, 0.36), true, -1, true)
		draw_circle(centro + Vector2(0, raio * 0.06), raio, tinta.darkened(0.55), true, -1, true)
		draw_circle(centro, raio * 0.98, tinta, true, -1, true)
		# As faixas claras da borda são as de uma ficha.
		for i in 6:
			var meio := TAU * i / 6.0
			draw_arc(centro, raio * 0.89, meio - 0.16, meio + 0.16, 8, UnoCardArt2D.PAPER, raio * 0.18, true)
		draw_circle(centro, raio * 0.74, tinta.darkened(0.22), true, -1, true)
		draw_circle(centro, raio * 0.74, UnoCardArt2D.PAPER, false, maxf(2.0, raio * 0.05), true)
		CARTA.simbolo(self, centro, raio * 0.38, cor, UnoCardArt2D.PAPER)


## O que a carta de ação fez, em cima de quem sofreu.
class Efeito extends Control:
	var tipo := "skip"

	func _init(qual: String, lado: float) -> void:
		mouse_filter = MOUSE_FILTER_IGNORE
		tipo = qual
		size = Vector2.ONE * lado
		pivot_offset = size * 0.5

	func _draw() -> void:
		draw_style_box(TableStyle.plate(TableStyle.NIGHT, TableStyle.GOLD, roundi(size.x * 0.5)), Rect2(Vector2.ZERO, size))
		var miolo := Rect2(size * 0.21, size * 0.58)
		UnoCardArt2D._symbol(self, miolo, "draw2" if tipo == "draw2" else tipo,
			TableStyle.GOLD if tipo == "reverse" else TableStyle.RED, false)


var assentos: Array[TableSeat] = []
var leques: Array[Leque] = []
var sentido := 1
## De onde sai a sua carta e para onde vão as que você compra.
var mao := Vector2.ZERO
var largura_da_mao := 150.0

var _l: Dictionary = RETRATO
var _area := Rect2(0, 0, 720, 770)
var _s := 1.0
var _no_monte := 0
var _monte := Control.new()
var _toque := Button.new()
var _cartas := Control.new()
var _marcador := Marcador.new()
var _nome_da_cor: Label
var _no_ar := Control.new()
var _descarte: Array[Control] = []
var _vez := -1


func _init(nome_da_cor: Label) -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	# É a mesa: a interface fica por cima dela de propósito.
	set_meta("allow_overlay", true)
	_nome_da_cor = nome_da_cor
	for camada: Control in [_monte, _cartas, _marcador, _no_ar]:
		camada.mouse_filter = MOUSE_FILTER_IGNORE
		add_child(camada)
	_monte.draw.connect(_pintar_monte)
	_toque.flat = true
	_toque.focus_mode = FOCUS_NONE
	for estado in ["normal", "hover", "pressed", "disabled"]:
		_toque.add_theme_stylebox_override(estado, StyleBoxEmpty.new())
	_toque.pressed.connect(monte_tocado.emit)
	_toque.accessibility_name = tr("DOMINO_BTN_DRAW")
	add_child(_toque)
	# O que voa e o sinal de quem sofreu passam por cima da mão.
	_no_ar.z_index = 1


## Uma partida nova. Cada adversário é `{"persona", "title", "caption"}`.
func sentar(quem: Array[Dictionary]) -> void:
	for velho: Control in assentos + leques:
		remove_child(velho)
		velho.queue_free()
	assentos.clear()
	leques.clear()
	for camada in [_cartas, _no_ar]:
		for carta in camada.get_children():
			camada.remove_child(carta)
			carta.queue_free()
	_descarte.clear()
	_vez = -1
	sentido = 1
	for i in quem.size():
		var assento := TableSeat.new()
		assento.persona = quem[i]["persona"]
		assento.title = quem[i]["title"]
		assento.caption = quem[i]["caption"]
		assentos.append(assento)
		leques.append(Leque.new())
		leques[i].modulate.a = 0.0
	for i in quem.size():
		add_child(assentos[i])
		move_child(assentos[i], i)
	for i in quem.size():
		add_child(leques[i])
		move_child(leques[i], quem.size() + i)
	_dispor()


func arrumar(area: Rect2, deitada: bool) -> void:
	_area = area
	_l = PAISAGEM if deitada else RETRATO
	_s = clampf(minf(area.size.x / _l.largura, area.size.y / _l.altura), 0.55, 1.45)
	_dispor()


func _ponto(x: float, y: float) -> Vector2:
	return Vector2(_area.get_center().x + x * _s, _area.position.y + y * _area.size.y / _l.altura)


func _dispor() -> void:
	var lugares: Array = _l.assentos.get(assentos.size(), [])
	for i in lugares.size():
		var lugar: Vector3 = lugares[i]
		var lado := lugar.z * _s
		var assento := assentos[i]
		assento.custom_minimum_size = Vector2.ZERO
		assento.size = Vector2(lado, lado + TableSeat.PLATE * 0.62)
		assento.position = _ponto(lugar.x, lugar.y) - Vector2(lado * 0.5, assento.size.y)
		leques[i].largura = lado * 0.25
		leques[i].position = _ponto(lugar.x, lugar.y) + Vector2(0, leques[i].largura * 0.78)
		leques[i].queue_redraw()
	var monte := CARTA.extent(_l.monte * _s)
	_monte.position = _ponto(_l.monte_x, _l.centro) - monte * 0.5
	_monte.size = monte
	_monte.queue_redraw()
	_toque.position = _monte.position - Vector2(0, 18)
	_toque.size = monte + Vector2(0, 18)
	for carta in _descarte:
		if carta.has_meta("voo"):
			(carta.get_meta("voo") as Tween).kill()
			carta.value = carta.get_meta("valor")
		carta.size = CARTA.extent(_l.carta * _s)
		carta.pivot_offset = carta.size * 0.5
		carta.place(_pouso(carta))
	_marcador.size = Vector2.ONE * _l.raio * 2.0 * _s
	_marcador.pivot_offset = _marcador.size * 0.5
	_marcador.position = _ponto(_l.marcador.x, _l.marcador.y) - _marcador.size * 0.5
	var placa := Vector2(150.0 * clampf(_s, 0.82, 1.0), 44)
	_nome_da_cor.size = placa
	_nome_da_cor.position = _marcador.position + Vector2((_marcador.size.x - placa.x) * 0.5, _marcador.size.y + 12)
	queue_redraw()


## Onde vai o botão de comprar: abaixo do monte ou, com a tela deitada, ao lado.
func lugar_do_botao(botao: Vector2) -> Vector2:
	var monte := _monte.get_rect()
	if _l.has("botao_x"):
		return _ponto(_l.botao_x, _l.centro) - botao * 0.5
	return Vector2(monte.get_center().x - botao.x * 0.5, monte.end.y + 14.0)


func tem_descarte() -> bool:
	return not _descarte.is_empty()


func area_do_descarte() -> Rect2:
	var carta := CARTA.extent(_l.carta * _s)
	return Rect2(_ponto(_l.descarte_x, _l.centro) - carta * 0.5, carta)


# ------------------------------------------------------------------- estado

## `cartas` e `vez` seguem os lugares da mesa; `vez` em -1 é partida encerrada.
func mostrar(cartas: Array[int], no_monte: int, cor: String, vez: int) -> void:
	for i in leques.size():
		leques[i].cartas = cartas[i + 1]
		leques[i].visible = cartas[i + 1] > 0
		assentos[i].active = vez == i + 1
	_no_monte = no_monte
	_monte.queue_redraw()
	_toque.disabled = vez != 0
	if _vez != vez and vez > 0:
		assentos[vez - 1].play(Gesto.PEEK, VOO)
	_vez = vez
	_mudar_cor(cor)
	queue_redraw()


func _mudar_cor(cor: String) -> void:
	if _marcador.cor == cor:
		return
	var primeira := _marcador.cor == ""
	if primeira or Quality3D.reduced_motion() or not is_inside_tree():
		_marcador.cor = cor
		return
	# O marcador vira como uma ficha e cai na outra cor.
	var giro := _marcador.create_tween()
	giro.tween_property(_marcador, "scale:x", 0.04, 0.12).set_delay(VOO * 0.6)
	giro.tween_callback(func() -> void: _marcador.cor = cor)
	giro.tween_property(_marcador, "scale:x", 1.0, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


# ------------------------------------------------------------------ animações

func _lugar_da_mao(quem: int) -> Transform2D:
	if quem == 0:
		return Transform2D(0.0, Vector2.ONE * largura_da_mao / (_l.carta * _s), 0.0, mao)
	return Transform2D(0.0, Vector2.ONE * leques[quem - 1].largura / (_l.carta * _s), 0.0, leques[quem - 1].position)


func _lugar_do_monte() -> Transform2D:
	return Transform2D(0.0, Vector2.ONE * _l.monte / _l.carta, 0.0, _monte.position + _monte.size * 0.5 - Vector2(0, _altura_do_monte()))


func _pouso(carta: Control) -> Transform2D:
	var torta: Vector3 = carta.get_meta("torta")
	return Transform2D(torta.z, area_do_descarte().get_center() + Vector2(torta.x, torta.y) * _s)


## Põe a carta no descarte. `quem` em -1 é a que abre a mesa, saída do monte.
func baixar(quem: int, carta: Card, origem := Vector2.INF) -> void:
	var valor := CARTA.valor_de(carta)
	var peca: Control = CARTA.new(valor if quem == 0 else "?", _l.carta * _s)
	peca.set_meta("torta", Vector3(randf_range(-9, 9), randf_range(-7, 7), randf_range(0.07, 0.24) * [-1.0, 1.0].pick_random()))
	_cartas.add_child(peca)
	_descarte.append(peca)
	while _descarte.size() > DESCARTE_A_VISTA:
		_descarte.pop_front().queue_free()
	if Quality3D.reduced_motion() or not is_inside_tree():
		peca.value = valor
		peca.place(_pouso(peca))
		return
	var saida := _lugar_do_monte() if quem < 0 else _lugar_da_mao(quem)
	if origem != Vector2.INF:
		saida.origin = origem
	peca.place(saida)
	if quem > 0:
		assentos[quem - 1].play(Gesto.BET)
	var voo := peca.create_tween()
	peca.set_meta("voo", voo)
	peca.set_meta("valor", valor)
	peca.fly(voo, _pouso(peca), 0.0, VOO, 46.0 * _s, "" if quem == 0 else valor)


## `quantas` cartas saem do monte para a mão do lugar `quem`. Devolve quanto
## tempo leva até a primeira chegar.
func comprar(quem: int, quantas: int, espera := 0.0) -> float:
	if quem > 0:
		leques[quem - 1].modulate.a = 1.0
	if Quality3D.reduced_motion() or not is_inside_tree():
		return 0.0
	if quem > 0:
		leques[quem - 1].chegando += quantas
	for i in quantas:
		var peca: Control = CARTA.new("?", _l.carta * _s)
		peca.place(_lugar_do_monte())
		peca.hide()
		_no_ar.add_child(peca)
		var voo := peca.create_tween()
		peca.fly(voo, _lugar_da_mao(quem), espera + i * PASSO, VOO, 30.0 * _s)
		voo.tween_callback(func() -> void:
			if quem > 0 and quem <= leques.size():
				leques[quem - 1].chegando -= 1
			peca.queue_free())
	return espera + VOO


## `tipo` é o da carta: "skip", "reverse", "draw2" ou "wild4". Sem quem sofra
## (`quem` em -1) o sinal aparece sobre o descarte.
func sofrer(quem: int, tipo: String) -> void:
	var centro := area_do_descarte().get_center()
	if quem > 0:
		var assento := assentos[quem - 1]
		centro = assento.position + Vector2(assento.size.x * 0.5, assento.size.x * 0.52)
		assento.play(Gesto.LOSS, VOO)
	elif quem == 0:
		centro = mao
	var sinal := Efeito.new(tipo, 132.0 * _s)
	sinal.position = centro - sinal.size * 0.5
	_no_ar.add_child(sinal)
	var parado := Quality3D.reduced_motion()
	sinal.scale = Vector2.ONE if parado else Vector2.ZERO
	var vida := sinal.create_tween()
	if not parado:
		vida.tween_property(sinal, "scale", Vector2.ONE, 0.20).set_delay(VOO * 0.8) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	vida.tween_interval(0.75)
	vida.tween_property(sinal, "modulate:a", 0.0, 0.18)
	vida.tween_callback(sinal.queue_free)


## Fim da partida: cada adversário reage. `vencedor` em -1 é empate.
func encerrar(vencedor: int) -> void:
	for i in assentos.size():
		assentos[i].react(0 if vencedor < 0 else (1 if vencedor == i + 1 else -1), VOO)


# -------------------------------------------------------------------- desenho

func _altura_do_monte() -> float:
	return clampi(ceili(_no_monte / 9.0), 0, 10) * 2.0 * _s


func _pintar_monte() -> void:
	var folhas := clampi(ceili(_no_monte / 9.0), 0, 10)
	if folhas == 0:
		var vazio := TableStyle.plate(Color(0, 0, 0, 0.18), Color(1, 1, 1, 0.22), 14)
		_monte.draw_style_box(vazio, Rect2(Vector2.ZERO, _monte.size))
	for i in folhas:
		CARTA.pintar(_monte, Rect2(Vector2(0, -(i + 1) * 2.0 * _s), _monte.size), "?")


## Com três ou mais na mesa, a seta no feltro mostra para que lado a vez corre.
func _draw() -> void:
	if assentos.size() < 2:
		return
	var alto := area_do_descarte().position.y - (20.0 if _l == RETRATO else 4.0) * _s
	var meio := _area.get_center().x
	var alcance := 128.0 * _s
	var pontos := PackedVector2Array()
	for i in 17:
		var t := lerpf(-1.0, 1.0, i / 16.0)
		pontos.append(Vector2(meio + t * alcance * sentido, alto + t * t * 14.0 * _s))
	var tinta := Color(TableStyle.GOLD, 0.62)
	draw_polyline(pontos, tinta, 5.0 * _s, true)
	var ponta := pontos[16]
	var aba := Vector2(-18.0 * sentido, 0) * _s
	draw_polyline(PackedVector2Array([ponta + aba.rotated(0.75 + 0.2 * sentido), ponta, ponta + aba.rotated(-0.75 + 0.2 * sentido)]), tinta, 5.0 * _s, true)
