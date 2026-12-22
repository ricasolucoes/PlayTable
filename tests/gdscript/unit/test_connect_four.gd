extends GutTest

## Quatro em Linha — exercita o GDScript de producao.
##
## Especificacao herdada de tests/test_board_games.py::TestConnectFour.
##
## O jogo tem DUAS implementacoes das regras: ConnectFourRules.gd (estatica,
## sobre Grid2D, nao referenciada por ninguem) e ConnectFourBoard.gd +
## ConnectFourAI.gd (as que a cena realmente usa). As duas indexam o
## tabuleiro de formas diferentes — Rules e [linha][coluna], Board e
## [coluna][linha] — e por isso sao testadas separadamente.

const RulesScript = preload("res://games/quatro_em_linha/ConnectFourRules.gd")
const GameScene = preload("res://games/quatro_em_linha/ConnectFourGame.tscn")

const ROWS := 6
const COLS := 7


func _grid() -> Grid2D:
	return Grid2D.new(ROWS, COLS, 0)


func test_modo_local_alterna_os_dois_jogadores() -> void:
	var jogo = add_child_autofree(GameScene.instantiate())
	jogo.vs_ai = false
	jogo._on_col_pressed(0)
	await wait_seconds(0.9)
	assert_eq(jogo.board.get_cell(ROWS - 1, 0), 1, "Jogador 1 deixa ficha vermelha")
	assert_false(jogo.is_player_turn, "a vez passa ao Jogador 2")
	jogo._on_col_pressed(1)
	await wait_seconds(0.9)
	assert_eq(jogo.board.get_cell(ROWS - 1, 1), 2, "Jogador 2 deixa ficha dourada")
	assert_true(jogo.is_player_turn, "a vez volta ao Jogador 1")


func test_rodada_nova_descarta_resultado_e_ia_pendentes() -> void:
	var jogo = add_child_autofree(GameScene.instantiate())
	jogo.reveal_result_modal(jogo.win_modal, 0.2)
	jogo._on_top_bar_mode_pressed(false)
	jogo._on_col_pressed(3)
	await wait_seconds(0.9)
	assert_false(jogo.win_modal.visible)
	assert_eq(jogo.board.get_cell(ROWS - 1, 3), 1)
	jogo._on_top_bar_mode_pressed(true)
	jogo._on_col_pressed(0)
	await wait_until(func(): return not jogo.is_player_turn, 2.0)
	jogo._on_top_bar_mode_pressed(false)
	await wait_seconds(0.8)
	assert_eq(jogo.piece_instances.size(), 0)
	assert_true(jogo.is_player_turn)


func test_alvos_coincidem_com_as_colunas() -> void:
	var jogo = add_child_autofree(GameScene.instantiate())
	await wait_frames(3)
	for c in COLS:
		var alvo: Control = jogo.col_buttons_container.get_child(c)
		assert_eq(alvo.position.x, c * jogo.CELL_SIZE)
		assert_eq(alvo.size, Vector2(jogo.CELL_SIZE, ROWS * jogo.CELL_SIZE))


## A cena numa tela do tamanho pedido, para medir o enquadramento e o toque.
func _na_tela(tamanho: Vector2i) -> Node:
	var tela := SubViewport.new()
	tela.size = tamanho
	tela.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child_autofree(tela)
	var jogo: Node = GameScene.instantiate()
	tela.add_child(jogo)
	await wait_process_frames(4)
	return jogo


func _retangulo(no: Control, area: Rect2) -> Rect2:
	return no.get_global_transform() * area


func test_painel_ocupa_a_tela_e_nao_cobre_o_adversario() -> void:
	for tamanho in [Vector2i(720, 1280), Vector2i(720, 1600), Vector2i(720, 960), Vector2i(960, 1280), Vector2i(1280, 720)]:
		var jogo := await _na_tela(tamanho)
		var util: Rect2 = jogo.get_mobile_hud_metrics().content_rect
		var painel := _retangulo(jogo.get_node("BoardArea"), ConnectFourLayout.RACK)
		assert_true(util.grow(1.0).encloses(painel), "%s: painel %s cabe em %s" % [tamanho, painel, util])
		if tamanho.x < tamanho.y:
			assert_gt(painel.size.x, util.size.x * 0.96, "%s: usa a largura" % tamanho)
		else:
			assert_gt(painel.size.y, util.size.y * 0.90, "%s: usa a altura" % tamanho)
		var rival: Control = jogo.get_node("Rival")
		assert_false(rival.get_global_rect().grow(-1.0).intersects(painel),
			"%s: o adversário fica fora do painel" % tamanho)
		assert_gt(rival.size.y, 120.0, "%s: o adversário aparece" % tamanho)
		var placa: Rect2 = jogo.get_node("StatusCard").get_global_rect()
		assert_false(placa.intersects(painel), "%s: a placa %s não cobre o painel %s" % [tamanho, placa, painel])
		assert_true(Rect2(Vector2.ZERO, tamanho).encloses(placa), "%s: a placa %s cabe na tela" % [tamanho, placa])


func test_ficha_erguida_mostra_de_quem_e_a_vez() -> void:
	var jogo = add_child_autofree(GameScene.instantiate())
	jogo._on_top_bar_mode_pressed(false)
	assert_true(jogo._held.visible, "a ficha espera sobre o painel")
	assert_eq(jogo._held.player, 1)
	jogo._on_col_pressed(2)
	assert_false(jogo._held.visible, "a ficha que cai é a mesma que estava erguida")
	await wait_until(func(): return not jogo.is_animating, 2.0)
	assert_true(jogo._held.visible)
	assert_eq(jogo._held.player, 2, "agora é a do outro lado")


func _ponteiro(jogo: Node, ponto: Vector2, evento: InputEventMouse, mascara: int) -> void:
	evento.position = jogo.get_node("BoardArea").get_global_transform() * ponto
	evento.global_position = evento.position
	evento.button_mask = mascara
	jogo.get_viewport().push_input(evento, true)


func _arrastar(jogo: Node, de: Vector2, para: Vector2) -> void:
	var aperta := InputEventMouseButton.new()
	aperta.button_index = MOUSE_BUTTON_LEFT
	aperta.pressed = true
	_ponteiro(jogo, de, aperta, MOUSE_BUTTON_MASK_LEFT)
	_ponteiro(jogo, para, InputEventMouseMotion.new(), MOUSE_BUTTON_MASK_LEFT)
	var solta := InputEventMouseButton.new()
	solta.button_index = MOUSE_BUTTON_LEFT
	_ponteiro(jogo, para, solta, 0)


func test_arrastar_solta_a_ficha_na_coluna_sob_o_dedo() -> void:
	var jogo := await _na_tela(Vector2i(720, 1280))
	jogo._on_top_bar_mode_pressed(false)
	await wait_process_frames(2)
	_arrastar(jogo, ConnectFourLayout.cell_center(2, 1), ConnectFourLayout.cell_center(3, 5))
	assert_eq(jogo.board.get_cell(ROWS - 1, 5), 1, "cai onde o dedo soltou")
	assert_eq(jogo.board.get_cell(ROWS - 1, 1), 0, "e não onde ele desceu")
	assert_eq(jogo.piece_instances.size(), 1, "uma jogada só")


func test_arrastar_para_fora_do_painel_desiste() -> void:
	var jogo := await _na_tela(Vector2i(720, 1280))
	jogo._on_top_bar_mode_pressed(false)
	await wait_process_frames(2)
	_arrastar(jogo, ConnectFourLayout.cell_center(2, 1), Vector2(200, 900))
	assert_eq(jogo.piece_instances.size(), 0)
	assert_false(jogo._ghost.visible, "a marca da casa de destino some")


func test_a_faixa_acima_do_painel_tambem_joga() -> void:
	var jogo := await _na_tela(Vector2i(720, 1280))
	jogo._on_top_bar_mode_pressed(false)
	await wait_process_frames(2)
	_arrastar(jogo, Vector2(3.5 * jogo.CELL_SIZE, -60), Vector2(0.5 * jogo.CELL_SIZE, -60))
	assert_eq(jogo.board.get_cell(ROWS - 1, 0), 1)


func test_resultado_deixa_a_linha_vencedora_a_vista() -> void:
	var jogo := await _na_tela(Vector2i(720, 1280))
	jogo._on_top_bar_mode_pressed(false)
	for i in 6:
		RulesScript.drop_piece(jogo.board, i % 3, 1 if i < 3 else 2)
	jogo._make_move(3, 1)
	await wait_until(func(): return jogo.win_modal.visible, 4.0)
	await wait_process_frames(3)
	assert_eq(jogo.marks._cells.size(), 4, "a linha fica marcada")
	var painel := _retangulo(jogo.get_node("BoardArea"), Rect2(0, 0, COLS * jogo.CELL_SIZE, ROWS * jogo.CELL_SIZE))
	assert_false(jogo.get_node("WinModal/Panel").get_global_rect().intersects(painel),
		"o resultado não cobre as casas")
	jogo.restart_game()
	assert_eq(jogo.marks._cells.size(), 0, "a rodada nova apaga a marca")


func test_catalogo_marca_quatro_em_linha_como_2_jogadores() -> void:
	var definicao := GameCatalog.find_by_id("quatro_em_linha")
	assert_not_null(definicao, "quatro em linha existe no catalogo")
	if definicao != null:
		assert_true(definicao.has_mode(GameDefinition.Mode.AI), "quatro em linha contra IA")
		assert_true(definicao.has_mode(GameDefinition.Mode.VERSUS), "quatro em linha local")


# ------------------------------------------------------------ ConnectFourRules

func test_peca_cai_ate_o_fundo_da_coluna() -> void:
	var g := _grid()
	assert_eq(RulesScript.drop_piece(g, 3, 1), ROWS - 1, "primeira peca no fundo")
	assert_eq(RulesScript.drop_piece(g, 3, 2), ROWS - 2, "segunda empilha em cima")
	assert_eq(RulesScript.drop_piece(g, 3, 1), ROWS - 3, "terceira empilha em cima")


func test_coluna_cheia_e_recusada() -> void:
	var g := _grid()
	for _i in range(ROWS):
		assert_ne(RulesScript.drop_piece(g, 3, 1), -1, "as 6 primeiras entram")
	assert_false(RulesScript.can_drop(g, 3), "coluna cheia")
	assert_eq(RulesScript.drop_piece(g, 3, 1), -1, "a setima e recusada")


func test_coluna_fora_do_tabuleiro_e_recusada() -> void:
	var g := _grid()
	for col in [-1, COLS, 99]:
		assert_false(RulesScript.can_drop(g, col), "coluna %d nao existe" % col)
		assert_eq(RulesScript.drop_piece(g, col, 1), -1, "drop em %d recusado" % col)


func test_sequencia_horizontal_vence() -> void:
	var g := _grid()
	for c in range(4):
		RulesScript.drop_piece(g, c, 1)
	assert_true(RulesScript.check_win(g, ROWS - 1, 3, 1), "4 na linha de baixo")


func test_sequencia_vertical_vence() -> void:
	var g := _grid()
	for _i in range(4):
		RulesScript.drop_piece(g, 6, 2)
	assert_true(RulesScript.check_win(g, 2, 6, 2), "4 empilhadas na coluna 6")


func test_sequencia_diagonal_vence() -> void:
	var g := _grid()
	RulesScript.drop_piece(g, 0, 1)
	RulesScript.drop_piece(g, 1, 2); RulesScript.drop_piece(g, 1, 1)
	RulesScript.drop_piece(g, 2, 2); RulesScript.drop_piece(g, 2, 2); RulesScript.drop_piece(g, 2, 1)
	RulesScript.drop_piece(g, 3, 2); RulesScript.drop_piece(g, 3, 2)
	RulesScript.drop_piece(g, 3, 2); RulesScript.drop_piece(g, 3, 1)
	assert_true(RulesScript.check_win(g, 2, 3, 1), "diagonal ascendente")


func test_tres_seguidas_nao_vencem() -> void:
	var g := _grid()
	for c in range(3):
		RulesScript.drop_piece(g, c, 1)
	assert_false(RulesScript.check_win(g, ROWS - 1, 2, 1), "3 nao bastam")


func test_tabuleiro_cheio_e_reconhecido() -> void:
	var g := _grid()
	assert_false(RulesScript.is_full(g), "tabuleiro vazio")
	for c in range(COLS):
		for r in range(ROWS):
			RulesScript.drop_piece(g, c, 1 + (r + c) % 2)
	assert_true(RulesScript.is_full(g), "42 pecas colocadas")
	assert_eq(RulesScript.get_valid_cols(g), [] as Array[int], "nenhuma coluna livre")


func test_get_valid_cols_ignora_as_colunas_cheias() -> void:
	var g := _grid()
	for _i in range(ROWS):
		RulesScript.drop_piece(g, 0, 1)
	assert_eq(RulesScript.get_valid_cols(g), [1, 2, 3, 4, 5, 6] as Array[int])


func test_ia_fecha_a_propria_vitoria() -> void:
	var g := _grid()
	for c in range(3):
		RulesScript.drop_piece(g, c, 2)
	assert_eq(RulesScript.get_best_move(g, 2), 3, "fecha em 3")


func test_ia_bloqueia_a_vitoria_do_oponente() -> void:
	var g := _grid()
	for c in range(3):
		RulesScript.drop_piece(g, c, 1)
	# A IA (2) nao tem vitoria disponivel, entao precisa bloquear.
	assert_eq(RulesScript.get_best_move(g, 2), 3, "bloqueia em 3")


func test_ia_prefere_a_coluna_central_no_tabuleiro_vazio() -> void:
	assert_eq(RulesScript.get_best_move(_grid(), 2), 3, "coluna do meio")


func test_ia_devolve_menos_um_com_o_tabuleiro_cheio() -> void:
	var g := _grid()
	for c in range(COLS):
		for r in range(ROWS):
			RulesScript.drop_piece(g, c, 1 + (r + c) % 2)
	assert_eq(RulesScript.get_best_move(g, 2), -1, "sem jogada possivel")


func test_get_best_move_nao_suja_o_tabuleiro() -> void:
	var g := _grid()
	for c in range(3):
		RulesScript.drop_piece(g, c, 1)
	var antes := Array(g.cells).duplicate()
	RulesScript.get_best_move(g, 2)
	assert_eq(Array(g.cells), antes, "grid restaurado apos a busca")


# ------------------------------- Guardas que vinham do par ConnectFourBoard/AI

## ConnectFourBoard e ConnectFourAI foram apagados: eram a mesma logica escrita
## de novo, e era essa copia que a cena usava enquanto a suite exercitava a
## outra. Os testes que so repetiam as regras sairam junto; ficaram os tres que
## cobriam algo proprio, agora apontados para ConnectFourRules.

func test_get_best_move_so_escolhe_coluna_jogavel() -> void:
	var g := _grid()
	# Enche todas as colunas menos a 5, alternando para nao formar 4 seguidas.
	for c in range(COLS):
		if c == 5:
			continue
		for r in range(ROWS):
			RulesScript.drop_piece(g, c, 1 + (r + c) % 2)
	assert_eq(RulesScript.get_best_move(g, 2), 5, "unica coluna livre")


func test_partida_completa_da_ia_contra_ela_mesma_termina() -> void:
	# Guarda contra deadlock: substitui test_e2e_connect_four_simulation. Num
	# degrau baixo de proposito -- aqui o que se mede e que a partida fecha,
	# nao a forca da busca, e o degrau do topo custaria minutos.
	for _partida in range(10):
		var g := _grid()
		var vez := 1
		var jogadas := 0
		var vencedor := 0
		while jogadas < ROWS * COLS:
			var col: int = RulesScript.get_move(g, vez, 4)
			if col == -1:
				break
			var row: int = RulesScript.drop_piece(g, col, vez)
			assert_true(row >= 0, "IA escolheu coluna jogavel")
			jogadas += 1
			if RulesScript.check_win(g, row, col, vez):
				vencedor = vez
				break
			vez = 1 if vez == 2 else 2
		assert_true(vencedor != 0 or RulesScript.is_full(g),
			"partida acaba com vitoria ou tabuleiro cheio")


func test_get_winning_cells_devolve_a_sequencia_inteira() -> void:
	var g := _grid()
	for c in range(4):
		RulesScript.drop_piece(g, c, 1)
	var celulas := RulesScript.get_winning_cells(g, ROWS - 1, 3, 1)
	assert_eq(celulas.size(), 4, "quatro casas na horizontal")
	for celula in celulas:
		assert_eq(g.get_cell_pos(celula), 1, "cada casa devolvida e do vencedor")


func test_get_winning_cells_vazio_quando_nao_ha_quatro() -> void:
	var g := _grid()
	for c in range(3):
		RulesScript.drop_piece(g, c, 1)
	assert_eq(RulesScript.get_winning_cells(g, ROWS - 1, 2, 1).size(), 0,
		"tres seguidas nao formam sequencia vencedora")



# ------------------------------------------------- Orientacao do desenho

## A primeira ficha de uma coluna tem de ser desenhada no fundo.
##
## drop_piece devolve ROWS-1 na primeira jogada, e no desenho o y cresce para
## baixo. Havia um (ROWS - 1) - row invertendo isso: a pilha nascia no topo e
## crescia para baixo.
func test_a_linha_do_fundo_e_desenhada_embaixo() -> void:
	var jogo = add_child_autofree(GameScene.instantiate())
	var y_fundo: float = jogo.cell_center_y(ROWS - 1)
	var y_topo: float = jogo.cell_center_y(0)
	assert_gt(y_fundo, y_topo, "a linha ROWS-1 fica abaixo da linha 0 na tela")


func test_a_pilha_cresce_do_fundo_para_o_topo() -> void:
	var jogo = add_child_autofree(GameScene.instantiate())
	var grid := _grid()
	var primeira := RulesScript.drop_piece(grid, 3, 1)
	var segunda := RulesScript.drop_piece(grid, 3, 2)
	assert_gt(jogo.cell_center_y(primeira), jogo.cell_center_y(segunda),
		"a segunda ficha da coluna e desenhada acima da primeira")


## Do toque a vitoria, pela cena: o botao da coluna c joga na coluna c, a ficha
## para no furo que o BoardBack desenha para (linha, coluna), a pilha sobe a
## partir do fundo e quatro em pe fecham a partida.
func test_toque_desenho_e_vitoria_concordam_sobre_linha_e_coluna() -> void:
	var jogo = add_child_autofree(GameScene.instantiate())
	jogo.vs_ai = false
	await wait_process_frames(2)
	var botoes: Array = jogo.col_buttons_container.get_children().filter(
		func(b): return not b.is_queued_for_deletion())
	assert_eq(botoes.size(), COLS, "um botao por coluna")

	# Vermelho empilha na coluna 0, amarelo na 1; o quarto vermelho vence.
	for col in [0, 1, 0, 1, 0, 1, 0]:
		botoes[col].pressed.emit()
		await wait_seconds(0.9)

	for r in range(ROWS - 4, ROWS):
		var peca = jogo.piece_instances.get(Vector2i(r, 0))
		assert_not_null(peca, "ficha na linha %d da coluna 0" % r)
		if peca != null:
			var furo := Vector2(0 * jogo.CELL_SIZE + jogo.CELL_SIZE * 0.5,
				r * jogo.CELL_SIZE + jogo.CELL_SIZE * 0.5)
			assert_almost_eq(peca.position, furo, Vector2(0.5, 0.5),
				"a ficha (%d, 0) para no furo desenhado para ela" % r)
	assert_eq(jogo.board.get_cell(ROWS - 4, 0), 1, "a quarta vermelha esta acima das outras tres")
	assert_eq(jogo.board.get_cell(ROWS - 5, 0), 0, "nada acima da quarta")
	assert_true(jogo.game_over, "quatro em pe fecham a partida")


# ------------------------------------------------------------- ConnectFourAI
#
# A IA antiga enxergava zero lances a frente: vencer agora, bloquear a vitoria
# de agora, e senao a primeira coluna livre de uma ordem fixa. Os testes abaixo
# cobrem o que ela nao conseguia fazer.

const AIScript = preload("res://games/quatro_em_linha/ConnectFourAI.gd")


func _planos(g: Grid2D) -> Array:
	return AIScript.achatar(g)


## Colocar uma peca entrega a casa de cima. A IA antiga nunca via isso porque
## nao olhava nem um lance a frente -- ela seguia a ordem fixa
## `[3, 2, 4, 1, 5, 0, 6]` e entregava a coluna alegremente.
##
## Posicao (linha 4 e a penultima):
##
##     . 1 1 1 . . .
##     . 2 2 1 . . .
##
## As vermelhas (1) tem tres na linha 4; as casas que fecham sao (4,0) e (4,4).
## As duas colunas estao vazias, entao a peca cai na linha 5 -- e quem jogar
## nelas levanta o chao ate a casa que ganha. As colunas 0 e 4 sao as duas
## unicas jogadas que perdem na hora.
func test_a_ia_nao_joga_debaixo_da_vitoria_do_oponente() -> void:
	var g := _grid()
	RulesScript.drop_piece(g, 1, 2)
	RulesScript.drop_piece(g, 1, 1)
	RulesScript.drop_piece(g, 2, 2)
	RulesScript.drop_piece(g, 2, 1)
	RulesScript.drop_piece(g, 3, 1)
	RulesScript.drop_piece(g, 3, 1)

	for _tentativa in range(6):
		var escolha: int = RulesScript.get_move(g, 2, 10)
		assert_ne(escolha, 0, "jogar na coluna 0 entrega (4,0) as vermelhas")
		assert_ne(escolha, 4, "jogar na coluna 4 entrega (4,4) as vermelhas")


func test_a_ia_fecha_a_vitoria_antes_de_qualquer_outra_coisa() -> void:
	var g := _grid()
	for c in range(3):
		RulesScript.drop_piece(g, c, 2)
	assert_eq(RulesScript.get_move(g, 2, 10), 3, "fecha em 3")


func test_a_ia_bloqueia_quando_nao_tem_vitoria() -> void:
	var g := _grid()
	for c in range(3):
		RulesScript.drop_piece(g, c, 1)
	assert_eq(RulesScript.get_move(g, 2, 10), 3, "bloqueia em 3")


## Abrir na lateral entrega o jogo: com jogo perfeito dos dois lados, a coluna
## do meio e a unica abertura que ganha. O sorteio entre jogadas de mesma nota
## abria fora do meio em metade das partidas ate o desempate por centralidade.
func test_o_degrau_do_topo_sempre_abre_no_meio() -> void:
	for _tentativa in range(8):
		assert_eq(RulesScript.get_move(_grid(), 2, 10), 3, "abertura no meio")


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


## A geracao da busca e as regras da cena tem de concordar: se elas divergem, a
## IA busca sobre um jogo diferente do que a cena joga.
func test_a_busca_e_as_regras_concordam_sobre_a_queda_da_peca() -> void:
	var g := _grid()
	var plano := _planos(g)
	var cells: PackedByteArray = plano[0]
	var alturas: PackedInt32Array = plano[1]
	for c in [3, 3, 3, 0, 6, 1]:
		var pela_cena: int = RulesScript.drop_piece(g, c, 1)
		var pela_busca: int = AIScript.aplicar(cells, alturas, c, 1)
		assert_eq(pela_busca, pela_cena, "a peca para na mesma linha na coluna %d" % c)
