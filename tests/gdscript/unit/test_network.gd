extends GutTest

## Partidas em rede: o NetworkManager (farol, assentos, sala) e os jogos
## que aceitam a jogada do outro aparelho por `_on_net_move()`.
##
## Nenhum teste abre dois peers de verdade: a suite roda num processo so e o
## SceneTree tem um MultiplayerAPI. O que se cobre e o protocolo (o texto do
## farol, quem e quem) e o lado do jogo, com `_test_activate()` no lugar do
## peer -- a jogada local vai para `sent_moves`, e a remota entra pelo mesmo
## sinal que o RPC dispara.

const VelhaScene = preload("res://games/jogo_da_velha/TicTacToeGame.tscn")
const QuatroScene = preload("res://games/quatro_em_linha/ConnectFourGame.tscn")
const ReversiScene = preload("res://games/reversi/ReversiGame.tscn")
const LobbyScene = preload("res://core/telas/LobbyScreen.tscn")
const LanBeacon := preload("res://core/net/LanBeacon.gd")


func after_each() -> void:
	NetworkManager.leave()


# ------------------------------------------------------------------ protocolo

func test_o_farol_vai_e_volta() -> void:
	var texto := LanBeacon.build("Rico", "jogo_da_velha", 47480, 1, 2)
	var info := LanBeacon.parse(texto)
	assert_eq(info, {"game_id": "jogo_da_velha", "name": "Rico", "port": 47480, "players": 1, "cap": 2})


func test_o_farol_recusa_lixo_outra_versao_e_jogo_desconhecido() -> void:
	for lixo in ["", "ola", "PLAYTABLE!|999|jogo_da_velha|x|47474|1|2",
			LanBeacon.build("x", "xadrez_4d", 47474, 1, 2), LanBeacon.build("x", "sudoku", 47474, 1, 2),
			LanBeacon.build("x", "reversi", 0, 1, 2), LanBeacon.build("x", "reversi", 70000, 1, 2)]:
		assert_true(LanBeacon.parse(lixo).is_empty(), lixo)
	var pipe := LanBeacon.parse(LanBeacon.build("a|b", "reversi", 47474, 1, 2))
	assert_eq(pipe.get("name", ""), "a b", "a barra do nome nao quebra o campo")


func test_a_varredura_cobre_a_sub_rede_sem_perguntar_a_si_mesmo() -> void:
	var vizinhos := LanBeacon.neighbours(["192.168.1.7"])
	assert_eq(vizinhos.size(), 253)
	assert_true(vizinhos.has("192.168.1.1") and vizinhos.has("192.168.1.254"))
	assert_false(vizinhos.has("192.168.1.7"))


func test_os_assentos() -> void:
	NetworkManager._test_activate("jogo_da_velha", 1)
	assert_true(NetworkManager.is_active(), "em partida")
	assert_true(NetworkManager.is_host(), "assento 1 e quem abriu a sala")
	assert_eq(NetworkManager.remote_side(), 2, "o outro e o 2")
	assert_true(NetworkManager.is_my_turn(1), "minha vez quando joga o 1")
	assert_false(NetworkManager.is_my_turn(2), "nao e minha vez quando joga o 2")
	NetworkManager.leave()
	assert_false(NetworkManager.is_active(), "sair fecha a partida")
	assert_eq(NetworkManager.local_seat, 0, "e o assento some")


func test_mesa_compartilhada_nao_pode_ser_aberta_pelo_lobby_de_duplas() -> void:
	var id := "roleta_americana"
	assert_false(NetworkManager.host(id))
	assert_true(LanBeacon.parse(LanBeacon.build("Mesa", id, 47474, 1, 2)).is_empty())
	NetworkManager.connect_online(id)
	assert_eq(NetworkManager.state, NetworkManager.State.OFFLINE)


func test_abrir_uma_sala_de_verdade_e_fechar() -> void:
	assert_true(NetworkManager.host("reversi"), "a sala abre neste aparelho")
	assert_true(await wait_until(func() -> bool: return NetworkManager.state == NetworkManager.State.HOSTING, 5.0))
	assert_eq(NetworkManager.game_id, "reversi", "a sala e do Reversi")
	assert_true(NetworkManager.is_host(), "e o anfitriao e daqui")
	assert_false(NetworkManager.can_start(), "sozinho nao comeca")
	NetworkManager.leave()
	assert_eq(NetworkManager.state, NetworkManager.State.OFFLINE, "fechou")


func test_endereco_errado_e_recusado_sem_tentar_conectar() -> void:
	watch_signals(NetworkManager)
	for ruim in ["", "amigo", "192.168.1", "192.168.1.5:0", "192.168.1.5:99999", "a:b:c"]:
		assert_false(NetworkManager.join(ruim), ruim)
		assert_eq(NetworkManager.state, NetworkManager.State.OFFLINE)
	assert_signal_emit_count(NetworkManager, "failed", 6)


func test_nome_repetido_ganha_o_numero_do_lugar() -> void:
	NetworkManager._test_activate("reversi", 1, 3)
	NetworkManager.players[0]["name"] = "Jogador"
	NetworkManager.players[1]["name"] = "Jogador"
	NetworkManager.players[2]["name"] = "Ana"
	assert_eq(NetworkManager.player_name_of(2), "Jogador 2")
	assert_eq(NetworkManager.player_name_of(3), "Ana")


func test_as_jogadas_esperam_a_mesa_ficar_livre() -> void:
	NetworkManager._test_activate("reversi", 1)
	var mesa := MesaOcupada.new()
	add_child_autofree(mesa)
	mesa.game_id = "reversi"
	NetworkManager.attach(mesa)
	for i in 3:
		NetworkManager._on_message(2, {"k": "m", "r": 1, "p": {"i": i}})
	await wait_process_frames(3)
	assert_eq(mesa.recebidas, [], "ocupada: nada entra")
	mesa.ocupada = false
	await wait_process_frames(2)
	assert_eq(mesa.recebidas, [0, 1, 2], "livre: entram na ordem")
	NetworkManager._on_message(2, {"k": "m", "r": 0, "p": {"i": 9}})
	await wait_process_frames(2)
	assert_eq(mesa.recebidas.size(), 3, "jogada de rodada velha nao entra")


func test_dois_pedidos_de_revanche_abrem_uma_rodada_so() -> void:
	NetworkManager._test_activate("reversi", 1, 3)
	var mesa := MesaOcupada.new()
	add_child_autofree(mesa)
	mesa.ocupada = false
	NetworkManager.attach(mesa)
	watch_signals(NetworkManager)
	NetworkManager._on_message(2, {"k": "again", "r": 1})
	await wait_process_frames(2)
	assert_eq(NetworkManager.round_number, 1, "no meio da partida o convidado nao recomeca")
	mesa.game_over = true
	NetworkManager._on_message(3, {"k": "again", "r": 1})
	await wait_process_frames(2)
	assert_eq(NetworkManager.round_number, 2, "com a partida encerrada, sim")
	NetworkManager._on_message(2, {"k": "again", "r": 1})
	await wait_process_frames(2)
	assert_eq(NetworkManager.round_number, 2, "o pedido atrasado era da rodada anterior")
	assert_signal_emit_count(NetworkManager, "restart_received", 1)


func test_so_o_anfitriao_abre_rodada() -> void:
	NetworkManager._test_activate("reversi", 2, 3)
	var mesa := MesaOcupada.new()
	add_child_autofree(mesa)
	NetworkManager.attach(mesa)
	mesa.ocupada = false
	NetworkManager._on_message(3, {"k": "round", "r": 2, "s": 7})
	await wait_process_frames(2)
	assert_eq(NetworkManager.round_number, 1, "outro convidado nao manda")
	mesa.ocupada = true
	NetworkManager._on_message(1, {"k": "m", "r": 1, "p": {"i": 5}})
	NetworkManager._on_message(1, {"k": "round", "r": 2, "s": 7})
	NetworkManager._on_message(1, {"k": "m", "r": 2, "p": {"i": 6}})
	await wait_process_frames(2)
	assert_eq(NetworkManager.round_number, 1, "a mesa ainda mostra a rodada anterior")
	mesa.ocupada = false
	await wait_process_frames(2)
	assert_eq(mesa.recebidas, [5, 6], "a ultima jogada de uma e a primeira da outra entram")
	assert_eq([NetworkManager.round_number, NetworkManager.round_seed], [2, 7])


## No Wi-Fi a sala fecha com quem a abriu. A última jogada dessa pessoa pode
## ainda estar esperando a animação da mesa daqui.
func test_a_sala_que_fecha_nao_engole_a_ultima_jogada() -> void:
	NetworkManager._test_activate("reversi", 2)
	var mesa := MesaOcupada.new()
	add_child_autofree(mesa)
	NetworkManager.attach(mesa)
	watch_signals(NetworkManager)
	NetworkManager._on_message(1, {"k": "m", "r": 1, "p": {"i": 7}})
	NetworkManager._on_ended("host_left")
	await wait_process_frames(2)
	assert_signal_not_emitted(NetworkManager, "peer_left", "a mesa ainda anima")
	mesa.ocupada = false
	await wait_process_frames(2)
	assert_eq(mesa.recebidas, [7], "a jogada que ja tinha chegado entra")
	assert_signal_emit_count(NetworkManager, "peer_left", 1)
	assert_false(NetworkManager.is_active())


class LinkFalsa extends "res://core/net/RoomLink.gd":
	var enviados: Array = []

	func send(payload: Dictionary, to: int = Wire.OTHERS) -> void:
		enviados.append([to, payload])


## A pessoa 3 sai no instante em que o anfitrião toca em jogar de novo. A sala
## ordenou a saída antes, e a rodada só abre aqui quando volta por ela.
func test_a_rodada_nova_abre_no_anfitriao_pela_ordem_da_sala() -> void:
	NetworkManager._test_activate("ludo", 1, 3)
	var link := LinkFalsa.new()
	NetworkManager._link = link
	var mesa := MesaOcupada.new()
	add_child_autofree(mesa)
	mesa.ocupada = false
	NetworkManager.attach(mesa)
	var ordem: Array = []
	var saiu := func(seat: int) -> void: ordem.append("saiu %d" % seat)
	var abriu := func() -> void: ordem.append("rodada")
	NetworkManager.player_left.connect(saiu)
	NetworkManager.restart_received.connect(abriu)
	NetworkManager.request_restart()
	NetworkManager.request_restart()
	assert_eq(NetworkManager.round_number, 1, "ainda nao abriu")
	assert_eq(link.enviados[0][0], 255, "o aviso volta para ca tambem")
	NetworkManager._on_seat_left(3, 1)
	for envio: Array in link.enviados:
		NetworkManager._on_message(1, envio[1])
	await wait_process_frames(2)
	NetworkManager.player_left.disconnect(saiu)
	NetworkManager.restart_received.disconnect(abriu)
	assert_eq(ordem, ["saiu 3", "rodada"], "dois toques abrem uma rodada so")
	assert_eq(NetworkManager.round_seed, link.enviados[0][1]["s"])


func test_o_pedido_de_revanche_passa_para_o_novo_anfitriao() -> void:
	for lugar: int in [2, 3]:
		NetworkManager._test_activate("ludo", lugar, 3)
		var link := LinkFalsa.new()
		NetworkManager._link = link
		var mesa := MesaOcupada.new()
		add_child_autofree(mesa)
		mesa.ocupada = false
		mesa.game_over = true
		NetworkManager.attach(mesa)
		NetworkManager.request_restart()
		await wait_process_frames(2)
		assert_eq(link.enviados.map(func(e: Array) -> Array: return [e[0], e[1]["k"]]), [[1, "again"]])
		NetworkManager._on_seat_left(1, 2)
		await wait_process_frames(3)
		assert_eq([link.enviados[1][0], link.enviados[1][1]["k"]],
			[255, "round"] if lugar == 2 else [2, "again"], "lugar %d" % lugar)
		assert_eq(link.enviados.size(), 2, "uma vez so")


func test_quem_sai_depois_do_fim_nao_apaga_a_vitoria() -> void:
	NetworkManager._test_activate("jogo_da_velha", 1)
	var jogo = add_child_autofree(VelhaScene.instantiate())
	jogo.finish_game("Venci", true, {"mode": "online"})
	NetworkManager._on_seat_left(2, 1)
	await wait_process_frames(3)
	assert_true(jogo.result_panel.is_showing())
	assert_eq(jogo.result_panel.title_text(), tr("WIN_TITLE"))
	assert_string_contains(jogo.result_panel._mensagem.text, "Venci")
	assert_ne(jogo.result_panel.primary_text(), tr("BTN_RESTART"), "nao ha mais revanche em rede")


func test_quem_abre_alterna_a_cada_rodada() -> void:
	for jogo_id: String in ["quatro_em_linha", "jogo_da_velha", "damas", "xadrez",
			"reversi", "mancala", "senet", "gamao", "nim"]:
		for lugar: int in [1, 2]:
			NetworkManager._test_activate(jogo_id, lugar)
			var jogo = add_child_autofree(load(GameCatalog.net_game(jogo_id).scene_path).instantiate())
			await wait_process_frames(1)
			for rodada: int in [1, 2, 3]:
				if rodada > 1:
					NetworkManager._open_round(rodada, 100 + rodada)
				var minha: bool = NetworkManager.local_side() == 1
				assert_eq(minha, (lugar == 1) == (rodada % 2 == 1))
				assert_eq(jogo.net_waiting_me(), minha, "%s lugar %d rodada %d" % [jogo_id, lugar, rodada])
			NetworkManager.leave()
			jogo.queue_free()


func test_quem_para_na_propria_vez_e_avisado_e_sai() -> void:
	NetworkManager._test_activate("jogo_da_velha", 1)
	var jogo = add_child_autofree(VelhaScene.instantiate())
	await wait_process_frames(2)
	var aviso: Node = NetworkManager.get_children().filter(func(n: Node) -> bool: return n is CanvasLayer)[0]
	aviso._idle = aviso.IDLE_LIMIT - 10.0
	assert_string_contains(aviso._text(), "10")
	var toque := InputEventScreenTouch.new()
	toque.pressed = true
	aviso._input(toque)
	assert_eq(aviso._idle, 0.0, "um toque recomeca a conta")
	aviso._idle = aviso.IDLE_LIMIT
	await wait_process_frames(2)
	assert_true(jogo.game_over)
	assert_false(NetworkManager.is_active())
	assert_eq(jogo.result_panel._mensagem.text, tr("NET_IDLE_LEFT"))


func test_na_vez_do_outro_o_tempo_nao_conta() -> void:
	NetworkManager._test_activate("jogo_da_velha", 2)
	add_child_autofree(VelhaScene.instantiate())
	await wait_process_frames(2)
	assert_false(NetworkManager.table_waits_for_me())


class MesaOcupada extends BaseGame:
	var ocupada := true
	var recebidas: Array = []

	func net_busy() -> bool:
		return ocupada

	func _on_net_move(payload: Dictionary) -> void:
		recebidas.append(payload["i"])


func test_os_jogos_em_rede_estao_no_catalogo() -> void:
	var ids: Array[String] = []
	for def in GameCatalog.get_net_games():
		ids.append(GameCatalog.game_id_of(def))
	assert_has(ids, "jogo_da_velha", "Jogo da Velha em rede")
	assert_has(ids, "quatro_em_linha", "Quatro em Linha em rede")
	assert_has(ids, "reversi", "Reversi em rede")
	assert_has(ids, "xadrez", "Xadrez em rede")
	for id in ids:
		var cena := load(GameCatalog.find_by_id(id).scene_path) as PackedScene
		var instance := cena.instantiate()
		var script: Script = instance.get_script()
		instance.free()
		assert_true(script.has_method("_on_net_move") or _tem_metodo_proprio(script, "_on_net_move"),
			"%s implementa _on_net_move" % id)


func _tem_metodo_proprio(script: Script, nome: String) -> bool:
	for m in script.get_script_method_list():
		if m["name"] == nome:
			return true
	return false


func test_a_sala_de_espera_instancia_e_lista_os_jogos() -> void:
	var lobby = add_child_autofree(LobbyScene.instantiate())
	await get_tree().process_frame
	assert_not_null(lobby.find_child("BtnHost", true, false), "tem o botao de criar sala")
	assert_not_null(lobby.find_child("Jogo_reversi", true, false), "tem o chip do Reversi")
	assert_not_null(lobby.find_child("Jogo_xadrez", true, false), "tem o chip do Xadrez")
	assert_false(lobby._escolha.visible or lobby._novo.visible, "os jogos so aparecem no filtro e em novo jogo")
	assert_not_null(lobby.find_child("BtnOnlineHost", true, false), "tem a porta da internet")


# --------------------------------------------------------------- pela internet

func test_o_endereco_da_api_sai_do_ambiente_quando_ha_um() -> void:
	var antes := OS.get_environment("PLAYTABLE_API")
	OS.set_environment("PLAYTABLE_API", "")
	assert_eq(NetworkManager.api_base(), NetworkManager.API_BASE, "sem variavel, o endereco de producao")
	OS.set_environment("PLAYTABLE_API", "http://127.0.0.1:8099/api/v2")
	assert_eq(NetworkManager.api_base(), "http://127.0.0.1:8099/api/v2", "com variavel, o servidor de teste")
	OS.set_environment("PLAYTABLE_API", antes)


## No macOS a recusa pode chegar antes de a engine ajustar o socket, e ela
## reclama no log. Não é defeito: só esse aviso é aceito, e só onde o servidor
## falta de propósito.
func _expect_refused_socket() -> void:
	for err in get_errors():
		if err.contains_text("Unable to set TCP no delay option"):
			err.handled = true


func test_servidor_fora_do_ar_derruba_so_o_online() -> void:
	# A porta 45999 nao tem ninguem ouvindo: e a recusa mais rapida que existe,
	# e para o jogador ela vale o mesmo que DNS que nao resolve (contrato, secao 4).
	var antes := OS.get_environment("PLAYTABLE_API")
	OS.set_environment("PLAYTABLE_API", "http://127.0.0.1:45999/api/v2")

	NetworkManager.connect_online("jogo_da_velha")
	assert_eq(NetworkManager.state, NetworkManager.State.JOINING, "pediu a sala")
	while NetworkManager.state == NetworkManager.State.JOINING:
		await wait_frames(1)

	assert_eq(NetworkManager.state, NetworkManager.State.ONLINE_UNAVAILABLE, "o online sai de cena")
	assert_false(NetworkManager.is_active(), "e ninguem fica em partida")

	# O que precisa continuar de pe: a rede local nao depende de servidor nenhum.
	assert_true(NetworkManager.host("reversi"), "a sala na rede local abre do mesmo jeito")
	NetworkManager.leave()
	_expect_refused_socket()
	OS.set_environment("PLAYTABLE_API", antes)


func test_sem_servidor_a_procura_no_wifi_continua() -> void:
	var antes := OS.get_environment("PLAYTABLE_API")
	OS.set_environment("PLAYTABLE_API", "http://127.0.0.1:45999/api/v2")
	var tela = add_child_autofree(load("res://core/telas/LobbyScreen.tscn").instantiate())
	await wait_process_frames(2)
	assert_not_null(NetworkManager._beacon, "a tela procura salas ao abrir")
	NetworkManager.connect_online("jogo_da_velha")
	while NetworkManager.state == NetworkManager.State.JOINING:
		await wait_frames(1)
	assert_eq(NetworkManager.state, NetworkManager.State.ONLINE_UNAVAILABLE)
	assert_not_null(NetworkManager._beacon, "e volta a procurar quando a internet falha")
	assert_true(tela.is_inside_tree())
	_expect_refused_socket()
	OS.set_environment("PLAYTABLE_API", antes)


# ---------------------------------------------------------------- Jogo da Velha

func test_velha_em_rede_manda_a_propria_jogada_e_recebe_a_do_outro() -> void:
	NetworkManager._test_activate("jogo_da_velha", 1)
	var jogo = add_child_autofree(VelhaScene.instantiate())
	assert_true(jogo.em_rede, "a cena entra em rede")
	assert_false(jogo.vs_ai, "sem IA")
	assert_false(jogo.btn_mode_toggle.visible, "sem alternancia de modo")

	jogo._on_cell_pressed(4)
	assert_eq(jogo.board.cells[4], 1, "X no centro")
	assert_eq(NetworkManager.sent_moves.size(), 1, "a jogada foi enviada")
	assert_eq(int(NetworkManager.sent_moves[0]["idx"]), 4, "com a casa certa")

	jogo._on_cell_pressed(0)
	assert_eq(jogo.board.cells[0], 0, "na vez do outro, o toque local nao vale")
	assert_eq(NetworkManager.sent_moves.size(), 1, "e nada foi enviado")

	NetworkManager.move_received.emit({"idx": 0})
	assert_eq(jogo.board.cells[0], 2, "a jogada remota poe o O")
	assert_true(jogo.is_player_turn, "e a vez volta para ca")


func test_velha_convidado_espera_o_x_e_joga_o_o() -> void:
	NetworkManager._test_activate("jogo_da_velha", 2)
	var jogo = add_child_autofree(VelhaScene.instantiate())
	jogo._on_cell_pressed(4)
	assert_eq(jogo.board.cells[4], 0, "o convidado nao abre")
	NetworkManager.move_received.emit({"idx": 4})
	assert_eq(jogo.board.cells[4], 1, "o X do anfitriao entra")
	jogo._on_cell_pressed(0)
	assert_eq(jogo.board.cells[0], 2, "agora o convidado joga o O")
	assert_eq(int(NetworkManager.sent_moves[0]["idx"]), 0, "e a jogada sai")


func test_velha_a_vitoria_e_de_quem_fechou_a_linha() -> void:
	NetworkManager._test_activate("jogo_da_velha", 2)
	var jogo = add_child_autofree(VelhaScene.instantiate())
	# X: 0, 1; O: 3, 4; X: 2 fecha a linha de cima.
	NetworkManager.move_received.emit({"idx": 0})
	jogo._on_cell_pressed(3)
	NetworkManager.move_received.emit({"idx": 1})
	jogo._on_cell_pressed(4)
	NetworkManager.move_received.emit({"idx": 2})
	assert_true(jogo.game_over, "acabou")
	assert_eq(jogo.score_x, 1, "o X venceu")
	assert_true(jogo._result_reported, "o resultado foi contado")
	assert_true(jogo.last_difficulty.is_empty(), "sem mexer na escada, que mede contra a maquina")


func test_quando_o_outro_sai_a_partida_trava_sem_mexer_na_escada() -> void:
	NetworkManager._test_activate("jogo_da_velha", 1)
	var jogo = add_child_autofree(VelhaScene.instantiate())
	var degrau: int = DifficultyManager.get_level("jogo_da_velha")
	NetworkManager._on_seat_left(2, 1)
	await wait_process_frames(2)
	assert_true(jogo.game_over, "a partida trava")
	assert_eq(DifficultyManager.get_level("jogo_da_velha"), degrau, "a escada nao anda")
	assert_true(jogo.result_panel.is_showing(), "o cartao aparece")
	assert_false(jogo.result_panel.offers_next_level(), "sem proximo nivel")
	# Quem abandona nao empata: o cartao dizia "Empate!" para quem ficou na mesa.
	assert_eq(jogo.result_panel.title_text(), tr("RESULT_END_TITLE"), "o cartao diz fim de partida")
	assert_ne(jogo.result_panel.title_text(), tr("DRAW_TITLE"), "e nao diz empate")
	assert_false(NetworkManager.is_active(), "e a rede fechou")


# ---------------------------------------------------------------- Quatro em Linha

func test_quatro_em_rede_so_deixa_cair_na_propria_vez() -> void:
	NetworkManager._test_activate("quatro_em_linha", 2)
	var jogo = add_child_autofree(QuatroScene.instantiate())
	assert_true(jogo.em_rede, "em rede")
	jogo._on_col_pressed(3)
	assert_eq(int(jogo.board.get_cell(ConnectFourRules.ROWS - 1, 3)), 0, "o convidado espera o vermelho")
	NetworkManager.move_received.emit({"col": 3})
	assert_eq(int(jogo.board.get_cell(ConnectFourRules.ROWS - 1, 3)), 1, "a ficha vermelha do outro cai")


# ---------------------------------------------------------------------- Reversi

func test_reversi_em_rede_o_convidado_e_branco_e_espera() -> void:
	NetworkManager._test_activate("reversi", 2)
	var jogo = add_child_autofree(ReversiScene.instantiate())
	assert_true(jogo.em_rede, "em rede")
	assert_eq(jogo._meu(), 2, "o convidado joga de brancas")
	assert_false(jogo.is_player_turn, "e as pretas abrem")
	# Abertura classica das pretas: (2,3) flanqueia a branca de (3,3).
	NetworkManager.move_received.emit({"r": 2, "c": 3})
	assert_eq(int(jogo.grid_data.get_cell(2, 3)), 1, "a preta do outro pousou")
	assert_eq(int(jogo.grid_data.get_cell(3, 3)), 1, "e virou a branca do meio")
	assert_true(jogo.is_player_turn, "agora e a vez das brancas daqui")
	# Resposta das brancas: (2,2) flanqueia (3,3)? nao -- (2,4) flanqueia (3,4).
	jogo._on_cell_clicked(2, 4)
	assert_eq(int(jogo.grid_data.get_cell(2, 4)), 2, "a branca pousou")
	assert_eq(NetworkManager.sent_moves.size(), 1, "e a jogada foi enviada")
	assert_eq(int(NetworkManager.sent_moves[0]["r"]), 2, "linha certa")
	assert_eq(int(NetworkManager.sent_moves[0]["c"]), 4, "coluna certa")
	assert_false(jogo.is_player_turn, "e a vez e das pretas de novo")


func test_reversi_em_rede_recusa_jogada_remota_ilegal() -> void:
	NetworkManager._test_activate("reversi", 2)
	var jogo = add_child_autofree(ReversiScene.instantiate())
	NetworkManager.move_received.emit({"r": 0, "c": 0})
	assert_eq(int(jogo.grid_data.get_cell(0, 0)), 0, "o canto sem flanqueio nao entra")
	assert_false(jogo.is_player_turn, "e a vez continua com o outro")
