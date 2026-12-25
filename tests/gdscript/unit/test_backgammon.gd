extends GutTest

## Testes Unitários de Regras e Lógica de Gamão (Backgammon).

const Rules := preload("res://games/gamao/BackgammonRules.gd")
const GameScene := preload("res://games/gamao/BackgammonGame.tscn")


## A mesma espera do `_montar` de test_touch_input: `BaseGame.fit_table()`
## agenda um reenquadramento que espera dois `process_frame` (e a HUD, ao
## assentar no primeiro quadro, pode agendar outro). Liberar a cena com essa
## corrotina no ar acorda-a num no que ja nao existe -- erro que o GUT conta
## como falha. Sem espera nenhuma nao ha erro; e a espera curta que expoe.
func _cena() -> Node:
	var jogo = add_child_autofree(GameScene.instantiate())
	await wait_process_frames(3)
	# Sob carga dois quadros de fisica cabem num quadro de process, e a
	# corrotina do refit ainda estaria no ar: espera ela baixar a bandeira.
	await wait_until(func() -> bool:
		return not ("_refit_pending" in jogo) or not jogo._refit_pending, 2.0)
	return jogo


## Em retrato o percurso corre na vertical: o enquadramento e mais fundo que
## largo, a casa do jogador (pontas 1 a 6) fica embaixo a esquerda, a ponta 24
## embaixo a direita, a 13 longe, e a saida dele na borda de perto.
func test_em_retrato_o_percurso_corre_na_vertical() -> void:
	var jogo = await _cena()
	var p1: Vector3 = jogo.board_root.to_global(jogo._get_point_center_3d(1))
	var p13: Vector3 = jogo.board_root.to_global(jogo._get_point_center_3d(13))
	var p24: Vector3 = jogo.board_root.to_global(jogo._get_point_center_3d(24))
	assert_lt(p1.x, 0.0, "a ponta 1 fica a esquerda")
	assert_gt(p1.z, 0.0, "e perto do jogador")
	assert_gt(p24.x, 0.0, "a ponta 24 fica a direita")
	assert_gt(p24.z, 0.0, "e tambem perto")
	assert_lt(p13.z, 0.0, "a ponta 13 fica longe")
	var saida: Vector3 = jogo.board_root.to_global(jogo._get_bear_off_pos(Rules.PLAYER_WHITE, 0))
	assert_gt(saida.z, p1.z, "a saida do jogador e a borda de perto")
	assert_gt(jogo._fit_size.y, jogo._fit_size.x, "o enquadramento e mais fundo que largo")


## A barra e a saida acendem com a mesma moldura das pontas -- e nao mais com
## uma caixa dourada propria -- nas mesmas cores de estado.
func test_barra_e_saida_acendem_com_a_moldura_do_tabuleiro() -> void:
	var jogo = await _cena()
	assert_true(jogo.bar_halo is CellHalo3D, "a barra e um CellHalo3D")
	assert_true(jogo.bear_halo is CellHalo3D, "a saida e um CellHalo3D")
	assert_eq(jogo.bar_halo.color_of(0), Color.TRANSPARENT, "barra apagada no inicio")
	assert_eq(jogo.bear_halo.color_of(0), Color.TRANSPARENT, "saida apagada no inicio")

	# Uma branca na barra e dados rolados: a barra e a origem obrigatoria.
	jogo.game_state["bar_white"] = 1
	jogo.has_rolled_dice = true
	jogo.available_moves.assign([1, 2])
	jogo._sync_all_checkers_3d()
	jogo._select_position(Rules.BAR_POS)
	assert_eq(jogo.selected_pos, Rules.BAR_POS, "a barra fica selecionada")
	assert_eq(jogo.bar_halo.color_of(0), Tokens3D.COLOR_SELECTED, "e acende como escolhida")

	# Todas as brancas em casa: a saida vira destino.
	jogo.game_state = Rules.create_initial_state()
	var board: Array = jogo.game_state["board"]
	for pt in range(1, 25):
		board[pt] = 0
	board[1] = 15
	jogo._sync_all_checkers_3d()
	jogo._select_position(1)
	assert_eq(jogo.selected_pos, 1, "a ponta 1 fica selecionada")
	assert_eq(jogo.bear_halo.color_of(0), Tokens3D.COLOR_VALID, "a saida acende como destino")
	assert_eq(jogo.bar_halo.color_of(0), Color.TRANSPARENT, "e a barra apaga")


func test_estado_inicial_tem_30_pecas() -> void:
	var state := Rules.create_initial_state()
	var board: Array = state["board"]
	assert_eq(board.size(), 25, "tabuleiro tem 25 posicoes (0 a 24)")

	# Brancas
	assert_eq(board[24], 2, "2 brancas no ponto 24")
	assert_eq(board[13], 5, "5 brancas no ponto 13")
	assert_eq(board[8], 3, "3 brancas no ponto 8")
	assert_eq(board[6], 5, "5 brancas no ponto 6")

	# Pretas
	assert_eq(board[1], -2, "2 pretas no ponto 1")
	assert_eq(board[12], -5, "5 pretas no ponto 12")
	assert_eq(board[17], -3, "3 pretas no ponto 17")
	assert_eq(board[19], -5, "5 pretas no ponto 19")

	# Contagem total
	var white_total := 0
	var black_total := 0
	for pt in range(1, 25):
		var v: int = int(board[pt])
		if v > 0:
			white_total += v
		elif v < 0:
			black_total += -v

	assert_eq(white_total, 15, "15 pecas brancas no total")
	assert_eq(black_total, 15, "15 pecas pretas no total")
	assert_eq(state["bar_white"], 0, "barra branca vazia")
	assert_eq(state["bar_black"], 0, "barra preta vazia")
	assert_eq(state["borne_white"], 0, "recolhidas brancas 0")
	assert_eq(state["borne_black"], 0, "recolhidas pretas 0")


func test_rolagem_de_dados_e_duplas() -> void:
	for _i in range(20):
		var roll := Rules.roll_dice()
		var d1: int = roll["d1"]
		var d2: int = roll["d2"]
		assert_true(d1 >= 1 and d1 <= 6, "dado 1 no intervalo 1..6")
		assert_true(d2 >= 1 and d2 <= 6, "dado 2 no intervalo 1..6")
		var moves: Array = roll["moves"]
		if d1 == d2:
			assert_true(roll["is_double"], "marcado como dupla")
			assert_eq(moves.size(), 4, "dupla gera 4 movimentos")
			assert_eq(moves[0], d1, "movimento igual ao dado")
		else:
			assert_false(roll["is_double"], "nao e dupla")
			assert_eq(moves.size(), 2, "diferentes geram 2 movimentos")


func test_valida_movimento_simples() -> void:
	var state := Rules.create_initial_state()
	# Branca move do 24 com dado 3 -> vai para o 21 (vazio)
	var check := Rules.validate_single_move(state, Rules.PLAYER_WHITE, 24, 3)
	assert_true(check["valid"], "movimento 24->21 e valido")
	assert_eq(check["to"], 21, "destino e 21")
	assert_false(check["is_hit"], "nao e captura")
	assert_false(check["is_bear_off"], "nao e bear off")

	var ok := Rules.apply_move_inplace(state, Rules.PLAYER_WHITE, 24, 3)
	assert_true(ok, "lance aplicado com sucesso")
	assert_eq(state["board"][24], 1, "sobra 1 branca no 24")
	assert_eq(state["board"][21], 1, "1 branca no 21")


func test_valida_bloqueio_inimigo() -> void:
	var state := Rules.create_initial_state()
	# Ponto 19 tem 5 pretas (bloqueado para brancas)
	# Branca no ponto 24 com dado 5 -> 24 - 5 = 19 (bloqueado)
	var check := Rules.validate_single_move(state, Rules.PLAYER_WHITE, 24, 5)
	assert_false(check["valid"], "movimento para ponto bloqueado e recusado")


func test_captura_blot_para_a_barra() -> void:
	var state := Rules.create_initial_state()
	# Coloca um blot preto solitário no ponto 20
	state["board"][20] = -1
	# Branca no ponto 24 com dado 4 -> 24 - 4 = 20 (blot preto)
	var check := Rules.validate_single_move(state, Rules.PLAYER_WHITE, 24, 4)
	assert_true(check["valid"], "ataque ao blot e valido")
	assert_true(check["is_hit"], "reconhecido como captura de blot")
	assert_eq(check["to"], 20, "destino e 20")

	Rules.apply_move_inplace(state, Rules.PLAYER_WHITE, 24, 4)
	assert_eq(state["board"][20], 1, "ponto 20 agora tem a peca branca")
	assert_eq(state["bar_black"], 1, "peca preta foi enviada para a barra")


func test_reentrada_obrigatoria_da_barra() -> void:
	var state := Rules.create_initial_state()
	state["bar_white"] = 1 # Branca tem peca na barra

	# Tentativa de mover peca do tabuleiro (ex: ponto 24) deve falhar
	var check_board := Rules.validate_single_move(state, Rules.PLAYER_WHITE, 24, 3)
	assert_false(check_board["valid"], "proibido mover do tabuleiro enquanto houver peca na barra")

	# Mover da barra com dado 3 -> 25 - 3 = 22 (aberto)
	var check_bar := Rules.validate_single_move(state, Rules.PLAYER_WHITE, Rules.BAR_POS, 3)
	assert_true(check_bar["valid"], "reentrada da barra e valida")
	assert_eq(check_bar["to"], 22, "destino no ponto 22")

	Rules.apply_move_inplace(state, Rules.PLAYER_WHITE, Rules.BAR_POS, 3)
	assert_eq(state["bar_white"], 0, "barra branca zerada")
	assert_eq(state["board"][22], 1, "peca branca entrou no ponto 22")


func test_bear_off_recolhimento_exato() -> void:
	var state := {
		"board": [0, 2, 3, 2, 3, 2, 3, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
		"bar_white": 0,
		"bar_black": 0,
		"borne_white": 0,
		"borne_black": 0
	}
	# Todas as 15 brancas estao em 1..6 (2+3+2+3+2+3 = 15)
	assert_true(Rules.can_bear_off(state, Rules.PLAYER_WHITE), "apto a recolher pecas")

	# Recolhe do ponto 6 com dado 6
	var check := Rules.validate_single_move(state, Rules.PLAYER_WHITE, 6, 6)
	assert_true(check["valid"], "recolhimento exato valido")
	assert_true(check["is_bear_off"], "marcado como bear off")
	assert_eq(check["to"], Rules.BEAR_OFF_POS, "destino e bear off tray")

	Rules.apply_move_inplace(state, Rules.PLAYER_WHITE, 6, 6)
	assert_eq(state["board"][6], 2, "sobraram 2 no ponto 6")
	assert_eq(state["borne_white"], 1, "1 peca recolhida")


func test_bear_off_recusa_com_peca_fora_do_home() -> void:
	var state := {
		"board": [0, 2, 3, 2, 3, 2, 2, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
		"bar_white": 0,
		"bar_black": 0,
		"borne_white": 0,
		"borne_black": 0
	}
	# Ha 1 peca no ponto 7 (fora do home 1..6)
	assert_false(Rules.can_bear_off(state, Rules.PLAYER_WHITE), "nao pode recolher com peca fora")
	var check := Rules.validate_single_move(state, Rules.PLAYER_WHITE, 6, 6)
	assert_false(check["valid"], "movimento de bear-off e recusado")


func test_bear_off_dado_maior_recolhe_do_ponto_mais_distante() -> void:
	var state := {
		"board": [0, 5, 5, 0, 0, 5, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
		"bar_white": 0,
		"bar_black": 0,
		"borne_white": 0,
		"borne_black": 0
	}
	# Ponto 6 esta vazio; o ponto mais alto ocupado e o 5
	# Com dado 6, deve poder recolher do ponto 5
	var check := Rules.validate_single_move(state, Rules.PLAYER_WHITE, 5, 6)
	assert_true(check["valid"], "dado 6 recolhe do ponto 5 porque o 6 esta vazio")

	# Mas nao pode recolher do ponto 2 com dado 6, pois o ponto 5 ainda tem pecas!
	var check_invalid := Rules.validate_single_move(state, Rules.PLAYER_WHITE, 2, 6)
	assert_false(check_invalid["valid"], "nao pode recolher do ponto 2 com dado 6 enquanto houver pecas no 5")


func test_pip_count_inicial() -> void:
	var state := Rules.create_initial_state()
	var white_pip := Rules.calculate_pip_count(state, Rules.PLAYER_WHITE)
	var black_pip := Rules.calculate_pip_count(state, Rules.PLAYER_BLACK)
	# 2*24 + 5*13 + 3*8 + 5*6 = 48 + 65 + 24 + 30 = 167
	assert_eq(white_pip, 167, "pip count inicial das brancas e 167")
	assert_eq(black_pip, 167, "pip count inicial das pretas e 167")


func test_vitoria_normal_gammon_e_backgammon() -> void:
	var state := Rules.create_initial_state()
	state["borne_white"] = 15
	state["borne_black"] = 1 # Pretas ja recolheram 1
	assert_true(Rules.is_game_over(state), "jogo finalizado")
	assert_eq(Rules.get_winner(state), Rules.PLAYER_WHITE, "brancas venceram")
	assert_eq(Rules.get_win_type(state, Rules.PLAYER_WHITE), "single", "vitoria simples")

	# Gammon: pretas com 0 recolhidas e sem pecas no home das brancas
	state["borne_black"] = 0
	# Limpa pontos 1..6 de pecas pretas
	for pt in range(1, 7):
		if state["board"][pt] < 0:
			state["board"][pt] = 0
	assert_eq(Rules.get_win_type(state, Rules.PLAYER_WHITE), "gammon", "vitoria por Gammon (2x)")

	# Backgammon: pretas na barra ou no home das brancas com 0 recolhidas
	state["bar_black"] = 1
	assert_eq(Rules.get_win_type(state, Rules.PLAYER_WHITE), "backgammon", "vitoria por Backgammon (3x)")


func test_ia_gera_jogadas_validas() -> void:
	var state := Rules.create_initial_state()
	var turn := Rules.get_best_ai_turn(state, Rules.PLAYER_BLACK, [3, 5], "hard")
	assert_false(turn.is_empty(), "IA encontrou sequencia de jogadas")
	for mv in turn:
		assert_true(mv.has("from"), "jogada tem from")
		assert_true(mv.has("die"), "jogada tem die")
		assert_true(mv.has("to"), "jogada tem to")


func test_partida_completa_ia_vs_ia_termina() -> void:
	# Simula 3 partidas completas entre IAs para garantir ausencia de deadlocks
	for _partida in range(3):
		var state := Rules.create_initial_state()
		var current_player: int = Rules.PLAYER_WHITE
		var turns: int = 0

		while not Rules.is_game_over(state) and turns < 600:
			turns += 1
			var roll := Rules.roll_dice()
			var moves_left: Array = roll["moves"]
			var ai_turn := Rules.get_best_ai_turn(state, current_player, moves_left, "hard")
			for mv in ai_turn:
				Rules.apply_move_inplace(state, current_player, mv["from"], mv["die"])
			current_player = 3 - current_player

		assert_true(Rules.is_game_over(state), "partida terminou em menos de 600 turnos")
		assert_ne(Rules.get_winner(state), Rules.PLAYER_NONE, "houve vencedor definido")


# ------------------------------------------------- escada de dificuldade
#
# O Gamao andava por tres botoes -- Facil, Medio, Mestre -- num campo proprio
# que nascia sempre em "Mestre" e sumia ao fechar a cena, enquanto a escada do
# DifficultyManager andava em paralelo mexendo so no XP. Agora e uma escada so.

func test_a_escada_de_perfis_e_monotonica() -> void:
	var erro_antes := 1.1
	var janela_antes := 99
	for perfil in Rules.PERFIS:
		assert_true(float(perfil["erro"]) <= erro_antes, "a chance de erro nunca sobe")
		assert_true(int(perfil["janela"]) <= janela_antes,
			"o sorteio entre as melhores nunca alarga ao subir o degrau")
		erro_antes = float(perfil["erro"])
		janela_antes = int(perfil["janela"])
	assert_eq(float(Rules.PERFIS[Rules.PERFIS.size() - 1]["erro"]), 0.0,
		"o degrau do topo nao sorteia a sequencia")
	assert_eq(int(Rules.PERFIS[Rules.PERFIS.size() - 1]["janela"]), 1,
		"o degrau do topo joga sempre a melhor sequencia")
	assert_eq(Rules.PERFIS.size(), DifficultyManager.MAX_LEVEL,
		"um perfil por degrau da escada")


func test_o_degrau_do_topo_joga_a_sequencia_de_maior_nota() -> void:
	var estado: Dictionary = Rules.create_initial_state()
	var dados: Array = [3, 1]
	var sequencias: Array = Rules.find_all_turn_sequences(estado, Rules.PLAYER_BLACK, dados)
	assert_false(sequencias.is_empty(), "ha jogada na abertura")

	var melhor := -999999.0
	for seq in sequencias:
		if seq.size() != 2:
			continue
		var sim: Dictionary = Rules.clone_state(estado)
		for mv in seq:
			Rules.apply_move_inplace(sim, Rules.PLAYER_BLACK, mv["from"], mv["die"])
		melhor = maxf(melhor, Rules.evaluate_board(sim, Rules.PLAYER_BLACK))

	for _tentativa in range(5):
		var escolhida: Array = Rules.get_ai_turn(estado, Rules.PLAYER_BLACK, dados, 10)
		var sim: Dictionary = Rules.clone_state(estado)
		for mv in escolhida:
			Rules.apply_move_inplace(sim, Rules.PLAYER_BLACK, mv["from"], mv["die"])
		assert_almost_eq(Rules.evaluate_board(sim, Rules.PLAYER_BLACK), melhor, 0.001,
			"o degrau 10 joga a sequencia de maior nota")


func test_todo_degrau_devolve_sequencia_legal() -> void:
	var estado: Dictionary = Rules.create_initial_state()
	var dados: Array = [5, 2]
	for nivel in range(1, DifficultyManager.MAX_LEVEL + 1):
		var seq: Array = Rules.get_ai_turn(estado, Rules.PLAYER_BLACK, dados, nivel)
		assert_false(seq.is_empty(), "degrau %d devolve jogada" % nivel)
		var sim: Dictionary = Rules.clone_state(estado)
		for mv in seq:
			var legais: Array = Rules.get_all_legal_single_moves(sim, Rules.PLAYER_BLACK, [mv["die"]])
			var achou := false
			for l in legais:
				if int(l["from"]) == int(mv["from"]) and int(l["die"]) == int(mv["die"]):
					achou = true
					break
			assert_true(achou, "degrau %d so joga movimento legal" % nivel)
			Rules.apply_move_inplace(sim, Rules.PLAYER_BLACK, mv["from"], mv["die"])


func test_saida_preserva_destinos_do_motor_sem_duplicar_o_alvo() -> void:
	var state := Rules.create_initial_state()
	state.board.fill(0)
	state.board[3] = 1
	state.borne_white = 14
	var moves := Rules.get_valid_moves_for_position(state, Rules.PLAYER_WHITE, 3, [3, 2])
	assert_eq(moves.size(), 2)
	moves = Rules.get_valid_moves_for_position(state, Rules.PLAYER_WHITE, 3, [3, 5])
	assert_eq(moves.size(), 1)
	assert_true(moves.front().is_bear_off)


func test_desfazer_tres_lances_preserva_dados_e_pontos() -> void:
	var jogo = await _cena()
	jogo.has_rolled_dice = true
	jogo.available_moves.assign([1, 1, 1, 1])
	jogo.turn_history.assign([Rules.clone_state(jogo.game_state)])
	for pt in [6, 5, 4]:
		jogo._on_position_touched(pt)
		jogo._on_position_touched(pt - 1)
	for pip in [165, 166, 167]:
		jogo._on_btn_undo_pressed()
		assert_eq(Rules.calculate_pip_count(jogo.game_state, Rules.PLAYER_WHITE), pip)
		assert_eq(jogo.available_moves.size(), pip - 163)


func _so_com(brancas: Dictionary, pretas: Dictionary) -> Dictionary:
	var state := BackgammonRules.create_initial_state()
	state["board"].fill(0)
	for pt: int in brancas:
		state["board"][pt] = brancas[pt]
	for pt: int in pretas:
		state["board"][pt] = -int(pretas[pt])
	return state


func _lances(state: Dictionary, dados: Array) -> Array:
	return BackgammonRules.get_turn_moves(state, 1, dados).map(
		func(m: Dictionary) -> Array: return [m["from"], m["die"]])


func test_quem_pode_usar_os_dois_dados_e_obrigado() -> void:
	# O 6 da peça da 20 está fechado. Gastar o 5 na da 10 deixaria o 6 sem uso.
	var state := _so_com({20: 1, 10: 1}, {14: 2, 9: 2})
	assert_eq(BackgammonRules.get_all_legal_single_moves(state, 1, [6, 5]).size(), 3)
	assert_eq(_lances(state, [6, 5]), [[10, 6], [20, 5]])


func test_se_so_um_dado_cabe_tem_de_ser_o_maior() -> void:
	# Da 24 cabem o 6 e o 5, e a seguinte está fechada para os dois.
	var state := _so_com({24: 1}, {13: 2})
	assert_eq(_lances(state, [6, 5]), [[24, 6]])


func test_dupla_nao_demora_para_conferir() -> void:
	var inicio := Time.get_ticks_msec()
	assert_false(_lances(BackgammonRules.create_initial_state(), [1, 1, 1, 1]).is_empty())
	assert_lt(Time.get_ticks_msec() - inicio, 100)
