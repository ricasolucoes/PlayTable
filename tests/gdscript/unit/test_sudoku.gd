extends GutTest

const CENA := preload("res://games/sudoku/SudokuGame.tscn")

func test_celula_fixa_volta_a_ser_editavel_na_proxima_partida() -> void:
	var jogo: SudokuGame = add_child_autofree(CENA.instantiate())
	var cell: SudokuCell = jogo.cells_2d[0][0]
	cell.set_fixed_value(5)
	assert_true(cell.is_fixed)
	assert_false(cell.disabled)
	cell.is_fixed = false
	cell.set_user_value(0)
	assert_false(cell.disabled)
	cell.pressed.emit()
	assert_same(jogo.selected_cell, cell)
	jogo._on_numpad_pressed(4)
	assert_eq(cell.value, 4)

func test_reiniciar_reabilita_todas_as_casas_vazias() -> void:
	var jogo: SudokuGame = add_child_autofree(CENA.instantiate())
	for row in jogo.cells_2d:
		for cell in row:
			cell.set_fixed_value(1)
	jogo.restart_game()
	var vazias := 0
	for row in jogo.cells_2d:
		for cell in row:
			if not cell.is_fixed:
				vazias += 1
				assert_false(cell.disabled)
	assert_gt(vazias, 0)

func test_anotacoes_ficam_abaixo_da_barra_e_fora_do_tabuleiro() -> void:
	var jogo: SudokuGame = add_child_autofree(CENA.instantiate())
	await wait_process_frames(3)
	assert_false(jogo.btn_notes.get_global_rect().intersects(jogo.top_bar.get_global_rect()))
	assert_false(jogo.btn_notes.get_global_rect().intersects(jogo.main_grid.get_global_rect()))
	jogo.btn_notes.button_pressed = true
	assert_true(jogo.notes_mode)

func test_pista_bloqueia_entrada_e_conflito_nao_mantem_selecao() -> void:
	var jogo: SudokuGame = add_child_autofree(CENA.instantiate())
	var a: SudokuCell = jogo.cells_2d[0][0]
	var pista: SudokuCell = jogo.cells_2d[0][1]
	var b: SudokuCell = jogo.cells_2d[0][2]
	a.is_fixed = false
	b.is_fixed = false
	pista.set_fixed_value(5)
	a.pressed.emit()
	jogo._on_numpad_pressed(2)
	pista.pressed.emit()
	assert_null(jogo.selected_cell)
	assert_true(jogo.num_pad.get_child(0).disabled)
	jogo._on_numpad_pressed(5)
	assert_eq(a.value, 2)
	a.pressed.emit()
	jogo._on_numpad_pressed(5)
	b.pressed.emit()
	assert_true(a.conflict and pista.conflict)
	assert_false(a.active)
	assert_true(b.active)

func test_apagar_limpa_todas_as_notas() -> void:
	var jogo: SudokuGame = add_child_autofree(CENA.instantiate())
	var cell: SudokuCell = jogo.cells_2d[0][0]
	cell.is_fixed = false
	cell.set_user_value(0)
	cell.pressed.emit()
	jogo.btn_notes.button_pressed = true
	for n in range(1, 10):
		jogo._on_numpad_pressed(n)
	assert_eq(cell.notes.size(), 9)
	jogo._on_numpad_pressed(0)
	assert_true(cell.notes.is_empty())


func test_teclado_mostra_quantos_faltam_de_cada_numero() -> void:
	var jogo: SudokuGame = add_child_autofree(CENA.instantiate())
	for row in jogo.cells_2d:
		for cell in row:
			cell.is_fixed = false
			cell.set_user_value(0)
	jogo.cells_2d[0][0].set_fixed_value(7)
	jogo.cells_2d[4][4].pressed.emit()
	jogo._on_numpad_pressed(7)
	assert_eq(jogo.num_pad.get_child(6).missing, 7)
	assert_eq(jogo.num_pad.get_child(0).missing, 9)
	jogo._on_numpad_pressed(0)
	assert_eq(jogo.num_pad.get_child(6).missing, 8)


func test_tocar_numa_casa_realca_vizinhas_e_numeros_iguais() -> void:
	var jogo: SudokuGame = add_child_autofree(CENA.instantiate())
	var pista: SudokuCell = jogo.cells_2d[4][4]
	pista.set_fixed_value(5)
	pista.pressed.emit()
	assert_true(pista.marked)
	assert_eq(jogo.cells_2d[8][8].twin, 5)
	for perto: Vector2i in [Vector2i(4, 0), Vector2i(0, 4), Vector2i(3, 3)]:
		assert_true(jogo.cells_2d[perto.x][perto.y].peer)
	assert_false(jogo.cells_2d[0][0].peer)


func test_so_linha_coluna_ou_bloco_completo_dispara_a_onda() -> void:
	var jogo: SudokuGame = add_child_autofree(CENA.instantiate())
	for row in jogo.cells_2d:
		for cell in row:
			cell.is_fixed = false
			cell.set_user_value(0)
	for c in 8:
		jogo.cells_2d[0][c].set_user_value(c + 1)
	assert_eq(jogo._finished_cells(jogo.cells_2d[0][7]).size(), 0)
	jogo.cells_2d[0][8].set_user_value(8)
	assert_eq(jogo._finished_cells(jogo.cells_2d[0][8]).size(), 0, "repetido não completa")
	jogo.cells_2d[0][8].set_user_value(9)
	assert_eq(jogo._finished_cells(jogo.cells_2d[0][8]).size(), 9)
