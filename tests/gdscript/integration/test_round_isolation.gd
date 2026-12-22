extends GutTest

var viewport: SubViewport
var profile: Dictionary
var blocked: bool


func before_each() -> void:
	profile = SaveManager.snapshot()
	blocked = GameEventBus.is_blocking_signals()
	GameEventBus.set_block_signals(true)
	viewport = SubViewport.new()
	viewport.size = Vector2i(720, 1280)
	viewport.gui_embed_subwindows = true
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child_autofree(viewport)


func after_each() -> void:
	GameEventBus.set_block_signals(blocked)
	SaveManager.restore(profile)
	DifficultyManager.reload()


func _game(path: String) -> Node:
	var game: Node = load("res://games/" + path + ".tscn").instantiate()
	viewport.add_child(game)
	await wait_process_frames(3)
	game.hide_rules()
	return game


func test_memoria_acerto_antigo_nao_trava_par_diferente() -> void:
	var game: Node = await _game("memoria/MemoryGame")
	var first: Node = game.cards[0]
	for card in game.cards:
		if card != first and card.symbol_type == first.symbol_type:
			game._on_card_clicked(first)
			game._on_card_clicked(card)
			break
	assert_eq(game.pairs_found, 1)
	game._on_mode_toggle_pressed()
	first = game.cards[0]
	for card in game.cards:
		if card.symbol_type != first.symbol_type:
			game._on_card_clicked(first)
			game._on_card_clicked(card)
			break
	await wait_seconds(0.3)
	assert_true(game.is_checking)
	assert_eq(game.first_card, first)
	assert_false(first.is_matched)
	await wait_seconds(1.15)
	assert_false(game.is_checking)
	assert_false(first.is_face_up)
	assert_eq(game.pairs_found, 0)


func test_modal_antigo_nao_cobre_revanche() -> void:
	var game: Node = await _game("quatro_em_linha/ConnectFourGame")
	var modal := Control.new()
	game.add_child(modal)
	modal.hide()
	game.reveal_result_modal(modal, 0.05)
	game.restart_game()
	await wait_seconds(0.15)
	assert_false(modal.visible)


func test_gamao_desfazer_devolve_apenas_um_lance_e_um_dado() -> void:
	var game: Node = await _game("gamao/BackgammonGame")
	game.has_rolled_dice = true
	game.available_moves.assign([1, 1, 1, 1])
	game.turn_history.append(game.game_state.duplicate(true))
	var initial: Dictionary = game.game_state.duplicate(true)
	var moves := BackgammonRules.get_all_legal_single_moves(initial, game.current_player, game.available_moves)
	game._execute_player_move(moves[0].from, moves[0])
	var first: Dictionary = game.game_state.duplicate(true)
	moves = BackgammonRules.get_all_legal_single_moves(first, game.current_player, game.available_moves)
	game._execute_player_move(moves[0].from, moves[0])
	game._on_btn_undo_pressed()
	assert_eq(game.game_state, first)
	assert_eq(game.available_moves.size(), 3)
	game._on_btn_undo_pressed()
	assert_eq(game.game_state, initial)
	assert_eq(game.available_moves.size(), 4)


func test_nim_confirmar_continua_visivel_ao_redimensionar() -> void:
	var game: Node = await _game("nim/NimGame")
	game._on_heap_selected(0)
	for height in [1280, 1600, 1280]:
		viewport.size = Vector2i(720, height)
		await wait_process_frames(5)
		var rect: Rect2 = game.btn_confirm_move.get_global_rect()
		assert_true(game.btn_confirm_move.is_visible_in_tree())
		assert_true(viewport.get_visible_rect().encloses(rect), "%d px %s" % [height, rect])


func test_mancala_trocar_para_dupla_cancela_ia() -> void:
	var game: Node = await _game("mancala/MancalaGame")
	var original: Array = game.pits.duplicate(true)
	game._on_player_pit_clicked(0)
	assert_false(game.is_player_turn)
	game._on_modo_trocado(false)
	await wait_seconds(1.1)
	assert_eq(game.pits, original)
	assert_true(game.is_player_turn)


func test_ludo_reinicio_descarta_rolagem_em_andamento() -> void:
	var game: Node = await _game("ludo/LudoGame")
	game._on_btn_dice_pressed()
	assert_true(game.dice_3d.is_rolling)
	game.restart_game()
	await wait_seconds(0.9)
	assert_eq(game.last_roll, 0)
	assert_true(game.can_roll)
	assert_false(game.dice_3d.is_rolling)


func test_xadrez_dupla_preserva_nivel_e_confirma_mudanca() -> void:
	var game: Node = await _game("xadrez/ChessGame")
	game._on_modo_trocado(false)
	assert_eq(game._close_difficulty(true, false), {})
	game.moves.append("e4")
	game._on_modo_trocado(true)
	assert_false(game.vs_ai)
	assert_eq(game.moves.size(), 1)
	assert_true(game._restart_dialog.visible)
	game._restart_dialog.get_ok_button().pressed.emit()
	await wait_process_frames(2)
	assert_true(game.vs_ai)
	assert_true(game.moves.is_empty())


func test_campo_minado_cancelar_reinicio_preserva_tabuleiro() -> void:
	var game: Node = await _game("campo_minado/MinesweeperGame")
	game.first_click = false
	game._on_btn_smiley_pressed()
	assert_true(game._restart_dialog.visible)
	game._restart_dialog.get_cancel_button().pressed.emit()
	await wait_process_frames(2)
	assert_false(game.first_click)


func test_hanoi_demo_interrompida_nao_entrega_vitoria() -> void:
	var game: Node = await _game("hanoi/HanoiGame")
	game._on_peg_pressed(0)
	game._on_peg_pressed(1)
	await wait_seconds(0.6)
	game._on_difficulty_selected(game.disk_count)
	assert_eq(game.move_count, 1)
	var manual: Array = game.pegs.duplicate(true)
	game._on_btn_auto_solve_pressed()
	assert_eq(game.move_count, 1)
	assert_true(game.is_auto_solving)
	game._on_btn_auto_solve_pressed()
	await wait_seconds(0.4)
	assert_false(game.is_auto_solving)
	assert_eq(game.pegs, manual)
	assert_eq(game.move_count, 1)
	assert_false(game._result_reported)
	game._used_auto_solver = true
	game._handle_game_won()
	assert_false(game._result_reported)


func test_caminho_ajuda_pausa_relogio_e_tempo_esgotado_impede_vitoria() -> void:
	var game: Node = await _game("caminho_numerico/NumberPathGame")
	game.time_elapsed = 0.0
	game.time_limit = 2.0
	game.is_timer_running = true
	game.show_rules()
	game._process(3.0)
	assert_false(game.game_over)
	game.hide_rules()
	game._process(3.0)
	assert_true(game.game_over)
	var level: int = game.current_level
	game._on_level_completed()
	assert_false(game.is_transitioning)
	assert_eq(game.current_level, level)


func test_dois_naturais_no_blackjack_empatam() -> void:
	var game: Node = await _game("blackjack/BlackjackGame")
	game._begin_round()
	game.game_over = false
	for hand in [game.player_hand, game.dealer_hand]:
		hand.clear()
		hand.add(Card.new(1, Card.Suit.CLUBS))
		hand.add(Card.new(13, Card.Suit.HEARTS))
	game._check_naturals()
	assert_true(game.game_over)
	assert_eq(game.status_label.text, tr("BLACKJACK_MSG_PUSH"))
	assert_eq(game.last_difficulty.get("delta"), 0)


func test_arrastar_casco_antes_de_completar_a_frota() -> void:
	var game: Node = await _game("batalha_naval/BattleshipGame")
	game._on_fleet_cell_clicked(2, 4)
	game._on_fleet_cell_released(2, 4)
	var first: String = game.player_ships[0].name
	game._on_fleet_cell_clicked(2, 4)
	game._on_fleet_cell_released(6, 4)
	assert_eq(game.player_ships.size(), 1)
	assert_eq(game.player_ships[0].name, first)
	assert_has(game.player_ships[0].cells, Vector2i(6, 4))


func test_toque_cancelado_e_toque_duplo_na_mesma_posicao() -> void:
	var hits := [0]
	for index in 4:
		var button := JogosTapButton.new()
		button.tap_group = viewport
		button.size = Vector2(180, 100)
		viewport.add_child(button)
		button.tapped.connect(func(): hits[0] += 1)
		for down in [true, false]:
			var event := InputEventScreenTouch.new()
			event.position = Vector2(120 if index == 3 else 10, 40)
			event.pressed = down
			event.canceled = index == 0 and not down
			viewport.push_input(event, true)
		button.hide()
		assert_eq(hits[0], [0, 1, 1, 2][index])


func test_pausa_ou_perda_de_foco_descarta_pressed_nativo() -> void:
	var button := JogosTapButton.new()
	button.size = Vector2(180, 100)
	viewport.add_child(button)
	var hits := [0]
	preload("res://core/telas/CasinoUI.gd").connect_action(button, func(): hits[0] += 1)
	for notice in [Node.NOTIFICATION_APPLICATION_FOCUS_OUT, Node.NOTIFICATION_APPLICATION_PAUSED,
			Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT, 0]:
		for down in [true, false]:
			var event := InputEventScreenTouch.new()
			event.position = Vector2(60, 40)
			event.pressed = down
			viewport.push_input(event, true)
			if down and notice != 0:
				button.notification(notice)
			await wait_process_frames(1)
		assert_eq(hits[0], 0 if notice != 0 else 1)
	button.pressed.emit()
	assert_eq(hits[0], 2, "ativação sem ponteiro continua disponível")


func test_velha_casas_e_pecas_alinhadas_com_o_tabuleiro() -> void:
	var game: Node = await _game("jogo_da_velha/TicTacToeGame")
	var camera: Camera3D = game.env_3d.camera
	for i in 9:
		var center := camera.unproject_position(game.board_view.cell_center(i))
		assert_eq(game.picker.target_at(center), i)
		assert_eq(game.piece_nodes[i].global_position, game.board_view.cell_center(i))
	# A divisória entre duas casas pertence à mais próxima, e fora da caixa não há casa.
	var center := camera.unproject_position(game.board_view.cell_center(4))
	var right := camera.unproject_position(game.board_view.cell_center(5))
	assert_eq(game.picker.target_at(center.lerp(right, 0.48)), 4)
	assert_eq(game.picker.target_at(center.lerp(right, 0.52)), 5)
	assert_null(game.picker.target_at(Vector2(360, 130)))
	assert_null(game.picker.target_at(Vector2(360, 1240)))


func test_velha_toque_na_caixa_joga_uma_vez_na_casa_certa() -> void:
	var game: Node = await _game("jogo_da_velha/TicTacToeGame")
	game._on_top_bar_mode_pressed(false)
	var camera: Camera3D = game.env_3d.camera
	var at := camera.unproject_position(game.board_view.cell_center(6))
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = at
		event.global_position = at
		event.pressed = down
		viewport.push_input(event, true)
	assert_eq(Array(game.board.cells), [0, 0, 0, 0, 0, 0, 1, 0, 0])
	assert_false(game.is_player_turn)


func test_velha_vareta_aparece_na_vitoria_e_some_no_reinicio() -> void:
	var game: Node = await _game("jogo_da_velha/TicTacToeGame")
	game._on_top_bar_mode_pressed(false)
	for cell in [0, 3, 1, 4, 2]:
		game._on_cell_pressed(cell)
	assert_true(game.game_over)
	await wait_seconds(1.0)
	assert_true(game.board_view.strike_visible())
	game.restart_game()
	assert_false(game.board_view.strike_visible())
	for piece in game.piece_nodes:
		assert_eq(piece.piece_type, 0)
		assert_false(piece.is_winning)


func test_ludo_arrasto_sobre_outro_peao_preserva_origem() -> void:
	var game: Node = await _game("ludo/LudoGame")
	game.players_pawns[0] = [3, 5, -1, -1]
	game._sync_pawns_positions(true)
	game._handle_player_roll(2)
	var point: Vector2 = game.picker.screen_of("dest_0")
	assert_eq(game.picker.target_at(point), "dest_0")
	game._on_peao_pego(0)
	game._on_peao_solto(0, 1)
	assert_eq(game.players_pawns[0], [5, 5, -1, -1])


func test_senet_topo_do_peao_tambem_recebe_o_toque() -> void:
	var game: Node = await _game("senet/SenetGame")
	game.board[24] = 1
	game._sync_pieces_3d()
	var pawn: Token3D = game.pieces_3d[24]
	var top := pawn.global_position + Vector3.UP * pawn.token_radius * 2.6
	assert_eq(game._picker.target_at(game.env_3d.camera.unproject_position(top)), 24)


func test_resta_um_toque_na_esfera_e_instrucao_apos_salto() -> void:
	var game: Node = await _game("solitario/PegSolitaireGame")
	var cell := Vector2i(1, 3)
	var marble: Token3D = game.marbles_3d[cell]
	var top := marble.global_position + Vector3.UP * marble.token_radius * 1.72
	assert_eq(game.picker.target_at(game.env_3d.camera.unproject_position(top)), cell)
	game._on_furo_tocado(cell)
	assert_eq(game.status_label.text, tr("PEG_DRAG_HINT"))
	game._on_furo_tocado(Vector2i(3, 3))
	assert_eq(game.status_label.text, tr("PEG_START"))


func test_roleta_borda_da_ficha_nao_aciona_aposta_vizinha() -> void:
	var table := preload("res://games/roleta_americana/RouletteTable.gd").new()
	table.size = Vector2(1120, 480)
	viewport.add_child(table)
	table.set_state({"1": 5}, "", false)
	var rect: Rect2 = table._cells["1"]
	var edge := rect.get_center() + Vector2.DOWN * rect.size.y * 0.43
	assert_eq(table.bet_at(edge), "1")
	table._press(edge, true)
	assert_eq(table._down, "1")
	table.cancel()
