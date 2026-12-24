extends GutTest

## Campo Minado — exercita o GDScript de producao.
##
## Especificacao herdada de tests/test_board_games.py::TestMinesweeper.

const RulesScript = preload("res://games/campo_minado/MinesweeperRules.gd")

const ROWS := 9
const COLS := 9
const MINAS := 10


func _conta_minas(g: Grid2D) -> int:
	var total := 0
	for r in range(ROWS):
		for c in range(COLS):
			if g.get_cell(r, c)["is_mine"]:
				total += 1
	return total


func _minas_em(g: Grid2D, posicoes: Array) -> void:
	for p in posicoes:
		g.get_cell(p[0], p[1])["is_mine"] = true
	for r in range(ROWS):
		for c in range(COLS):
			var cell: Dictionary = g.get_cell(r, c)
			if cell["is_mine"]:
				continue
			var total := 0
			for n in g.get_all_neighbors(r, c):
				if g.get_cell(n.x, n.y)["is_mine"]:
					total += 1
			cell["adjacent_mines"] = total


func test_grade_vazia_tem_81_casas_limpas() -> void:
	var g: Grid2D = RulesScript.create_empty_grid()
	assert_eq(g.rows, ROWS, "9 linhas")
	assert_eq(g.cols, COLS, "9 colunas")
	for r in range(ROWS):
		for c in range(COLS):
			var cell: Dictionary = g.get_cell(r, c)
			assert_false(cell["is_mine"], "sem mina")
			assert_false(cell["is_revealed"], "fechada")
			assert_false(cell["is_flagged"], "sem bandeira")
			assert_eq(cell["adjacent_mines"], 0, "sem vizinhos contados")


func test_geracao_planta_exatamente_dez_minas() -> void:
	for _tentativa in range(20):
		var g: Grid2D = RulesScript.create_empty_grid()
		RulesScript.generate_mines(g, 4, 4)
		assert_eq(_conta_minas(g), MINAS, "10 minas")


func test_primeiro_clique_e_sempre_seguro_com_os_oito_vizinhos() -> void:
	for centro in [[4, 4], [0, 0], [8, 8], [0, 8], [4, 0]]:
		for _tentativa in range(10):
			var g: Grid2D = RulesScript.create_empty_grid()
			RulesScript.generate_mines(g, centro[0], centro[1])
			for dr in [-1, 0, 1]:
				for dc in [-1, 0, 1]:
					var r: int = centro[0] + dr
					var c: int = centro[1] + dc
					if g.is_valid(r, c):
						assert_false(g.get_cell(r, c)["is_mine"],
							"(%d,%d) na caixa segura de %s" % [r, c, str(centro)])


func test_contagem_de_vizinhos_bate_com_o_tabuleiro() -> void:
	var g: Grid2D = RulesScript.create_empty_grid()
	RulesScript.generate_mines(g, 4, 4)
	for r in range(ROWS):
		for c in range(COLS):
			var cell: Dictionary = g.get_cell(r, c)
			if cell["is_mine"]:
				continue
			var esperado := 0
			for n in g.get_all_neighbors(r, c):
				if g.get_cell(n.x, n.y)["is_mine"]:
					esperado += 1
			assert_eq(cell["adjacent_mines"], esperado, "vizinhos de (%d,%d)" % [r, c])


func test_numero_maximo_de_vizinhos_e_oito() -> void:
	var g: Grid2D = RulesScript.create_empty_grid()
	assert_eq(g.get_all_neighbors(4, 4).size(), 8, "casa do meio")
	assert_eq(g.get_all_neighbors(0, 0).size(), 3, "quina")
	assert_eq(g.get_all_neighbors(0, 4).size(), 5, "borda")


func test_flood_fill_abre_a_regiao_vazia_inteira() -> void:
	# Uma unica mina na quina: abrir do lado oposto revela as 80 casas livres.
	var g: Grid2D = RulesScript.create_empty_grid()
	_minas_em(g, [[0, 0]])
	var abertas: Array[Vector2i] = RulesScript.reveal_cell(g, 8, 8)
	assert_eq(abertas.size(), ROWS * COLS - 1, "80 casas abertas de uma vez")
	assert_true(g.get_cell(8, 8)["is_revealed"], "a casa clicada abriu")
	assert_false(g.get_cell(0, 0)["is_revealed"], "a mina continua fechada")


func test_flood_fill_para_nos_numeros() -> void:
	# Parede de minas na linha 4: abrir na linha 8 nao passa para a linha 3.
	var g: Grid2D = RulesScript.create_empty_grid()
	var parede: Array = []
	for c in range(COLS):
		parede.append([4, c])
	_minas_em(g, parede)
	RulesScript.reveal_cell(g, 8, 4)
	for c in range(COLS):
		assert_true(g.get_cell(5, c)["is_revealed"], "(5,%d) e numero e abre" % c)
	for r in range(4):
		for c in range(COLS):
			assert_false(g.get_cell(r, c)["is_revealed"], "(%d,%d) do outro lado da parede" % [r, c])


func test_clique_numa_casa_com_numero_abre_so_ela() -> void:
	var g: Grid2D = RulesScript.create_empty_grid()
	_minas_em(g, [[0, 0]])
	var abertas: Array[Vector2i] = RulesScript.reveal_cell(g, 0, 1)
	assert_eq(abertas, [Vector2i(0, 1)] as Array[Vector2i], "so a casa clicada")
	assert_eq(g.get_cell(0, 1)["adjacent_mines"], 1, "1 mina vizinha")


func test_casa_com_bandeira_nao_abre() -> void:
	var g: Grid2D = RulesScript.create_empty_grid()
	_minas_em(g, [[0, 0]])
	g.get_cell(8, 8)["is_flagged"] = true
	assert_eq(RulesScript.reveal_cell(g, 8, 8), [] as Array[Vector2i], "bandeira bloqueia")
	assert_false(g.get_cell(8, 8)["is_revealed"], "continua fechada")


func test_flood_fill_nao_atravessa_bandeira() -> void:
	var g: Grid2D = RulesScript.create_empty_grid()
	_minas_em(g, [[0, 0]])
	g.get_cell(4, 4)["is_flagged"] = true
	RulesScript.reveal_cell(g, 8, 8)
	assert_false(g.get_cell(4, 4)["is_revealed"], "a casa marcada fica fechada")


func test_mina_nunca_e_revelada_pelo_flood_fill() -> void:
	var g: Grid2D = RulesScript.create_empty_grid()
	RulesScript.generate_mines(g, 4, 4)
	RulesScript.reveal_cell(g, 4, 4)
	for r in range(ROWS):
		for c in range(COLS):
			var cell: Dictionary = g.get_cell(r, c)
			if cell["is_mine"]:
				assert_false(cell["is_revealed"], "mina em (%d,%d) segue escondida" % [r, c])


func test_abrir_de_novo_nao_soma_casas() -> void:
	var g: Grid2D = RulesScript.create_empty_grid()
	_minas_em(g, [[0, 0]])
	RulesScript.reveal_cell(g, 8, 8)
	assert_eq(RulesScript.reveal_cell(g, 8, 8), [] as Array[Vector2i], "nada a revelar")


func test_contagem_de_bandeiras() -> void:
	var g: Grid2D = RulesScript.create_empty_grid()
	assert_eq(RulesScript.count_flagged(g), 0, "nenhuma bandeira")
	g.get_cell(0, 0)["is_flagged"] = true
	g.get_cell(5, 5)["is_flagged"] = true
	assert_eq(RulesScript.count_flagged(g), 2, "duas bandeiras")


func test_vitoria_quando_todas_as_casas_livres_abrem() -> void:
	var g: Grid2D = RulesScript.create_empty_grid()
	_minas_em(g, [[0, 0]])
	assert_false(RulesScript.check_win(g), "nada aberto ainda")
	RulesScript.reveal_cell(g, 8, 8)
	assert_true(RulesScript.check_win(g), "80 casas livres abertas, mina intacta")


func test_bandeira_esquecida_nao_impede_a_vitoria() -> void:
	# check_win olha so as casas livres reveladas — a mina marcada nao conta.
	var g: Grid2D = RulesScript.create_empty_grid()
	_minas_em(g, [[0, 0]])
	g.get_cell(0, 0)["is_flagged"] = true
	RulesScript.reveal_cell(g, 8, 8)
	assert_true(RulesScript.check_win(g), "vitoria com a mina sinalizada")


func test_partida_completa_nao_trava() -> void:
	# Guarda contra deadlock: substitui test_e2e_minesweeper_simulation.
	var g: Grid2D = RulesScript.create_empty_grid()
	RulesScript.generate_mines(g, 4, 4)
	RulesScript.reveal_cell(g, 4, 4)
	var passos := 0
	while not RulesScript.check_win(g) and passos < ROWS * COLS:
		passos += 1
		var achou := false
		for r in range(ROWS):
			for c in range(COLS):
				var cell: Dictionary = g.get_cell(r, c)
				if not achou and not cell["is_mine"] and not cell["is_revealed"]:
					RulesScript.reveal_cell(g, r, c)
					achou = true
		assert_true(achou, "sobrou casa livre fechada mas check_win negou a vitoria")
	assert_true(RulesScript.check_win(g), "partida vencida abrindo todas as casas livres")
	assert_eq(_conta_minas(g), MINAS, "as 10 minas continuam la")


# ------------------------------------------------------------------ a escada

## O Campo Minado nao tem adversario: campo e densidade sao a dificuldade. Cada
## degrau tem de ser um campo pelo menos tao grande e tao denso quanto o
## anterior, e as colunas param em 10 para a casa continuar cabendo no dedo.
func test_cada_degrau_e_um_campo_maior_ou_mais_denso() -> void:
	var casas_antes := 0
	var densidade_antes := 0.0
	for nivel in range(DifficultyManager.MIN_LEVEL, DifficultyManager.MAX_LEVEL + 1):
		var dims: Vector2i = RulesScript.dimensoes_do_degrau(nivel)
		var minas: int = RulesScript.minas_do_degrau(nivel)
		var casas := dims.x * dims.y
		var densidade := float(minas) / float(casas)
		assert_true(casas >= casas_antes, "degrau %d nao encolhe o campo" % nivel)
		assert_true(densidade >= densidade_antes - 0.001, "degrau %d nao afrouxa a densidade" % nivel)
		assert_true(dims.y <= 10, "degrau %d cabe em 10 colunas" % nivel)
		assert_true(dims.x >= dims.y, "degrau %d e mais alto que largo, como a tela" % nivel)
		assert_true(minas <= casas - 9, "degrau %d deixa a zona segura do primeiro toque" % nivel)
		casas_antes = casas
		densidade_antes = densidade
	assert_eq(RulesScript.dimensoes_do_degrau(3), Vector2i(9, 9), "o degrau de entrada e o 9x9 classico")
	assert_eq(RulesScript.minas_do_degrau(3), 10, "com as 10 minas classicas")


func test_as_regras_valem_num_campo_de_outro_tamanho() -> void:
	var g: Grid2D = RulesScript.create_empty_grid(16, 10)
	assert_eq(g.rows, 16, "16 linhas")
	assert_eq(g.cols, 10, "10 colunas")
	RulesScript.generate_mines(g, 8, 5, 36)
	var minas := 0
	for r in range(16):
		for c in range(10):
			if g.get_cell(r, c)["is_mine"]:
				minas += 1
			if abs(r - 8) <= 1 and abs(c - 5) <= 1:
				assert_false(g.get_cell(r, c)["is_mine"], "zona segura respeitada em (%d,%d)" % [r, c])
	assert_eq(minas, 36, "36 minas no 16x10")
	RulesScript.reveal_cell(g, 8, 5)
	assert_false(RulesScript.check_win(g), "abrir uma regiao nao vence")


# ----------------------------------------------------------- MinesweeperGame

const GameScene = preload("res://games/campo_minado/MinesweeperGame.tscn")


## O degrau monta o campo: a cena reconstroi o Board3D no tamanho do degrau, e
## a casa aberta ganha a placa clara (`REVEALED`) que a separa da fechada.
func test_a_cena_monta_o_campo_do_degrau_e_marca_as_casas_abertas() -> void:
	var antes: int = DifficultyManager.get_level("campo_minado")
	DifficultyManager.set_level("campo_minado", DifficultyManager.MAX_LEVEL)
	var jogo = add_child_autofree(GameScene.instantiate())
	assert_eq(jogo.board_3d.rows, 16, "degrau 10 monta 16 linhas")
	assert_eq(jogo.board_3d.cols, 10, "e 10 colunas")
	assert_eq(jogo.grid_data.rows, 16, "a grade de regras acompanha")
	assert_eq(jogo.total_minas, 36, "com 36 minas")
	assert_eq(jogo.board_3d.board_style, "slate_grid", "e continua ardosia")

	jogo._on_cell_clicked(8, 5)
	assert_true(jogo.board_3d.revealed_count() > 0, "a casa tocada virou placa clara")
	assert_eq(jogo.board_3d.state_of(8, 5), Board3D.CellState.REVEALED, "a casa tocada esta REVEALED")

	DifficultyManager.set_level("campo_minado", DifficultyManager.MIN_LEVEL)
	jogo.restart_game()
	assert_eq(jogo.board_3d.rows, 8, "voltar ao degrau 1 remonta o 8x8")
	assert_eq(jogo.grid_data.cols, 8, "e a grade de regras junto")
	assert_eq(jogo.board_3d.revealed_count(), 0, "campo novo sem casa aberta")
	DifficultyManager.set_level("campo_minado", antes)


func test_vitoria_anuncia_o_tempo_no_rotulo() -> void:
	# "100%" dentro da string de formato precisa ser escapado: com um unico %
	# o operador falha e o rotulo da vitoria fica vazio.
	var jogo = add_child_autofree(GameScene.instantiate())
	_minas_em(jogo.grid_data, [[0, 0]])
	RulesScript.reveal_cell(jogo.grid_data, 8, 8)
	jogo.game_timer.elapsed_time = 42.0
	jogo._check_win_condition()
	assert_true(jogo.game_won, "partida vencida")
	assert_eq(jogo.status_label.text, tr("MINESWEEPER_WIN") % 42, "o tempo entrou no texto")


func test_soltar_em_outra_casa_cancela_e_reinicio_volta_a_revelar() -> void:
	var jogo = add_child_autofree(GameScene.instantiate())
	jogo._begin_press(0, 0)
	assert_true(jogo.first_click)
	jogo._release_press(1, 0)
	assert_true(jogo.first_click)
	jogo._on_btn_mode_pressed()
	jogo._begin_press(0, 0)
	jogo._release_press(0, 0)
	assert_eq(RulesScript.count_flagged(jogo.grid_data), 1)
	jogo.restart_game()
	assert_false(jogo.is_flag_mode)
	assert_false(jogo.btn_restart.visible)
	assert_eq(RulesScript.count_flagged(jogo.grid_data), 0)


## O que se vê acompanha a regra: tecla afundada é casa aberta, e só ela.
func test_a_tecla_afunda_so_nas_casas_abertas_e_a_bandeira_finca() -> void:
	var jogo = add_child_autofree(GameScene.instantiate())
	_minas_em(jogo.grid_data, [[0, 0]])
	jogo.first_click = false
	jogo._choose_mode(true)
	jogo._on_cell_clicked(0, 0)
	assert_true(jogo.flags_3d.has(Vector2i(0, 0)), "a bandeira esta na casa")
	jogo._choose_mode(false)
	jogo._on_cell_clicked(0, 1)
	assert_true(jogo.tray.is_open(0, 1), "a casa tocada afundou")
	assert_false(jogo.tray.is_open(0, 0), "a marcada continua alta")
	assert_false(jogo.tray.is_open(8, 8), "e a que ninguem tocou tambem")
	jogo.restart_game()
	assert_false(jogo.tray.is_open(0, 1), "campo novo, tecla de volta ao alto")
	assert_true(jogo.flags_3d.is_empty(), "sem bandeira da partida anterior")


# --------------------------------------------------------------- o toque

func _campo_aberto() -> Node:
	var jogo = add_child_autofree(GameScene.instantiate())
	_minas_em(jogo.grid_data, [[0, 0]])
	jogo.first_click = false
	return jogo


func _toca(jogo: Node, r: int, c: int) -> void:
	jogo._begin_press(r, c)
	jogo._release_press(r, c)


func test_um_toque_abre_a_casa_depois_da_espera() -> void:
	var jogo = _campo_aberto()
	_toca(jogo, 0, 1)
	assert_false(jogo.grid_data.get_cell(0, 1)["is_revealed"], "ainda pode vir o segundo toque")
	await wait_seconds(jogo.DOUBLE_TAP_TIME + 0.15)
	assert_true(jogo.grid_data.get_cell(0, 1)["is_revealed"], "um toque so abre")
	assert_true(jogo.flags_3d.is_empty())


func test_um_toque_na_mina_detona() -> void:
	var jogo = _campo_aberto()
	_toca(jogo, 0, 0)
	await wait_seconds(jogo.DOUBLE_TAP_TIME + 0.15)
	assert_true(jogo.game_over)
	assert_false(jogo.game_won)


func test_dois_toques_poem_e_tiram_a_bandeira() -> void:
	var jogo = _campo_aberto()
	for marcada in [true, false]:
		_toca(jogo, 0, 0)
		_toca(jogo, 0, 0)
		assert_eq(jogo.grid_data.get_cell(0, 0)["is_flagged"], marcada)
	await wait_seconds(jogo.DOUBLE_TAP_TIME + 0.15)
	assert_false(jogo.game_over, "o primeiro toque nao abre a mina depois")


func test_segurar_marca_sem_abrir_ao_soltar() -> void:
	var jogo = _campo_aberto()
	jogo._begin_press(0, 0)
	await wait_seconds(jogo.HOLD_TIME + 0.15)
	assert_true(jogo.grid_data.get_cell(0, 0)["is_flagged"], "marca com o dedo ainda na casa")
	jogo._release_press(0, 0)
	await wait_seconds(jogo.DOUBLE_TAP_TIME + 0.15)
	assert_true(jogo.grid_data.get_cell(0, 0)["is_flagged"], "soltar nao desfaz")
	assert_false(jogo.game_over)


func test_toques_seguidos_em_casas_diferentes_abrem_as_duas() -> void:
	var jogo = _campo_aberto()
	_toca(jogo, 0, 1)
	_toca(jogo, 1, 0)
	assert_true(jogo.grid_data.get_cell(0, 1)["is_revealed"], "a primeira abre na hora")
	await wait_seconds(jogo.DOUBLE_TAP_TIME + 0.15)
	assert_true(jogo.grid_data.get_cell(1, 0)["is_revealed"])


func test_reiniciar_descarta_o_toque_pendente() -> void:
	var jogo = _campo_aberto()
	_toca(jogo, 0, 1)
	jogo.restart_game()
	await wait_seconds(jogo.DOUBLE_TAP_TIME + 0.15)
	assert_true(jogo.first_click, "o campo novo continua intocado")
