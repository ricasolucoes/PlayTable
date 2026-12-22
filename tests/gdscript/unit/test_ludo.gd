extends GutTest

## Ludo Simplificado — exercita o GDScript de producao.
##
## Especificacao herdada de tests/test_board_games.py::TestLudo.
##
## O Ludo nao tem arquivo Rules: as regras moram em LudoGame.gd. Posicao -1
## significa peao na base; 0..27 e a pista compartilhada; 28..32 e a reta
## final de cada cor.

const GameScene = preload("res://games/ludo/LudoGame.tscn")

const TRACK_LENGTH := 28
const START_OFFSETS := [0, 7, 14, 21]


func _jogo() -> Node:
	return add_child_autofree(GameScene.instantiate())


## Para o teste que precisa da cena assentada (picker projetado, HUD medida):
## a mesma espera do `_montar` de test_touch_input. `BaseGame.fit_table()`
## agenda um reenquadramento em dois `process_frame`, e liberar a cena com a
## corrotina no ar acorda-a num no que nao existe mais -- erro que o GUT conta
## como falha. Sem espera nenhuma nao ha erro; e a espera curta que expoe.
func _cena() -> Node:
	var jogo := _jogo()
	await wait_process_frames(3)
	# Sob carga dois quadros de fisica cabem num quadro de process, e a
	# corrotina do refit ainda estaria no ar: espera ela baixar a bandeira.
	await wait_until(func() -> bool:
		return not ("_refit_pending" in jogo) or not jogo._refit_pending, 2.0)
	return jogo


func test_todos_os_peoes_comecam_na_base() -> void:
	var jogo := _jogo()
	assert_eq(jogo.players_pawns.size(), 4, "4 jogadores")
	for p in range(4):
		assert_eq(jogo.players_pawns[p].size(), 4, "4 peoes por jogador")
		for idx in range(4):
			assert_eq(jogo.players_pawns[p][idx], -1, "peao %d de %d na base" % [idx, p])
	assert_eq(jogo.current_turn, 0, "o jogador comeca")
	assert_false(jogo.game_over, "partida aberta")


func test_peao_so_sai_da_base_com_seis() -> void:
	var jogo := _jogo()
	for roll in [1, 2, 3, 4, 5]:
		jogo.players_pawns[0] = [-1, -1, -1, -1]
		jogo._handle_player_roll(roll)
		assert_eq(jogo.players_pawns[0], [-1, -1, -1, -1], "com %d nenhum peao sai" % roll)

	jogo.players_pawns[0] = [-1, -1, -1, -1]
	jogo.current_turn = 0
	jogo._move_player_pawn(0, 6)
	assert_eq(jogo.players_pawns[0][0], 0, "com 6 o peao entra na casa 0")


## Quando ha mais de um peao para escolher, a casa onde cada um pararia
## acende, vira alvo do picker, e soltar o peao nela e a escolha.
func test_o_peao_que_pode_andar_mostra_o_destino_e_aceita_o_arrasto() -> void:
	var jogo := await _cena()
	jogo.players_pawns[0] = [3, 10, -1, -1]
	jogo._sync_pawns_positions(true)
	jogo._handle_player_roll(2)
	assert_eq(jogo._movable_atual, [0, 1], "os dois peoes na pista podem andar")
	assert_eq(jogo.halos.color_of(0), Tokens3D.COLOR_VALID, "a casa de destino do peao 1 acende")
	assert_eq(jogo.halos.color_of(1), Tokens3D.COLOR_VALID, "a do peao 2 tambem")
	assert_eq(jogo.halos.color_of(2), Color.TRANSPARENT, "peao na base nao tem destino")
	var casa: Vector3 = jogo._get_track_position_3d(0, 5, 0)
	assert_almost_eq(jogo.halos.position_of(0).x, casa.x, 0.01, "o anel esta na casa 5")
	assert_almost_eq(jogo.halos.position_of(0).z, casa.z, 0.01, "o anel esta na casa 5")
	assert_ne(jogo.picker.screen_of("dest_0"), Vector2.INF, "o destino e um alvo do picker")
	assert_ne(jogo.picker.screen_of(0), Vector2.INF, "e o peao tambem")

	jogo._on_peao_pego(0)
	jogo._on_peao_solto(0, "dest_0")
	assert_eq(jogo.players_pawns[0][0], 5, "soltar no destino anda as duas casas")
	assert_true(jogo._movable_atual.is_empty(), "a escolha fechou")
	assert_eq(jogo.halos.color_of(0), Color.TRANSPARENT, "e o anel apagou")


func test_soltar_o_peao_fora_do_destino_o_devolve_e_mantem_a_escolha() -> void:
	var jogo := await _cena()
	jogo.players_pawns[0] = [3, 10, -1, -1]
	jogo._sync_pawns_positions(true)
	jogo._handle_player_roll(2)
	jogo._on_peao_pego(1)
	jogo._on_peao_solto(1, null)
	assert_eq(jogo.players_pawns[0], [3, 10, -1, -1], "nada andou")
	assert_eq(jogo._movable_atual, [0, 1], "a escolha continua de pe")
	# Um peao que nao pode andar nao sobe com o dedo.
	jogo._on_peao_pego(2)
	assert_eq(jogo._drag_idx, -1, "o peao da base nao e pego")
	# Tocar o peao levantado e a escolha.
	jogo._on_peao_tocado(1)
	assert_eq(jogo.players_pawns[0][1], 12, "tocar o peao levantado o escolhe")


func test_peao_na_pista_anda_o_valor_do_dado() -> void:
	var jogo := _jogo()
	jogo.players_pawns[0] = [5, -1, -1, -1]
	jogo._move_player_pawn(0, 3)
	assert_eq(jogo.players_pawns[0][0], 8, "5 + 3")


func test_peao_nao_passa_da_casa_32() -> void:
	var jogo := _jogo()
	jogo.players_pawns[0] = [30, 30, -1, -1]
	jogo._handle_player_roll(5)
	assert_eq(jogo.players_pawns[0], [30, 30, -1, -1], "35 estouraria a reta final")

	jogo.players_pawns[0] = [30, -1, -1, -1]
	jogo._move_player_pawn(0, 2)
	assert_eq(jogo.players_pawns[0][0], 32, "32 e a casa final exata")


func test_pistas_se_cruzam_pelo_deslocamento_de_largada() -> void:
	# Espec. do teste Python: o passo 7 do jogador 0 e o passo 0 do jogador 1
	# ocupam a mesma casa absoluta.
	assert_eq((7 + START_OFFSETS[0]) % TRACK_LENGTH, (0 + START_OFFSETS[1]) % TRACK_LENGTH,
		"as duas pistas colidem na casa absoluta 7")


func test_captura_manda_o_adversario_para_a_base() -> void:
	var jogo := _jogo()
	jogo.players_pawns[0] = [7, -1, -1, -1]
	jogo.players_pawns[1] = [0, -1, -1, -1]
	jogo._check_captures(0, 0)
	assert_eq(jogo.players_pawns[1][0], -1, "peao azul volta para a base")
	assert_eq(jogo.players_pawns[0][0], 7, "o peao que capturou fica")


func test_captura_nao_atinge_peao_da_propria_cor() -> void:
	var jogo := _jogo()
	jogo.players_pawns[0] = [7, 7, -1, -1]
	jogo._check_captures(0, 0)
	assert_eq(jogo.players_pawns[0], [7, 7, -1, -1], "sem fogo amigo")


func test_captura_ignora_casas_diferentes() -> void:
	var jogo := _jogo()
	jogo.players_pawns[0] = [7, -1, -1, -1]
	jogo.players_pawns[1] = [1, -1, -1, -1]
	jogo._check_captures(0, 0)
	assert_eq(jogo.players_pawns[1][0], 1, "casa absoluta 8 nao e 7")


func test_captura_nao_alcanca_a_reta_final() -> void:
	var jogo := _jogo()
	jogo.players_pawns[0] = [30, -1, -1, -1]
	jogo.players_pawns[1] = [23, -1, -1, -1]  # absoluta (23 + 7) % 28 = 2
	jogo._check_captures(0, 0)
	assert_eq(jogo.players_pawns[1][0], 23, "quem esta na reta final nao captura")

	jogo.players_pawns[0] = [2, -1, -1, -1]
	jogo.players_pawns[2] = [30, -1, -1, -1]
	jogo._check_captures(0, 0)
	assert_eq(jogo.players_pawns[2][0], 30, "quem esta na reta final nao e capturado")


func test_captura_com_a_pista_dando_a_volta() -> void:
	var jogo := _jogo()
	# Jogador 3 largando em 21: passo 10 cai na casa absoluta (10+21)%28 = 3.
	jogo.players_pawns[3] = [10, -1, -1, -1]
	jogo.players_pawns[0] = [3, -1, -1, -1]
	jogo._check_captures(3, 0)
	assert_eq(jogo.players_pawns[0][0], -1, "a volta na pista tambem captura")


func test_vitoria_so_com_todos_os_peoes_na_casa_final() -> void:
	var jogo := _jogo()
	jogo.players_pawns[0] = [32, 32, 32, 31]
	assert_false(jogo._check_win(0), "um peao ainda esta na estrada")
	jogo.players_pawns[0] = [32, 32, 32, 32]
	assert_true(jogo._check_win(0), "todos chegaram")
	assert_true(jogo.game_over, "partida encerrada")


func test_reiniciar_devolve_todos_os_peoes_a_base() -> void:
	var jogo := _jogo()
	jogo.players_pawns[0] = [32, 32, 32, 32]
	jogo.game_over = true
	jogo._start_new_game()
	for p in range(4):
		assert_eq(jogo.players_pawns[p], [-1, -1, -1, -1], "jogador %d zerado" % p)
	assert_false(jogo.game_over, "partida reaberta")
	assert_eq(jogo.current_turn, 0, "a vez volta para o jogador")


func test_partida_completa_nao_trava() -> void:
	# Guarda contra deadlock: substitui test_e2e_ludo_simulation. Roda as
	# mesmas regras da cena sem esperar dado nem animacao.
	for _partida in range(20):
		var pawns := [[-1, -1, -1, -1], [-1, -1, -1, -1], [-1, -1, -1, -1], [-1, -1, -1, -1]]
		var vez := 0
		var rodadas := 0
		var vencedor := -1
		while vencedor == -1 and rodadas < 4000:
			rodadas += 1
			var roll := randi_range(1, 6)
			var movable: Array = []
			for idx in range(4):
				var pos: int = pawns[vez][idx]
				if pos == -1 and roll == 6:
					movable.append(idx)
				elif pos >= 0 and pos + roll <= 32:
					movable.append(idx)
			if not movable.is_empty():
				var escolhido: int = movable[randi() % movable.size()]
				if pawns[vez][escolhido] == -1:
					pawns[vez][escolhido] = 0
				else:
					pawns[vez][escolhido] += roll
				var ativo: int = pawns[vez][escolhido]
				if ativo >= 0 and ativo < TRACK_LENGTH:
					var abs_ativo: int = (ativo + START_OFFSETS[vez]) % TRACK_LENGTH
					for outro in range(4):
						if outro == vez:
							continue
						for oidx in range(4):
							var opos: int = pawns[outro][oidx]
							if opos >= 0 and opos < TRACK_LENGTH:
								if (opos + START_OFFSETS[outro]) % TRACK_LENGTH == abs_ativo:
									pawns[outro][oidx] = -1
			var todos_em_casa := true
			for idx in range(4):
				if pawns[vez][idx] < 32:
					todos_em_casa = false
					break
			if todos_em_casa:
				vencedor = vez
			elif roll != 6:
				vez = (vez + 1) % 4
		assert_ne(vencedor, -1, "alguem venceu em menos de 4000 rodadas")
		assert_eq(pawns[vencedor], [32, 32, 32, 32], "o vencedor levou os quatro peoes ao fim")


# -------------------------------------------------------------------- LudoAI
#
# A IA antiga era `movable.pick_random()` -- e valia para os TRES adversarios.
# Elas passavam ao lado de captura de graca, deixavam peao parado na base e
# adiantavam o peao errado.

const AIScript = preload("res://games/ludo/LudoAI.gd")


func _peoes(a: Array, b: Array, c: Array, d: Array) -> Array:
	return [a.duplicate(), b.duplicate(), c.duplicate(), d.duplicate()]


## Mandar peao adversario para a base vale o caminho inteiro que ele andou. A
## IA de sorteio passava ao lado disso metade das vezes.
func test_a_ia_captura_quando_a_captura_esta_na_mesa() -> void:
	# IA azul (1) larga em 7. Peao dela em 3 (casa absoluta 10) anda 4 e cai em
	# 7 (casa absoluta 14). O peao verde (2) larga em 14 e esta em 0 -- casa
	# absoluta 14. O outro peao azul, em 20, so anda.
	var pawns := _peoes([-1, -1, -1, -1], [3, 20, -1, -1], [0, -1, -1, -1], [-1, -1, -1, -1])
	assert_eq(AIScript.capturas(pawns, 1, 0, 4, START_OFFSETS), 1, "o peao 0 come")
	assert_eq(AIScript.capturas(pawns, 1, 1, 4, START_OFFSETS), 0, "o peao 1 nao")

	for _tentativa in range(8):
		assert_eq(AIScript.choose_pawn(pawns, 1, 4, START_OFFSETS, 10), 0,
			"a IA move o peao que captura")


## Peao na base nao anda e nao ameaca: tirar um da base vale mais que adiantar
## quem ja esta na pista.
func test_a_ia_tira_o_peao_da_base_com_o_seis() -> void:
	var pawns := _peoes([-1, -1, -1, -1], [-1, 12, -1, -1], [-1, -1, -1, -1], [-1, -1, -1, -1])
	var saiu := 0
	for _tentativa in range(8):
		# Os indices 0, 2 e 3 estao todos na base e valem a mesma jogada: o que
		# se afirma e que a IA tira ALGUEM de la, nao que ela prefira o indice 0.
		if AIScript.choose_pawn(pawns, 1, 6, START_OFFSETS, 10) != 1:
			saiu += 1
	assert_gt(saiu, 4, "com 6 na mao, a base esvazia antes de a pista adiantar")


## Peao na reta final nao pode mais ser capturado; peao chegado nao sai de la.
func test_a_avaliacao_paga_a_reta_final_e_a_chegada() -> void:
	var perto := _peoes([-1, -1, -1, -1], [27, -1, -1, -1], [-1, -1, -1, -1], [-1, -1, -1, -1])
	var dentro := _peoes([-1, -1, -1, -1], [29, -1, -1, -1], [-1, -1, -1, -1], [-1, -1, -1, -1])
	var chegou := _peoes([-1, -1, -1, -1], [32, -1, -1, -1], [-1, -1, -1, -1], [-1, -1, -1, -1])

	var n_perto: int = AIScript.evaluate(perto, 1, START_OFFSETS)
	var n_dentro: int = AIScript.evaluate(dentro, 1, START_OFFSETS)
	var n_chegou: int = AIScript.evaluate(chegou, 1, START_OFFSETS)
	assert_gt(n_dentro, n_perto, "entrar na reta final vale mais que a ultima casa da pista")
	assert_gt(n_chegou, n_dentro, "chegar vale mais que estar na reta final")


## O Ludo nao tem casa segura, so distancia. Entre dois peoes que andariam o
## mesmo tanto, a IA move o que escapa do adversario.
##
## Os dois lances avancam 5 casas, entao o termo de avanco se cancela e sobra
## so a ameaca -- que e exatamente o que a IA de sorteio nao enxergava.
func test_a_ia_tira_da_frente_o_peao_ameacado() -> void:
	# Azul (1) larga em 7: peao em 3 fica na casa absoluta 10, peao em 12 na 19.
	# Vermelho (0) larga em 0: peao em 8 fica na casa absoluta 8, duas atras do
	# primeiro peao azul. Andando 5, o peao 0 vai para a absoluta 15 e sai do
	# alcance; o peao 1 so adianta e deixa o companheiro exposto.
	var pawns := _peoes([8, -1, -1, -1], [3, 12, -1, -1], [-1, -1, -1, -1], [-1, -1, -1, -1])
	var fugiu := 0
	for _tentativa in range(8):
		if AIScript.choose_pawn(pawns, 1, 5, START_OFFSETS, 10) == 0:
			fugiu += 1
	assert_gt(fugiu, 4, "a IA prefere tirar da frente o peao que esta ao alcance")


## A geracao da IA e a regra da cena tem de concordar.
func test_a_geracao_da_ia_bate_com_a_regra_da_cena() -> void:
	assert_eq(AIScript.gerar(_peoes([-1, -1, -1, -1], [-1, -1, -1, -1], [-1, -1, -1, -1], [-1, -1, -1, -1]), 1, 3).size(), 0,
		"da base so se sai com 6")
	assert_eq(AIScript.gerar(_peoes([-1, -1, -1, -1], [-1, -1, -1, -1], [-1, -1, -1, -1], [-1, -1, -1, -1]), 1, 6).size(), 4,
		"com 6, os quatro peoes podem sair")
	assert_eq(AIScript.gerar(_peoes([-1, -1, -1, -1], [31, 20, -1, -1], [-1, -1, -1, -1], [-1, -1, -1, -1]), 1, 3).size(), 1,
		"o peao em 31 nao passa da casa 32")


func test_a_escada_de_perfis_e_monotonica() -> void:
	var erro_antes := 1.1
	for perfil in AIScript.PERFIS:
		assert_true(float(perfil["erro"]) <= erro_antes, "a chance de erro nunca sobe")
		erro_antes = float(perfil["erro"])
	assert_eq(float(AIScript.PERFIS[AIScript.PERFIS.size() - 1]["erro"]), 0.0,
		"o degrau do topo nao sorteia o peao")
	assert_gt(float(AIScript.PERFIS[0]["erro"]), 0.25,
		"o degrau de baixo erra com frequencia")
	assert_lt(float(AIScript.PERFIS[0]["erro"]), 0.55,
		"mas nao sorteia a maioria das jogadas: fraco e inexperiente, nao aleatorio")


# ------------------------------------------------------- escolha pelo tabuleiro

## Nao ha mais tira de botoes "Peao 1".."Peao 4" no pe da tela. O rotulo nao
## apontava para peao nenhum do tabuleiro e obrigava a olhar para baixo no meio
## da jogada; quem escolhe agora e o proprio peao.
func test_a_tira_de_botoes_de_peao_nao_existe_mais() -> void:
	var jogo := _jogo()
	assert_null(jogo.get_node_or_null("UI/PawnSelectionArea"),
		"a tira de botoes saiu da cena")


func test_dado_fica_no_trilho_inferior_sem_invadir_o_conteudo() -> void:
	var jogo := await _cena()
	var metrics: MobileHudMetrics = jogo.get_mobile_hud_metrics()
	var dado: Rect2 = jogo.btn_dice.get_global_rect()
	assert_true(metrics.bottom_rect.has_point(dado.get_center()), "dado dentro da banda inferior")
	assert_false(metrics.content_rect.intersects(dado), "dado nao cobre a area do tabuleiro")


func test_tocar_o_peao_levantado_o_move() -> void:
	var jogo := _jogo()
	await wait_process_frames(1)
	jogo.players_pawns[0] = [-1, -1, 3, 9]
	jogo.can_roll = false
	jogo._sync_pawns_positions(true)
	jogo._handle_player_roll(6)
	await wait_process_frames(1)
	assert_gt(jogo._movable_atual.size(), 1, "com o seis ha mais de uma escolha")
	var idx: int = int(jogo._movable_atual[0])
	var antes: int = jogo.players_pawns[0][idx]
	jogo._on_peao_tocado(idx)
	var esperado: int = 0 if antes == -1 else antes + 6
	assert_eq(jogo.players_pawns[0][idx], esperado, "o peao tocado andou")


## O anel na casa de destino tambem responde: ele e o alvo que diz PARA ONDE o
## peao vai, e tocar nele e a leitura mais natural do tabuleiro.
func test_tocar_o_anel_de_destino_move_o_peao_dele() -> void:
	var jogo := _jogo()
	await wait_process_frames(1)
	jogo.players_pawns[0] = [-1, -1, 3, 9]
	jogo.can_roll = false
	jogo._sync_pawns_positions(true)
	jogo._handle_player_roll(6)
	await wait_process_frames(1)
	var idx: int = int(jogo._movable_atual[jogo._movable_atual.size() - 1])
	var antes: int = jogo.players_pawns[0][idx]
	jogo._on_peao_tocado("dest_%d" % idx)
	assert_eq(jogo.players_pawns[0][idx], antes + 6, "o peao do anel andou")


## O dado da mesa e um alvo de toque enquanto e a vez de rolar -- e sai dos
## alvos assim que ele rola, para nao rolar duas vezes.
func test_o_dado_da_mesa_rola_no_toque() -> void:
	var jogo := _jogo()
	await wait_process_frames(1)
	jogo.game_over = false
	jogo.current_turn = 0
	jogo.can_roll = true
	jogo._refresh_picker_targets()
	assert_ne(jogo.picker.screen_of("dado"), Vector2.INF, "o dado esta entre os alvos")
	jogo._on_peao_tocado("dado")
	assert_false(jogo.can_roll, "tocar o dado gastou a tirada")
	assert_eq(jogo.picker.screen_of("dado"), Vector2.INF, "e ele saiu dos alvos")


# ------------------------------------------------------- dois no mesmo aparelho

func _cena_em_dupla() -> Node:
	var jogo := _jogo()
	jogo.vs_ai = false
	jogo._start_new_game()
	return jogo


func test_destino_ocupado_aguarda_escolha_e_empilha_uma_vez() -> void:
	var jogo := await _cena_em_dupla()
	jogo.players_pawns[0] = [3, 5, 30, -1]
	jogo.can_roll = false
	jogo._sync_pawns_positions(true)
	jogo._handle_player_roll(2)
	jogo._on_peao_tocado(1)
	assert_eq(jogo.current_turn, 0)
	assert_eq(jogo.players_pawns[0], [3, 5, 30, -1])
	assert_true(jogo._choices[0].visible)
	jogo._choices[0].pressed.emit()
	assert_eq(jogo.current_turn, 2)
	assert_eq(jogo.players_pawns[0], [5, 5, 30, -1])
	assert_false(jogo._choices[0].visible)
	var a: Vector3 = jogo._rest_position(0, 5, 0)
	var b: Vector3 = jogo._rest_position(0, 5, 1)
	assert_gt(a.distance_to(b), 2.0 * jogo.Pieces.FOOT_RADIUS * jogo._rest_scale(0, 5), "os dois cabem na casa sem se sobrepor")
	await wait_seconds(0.8)
	assert_almost_eq(jogo.pawns_3d[0][0].position, a, Vector3.ONE * 0.01)
	assert_almost_eq(jogo.pawns_3d[0][1].position, b, Vector3.ONE * 0.01)


func test_a_mesa_compartilhada_oferece_o_botao_de_modo() -> void:
	var jogo := _jogo()
	assert_not_null(jogo.top_bar.find_child("BtnMode", true, false), "a barra de cima ganhou o botao de modo")
	assert_true(jogo.vs_ai, "a partida abre contra a maquina")


func test_em_dupla_jogam_os_quadrantes_opostos() -> void:
	var jogo := _cena_em_dupla()
	assert_eq(jogo._assentos_humanos(), [0, 2], "vermelho e verde, que ficam frente a frente")
	assert_eq(jogo._passo_da_vez(), 2, "a vez pula os assentos que nao jogam")
	assert_true(jogo._vez_humana(), "o vermelho abre")
	assert_eq(jogo._assento(), 0, "e o toque comanda o vermelho")


func test_em_dupla_a_vez_vai_do_vermelho_ao_verde_sem_passar_pela_maquina() -> void:
	var jogo := _cena_em_dupla()
	jogo._next_turn()
	assert_eq(jogo.current_turn, 2, "a vez pulou o azul e chegou ao verde")
	assert_true(jogo._vez_humana(), "que tambem esta na mesa")
	assert_eq(jogo._assento(), 2, "e agora o toque comanda o verde")
	assert_false(jogo.btn_dice.disabled, "o dado continua ligado para quem esta com o aparelho")
	jogo._next_turn()
	assert_eq(jogo.current_turn, 0, "e volta ao vermelho")


func test_contra_a_maquina_a_vez_continua_andando_de_um_em_um() -> void:
	var jogo := _jogo()
	jogo._start_new_game()
	assert_eq(jogo._passo_da_vez(), 1, "os quatro assentos jogam")
	jogo._next_turn()
	assert_eq(jogo.current_turn, 1, "a vez foi para o azul, que e da maquina")
	assert_false(jogo._vez_humana(), "e o aparelho nao joga por ela")


func test_em_dupla_os_peoes_dos_assentos_vazios_saem_da_mesa() -> void:
	var jogo := _cena_em_dupla()
	for idx in range(jogo.PAWNS_PER_PLAYER):
		assert_true(jogo.pawns_3d[0][idx].visible, "o vermelho esta na mesa")
		assert_true(jogo.pawns_3d[2][idx].visible, "o verde tambem")
		assert_false(jogo.pawns_3d[1][idx].visible, "o azul nao joga esta partida")
		assert_false(jogo.pawns_3d[3][idx].visible, "o amarelo tampouco")


func test_em_dupla_o_fim_anuncia_o_lado_e_nao_voce() -> void:
	var jogo := _cena_em_dupla()
	for idx in range(jogo.PAWNS_PER_PLAYER):
		jogo.players_pawns[2][idx] = 32
	assert_true(jogo._check_win(2), "o verde levou os quatro peoes ao centro")
	assert_eq(jogo.status_label.text, tr("PLAYER_WINS") % 2, "e o cartao anuncia o jogador 2")
