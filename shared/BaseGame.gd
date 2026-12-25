class_name BaseGame
extends Control

## Ciclo de vida comum aos 16 jogos: voltar ao menu, reiniciar a partida e
## encerrar o jogo.
##
## Aqui mora só o que era idêntico em todos eles — o botão voltar tinha 13
## cópias, o reiniciar 11 e o encerramento 8, todas terminando do mesmo jeito.
## A partida em si (montar o tabuleiro, aplicar as regras, mover as peças)
## continua sendo de cada jogo: esta classe não guarda estado de partida nem
## bandeira nenhuma para acomodar exceção.
##
## Contrato para quem herda:
##
##   - `_ready()` preenche os nós que o jogo tem (`status_label`, `btn_restart`,
##     `env_3d`) e ajusta `menu_scene_path` quando o jogo é de cartas. Todos são
##     opcionais: os ajudantes abaixo simplesmente não fazem nada sem eles.
##   - `_start_new_game()` é o ponto de reinício, chamado pelo botão reiniciar.
##   - `finish_game()` é o final de partida; a assinatura do `_end_game` de cada
##     jogo continua sendo dele.

const MENU_TABULEIRO := "res://core/telas/MenuTabuleiro.tscn"
const MENU_CARTAS := "res://core/telas/MenuCartas.tscn"
const MENU_FESTA := "res://core/telas/MenuFesta.tscn"
const MENU_CASSINO := "res://core/telas/MenuCassino.tscn"

## Camada do salão pintado, atrás do mundo 3D e de toda a interface.
const CAMADA_SALAO := -2

## Menu para onde o botão voltar leva. Os jogos de cartas trocam para MENU_CARTAS.
var menu_scene_path: String = MENU_TABULEIRO

## Verdadeiro depois que a partida termina. Trava a entrada de jogadas.
var game_over: bool = false

## Rótulo de status da partida, quando o jogo tem um.
var status_label: Label = null

## Botão de reiniciar, quando o jogo tem um. `finish_game()` o revela.
var btn_restart: BaseButton = null

## Mesa 3D, quando o jogo tem uma. `finish_game()` comemora nela.
var env_3d: TabletopEnvironment3D = null

## O salão atrás da mesa. Jogo 3D ganha o do próprio tema em `fit_table()`; os
## outros chamam `use_room()`.
var room: TableRoom = null

## A barra de cima, montada aqui para os 19 jogos. Nenhuma cena a carrega.
var top_bar: GameTopBar = null

## Contrato de composição mobile compartilhado pelo chrome, HUD e câmera.
var mobile_hud_metrics: MobileHudMetrics = null
var _mobile_bands: Array[Dictionary] = []
var _mobile_layouting: bool = false

## Identificador do jogo no barramento de eventos, tirado da pasta da cena
## (`res://games/gamao/BackgammonGame.tscn` -> `gamao`).
var game_id: String = ""

## Trava para o resultado nao ser contado duas vezes na mesma partida: varios
## jogos chamam `finish_game()` de mais de um caminho de fim.
var _result_reported: bool = false

## O que `finish_game()` disse nesta rodada: mensagem, vitória, empate, dupla.
var _ultimo_resultado: Array = []
var _round_serial := 0
var _restart_dialog: ConfirmationDialog

## Painel de "como se joga". Montado aqui para todos os jogos; nenhuma cena o
## carrega. Fica `null` no jogo sem entrada em `rules.json`.
var rules_panel: RulesPanel = null

## O cartao de fim de partida, comum aos jogos: resultado, degrau da escada e o
## proximo passo ("Proximo nivel" quando a escada subiu). `finish_game()` o
## apresenta; jogos com modal proprio de resultado desligam `uses_result_panel`.
var result_panel: ResultPanel = null
var _restore_restart_button := false
var uses_result_panel: bool = true

## Desligue antes de `fit_table()` no jogo que pinta o próprio cenário.
var uses_room: bool = true

## O ultimo fechamento na escada: `{"level": degrau, "delta": +1/-1/0}`. Vazio
## antes da primeira partida terminar.
var last_difficulty: Dictionary = {}


## O raiz de cada jogo é uma Control de tela inteira. No filtro padrão ela
## retém o clique, e ele nunca chega ao Picker do Board3D — foi assim que as
## Damas, o único jogo que entra por picking 3D, ficaram sem clique depois do
## merge que apagou a grade 2D delas. Os botões da HUD continuam recebendo o
## toque: o filtro do pai não impede os filhos. Fica no `_init` porque o Godot
## não encadeia `_ready` entre pai e filho, e os 16 jogos têm o próprio.
func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Liga a gamificacao sem que nenhum dos 19 jogos precise saber dela.
##
## O motor (GamificationManager, XP, nivel, streak, conquistas) ja existia e
## escutava o GameEventBus, mas so tres jogos publicavam alguma coisa nele e
## nada aparecia na tela: era gamificacao invisivel. Aqui a cena ganha o aviso
## visual, e `finish_game()` passa a publicar o resultado da partida.
func _enter_tree() -> void:
	game_id = _derive_game_id()
	# O Blackjack pode terminar durante a distribuição inicial em _ready().
	_begin_round()
	if get_node_or_null("RewardToast") == null:
		var toast := RewardToast.new()
		toast.name = "RewardToast"
		add_child(toast)
	_montar_barra()
	_montar_ajuda()
	_montar_resultado()
	_ligar_rede()
	# A mao de cartas do UNO, a grade do Memoria, as pecas do Nim e do Hanoi:
	# toda rolagem de cena de jogo passa a rolar no dedo. Adiado porque em
	# `_enter_tree` os filhos da cena ainda nao entraram na arvore.
	_ligar_rolagens.call_deferred()
	# Algumas cenas têm HUD próprio (cartas, Sudoku, controles de tabuleiro).
	# Elas declaram a banda no .tscn; o shell comum continua registrando os seus
	# dois trilhos no próprio _ready().
	_registrar_bandas_declaradas.call_deferred()


func _exit_tree() -> void:
	_desligar_rede()


## Poe `DragScroll` em todo ScrollContainer da cena. O da engine nao rola no
## arrasto do dedo -- a medicao esta no proprio `DragScroll`.
func _ligar_rolagens() -> void:
	if is_inside_tree():
		DragScroll.attach_all(self)


## Pendura o cartao de fim de partida. Entra por ultimo e numa camada propria,
## acima da HUD e do picker de arrasto, que sao Controls de tela cheia.
func _montar_resultado() -> void:
	if get_node_or_null("ResultPanel") != null:
		return
	result_panel = ResultPanel.new()
	result_panel.name = "ResultPanel"
	result_panel.primary_pressed.connect(_on_result_primary)
	result_panel.menu_pressed.connect(go_back_to_menu)
	result_panel.put_away.connect(_on_result_put_away)
	add_child(result_panel)
	result_panel.visibility_changed.connect(_sync_restart_visibility)


## Quem dispensa o cartão para ver a mesa continua podendo jogar de novo.
func _on_result_put_away() -> void:
	if game_over and is_instance_valid(btn_restart):
		btn_restart.show()


func _sync_restart_visibility() -> void:
	if not is_instance_valid(btn_restart):
		return
	if result_panel.visible:
		_restore_restart_button = btn_restart.visible
		btn_restart.hide()
	elif _restore_restart_button:
		_restore_restart_button = false
		btn_restart.visible = game_over


# ------------------------------------------------------------ partida em rede

## Liga esta cena ao NetworkManager. Toda cena liga; só a partida em rede
## recebe alguma coisa, e só o jogo que implementa `_on_net_move()` faz algo
## com ela.
func _ligar_rede() -> void:
	if NetworkManager == null:
		return
	if not NetworkManager.move_received.is_connected(_on_net_move):
		NetworkManager.move_received.connect(_on_net_move)
	if not NetworkManager.restart_received.is_connected(_on_net_restart):
		NetworkManager.restart_received.connect(_on_net_restart)
	if not NetworkManager.peer_left.is_connected(_on_net_peer_left):
		NetworkManager.peer_left.connect(_on_net_peer_left)
	if not NetworkManager.player_left.is_connected(_on_net_player_left):
		NetworkManager.player_left.connect(_on_net_player_left)
	# Adiado: as jogadas que já chegaram só podem entrar depois do `_ready` do
	# jogo, com o tabuleiro montado.
	_apresentar_na_rede.call_deferred()


func _apresentar_na_rede() -> void:
	if is_inside_tree() and net_active():
		NetworkManager.attach(self)


func _desligar_rede() -> void:
	if NetworkManager == null:
		return
	NetworkManager.detach(self)
	if NetworkManager.move_received.is_connected(_on_net_move):
		NetworkManager.move_received.disconnect(_on_net_move)
	if NetworkManager.restart_received.is_connected(_on_net_restart):
		NetworkManager.restart_received.disconnect(_on_net_restart)
	if NetworkManager.peer_left.is_connected(_on_net_peer_left):
		NetworkManager.peer_left.disconnect(_on_net_peer_left)
	if NetworkManager.player_left.is_connected(_on_net_player_left):
		NetworkManager.player_left.disconnect(_on_net_player_left)


## Verdadeiro quando esta cena é uma partida em rede: o gerente está em partida
## e a partida é deste jogo.
func net_active() -> bool:
	return NetworkManager != null and NetworkManager.is_active() and NetworkManager.game_id == game_id


## O lugar deste aparelho na partida em rede, de 1 a N. Quem abriu a sala é o 1.
## Zero fora da rede.
func net_seat() -> int:
	return NetworkManager.local_seat if net_active() else 0


## O lado deste aparelho numa mesa de duas pessoas: o 1 abre, e alterna a cada
## rodada. Zero fora da rede.
func net_side() -> int:
	return NetworkManager.local_side() if net_active() else 0


## Quantas pessoas começaram a partida em rede.
func net_seats() -> int:
	return NetworkManager.players.size() if net_active() else 0


## Nome de quem está num lugar.
func net_name(seat: int) -> String:
	return NetworkManager.player_name_of(seat) if NetworkManager != null else tr("NET_OPPONENT")


## Nome de quem está do outro lado, nas partidas de duas pessoas.
func net_opponent_name() -> String:
	if NetworkManager == null or NetworkManager.opponent_name == "":
		return tr("NET_OPPONENT")
	return NetworkManager.opponent_name


## Manda a jogada aos outros aparelhos. O formato é do jogo.
func net_send(payload: Dictionary) -> void:
	if net_active():
		NetworkManager.send_move(payload)


## Segura as jogadas que chegam enquanto a mesa ainda mexe peças. O jogo que
## anima a jogada antes de aceitar a próxima sobrescreve; sem isso, uma jogada
## que chegasse no meio da animação seria recusada e os aparelhos discordariam.
func net_busy() -> bool:
	return false


## A mesa espera uma decisão da pessoa daqui? Cada jogo em rede responde: quem
## fica muito tempo sem jogar na própria vez é avisado e depois sai.
func net_waiting_me() -> bool:
	return false


## A jogada de outro aparelho chegou. Cada jogo em rede sobrescreve.
func _on_net_move(_payload: Dictionary) -> void:
	pass


## Alguém saiu e a mesa segue. Os jogos em que a máquina assume a cadeira
## (`networked(..., true)` no catálogo) sobrescrevem.
func _on_net_player_left(_seat: int) -> void:
	pass


## A rodada nova começa em todos os aparelhos.
func _on_net_restart() -> void:
	if not net_active():
		return
	_begin_round()
	if result_panel != null:
		result_panel.dismiss()
	if top_bar != null:
		top_bar.mark_win(false)
	_start_new_game()
	begin_match("online")


## Não há mais com quem jogar. A partida trava sem contar na escada, e o cartão
## oferece jogar de novo -- agora sem rede, no modo local do jogo.
func _on_net_peer_left() -> void:
	# Uma animação pendente não pode publicar vitória depois da desconexão.
	_result_reported = true
	game_over = true
	var motivo: String = NetworkManager.end_reason_key
	var aviso := tr(motivo) if motivo != "" else tr("NET_OPPONENT_LEFT") % net_opponent_name()
	var com_cartao := result_panel != null and uses_result_panel
	if _ultimo_resultado.is_empty() or not com_cartao:
		set_status(aviso)
	if com_cartao:
		# Após a saída a cena volta ao modo local que manteve durante a partida.
		# Quem sai depois do fim não apaga o resultado de quem ficou.
		result_panel.present_disconnect(aviso, "vs_ai" in self and bool(get("vs_ai")), _ultimo_resultado)


## O botao principal do cartao: recomecar no degrau em que a escada ficou. Se
## ela subiu, isto E o proximo nivel -- `_start_new_game()` de cada jogo le o
## degrau de novo.
func _on_result_primary() -> void:
	if result_panel:
		result_panel.dismiss()
	restart_game()


## Põe a barra de cima na cena. Entra por último para desenhar sobre a mesa 3D
## e sobre a HUD do jogo, e é medida por `measure_hud_bands()` como qualquer
## bloco ancorado no topo -- mexer na altura dela reenquadra o tabuleiro sozinho.
func _montar_barra() -> void:
	if get_node_or_null("TopBar") != null:
		return
	top_bar = GameTopBar.new()
	top_bar.name = "TopBar"
	top_bar.game_title = GameCatalog.bar_title(game_id)
	top_bar.back_pressed.connect(go_back_to_menu)
	top_bar.layout_changed.connect(_on_top_bar_layout_changed)
	add_child(top_bar)
	_recompute_mobile_hud_metrics.call_deferred()


func get_mobile_hud_metrics() -> MobileHudMetrics:
	if mobile_hud_metrics == null:
		_recompute_mobile_hud_metrics()
	return mobile_hud_metrics


## Registra um bloco de HUD na faixa comum. O nó continua dono da sua
## hierarquia interna; apenas o retângulo externo é governado pelo BaseGame.
func register_mobile_band(control: Control, band: StringName,
		margin: float = 16.0) -> void:
	if control == null or not is_instance_valid(control):
		return
	if band != &"content" and band != &"content_header" and band != &"bottom":
		push_error("Banda mobile desconhecida: %s" % band)
		return
	for binding in _mobile_bands:
		if binding["control"] == control:
			binding["band"] = band
			binding["margin"] = margin
			control.set_meta("mobile_hud_band", band)
			_recompute_mobile_hud_metrics()
			return
	_mobile_bands.append({"control": control, "band": band, "margin": margin})
	control.set_meta("mobile_hud_band", band)
	_recompute_mobile_hud_metrics()


func _on_top_bar_layout_changed(_metrics: MobileHudMetrics) -> void:
	_recompute_mobile_hud_metrics()
	_schedule_refit()


func _bottom_band_height() -> float:
	var height := 0.0
	var quantidade := 0
	for binding in _mobile_bands:
		if binding["band"] != &"bottom":
			continue
		var control := binding["control"] as Control
		if control == null or not is_instance_valid(control):
			continue
		if _band_collapsed(control):
			continue
		height += _mobile_band_height(control) + maxf(0.0, float(binding["margin"])) * 2.0
		quantidade += 1
	if quantidade > 1:
		height += float(quantidade - 1) * 8.0
	return height


## Apenas barras que saem de cena por fase liberam espaço para a mesa.
## As demais mantêm a reserva para evitar saltos da câmera a cada turno.
func _band_collapsed(control: Control) -> bool:
	return not control.visible and control.get_meta("collapse_when_hidden", false)


func _mobile_band_height(control: Control) -> float:
	var measured := maxf(control.custom_minimum_size.y, control.get_combined_minimum_size().y)
	if measured <= 1.0 or measured > get_viewport_rect().size.y * 0.55:
		return 88.0
	return measured


func _recompute_mobile_hud_metrics() -> void:
	if _mobile_layouting:
		return
	var viewport := get_viewport()
	if viewport == null:
		return
	var size := viewport.get_visible_rect().size
	if size.y <= 0.0:
		return
	var insets := JogosSafeArea.insets(viewport)
	var chrome_height := GameTopBar.TOPO_BASE + GameTopBar.ALTURA
	if top_bar != null:
		chrome_height = top_bar.BANDA - insets.y
	mobile_hud_metrics = MobileHudMetrics.calculate(size, insets, chrome_height,
		_bottom_band_height())
	_layout_mobile_bands()


func _layout_mobile_bands() -> void:
	if mobile_hud_metrics == null or _mobile_layouting:
		return
	_mobile_layouting = true
	var bottom_cursor := mobile_hud_metrics.bottom_rect.end.y
	var content_cursor := mobile_hud_metrics.content_rect.position.y
	var content_end := mobile_hud_metrics.content_rect.end.y
	var has_game_header := false
	var bandas_ordenadas := _mobile_bands.duplicate()
	bandas_ordenadas.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var a_ctrl: Control = a.get("control")
		var b_ctrl: Control = b.get("control")
		var a_is_header: bool = a.get("band") == &"content_header" or (a.get("band") == &"content" and a_ctrl != null and a_ctrl.get_parent() is GameShell)
		var b_is_header: bool = b.get("band") == &"content_header" or (b.get("band") == &"content" and b_ctrl != null and b_ctrl.get_parent() is GameShell)
		if a_is_header and not b_is_header:
			return true
		if not a_is_header and b_is_header:
			return false
		return false
	)
	for binding in bandas_ordenadas:
		var control := binding["control"] as Control
		if control == null or not is_instance_valid(control):
			continue
		if _band_collapsed(control):
			continue
		var margin: float = maxf(0.0, float(binding["margin"]))
		var area := mobile_hud_metrics.content_rect
		if binding["band"] == &"content_header":
			has_game_header = true
			var header_row_height := maxf(100.0, _mobile_band_height(control) + margin * 2.0)
			area = Rect2(mobile_hud_metrics.content_rect.position.x, content_cursor,
				mobile_hud_metrics.content_rect.size.x,
				minf(header_row_height, content_end - content_cursor))
			content_cursor = minf(content_end, content_cursor + header_row_height + 8.0)
		elif binding["band"] == &"content":
			var is_game_header := control.get_parent() is GameShell
			if is_game_header:
				has_game_header = true
				var header_height := maxf(120.0, _mobile_band_height(control) + margin * 2.0)
				area = Rect2(mobile_hud_metrics.content_rect.position.x, content_cursor,
					mobile_hud_metrics.content_rect.size.x, minf(header_height, content_end - content_cursor))
				content_cursor = minf(content_end, content_cursor + header_height + 8.0)
			elif has_game_header:
				area = Rect2(mobile_hud_metrics.content_rect.position.x, content_cursor,
					mobile_hud_metrics.content_rect.size.x, maxf(0.0, content_end - content_cursor))
			else:
				area = mobile_hud_metrics.content_rect
		elif binding["band"] == &"bottom":
			# A margem sai de dentro da faixa (`available` logo abaixo), entao
			# a faixa tem de trazer a margem por cima da altura do controle.
			# Sem isso todo controle do rodape ganhava 24 px a menos do que
			# pede e vazava para baixo -- o "Jogar de novo" do 21 saia da tela.
			var band_height := _mobile_band_height(control) + margin * 2.0
			bottom_cursor -= band_height
			area = Rect2(mobile_hud_metrics.bottom_rect.position.x, bottom_cursor,
				mobile_hud_metrics.bottom_rect.size.x, band_height)
		var available := Vector2(maxf(0.0, area.size.x - margin * 2.0),
			maxf(0.0, area.size.y - margin * 2.0))
		control.set_anchors_preset(Control.PRESET_TOP_LEFT)
		control.position = area.position + Vector2(margin, margin)
		control.size = available
	_mobile_layouting = false


func _registrar_bandas_declaradas() -> void:
	if not is_inside_tree():
		return
	var pending: Array[Node] = [self]
	while not pending.is_empty():
		var node: Node = pending.pop_back()
		if node is Control and node.has_meta("mobile_hud_band"):
			var band := StringName(str(node.get_meta("mobile_hud_band")))
			var margin := float(node.get_meta("mobile_hud_margin", 12.0))
			register_mobile_band(node as Control, band, margin)
		pending.append_array(node.get_children())


## Pendura o painel de regras e liga o "?" da barra.
##
## Chamado por `_enter_tree()`, logo depois de `_montar_barra()`: o painel usa
## `GameTopBar.BANDA` para nao comecar debaixo da barra, e o botao mora nela.
func _montar_ajuda() -> void:
	if get_node_or_null("RulesPanel") != null:
		return
	rules_panel = RulesPanel.new()
	rules_panel.name = "RulesPanel"
	rules_panel.build(game_id, GameCatalog.bar_title(game_id))
	rules_panel.closed.connect(_on_rules_closed)
	add_child(rules_panel)

	var tem := rules_panel.has_content()
	if top_bar:
		top_bar.help_pressed.connect(show_rules)
		top_bar.ready.connect(func() -> void: top_bar.set_help_available(tem), CONNECT_ONE_SHOT)
	if tem:
		_abrir_regras_na_primeira_vez.call_deferred()


## Abre as regras sozinho na primeira vez que a pessoa entra neste jogo.
##
## So quando a cena E a cena corrente. Sob o GUT e sob `tools/shot.gd` o jogo e
## filho de outra raiz, e um painel que abre sozinho ali tornaria a suite nao
## deterministica: passaria na primeira execucao e falharia na segunda, porque a
## bandeira ja teria sido gravada.
func _abrir_regras_na_primeira_vez() -> void:
	if not is_inside_tree() or get_tree() == null:
		return
	if get_tree().current_scene != self:
		return
	if not regras_ineditas():
		return
	if rules_panel and rules_panel.has_content():
		rules_panel.open_automatic()


## Verdadeiro enquanto o jogador nunca fechou as regras deste jogo.
func regras_ineditas() -> bool:
	if PlayerProfile == null:
		return false
	return not PlayerProfile.has_flag(FLAG_REGRAS % game_id)


## Abre o painel de regras. Ligado ao "?" da barra.
func show_rules() -> void:
	if rules_panel == null or not rules_panel.has_content():
		return
	play_click()
	rules_panel.open()


func hide_rules() -> void:
	if rules_panel:
		rules_panel.close()


## Fechou o painel. Só a abertura automática da primeira partida grava a
## bandeira e publica no barramento -- reabrir pelo botão não paga de novo.
func _on_rules_closed(era_automatico: bool) -> void:
	play_click()
	if not era_automatico or PlayerProfile == null:
		return
	if PlayerProfile.set_flag(FLAG_REGRAS % game_id):
		PlayerProfile.save_profile()
		if GameEventBus:
			GameEventBus.tutorial_completed.emit(game_id)


func _derive_game_id() -> String:
	var path := scene_file_path
	if path.begins_with("res://games/"):
		var parts := path.split("/")
		if parts.size() >= 4:
			return parts[3]
	return "playtable"


# ------------------------------------------------------------ enquadramento

## Folga entre a HUD e a borda do tabuleiro, em pixels do viewport logico.
const HUD_GAP := 10.0

## Bandeira de "já leu as regras deste jogo", uma por `game_id`.
const FLAG_REGRAS := "viu_regras_%s"

## Põe o salão pintado atrás do jogo e devolve a peça, para o jogo ajustar o
## tampo (`set_felt`, `set_surface`) e quanto do salão aparece (`room_share`).
func use_room(felt: Color = TableRoom.FELT_GREEN) -> TableRoom:
	if room == null:
		var layer := CanvasLayer.new()
		layer.name = "Salao"
		layer.layer = CAMADA_SALAO
		room = TableRoom.new()
		layer.add_child(room)
		add_child(layer)
		move_child(layer, 0)
		if env_3d != null:
			env_3d.use_backdrop(CAMADA_SALAO)
		get_viewport().size_changed.connect(_arrange_room)
	room.set_felt(felt)
	_arrange_room()
	return room


func _arrange_room() -> void:
	if room == null or not is_inside_tree():
		return
	var area := get_mobile_hud_metrics().content_rect
	if not _has_bottom_controls():
		area.end.y = get_viewport_rect().size.y
	room.arrange(area)


## Sem botão no rodapé, o tampo desce até o fim da tela em vez de deixar uma
## faixa vazia. A câmera mantém a reserva: só o cenário muda.
func _has_bottom_controls() -> bool:
	for binding in _mobile_bands:
		var control := binding["control"] as Control
		if binding["band"] != &"bottom" or not is_instance_valid(control) or not control.is_visible_in_tree():
			continue
		if control is Button or control.get_child_count() == 0:
			return true
		for child in control.find_children("*", "Control", true, false):
			if child.is_visible_in_tree() and not child is Container:
				return true
	return false


func _use_theme_room() -> void:
	var theme_3d := env_3d.theme
	use_room(theme_3d.room_felt)
	if theme_3d.room_wood != &"":
		var wood := MaterialFactory3D.by_name(String(theme_3d.room_wood))
		room.set_surface(wood.albedo_texture, wood.albedo_color)


var _fit_size: Vector2 = Vector2.ZERO
var _fit_center: Vector3 = Vector3.ZERO
var _fit_max_tilt: float = -1.0
var _refit_pending: bool = false


## Enquadra a mesa no espaco que a HUD deixa livre.
##
## Regra da casa: o jogo ocupa a tela. Sem isto a camera usa o enquadramento
## padrao de 6x6 unidades para qualquer conteudo -- um tabuleiro de damas de 6,4
## fica cortado nas laterais e um monte de descarte de uma carta so fica do
## tamanho de uma unha, com metade da tela em feltro vazio.
##
## A faixa util nao e um numero escrito a mao: sai da HUD que a cena realmente
## tem. Mexer no cabecalho ou nos botoes reenquadra sozinho.
## `max_tilt` acima de zero levanta o teto de inclinacao da camera so para este
## enquadramento -- para o conteudo que e uma grade rasa e aceita ser visto
## quase de cima. Sem ele, vale o teto do tema.
func fit_table(content_size: Vector2, center: Vector3 = Vector3.ZERO,
		max_tilt: float = -1.0) -> void:
	_fit_size = content_size
	_fit_center = center
	_fit_max_tilt = max_tilt
	if env_3d == null:
		return
	if room == null and uses_room:
		_use_theme_room()
	_apply_fit()
	# No `_ready` os Control ainda nao tem retangulo: o container de baixo ainda
	# mede a tela inteira e a HUD sairia com 1260 px de altura. Refaz a conta
	# depois do primeiro passe de layout, e sempre que a janela mudar.
	_schedule_refit()
	var vp := get_viewport()
	if vp and not vp.size_changed.is_connected(_apply_fit):
		vp.size_changed.connect(_apply_fit)
	if vp and not vp.size_changed.is_connected(_recompute_mobile_hud_metrics):
		vp.size_changed.connect(_recompute_mobile_hud_metrics)


func _apply_fit() -> void:
	if env_3d == null or _fit_size == Vector2.ZERO:
		return
	var bandas := measure_hud_bands()
	_arrange_room()
	env_3d.set_safe_area(bandas.x, bandas.y)
	env_3d.frame_content(_fit_size, _fit_center, _fit_max_tilt)


## Espera dois quadros sem `await`: uma cadeia de `call_deferred`. Uma corrotina
## que acorda depois de o no ter sido liberado -- a suite instancia a cena,
## espera um quadro e a solta -- imprime "Resumed function after await, but
## class instance is gone"; a chamada adiada num objeto liberado e descartada
## em silencio.
func _schedule_refit() -> void:
	if _refit_pending or not is_inside_tree():
		return
	_refit_pending = true
	_refit_passo.call_deferred(2)


func _refit_passo(restantes: int) -> void:
	if not is_inside_tree():
		_refit_pending = false
		return
	if restantes > 0:
		_refit_passo.call_deferred(restantes - 1)
		return
	_refit_pending = false
	_apply_fit()


## Quanto a HUD come em cima e embaixo, em pixels do viewport logico.
##
## Conta so os blocos de HUD de primeiro nivel -- os que a propria cena ancora
## ao topo (`anchor_bottom == 0`) ou ao rodape (`anchor_top == 1`). O que esta
## dentro de um Container nao entra: quem posiciona esses e o container, e as
## ancoras deles ficam em zero mesmo quando o bloco esta colado no rodape. Era
## por isso que um botao de "Pedir Carta" no pe da tela era lido como HUD de
## topo de 1260 px de altura.
func measure_hud_bands() -> Vector2:
	var vp := get_viewport_rect().size
	if vp.y <= 0.0:
		return Vector2(HUD_GAP, HUD_GAP)
	_recompute_mobile_hud_metrics()
	var legacy := _scan_hud(self, vp.y)
	if mobile_hud_metrics == null:
		return legacy + Vector2(HUD_GAP, HUD_GAP)
	var chrome_top := maxf(mobile_hud_metrics.chrome_rect.end.y, _game_header_end())
	var bottom_band := mobile_hud_metrics.viewport_size.y - mobile_hud_metrics.bottom_rect.position.y
	return Vector2(maxf(legacy.x, chrome_top), maxf(legacy.y, bottom_band)) \
		+ Vector2(HUD_GAP, HUD_GAP)


## Onde termina, de verdade, o cabecalho do jogo (dificuldade, status e o que o
## jogo pendurar ali -- a Spider poe a fila de controles). A faixa de conteudo o
## posiciona mas nao o conta como HUD, e a mesa 3D subia por baixo dele quando
## o status quebrava em duas linhas.
func _game_header_end() -> float:
	var fim := 0.0
	for binding in _mobile_bands:
		var control := binding["control"] as Control
		if control == null or not is_instance_valid(control) or not control.visible:
			continue
		var cabecalho: bool = binding["band"] == &"content_header" \
			or (binding["band"] == &"content" and control.get_parent() is GameShell)
		if not cabecalho:
			continue
		var topo := control.get_global_rect().position.y
		fim = maxf(fim, topo + control.get_combined_minimum_size().y)
	return fim


## Devolve (topo, rodape). Vector2 anda por valor no GDScript, entao a soma sobe
## pelo retorno -- passar um acumulador nao funcionaria.
func _scan_hud(node: Node, altura: float) -> Vector2:
	var bandas := Vector2.ZERO
	for child in node.get_children():
		if child is CanvasLayer:
			continue                       # o aviso de recompensa nao e HUD fixa
		if child is Control:
			var ctrl := child as Control
			if not ctrl.visible or ctrl.name.begins_with("Touch"):
				continue
			var banda := str(ctrl.get_meta("mobile_hud_band", ""))
			if banda == "bottom":
				bandas.y = maxf(bandas.y, altura - ctrl.get_global_rect().position.y)
				continue
			if banda == "content" or banda == "content_header":
				continue
			if not (node is Container):
				var r := ctrl.get_global_rect()
				if r.size.x > 0.0 and r.size.y > 0.0:
					if ctrl.anchor_top <= 0.001 and ctrl.anchor_bottom <= 0.001:
						bandas.x = maxf(bandas.x, r.end.y)
						continue           # o bloco ja foi medido inteiro
					elif ctrl.anchor_top >= 0.999 and ctrl.anchor_bottom >= 0.999:
						bandas.y = maxf(bandas.y, altura - r.position.y)
						continue
		var filho := _scan_hud(child, altura)
		bandas.x = maxf(bandas.x, filho.x)
		bandas.y = maxf(bandas.y, filho.y)
	return bandas


# ---------------------------------------------------------------- navegação

## Ligado no `.tscn` de 13 jogos.
func _on_btn_back_pressed() -> void:
	go_back_to_menu()


## Mesmo botão, nome que 3 cenas usam.
func _on_back_pressed() -> void:
	go_back_to_menu()


func go_back_to_menu() -> void:
	_result_reported = true
	play_click()
	if NetworkManager != null and NetworkManager.state != NetworkManager.State.OFFLINE:
		NetworkManager.leave()
	SceneManager.goto_scene(menu_scene_path)


## O Voltar do aparelho, dentro de um jogo.
##
## Com as regras abertas, fecha as regras: é o que está por cima da mesa, e é o
## que o jogador quer fechar. Fora isso — inclusive com o cartão de fim de
## partida à vista, quando sair do jogo é justamente o que ele quer — volta ao
## menu da categoria. Nunca devolve `false`: de dentro de uma partida o Voltar
## não fecha o aplicativo.
func voltar_do_aparelho() -> bool:
	if rules_panel != null and rules_panel.is_open():
		hide_rules()
		return true
	go_back_to_menu()
	return true


# ----------------------------------------------------------------- reinício

## Ligado no `.tscn` de 11 jogos.
func _on_btn_restart_pressed() -> void:
	restart_game()


## Mesmo botão, nome que 3 cenas usam.
func _on_restart_pressed() -> void:
	restart_game()


## Só uma nova partida reabre o resultado. Anúncios de início no barramento
## podem se repetir e não concedem outra oportunidade de crédito.
func _begin_round() -> void:
	_round_serial += 1
	_result_reported = false
	_ultimo_resultado = []
	var notices := get_node_or_null("RewardToast") as RewardToast
	if notices:
		notices.clear_round_notices()
	if is_instance_valid(_restart_dialog):
		_restart_dialog.hide()
	if WalletService != null:
		WalletService.begin_game(self)


## Uma espera, animação ou busca de IA pertence à partida que a iniciou.
func _same_round(round_id: int) -> bool:
	return is_inside_tree() and round_id == _round_serial


func _confirm_restart(action: Callable) -> void:
	if is_instance_valid(_restart_dialog) and _restart_dialog.visible:
		return
	var round_id := _round_serial
	var dialog := ConfirmationDialog.new()
	_restart_dialog = dialog
	dialog.title = tr("BTN_RESET")
	dialog.dialog_text = tr("RESTART_DISCARD_PROGRESS")
	dialog.ok_button_text = tr("BTN_RESET")
	dialog.cancel_button_text = tr("BTN_CANCEL")
	dialog.dialog_hide_on_ok = true
	dialog.confirmed.connect(func():
		if _same_round(round_id) and action.is_valid():
			action.call()
	)
	dialog.visibility_changed.connect(func():
		if not dialog.visible:
			dialog.queue_free()
	)
	add_child(dialog)
	dialog.popup_centered()
	dialog.get_cancel_button().grab_focus()


func restart_game() -> void:
	play_click()
	# Em rede quem abre a rodada é o anfitrião, para todos ao mesmo tempo. O
	# pedido volta por `_on_net_restart()`.
	if net_active():
		if game_over or NetworkManager.is_host():
			NetworkManager.request_restart()
		else:
			set_status(tr("NET_RESTART_HOST"))
		return
	_begin_round()
	if result_panel != null:
		result_panel.dismiss()
	if top_bar != null:
		top_bar.mark_win(false)
	_start_new_game()
	begin_match("solo")


## Recomeça a partida. Cada jogo sobrescreve.
func _start_new_game() -> void:
	pass


# ------------------------------------------------------------ fim de partida

## Fecha a partida: trava a entrada, anuncia o resultado, libera o reiniciar e
## comemora quando o jogador venceu.
func finish_game(message: String, player_won: bool = false, extra: Dictionary = {}) -> void:
	game_over = true
	set_status(message)
	report_match_result(player_won, extra)
	if top_bar != null:
		top_bar.mark_win(player_won)
	if btn_restart != null:
		btn_restart.show()
	if player_won and env_3d != null:
		env_3d.celebrate_win()
	var draw := bool(extra.get("draw", false))
	# A derrota tinha silencio; a vitoria, cada jogo toca a sua fanfarra.
	var dupla := str(extra.get("mode", "")) in ["versus", "pass_play"]
	if AudioManager != null and not player_won and not draw and not dupla:
		AudioManager.play_lose()
	_ultimo_resultado = [message, player_won, draw, dupla]
	_apresentar_resultado(message, player_won, draw, dupla)


## Mostra o cartao de fim de partida com o degrau que `report_match_result()`
## acabou de fechar. Sem DifficultyManager (suite sem autoload) o cartao ainda
## aparece, so sem a linha do degrau.
func _apresentar_resultado(message: String, player_won: bool, draw: bool, dupla: bool = false) -> void:
	if not uses_result_panel or result_panel == null:
		return
	# Zero esconde a linha do degrau, que não conta em rede.
	var nivel := 0 if net_active() else int(last_difficulty.get("level", DifficultyManager.DEFAULT_LEVEL if DifficultyManager else 1))
	var delta := int(last_difficulty.get("delta", 0))
	result_panel.present(player_won, draw, nivel, delta, message, dupla)


## Anuncia que uma partida comecou.
##
## Serve para a gamificacao virar o balde do dia (contadores de "hoje") antes
## do primeiro ponto subir, e para o Play Games contar sessao. Chamar de novo
## na mesma partida nao faz mal: o balde so vira quando a data muda.
##
## Nem todo jogo precisa chamar -- `report_match_result()` tambem vira o balde
## por seguranca. Quem chama e o jogo cujo `_start_new_game()` recomeca a
## partida sem passar por `restart_game()`, como o Video Poker.
func begin_match(mode: String = "solo") -> void:
	if GameEventBus != null:
		GameEventBus.emit_match_started(game_id, mode)


## Publica o fim de partida no barramento: dai saem o XP, a streak do dia, as
## conquistas e o aviso na tela. Jogos que terminam por modal em vez de
## `finish_game()` -- o Jogo da Velha e um -- chamam isto direto.
##
## Ignora chamadas repetidas na mesma partida. A carteira recebe os recordes
## anteriores e inclui as conquistas disparadas durante a publicação.
func report_match_result(player_won: bool, extra: Dictionary = {}) -> void:
	if _result_reported:
		return
	_result_reported = true
	if GameEventBus == null:
		return
	var payload := extra.duplicate()
	payload["win"] = player_won
	# A escada mede a pessoa contra a máquina. Ganhar ou perder de outra pessoa
	# vale XP, mas não muda o degrau.
	if payload.get("mode") == "online":
		last_difficulty = {}
	else:
		payload.merge(_close_difficulty(player_won, bool(payload.get("draw", false))))
	if payload.has("difficulty"):
		last_difficulty = {"level": int(payload["difficulty"]), "delta": int(payload.get("difficulty_delta", 0))}
	if WalletService != null:
		WalletService.prepare_result(self, payload)
	GameEventBus.emit_match_completed(game_id, payload)
	if WalletService != null:
		WalletService.finish_result(self)


## Fecha a partida na escada de dificuldade e devolve o que a gamificacao
## precisa saber dela.
##
## Todo jogo anda na escada, tenha IA ou nao: `difficulty` conta ao XP que a
## partida valia (o `xp_scale`), e `difficulty_delta` diz para a HUD se o
## degrau subiu ou desceu. Quem consome o degrau para escolher a jogada da IA
## e cada jogo, no proprio `_ready()`.
func _close_difficulty(player_won: bool, draw: bool) -> Dictionary:
	if DifficultyManager == null:
		return {}
	var delta := DifficultyManager.register_result(game_id, player_won, draw)
	var nivel := DifficultyManager.get_level(game_id)
	return {
		"difficulty": nivel,
		"difficulty_delta": delta,
		"xp_scale": DifficultyManager.xp_scale(nivel - delta),
	}


## Sufixo com o degrau atual, para a HUD dizer em que dificuldade a partida
## esta acontecendo.
##
## O numero existia, andava a cada partida e mexia no XP de 0,6x a 2,0x sem o
## jogador nunca ver: so as Damas e o Jogo da Velha o mostravam. Cada jogo
## pendura isto no rotulo estavel que ja tem -- placar, contador de pecas,
## faixa de turno -- em vez de ganhar um rotulo novo na cena.
func difficulty_suffix() -> String:
	if DifficultyManager == null:
		return ""
	return "  •  %s" % DifficultyManager.label_for(game_id)


## Revela o modal de resultado com o fade que os jogos 2D repetiam.
func reveal_result_modal(modal: Control, delay: float = 0.6) -> void:
	var round_id := _round_serial
	await get_tree().create_timer(delay).timeout
	if not _same_round(round_id) or not is_instance_valid(modal):
		return
	modal.visible = true
	modal.modulate.a = 0.0
	var fade := create_tween()
	fade.tween_property(modal, "modulate:a", 1.0, 0.3)


# ---------------------------------------------------------------- placar

## Placar de dois lados na barra: o seu número em ouro, o do adversário em
## claro. É a forma de doze dos dezenove jogos -- peças, discos, pontos, pip.
func set_duel_score(mine: Variant, theirs: Variant, mine_label: String = GameTopBar.ROTULO_VOCE, theirs_label: String = GameTopBar.ROTULO_IA) -> void:
	if top_bar != null:
		top_bar.set_duel_score(mine, theirs, mine_label, theirs_label)


## Placar de jogo solo: uma ou duas células rotuladas -- jogadas, tempo, minas.
func set_counters(cells: Array) -> void:
	if top_bar != null:
		top_bar.set_counters(cells)


## Atalho para o jogo que só tem um número a mostrar.
func set_counter(value: Variant, label: String) -> void:
	if top_bar != null:
		top_bar.set_counter(value, label)


## De quem é a vez: no duelo, o lado que espera fica meio apagado.
func set_active_side(mine: bool) -> void:
	if top_bar != null:
		top_bar.set_active_side(mine)


# ------------------------------------------------------------------ auxiliares

func set_status(text: String) -> void:
	if status_label != null and text != "":
		status_label.text = text


func play_click() -> void:
	if AudioManager:
		AudioManager.play_click()
