extends GutTest

## Reversi — exercita o GDScript de producao.
##
## Especificacao herdada de tests/test_board_games.py::TestReversi e da
## simulacao E2E de test_integration_simulations.py.

const RulesScript = preload("res://games/reversi/ReversiRules.gd")

const VAZIO := 0
const PRETO := 1
const BRANCO := 2


func _vazio() -> Grid2D:
	return Grid2D.new(8, 8, VAZIO)


func test_tabuleiro_inicial_tem_as_quatro_pecas_cruzadas() -> void:
	var g: Grid2D = RulesScript.create_initial_board()
	assert_eq(g.get_cell(3, 3), BRANCO, "(3,3) branca")
	assert_eq(g.get_cell(3, 4), PRETO, "(3,4) preta")
	assert_eq(g.get_cell(4, 3), PRETO, "(4,3) preta")
	assert_eq(g.get_cell(4, 4), BRANCO, "(4,4) branca")
	assert_eq(RulesScript.count_scores(g), {"black": 2, "white": 2}, "2 a 2")


func test_flanqueio_valido_vira_a_peca_do_meio() -> void:
	var g: Grid2D = RulesScript.create_initial_board()
	assert_eq(RulesScript.get_flipped_pieces(g, Vector2i(2, 3), PRETO), [Vector2i(3, 3)] as Array[Vector2i],
		"preta em (2,3) flanqueia a branca em (3,3)")


func test_jogada_sem_flanqueio_e_invalida() -> void:
	var g: Grid2D = RulesScript.create_initial_board()
	assert_eq(RulesScript.get_flipped_pieces(g, Vector2i(0, 0), PRETO), [] as Array[Vector2i],
		"(0,0) nao flanqueia nada")


func test_abertura_tem_exatamente_quatro_jogadas_para_cada_lado() -> void:
	var g: Grid2D = RulesScript.create_initial_board()
	var pretas: Array[Vector2i] = RulesScript.get_valid_moves(g, PRETO)
	var brancas: Array[Vector2i] = RulesScript.get_valid_moves(g, BRANCO)
	assert_eq(pretas.size(), 4, "4 aberturas para as pretas")
	assert_eq(brancas.size(), 4, "4 aberturas para as brancas")
	for p in [Vector2i(2, 3), Vector2i(3, 2), Vector2i(4, 5), Vector2i(5, 4)]:
		assert_true(p in pretas, "%s e abertura das pretas" % str(p))


func test_casa_ocupada_nunca_e_jogada_valida() -> void:
	var g: Grid2D = RulesScript.create_initial_board()
	for pos in [Vector2i(3, 3), Vector2i(3, 4), Vector2i(4, 3), Vector2i(4, 4)]:
		assert_eq(RulesScript.get_flipped_pieces(g, pos, PRETO), [] as Array[Vector2i],
			"%s ja esta ocupada" % str(pos))


func test_flanqueio_atravessa_varias_pecas() -> void:
	var g := _vazio()
	g.set_cell(0, 0, PRETO)
	for c in range(1, 6):
		g.set_cell(0, c, BRANCO)
	var flips: Array[Vector2i] = RulesScript.get_flipped_pieces(g, Vector2i(0, 6), PRETO)
	assert_eq(flips.size(), 5, "5 brancas viradas de uma vez")


func test_linha_de_pecas_sem_fechamento_nao_vira() -> void:
	# Seis brancas seguidas ate a borda: sem uma preta ancorando do outro
	# lado, jogar em (0,7) nao vira nada.
	var g := _vazio()
	for c in range(1, 7):
		g.set_cell(0, c, BRANCO)
	assert_eq(RulesScript.get_flipped_pieces(g, Vector2i(0, 7), PRETO), [] as Array[Vector2i],
		"sem peca propria ancorando, nao ha flanqueio")


func test_flanqueio_em_oito_direcoes() -> void:
	var g := _vazio()
	# Preta no centro cercada de brancas, com pretas logo atras em todas as
	# oito direcoes: jogar no centro vira as oito.
	var centro := Vector2i(4, 4)
	for d in BoardCoord.ALL_8_DIRECTIONS:
		g.set_cell(centro.x + d.x, centro.y + d.y, BRANCO)
		g.set_cell(centro.x + d.x * 2, centro.y + d.y * 2, PRETO)
	var flips: Array[Vector2i] = RulesScript.get_flipped_pieces(g, centro, PRETO)
	assert_eq(flips.size(), 8, "uma peca virada por direcao")


func test_apply_move_grava_a_jogada_e_as_viradas() -> void:
	var g: Grid2D = RulesScript.create_initial_board()
	var pos := Vector2i(2, 3)
	var flips: Array[Vector2i] = RulesScript.get_flipped_pieces(g, pos, PRETO)
	RulesScript.apply_move(g, pos, PRETO, flips)
	assert_eq(g.get_cell(2, 3), PRETO, "jogada gravada")
	assert_eq(g.get_cell(3, 3), PRETO, "branca virada")
	assert_eq(RulesScript.count_scores(g), {"black": 4, "white": 1}, "4 a 1 apos a abertura")


func test_placar_e_vencedor() -> void:
	var g := _vazio()
	for c in range(5):
		g.set_cell(0, c, PRETO)
	for c in range(3):
		g.set_cell(1, c, BRANCO)
	assert_eq(RulesScript.get_winner(g), {"winner": PRETO, "black": 5, "white": 3}, "pretas vencem")

	var empatado := _vazio()
	empatado.set_cell(0, 0, PRETO)
	empatado.set_cell(0, 1, BRANCO)
	assert_eq(RulesScript.get_winner(empatado)["winner"], 0, "empate")

	var brancas := _vazio()
	brancas.set_cell(0, 0, PRETO)
	brancas.set_cell(0, 1, BRANCO)
	brancas.set_cell(0, 2, BRANCO)
	assert_eq(RulesScript.get_winner(brancas)["winner"], BRANCO, "brancas vencem")


func test_ia_escolhe_uma_jogada_valida() -> void:
	var g: Grid2D = RulesScript.create_initial_board()
	var escolha: Vector2i = RulesScript.get_best_ai_move(g, BRANCO)
	assert_true(escolha in RulesScript.get_valid_moves(g, BRANCO), "IA joga dentro das regras")


func test_ia_prefere_o_canto() -> void:
	# Pretas em (0,1)..(0,3) com branca em (0,4): (0,0) fecha o canto, que
	# vale 100 na tabela posicional.
	var g := _vazio()
	for c in range(1, 4):
		g.set_cell(0, c, PRETO)
	g.set_cell(0, 4, BRANCO)
	g.set_cell(7, 7, BRANCO)
	var escolha: Vector2i = RulesScript.get_best_ai_move(g, BRANCO)
	assert_eq(escolha, Vector2i(0, 0), "IA pega o canto")


func test_ia_devolve_menos_um_sem_jogada() -> void:
	var g := _vazio()
	g.set_cell(0, 0, BRANCO)
	assert_eq(RulesScript.get_best_ai_move(g, BRANCO), Vector2i(-1, -1), "nada a jogar")


func test_partida_completa_termina_com_o_tabuleiro_resolvido() -> void:
	# Guarda contra deadlock: substitui test_e2e_reversi_simulation. Usa a
	# primeira jogada valida em vez do minimax para nao gastar minutos.
	var g: Grid2D = RulesScript.create_initial_board()
	var vez := PRETO
	var passes := 0
	var jogadas := 0
	while passes < 2 and jogadas < 64:
		var moves: Dictionary = RulesScript.find_all_valid_moves(g, vez)
		if moves.is_empty():
			passes += 1
		else:
			passes = 0
			var pos: Vector2i = moves.keys()[0]
			RulesScript.apply_move(g, pos, vez, moves[pos])
			jogadas += 1
		vez = BRANCO if vez == PRETO else PRETO
	var placar: Dictionary = RulesScript.count_scores(g)
	assert_eq(passes, 2, "a partida acabou por falta de jogadas dos dois lados")
	assert_true(jogadas > 0, "houve jogadas")
	assert_eq(placar["black"] + placar["white"], 4 + jogadas, "cada jogada poe uma peca nova")
	assert_true(placar["black"] + placar["white"] <= 64, "no maximo 64 pecas")


# --------------------------------------------------------------- ReversiGame

const GameScene = preload("res://games/reversi/ReversiGame.tscn")


func _cena_com_placar(pretas: int, brancas: int) -> Node:
	var jogo = add_child_autofree(GameScene.instantiate())
	var g := _vazio()
	var posta := 0
	for i in range(pretas):
		g.set_cell(posta / 8, posta % 8, PRETO)
		posta += 1
	for i in range(brancas):
		g.set_cell(posta / 8, posta % 8, BRANCO)
		posta += 1
	jogo.grid_data = g
	return jogo


func test_fim_de_partida_anuncia_quem_venceu() -> void:
	# get_winner devolve um dicionario; comparar o dicionario com 1 ou 2 dava
	# sempre falso e o placar terminava em "Empate!" mesmo com vencedor.
	var vitoria := _cena_com_placar(10, 3)
	vitoria._end_game()
	assert_true(vitoria.game_over, "partida encerrada")
	var placar := "\n%s %%d × %%d %s" % [tr("REVERSI_BLACK"), tr("REVERSI_WHITE")]
	assert_eq(vitoria.status_label.text, tr("RESULT_YOU_WIN") + placar % [10, 3], "vitoria e placar")

	var derrota := _cena_com_placar(3, 10)
	derrota._end_game()
	assert_eq(derrota.status_label.text, tr("RESULT_AI_WINS") + placar % [3, 10], "vitoria da IA e placar")

	var empate := _cena_com_placar(4, 4)
	empate._end_game()
	assert_eq(empate.status_label.text, tr("DRAW_TITLE") + placar % [4, 4], "empate e placar")


func test_flip_de_reversi_troca_material_preto_por_branco() -> void:
	var jogo = add_child_autofree(GameScene.instantiate())
	await wait_process_frames(3)
	jogo._sync_pieces_3d()
	var preta: Token3D = jogo.pieces_3d[Vector2i(3, 4)] as Token3D
	var branca: Token3D = jogo.pieces_3d[Vector2i(3, 3)] as Token3D
	var material_preto: StandardMaterial3D = preta.get_visual_material() as StandardMaterial3D
	var material_branco: StandardMaterial3D = branca.get_visual_material() as StandardMaterial3D
	assert_lt(material_preto.albedo_color.get_luminance(), 0.25)
	assert_gt(material_branco.albedo_color.get_luminance(), 0.65)
	preta.flip_180_visual(MaterialFactory3D.reversi_piece(2, "reversi/disco_branco"), 0.0)
	var material_depois: StandardMaterial3D = preta.get_visual_material() as StandardMaterial3D
	assert_gt(material_depois.albedo_color.get_luminance(), 0.65,
		"o disco virado assume o material branco")


# ---------------------------------------------------------------- ReversiAI
#
# Os dois defeitos que a busca antiga tinha, cada um com o seu teste. Eles se
# somavam e cegavam a IA justamente no fim da partida, que e onde o Reversi se
# decide -- e nenhum teste os pegava porque nada exercitava o minimax.

const AIScript = preload("res://games/reversi/ReversiAI.gd")


func _plano(g: Grid2D) -> PackedByteArray:
	return AIScript.achatar(g)


## O no terminal era lido para duas variaveis declaradas `bool`: 60 e 4 viravam
## `true` e `true`, e a comparacao dava empate. A busca nao distinguia vencer
## de 60 a 4 de perder de 4 a 60 -- as duas valiam zero.
func test_o_fim_de_partida_distingue_vitoria_de_derrota() -> void:
	var vencendo := _vazio()
	for i in range(64):
		vencendo.cells[i] = BRANCO
	for idx in [0, 1, 8, 9]:
		vencendo.cells[idx] = PRETO

	var nota_ganhando: int = AIScript.evaluate(_plano(vencendo), BRANCO)
	var nota_perdendo: int = AIScript.evaluate(_plano(vencendo), PRETO)

	assert_gt(nota_ganhando, AIScript.VITORIA - 1, "60 a 4 a favor e vitoria, nao empate")
	assert_lt(nota_perdendo, -AIScript.VITORIA + 1, "4 a 60 contra e derrota, nao empate")
	assert_ne(nota_ganhando, nota_perdendo, "os dois lados nao podem valer o mesmo")


## Vencer por muito vale mais que vencer por pouco: sem isso a IA larga a
## partida ganha no lance em que ela ja esta ganha por uma peca.
func test_vencer_por_muito_vale_mais_que_vencer_por_pouco() -> void:
	var folgado := _vazio()
	var apertado := _vazio()
	for i in range(64):
		folgado.cells[i] = BRANCO
		apertado.cells[i] = BRANCO
	for idx in range(4):
		folgado.cells[idx] = PRETO
	for idx in range(31):
		apertado.cells[idx] = PRETO

	assert_gt(AIScript.evaluate(_plano(folgado), BRANCO),
		AIScript.evaluate(_plano(apertado), BRANCO), "60 a 4 vale mais que 33 a 31")


## Passar a vez e rotina no Reversi. A busca antiga, no no do adversario,
## consultava quem estava sem jogada de novo no lugar do outro lado -- entao
## um lado travado virava fim de jogo com o tabuleiro cheio de jogadas.
func test_um_lado_sem_jogada_nao_e_fim_de_partida() -> void:
	var g := _vazio()
	g.set_cell(0, 1, PRETO)
	for c in range(2, 8):
		g.set_cell(0, c, BRANCO)
	var cells := _plano(g)

	assert_true(AIScript.gerar(cells, PRETO).is_empty(), "as pretas nao tem jogada")
	assert_false(AIScript.gerar(cells, BRANCO).is_empty(), "as brancas tem")

	var nota: int = AIScript.evaluate(cells, PRETO)
	assert_lt(absi(nota), AIScript.VITORIA,
		"sem jogada de um lado so, a partida continua -- a nota nao e terminal")


## A geracao da busca e a das regras tem de concordar casa a casa: se elas
## divergem, a IA busca sobre um jogo diferente do que a cena joga.
func test_as_duas_geracoes_de_jogada_concordam() -> void:
	var g: Grid2D = RulesScript.create_initial_board()
	var vez := PRETO
	for _lance in range(24):
		var cells := _plano(g)
		var da_busca: PackedInt32Array = AIScript.gerar(cells, vez)
		var das_regras: Array[Vector2i] = RulesScript.get_valid_moves(g, vez)

		assert_eq(da_busca.size(), das_regras.size(), "mesma quantidade de jogadas")
		for idx in da_busca:
			var pos := Vector2i(idx / 8, idx % 8)
			assert_true(pos in das_regras, "a busca so gera jogada que as regras aceitam")
			var viradas: PackedInt32Array = AIScript.viradas_de(cells, idx, vez)
			var pelas_regras: Array[Vector2i] = RulesScript.get_flipped_pieces(g, pos, vez)
			assert_eq(viradas.size(), pelas_regras.size(),
				"mesma quantidade de pecas viradas em %s" % pos)

		if da_busca.is_empty():
			vez = 3 - vez
			continue
		var escolha := Vector2i(da_busca[0] / 8, da_busca[0] % 8)
		RulesScript.apply_move(g, escolha, vez, RulesScript.get_flipped_pieces(g, escolha, vez))
		vez = 3 - vez


## A escada tem de subir por construcao: degrau que pensa mais nunca pode
## pensar menos que o de baixo, nem errar mais.
func test_a_escada_de_perfis_e_monotonica() -> void:
	var nos_antes := 0
	var erro_antes := 1.1
	for perfil in AIScript.PERFIS:
		assert_gt(int(perfil["nos"]), nos_antes, "o orcamento cresce a cada degrau")
		assert_true(float(perfil["erro"]) <= erro_antes, "a chance de erro nunca sobe")
		nos_antes = int(perfil["nos"])
		erro_antes = float(perfil["erro"])
	assert_eq(float(AIScript.PERFIS[AIScript.PERFIS.size() - 1]["erro"]), 0.0,
		"o degrau do topo nao erra de proposito")


func test_a_ia_pega_o_canto_livre_no_degrau_do_topo() -> void:
	var g := _vazio()
	for c in range(1, 4):
		g.set_cell(0, c, PRETO)
	g.set_cell(0, 4, BRANCO)
	g.set_cell(7, 7, BRANCO)
	assert_eq(AIScript.choose_move(g, BRANCO, 10), Vector2i(0, 0), "canto antes de tudo")


# ------------------------------------------------------- dois no mesmo aparelho

func _cena_em_dupla() -> Node:
	var jogo = add_child_autofree(GameScene.instantiate())
	jogo.vs_ai = false
	jogo._start_new_game()
	return jogo


func test_a_mesa_compartilhada_oferece_o_botao_de_modo() -> void:
	var jogo = add_child_autofree(GameScene.instantiate())
	var botao: Button = jogo.top_bar.find_child("BtnMode", true, false)
	assert_not_null(botao, "a barra de cima ganhou o botao de modo")
	assert_true(botao.visible, "e ele aparece fora da rede")
	assert_true(jogo.vs_ai, "a partida abre contra a maquina")


func test_em_dupla_a_vez_passa_para_o_outro_lado_sem_a_ia_jogar() -> void:
	var jogo = _cena_em_dupla()
	assert_eq(jogo._meu(), PRETO, "as pretas abrem")

	# (2,3) flanqueia a branca de (3,3): jogada legal de abertura.
	jogo._on_cell_clicked(2, 3)
	assert_eq(jogo.grid_data.get_cell(2, 3), PRETO, "a preta pousou")
	assert_eq(jogo.grid_data.get_cell(3, 3), PRETO, "e virou a branca do meio")
	assert_eq(jogo._meu(), BRANCO, "a vez passou para as brancas, na mesma mesa")
	assert_true(jogo.is_player_turn, "e o toque continua valendo: quem joga agora tambem esta aqui")

	# Contra a maquina, a esta altura a IA ja teria posto uma branca. Aqui nao:
	# o tabuleiro tem exatamente as quatro da abertura mais a que a pessoa pos.
	var contagem: Dictionary = RulesScript.count_scores(jogo.grid_data)
	assert_eq(int(contagem["black"]) + int(contagem["white"]), 5, "so a jogada da pessoa entrou")


func test_em_dupla_o_placar_fala_de_jogadores_e_nao_de_ia() -> void:
	var jogo = _cena_em_dupla()
	assert_eq(jogo.level_label.text, tr("MODE_LABEL") % tr("MODE_TWO_PLAYERS"),
		"a linha do degrau vira a linha do modo")


func test_em_dupla_o_fim_anuncia_o_lado_e_nao_voce() -> void:
	var jogo = _cena_em_dupla()
	var g := _vazio()
	for c in range(5):
		g.set_cell(0, c, PRETO)
	g.set_cell(1, 0, BRANCO)
	jogo.grid_data = g
	jogo._end_game()
	assert_true(jogo.game_over, "a partida fechou")
	var placar := "\n%s 5 × 1 %s" % [tr("REVERSI_BLACK"), tr("REVERSI_WHITE")]
	assert_eq(jogo.status_label.text, tr("PLAYER_WINS") % PRETO + placar, "o cartao anuncia o jogador 1 e o placar")


# ------------------------------------------------------------ mesa e animacao

const DiscScene = preload("res://games/reversi/ReversiDisc.tscn")


## Cada face esta de um lado do disco: preta em +Y, branca em -Y.
func _para_cima(disco: Node) -> int:
	return PRETO if disco.mesh_instance.basis.y.y > 0.0 else BRANCO


func test_virar_o_disco_mostra_a_face_de_baixo() -> void:
	var disco = add_child_autofree(DiscScene.instantiate())
	assert_eq(_para_cima(disco), PRETO, "comeca com a preta para cima")
	disco.turn_to(BRANCO, Vector3.RIGHT)
	assert_true(await wait_until(func(): return _para_cima(disco) == BRANCO, 5.0), "a branca subiu")
	# Uma virada que chega no meio de outra parte da face ja anunciada.
	disco.turn_to(PRETO, Vector3.BACK)
	disco.turn_to(BRANCO, Vector3.LEFT, 0.0, 0.0)
	assert_eq(_para_cima(disco), BRANCO, "a ultima ordem vale")


func test_a_jogada_sai_do_suporte_e_a_mesa_termina_igual_ao_tabuleiro() -> void:
	var jogo = _cena_em_dupla()
	assert_eq([jogo.table.stock(PRETO), jogo.table.stock(BRANCO)], [30, 30], "suportes cheios")
	jogo._on_cell_clicked(2, 3)
	jogo._on_cell_clicked(2, 2)
	assert_eq([jogo.table.stock(PRETO), jogo.table.stock(BRANCO)], [29, 29], "um disco de cada")
	await wait_until(func(): return jogo._settle_left() <= 0.0, 5.0)
	await wait_seconds(0.1)
	for casa in jogo.pieces_3d:
		assert_eq(_para_cima(jogo.pieces_3d[casa]), jogo.grid_data.get_cell(casa.x, casa.y), str(casa))


func test_os_aneis_marcam_exatamente_as_jogadas_legais() -> void:
	var jogo = _cena_em_dupla()
	assert_eq(jogo.table.move_count(), 4, "quatro aberturas")
	jogo.game_over = true
	jogo._highlight_valid_moves()
	assert_eq(jogo.table.move_count(), 0, "nada a jogar depois do fim")


func test_o_adversario_e_a_placa_nao_encolhem_o_tabuleiro() -> void:
	for tamanho: Vector2i in [Vector2i(720, 1280), Vector2i(720, 1600), Vector2i(720, 960)]:
		var tela := SubViewport.new()
		tela.size = tamanho
		tela.render_target_update_mode = SubViewport.UPDATE_DISABLED
		add_child_autofree(tela)
		var jogo = GameScene.instantiate()
		tela.add_child(jogo)
		await wait_process_frames(5)
		var meio: Vector2 = jogo.board_3d.content_size() * 0.5
		var camera: Camera3D = jogo.env_3d.camera
		var esquerda := camera.unproject_position(Vector3(-meio.x, 0.0, meio.y))
		var direita := camera.unproject_position(Vector3(meio.x, 0.0, meio.y))
		assert_gt(direita.x - esquerda.x, tamanho.x * 0.92, "%s: o tabuleiro usa a largura" % tamanho)
		var fundo := camera.unproject_position(Vector3(0.0, 0.0, -meio.y))
		assert_gt(fundo.y, jogo.rival_seat.get_global_rect().end.y, "%s: o adversario fica acima" % tamanho)


func test_o_cartao_vem_depois_da_contagem_e_a_mesa_volta_a_posicao_final() -> void:
	var jogo = _cena_em_dupla()
	jogo._end_game()
	assert_false(jogo.btn_restart.visible, "a contagem vem antes do botao")
	assert_true(await wait_until(func(): return jogo.result_panel.is_showing(), 8.0), "o cartao aparece")
	jogo.result_panel.dismiss()
	assert_true(jogo.btn_restart.visible, "reiniciar fica a mao com o cartao fechado")
	await wait_seconds(0.8)
	var preta: Vector3 = jogo.board_3d.get_cell_position_3d(3, 4, jogo.FLOOR)
	assert_almost_eq(jogo.pieces_3d[Vector2i(3, 4)].position, preta, Vector3.ONE * 0.01, "o disco voltou")


func test_reiniciar_durante_a_contagem_nao_mostra_o_cartao_velho() -> void:
	var jogo = _cena_em_dupla()
	jogo._end_game()
	jogo.restart_game()
	await wait_seconds(2.5)
	assert_false(jogo.result_panel.is_showing(), "o resultado da partida anterior morreu com ela")
