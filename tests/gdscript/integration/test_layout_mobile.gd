extends GutTest

const LayoutAudit = preload("res://tools/mobile_layout_audit.gd")

## Aparencia no telefone — a regua que mede M1, M3, M4 e M6 do plano.
##
## Os 349 testes anteriores exercitam regras, ciclo de vida e instanciacao.
## Nenhum le tamanho, posicao ou pixel, e foi por isso que a camera fixa em 15
## dos 16 jogos, os alvos de toque pela metade do minimo e a tipografia sem
## escala passaram despercebidos por toda a v0.4.0.
##
## Cada cena e instanciada sob um SubViewport de tamanho controlado, para que
## o layout e o enquadramento da camera aconteçam na proporcao que o teste
## pede, e nao na da janela do runner.
##
## Livro-razao de defeitos abertos. Enquanto o ID esta em ABERTOS, o teste
## correspondente mede, imprime a medicao e marca pending com os numeros — a
## suite segue verde e a CI continua enxergando qualquer outra regressao. Cada
## correcao remove o seu ID daqui; a partir dai o teste e uma assercao dura e
## reprova se o defeito voltar.
##
## M6 nao estava no plano: a propria regua o achou na primeira rodada. Em 3:4 o
## Jogo da Memoria nao cabe na altura — a VBoxContainer e ancorada de ponta a
## ponta com grow_vertical = 2, e quando o conteudo (grade de cartas de 75x120
## mais o cabecalho) passa dos 960 px ela cresce para os dois lados e empurra
## BtnBack, Title e BtnRestart para y = -20, acima da borda da tela.
const ABERTOS: Array[String] = []


# ------------------------------------------------------------------ a regua

## Aparelho de referencia: 1080x2400, ~393 dp de largura. O viewport do projeto
## mapeia sua largura no lado curto da tela (stretch canvas_items + expand),
## entao 1 px de viewport vale REFERENCE_DP_WIDTH / viewport_width dp. Em outras
## densidades o numero muda, mas nenhum alvo medido chega perto de 48 dp em
## nenhuma densidade comum.
const REFERENCE_DP_WIDTH := 393.0

## Minimos de acessibilidade em telefone: alvo de toque de 48 dp (Material e
## WCAG 2.5.8 AAA) e corpo de texto de 14 sp.
const MIN_TOUCH_DP := 48.0
const MIN_TEXT_SP := 14.0

## Proporcoes de tela: telefone comum, telefone alto e tablet em retrato. A
## largura fica em 720 porque e o lado curto que o stretch amarra.
const PROPORCOES := {
	"9:16": Vector2i(720, 1280),
	"20:9": Vector2i(720, 1600),
	"3:4":  Vector2i(720, 960),
}

const JOGOS := [
	"res://games/jogo_da_velha/TicTacToeGame.tscn",
	"res://games/damas/CheckersGame.tscn",
	"res://games/xadrez/ChessGame.tscn",
	"res://games/batalha_naval/BattleshipGame.tscn",
	"res://games/quatro_em_linha/ConnectFourGame.tscn",
	"res://games/solitario/PegSolitaireGame.tscn",
	"res://games/campo_minado/MinesweeperGame.tscn",
	"res://games/domino/DominoGame.tscn",
	"res://games/ludo/LudoGame.tscn",
	"res://games/reversi/ReversiGame.tscn",
	"res://games/mancala/MancalaGame.tscn",
	"res://games/senet/SenetGame.tscn",
	"res://games/paciencia/KlondikeGame.tscn",
	"res://games/paciencia_spider/SpiderGame.tscn",
	"res://games/memoria/MemoryGame.tscn",
	"res://games/blackjack/BlackjackGame.tscn",
	"res://games/unolike/UnoLikeGame.tscn",
	"res://games/poker/PokerGame.tscn",
	"res://games/hanoi/HanoiGame.tscn",
	"res://games/nim/NimGame.tscn",
	"res://games/gamao/BackgammonGame.tscn",
]

const MENUS := [
	"res://core/telas/MainMenu.tscn",
	"res://core/telas/MenuTabuleiro.tscn",
	"res://core/telas/MenuCartas.tscn",
	"res://core/telas/PerfilScreen.tscn",
]

## Os cinco jogos que montam o tabuleiro com Board3D.setup_board(): sao os que a
## camera consegue medir hoje, porque Board3D.content_size() diz quanto o
## tabuleiro ocupa. Os outros onze — inclusive o Resta Um, que constroi a
## propria malha — definem o conteudo por codigo e so entram no teste de
## enquadramento quando M1 lhes der um tamanho para informar.
const JOGOS_COM_TABULEIRO_3D := [
	"res://games/damas/CheckersGame.tscn",
	"res://games/xadrez/ChessGame.tscn",
	"res://games/batalha_naval/BattleshipGame.tscn",
	"res://games/campo_minado/MinesweeperGame.tscn",
	"res://games/reversi/ReversiGame.tscn",
	"res://games/senet/SenetGame.tscn",
]

var _dp_por_px: float


func before_all() -> void:
	var largura: int = ProjectSettings.get_setting("display/window/size/viewport_width", 0)
	_dp_por_px = REFERENCE_DP_WIDTH / float(largura) if largura > 0 else 0.0


# --------------------------------------------------------------- utilitarios

func _aberto(id: String) -> bool:
	return id in ABERTOS


## Assercao dura quando o defeito esta fechado; pending com a medicao quando
## ainda esta no livro-razao. So uma das duas acontece, nunca as duas.
func _regua(id: String, violacoes: Array[String], resumo: String) -> void:
	if violacoes.is_empty():
		pass_test("%s: %s" % [id, resumo])
		return
	var texto := "%s: %d violacao(oes). %s" % [id, violacoes.size(), resumo]
	for v in violacoes.slice(0, 6):
		texto += "\n      " + v
	if violacoes.size() > 6:
		texto += "\n      ... e mais %d" % (violacoes.size() - 6)
	if _aberto(id):
		pending(texto)
	else:
		fail_test(texto)


func _nome_curto(caminho: String) -> String:
	return caminho.get_file().get_basename()


## Instancia a cena dentro de um SubViewport do tamanho pedido e espera o
## layout e o enquadramento acontecerem. Devolve a raiz da cena.
func _montar(caminho: String, tamanho: Vector2i) -> Node:
	var vp := SubViewport.new()
	vp.size = tamanho
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child_autofree(vp)
	var cena := load(caminho) as PackedScene
	assert_not_null(cena, "%s carrega" % caminho)
	if cena == null:
		return null
	var no := cena.instantiate()
	vp.add_child(no)
	await wait_process_frames(3)
	return no


func _controles(raiz: Node, tipo: String) -> Array[Control]:
	var achados: Array[Control] = []
	var fila: Array[Node] = [raiz]
	while not fila.is_empty():
		var n: Node = fila.pop_back()
		if n is Control and n.is_class(tipo) and (n as Control).is_visible_in_tree():
			achados.append(n)
		fila.append_array(n.get_children())
	return achados


func _px_para_dp(px: float) -> float:
	return px * _dp_por_px


func _fmt_dp(px: float) -> String:
	return "%.0f px (%.0f dp)" % [px, _px_para_dp(px)]


# ------------------------------------------------------------ M1: camera

## Os quatro cantos do tabuleiro no plano da mesa, em coordenadas de mundo.
func _cantos_do_tabuleiro(board: Board3D) -> Array[Vector3]:
	var meio := board.content_size() * 0.5
	var c := board.global_position
	return [
		c + Vector3(-meio.x, 0.0, -meio.y), c + Vector3(meio.x, 0.0, -meio.y),
		c + Vector3(-meio.x, 0.0, meio.y),  c + Vector3(meio.x, 0.0, meio.y),
	]


## Os tabuleiros que estao NA MESA agora.
##
## Fora de cena nao entra: a Batalha Naval tira o mapa de ataque enquanto o
## jogador posiciona a frota, para que o mapa que recebe o dedo fique com a tela
## inteira. Cobrar da camera um tabuleiro invisivel obrigaria a enquadrar espaco
## vazio -- e o vazio em volta do tabuleiro e justamente o que estas reguas
## existem para impedir.
func _tabuleiros_3d(raiz: Node) -> Array[Board3D]:
	var achados: Array[Board3D] = []
	var fila: Array[Node] = [raiz]
	while not fila.is_empty():
		var no: Node = fila.pop_back()
		if no is Board3D and (no as Board3D).is_visible_in_tree():
			achados.append(no)
		fila.append_array(no.get_children())
	return achados


func _limites_dos_tabuleiros(boards: Array[Board3D]) -> Vector2:
	var minimo_x := INF
	var minimo_z := INF
	var maximo_x := -INF
	var maximo_z := -INF
	for board in boards:
		var metade := board.content_size() * 0.5
		minimo_x = minf(minimo_x, board.global_position.x - metade.x)
		maximo_x = maxf(maximo_x, board.global_position.x + metade.x)
		minimo_z = minf(minimo_z, board.global_position.z - metade.y)
		maximo_z = maxf(maximo_z, board.global_position.z + metade.y)
	return Vector2(maximo_x - minimo_x, maximo_z - minimo_z)


## A faixa da tela que a camera considera util: entre a HUD de cima e a de
## baixo. Sao os mesmos numeros que o CameraRig3D usa para enquadrar.
func _faixa_util(camera: CameraRig3D, tamanho: Vector2i) -> Rect2:
	return Rect2(0.0, camera.safe_top_px,
		float(tamanho.x), float(tamanho.y) - camera.safe_top_px - camera.safe_bottom_px)


func test_o_tabuleiro_cabe_no_quadro_em_tres_proporcoes() -> void:
	var violacoes: Array[String] = []
	for caminho in JOGOS_COM_TABULEIRO_3D:
		for rotulo in PROPORCOES:
			var tamanho: Vector2i = PROPORCOES[rotulo]
			var jogo := await _montar(caminho, tamanho)
			if jogo == null:
				continue
			var env: TabletopEnvironment3D = jogo.get_node_or_null("TabletopEnvironment3D")
			var boards := _tabuleiros_3d(jogo)
			if boards.is_empty() or env == null or env.camera == null:
				violacoes.append("%s: sem Board3D ou camera" % _nome_curto(caminho))
				continue
			var faixa := _faixa_util(env.camera, tamanho)
			var fora: Array[String] = []
			for board in boards:
				for canto in _cantos_do_tabuleiro(board):
					if env.camera.is_position_behind(canto):
						fora.append("atras da camera")
						continue
					var p := env.camera.unproject_position(canto)
					if not faixa.has_point(p):
						fora.append("(%.0f, %.0f)" % [p.x, p.y])
			if not fora.is_empty():
				violacoes.append("%s em %s: %d canto(s) fora da faixa util %s — %s" % [
					_nome_curto(caminho), rotulo, fora.size(), faixa, ", ".join(fora)])
	_regua("M1", violacoes,
		"tabuleiro dentro da faixa util em %d jogos x %d proporcoes" % [
			JOGOS_COM_TABULEIRO_3D.size(), PROPORCOES.size()])


func test_a_camera_conhece_o_tamanho_real_do_tabuleiro() -> void:
	var violacoes: Array[String] = []
	for caminho in JOGOS_COM_TABULEIRO_3D:
		var jogo := await _montar(caminho, PROPORCOES["9:16"])
		if jogo == null:
			continue
		var env: TabletopEnvironment3D = jogo.get_node_or_null("TabletopEnvironment3D")
		var boards := _tabuleiros_3d(jogo)
		if boards.is_empty() or env == null or env.camera == null:
			continue
		var real := _limites_dos_tabuleiros(boards)
		var informado := env.camera.content_size
		if informado.x + 0.001 < real.x or informado.y + 0.001 < real.y:
			violacoes.append("%s: camera enquadra %s, conjunto de tabuleiros mede %s" % [
				_nome_curto(caminho), informado, real])
	_regua("M1", violacoes, "camera cobre todos os tabuleiros nos %d jogos" % JOGOS_COM_TABULEIRO_3D.size())


# --------------------------------------------------------- M3: alvos de toque

## Alvo posicionado projetando um ponto do mundo com `unproject_position` tem o
## tamanho ditado pela geometria, nao pelo dedo: no Gamao sao doze pontas
## atravessando 720 px, ~50 px cada, e engorda-las ate 88 px faria cada uma
## roubar metade da vizinha. O jogo que precisar disso marca o container com
## `alvo_projetado` e assume a saida do CLAUDE.md: mandar o toque para a casa
## mais proxima, em vez de exigir que ela esteja exatamente sob o dedo.
func _alvo_projetado(c: Control) -> bool:
	var n: Node = c
	while n != null:
		if n.has_meta("alvo_projetado"):
			return true
		n = n.get_parent()
	return false


func test_todo_alvo_de_toque_tem_ao_menos_48dp() -> void:
	var minimo_px := MIN_TOUCH_DP / _dp_por_px
	var violacoes: Array[String] = []
	var total := 0
	var pior := INF
	for caminho in JOGOS + MENUS:
		var raiz := await _montar(caminho, PROPORCOES["9:16"])
		if raiz == null:
			continue
		var botoes := _controles(raiz, "BaseButton")
		# Grades de toque repetem o mesmo botao dezenas de vezes: conta uma vez
		# por pai, com a menor medida entre os irmaos.
		var por_pai := {}
		for b in botoes:
			if _alvo_projetado(b):
				continue
			var chave := b.get_parent().get_path()
			var lado := minf(b.size.x, b.size.y)
			if lado <= 0.0:
				lado = minf(b.custom_minimum_size.x, b.custom_minimum_size.y)
			if not por_pai.has(chave) or lado < por_pai[chave]["lado"]:
				por_pai[chave] = {"lado": lado, "nome": b.name, "quantos": 0}
			por_pai[chave]["quantos"] += 1
		for chave in por_pai:
			total += 1
			var lado: float = por_pai[chave]["lado"]
			pior = minf(pior, lado)
			if lado < minimo_px:
				var quantos: int = por_pai[chave]["quantos"]
				violacoes.append("%s › %s%s: %s" % [
					_nome_curto(caminho), por_pai[chave]["nome"],
					(" (x%d)" % quantos) if quantos > 1 else "", _fmt_dp(lado)])
	_regua("M3", violacoes, "%d grupo(s) de botoes medidos, minimo %s, pior %s" % [
		total, _fmt_dp(minimo_px), _fmt_dp(pior) if pior < INF else "—"])


# ---------------------------------------------------------- M4: tipografia

func test_todo_texto_tem_ao_menos_14sp() -> void:
	var minimo_px := MIN_TEXT_SP / _dp_por_px
	var violacoes: Array[String] = []
	var total := 0
	var pior := INF
	for caminho in JOGOS + MENUS:
		var raiz := await _montar(caminho, PROPORCOES["9:16"])
		if raiz == null:
			continue
		var por_tamanho := {}
		for c in _controles(raiz, "Label") + _controles(raiz, "Button"):
			var px := float(c.get_theme_font_size("font_size"))
			total += 1
			pior = minf(pior, px)
			if px < minimo_px:
				if not por_tamanho.has(px):
					por_tamanho[px] = []
				por_tamanho[px].append(c.name)
		for px in por_tamanho:
			var nomes: Array = por_tamanho[px]
			violacoes.append("%s: %d texto(s) em %s — %s" % [
				_nome_curto(caminho), nomes.size(), _fmt_dp(px),
				", ".join(nomes.slice(0, 4)) + (", ..." if nomes.size() > 4 else "")])
	_regua("M4", violacoes, "%d texto(s) medidos, minimo %s, pior %s" % [
		total, _fmt_dp(minimo_px), _fmt_dp(pior) if pior < INF else "—"])


func test_sobrescritas_de_fonte_respeitam_o_piso_movel() -> void:
	var minimo_px := MIN_TEXT_SP / _dp_por_px
	var violacoes: Array[String] = []
	for caminho in JOGOS + MENUS:
		var raiz := await _montar(caminho, PROPORCOES["9:16"])
		if raiz == null:
			continue
		for c in _controles(raiz, "Label") + _controles(raiz, "Button"):
			if c.has_theme_font_size_override("font_size") and c.get_theme_font_size("font_size") < minimo_px:
				violacoes.append("%s › %s: %s" % [
					_nome_curto(caminho), c.name, _fmt_dp(c.get_theme_font_size("font_size"))])
	_regua("M4", violacoes, "sobrescritas de fonte tambem respeitam o piso de 14 sp")


# ------------------------------------------------- guardas da propria regua

func test_a_regua_deriva_do_viewport_do_projeto() -> void:
	# Se alguem mudar o viewport, a conversao para dp muda junto e este teste
	# denuncia antes que os outros passem a medir errado sem avisar.
	var largura: int = ProjectSettings.get_setting("display/window/size/viewport_width", 0)
	assert_eq(largura, 720, "viewport de 720 px de largura, como na v0.4.0")
	assert_almost_eq(_dp_por_px, 0.546, 0.005, "1 px de viewport ≈ 0,55 dp no aparelho de referencia")
	assert_eq(ProjectSettings.get_setting("display/window/stretch/mode", ""), "canvas_items",
		"stretch canvas_items: a largura do viewport casa com o lado curto da tela")


## Um controle dentro de um ScrollContainer pode estar fora da tela de
## proposito: e para isso que a rolagem existe. O que precisa caber e o proprio
## ScrollContainer. Sem esta regra, os tres ultimos jogos do MenuTabuleiro em
## 3:4 apareciam como violacao — e sao alcancaveis com um gesto.
func _alvo_de_medida(c: Control) -> Control:
	var n: Node = c.get_parent()
	while n != null:
		if n is ScrollContainer:
			return n
		n = n.get_parent()
	return c


func test_nada_da_interface_sai_da_tela() -> void:
	var violacoes: Array[String] = []
	for caminho in JOGOS + MENUS:
		for rotulo in PROPORCOES:
			var tamanho: Vector2i = PROPORCOES[rotulo]
			var raiz := await _montar(caminho, tamanho)
			if raiz == null:
				continue
			var tela := Rect2(Vector2.ZERO, Vector2(tamanho))
			var vistos := {}
			for c in _controles(raiz, "Label") + _controles(raiz, "BaseButton"):
				var alvo := _alvo_de_medida(c)
				var chave := alvo.get_path()
				if vistos.has(chave):
					continue
				vistos[chave] = true
				var r := alvo.get_global_rect()
				if r.size.x <= 0.0 or r.size.y <= 0.0:
					continue
				if not tela.encloses(r):
					violacoes.append("%s em %s: %s em %s" % [_nome_curto(caminho), rotulo, alvo.name, r])
	_regua("M6", violacoes,
		"todo rotulo e botao, ou a area de rolagem que o contem, dentro da tela nas %d proporcoes" % PROPORCOES.size())


# ----------------------------------------------------------- M7: chrome e colisao

func _achar_chrome(raiz: Node) -> GameTopBar:
	for no in _controles(raiz, "Control"):
		if no is GameTopBar:
			return no as GameTopBar
	return null


func _controle_de_layout(no: Control, raiz: Node) -> bool:
	if no == raiz or not no.is_visible_in_tree():
		return false
	if _tem_overlay(no):
		return false
	if no is Container and not no is PanelContainer:
		return false
	if no.size.x <= 0.0 or no.size.y <= 0.0:
		return false
	# Raizes de tela inteira são containers de composição, não superfícies que
	# possam colidir com outro HUD. A proporção muda por iteração.
	var viewport_size := no.get_viewport_rect().size
	if no.size.x >= 0.98 * viewport_size.x and no.size.y >= 0.98 * viewport_size.y:
		return false
	return true


func _tem_overlay(no: Node) -> bool:
	var atual := no
	while atual != null:
		if atual.get_meta("allow_overlay", false):
			return true
		atual = atual.get_parent()
	return false


func _pares_de_controles_sobrepostos(raiz: Node) -> Array[Dictionary]:
	var controles: Array[Control] = []
	for no in _controles(raiz, "Control"):
		if _controle_de_layout(no, raiz):
			controles.append(no)
	var pares: Array[Dictionary] = []
	for i in controles.size():
		for j in range(i + 1, controles.size()):
			var a := controles[i]
			var b := controles[j]
			if a.is_ancestor_of(b) or b.is_ancestor_of(a):
				continue
			if _tem_overlay(a) or _tem_overlay(b):
				continue
			var inter := a.get_global_rect().intersection(b.get_global_rect())
			if inter.size.x > 1.0 and inter.size.y > 1.0:
				pares.append({"a": a, "b": b, "rect": inter})
	return pares


func test_nenhum_hud_fica_sob_a_faixa_ou_sobre_outro_controle() -> void:
	var violacoes: Array[String] = []
	for caminho in JOGOS + MENUS:
		for rotulo in PROPORCOES:
			var tamanho: Vector2i = PROPORCOES[rotulo]
			var raiz := await _montar(caminho, tamanho)
			if raiz == null:
				continue
			var chrome := _achar_chrome(raiz)
			if chrome == null:
				continue
			var proibida := Rect2(0.0, 0.0, float(tamanho.x), chrome.content_top_px)
			for controle in _controles(raiz, "Control"):
				if not _controle_de_layout(controle, raiz) or controle == chrome or chrome.is_ancestor_of(controle):
					continue
				if proibida.intersects(controle.get_global_rect()):
					violacoes.append("%s/%s: %s sob chrome em %s" % [
						_nome_curto(caminho), rotulo, controle.get_path(), controle.get_global_rect()])
			for par in _pares_de_controles_sobrepostos(raiz):
				violacoes.append("%s/%s: %s sobre %s em %s" % [
					_nome_curto(caminho), rotulo, par["a"].get_path(), par["b"].get_path(), par["rect"]])
	_regua("M7", violacoes, "nenhum HUD sob chrome nem controles não modais sobrepostos")


func test_audit_finds_nested_overlap() -> void:
	var holder := Control.new()
	holder.name = "NestedOverlap"
	holder.size = Vector2(320.0, 240.0)
	add_child_autofree(holder)
	var box := VBoxContainer.new()
	box.name = "Box"
	box.position = Vector2(24.0, 24.0)
	box.size = Vector2(240.0, 140.0)
	holder.add_child(box)
	var first := Button.new()
	first.name = "First"
	first.custom_minimum_size = Vector2(220.0, 80.0)
	box.add_child(first)
	var second := Button.new()
	second.name = "Second"
	second.position = Vector2(12.0, -48.0)
	second.size = Vector2(220.0, 80.0)
	box.add_child(second)
	await wait_process_frames(2)
	second.set_as_top_level(true)
	second.global_position = first.global_position + Vector2(12.0, 24.0)
	second.size = Vector2(220.0, 80.0)
	var overlaps: Array = LayoutAudit.find_overlaps(holder)
	assert_eq(overlaps.size(), 1, "auditoria deve detectar a colisão aninhada uma vez")
	if overlaps.size() == 1:
		var nomes := "%s %s" % [str(overlaps[0]["a"]), str(overlaps[0]["b"])]
		assert_string_contains(nomes, "First")
		assert_string_contains(nomes, "Second")
