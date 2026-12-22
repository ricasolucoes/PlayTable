extends GutTest

const CHESS := preload("res://games/xadrez/ChessGame.tscn")
var saved: Dictionary
var blocked: bool
var viewport: SubViewport


func before_each() -> void:
	saved = SaveManager.snapshot()
	blocked = GameEventBus.is_blocking_signals()
	GameEventBus.set_block_signals(true)


func after_each() -> void:
	NetworkManager.leave()
	GameEventBus.set_block_signals(blocked)
	SaveManager.restore(saved)
	DifficultyManager.reload()


func _game() -> Node:
	viewport = SubViewport.new()
	viewport.size = Vector2i(720, 1280)
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child_autofree(viewport)
	var game: Node = CHESS.instantiate()
	viewport.add_child(game)
	await wait_process_frames(3)
	return game


func _point(game: Node, square: String) -> Vector2:
	var world: Vector3 = game.board_3d.to_global(game._cell_pos(ChessRules.sq(square)))
	return game.env_3d.camera.unproject_position(world)


func _finger(point: Vector2, down: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.position = point
	event.pressed = down
	viewport.push_input(event, true)


func _tap(point: Vector2) -> void:
	_finger(point, true)
	_finger(point, false)


func _click(game: Node, square: String) -> void:
	var idx := ChessRules.sq(square)
	game._on_cell_clicked(idx >> 3, idx & 7)


func test_toque_arrasto_e_mate_na_mesa_de_damas() -> void:
	var game := await _game()
	assert_eq(game.board_3d.board_style, "wood_checkered")
	assert_eq(game.board_3d.cell_size, 0.75)
	assert_eq(game.pieces_3d.size(), 32)
	game._on_modo_trocado(false)
	await wait_process_frames(3)
	_tap(_point(game, "f2"))
	assert_eq(game.selected, ChessRules.sq("f2"))
	_tap(_point(game, "f3"))
	assert_eq(game.moves, PackedStringArray(["f3"]))
	var from := _point(game, "e7")
	var to := _point(game, "e5")
	_finger(from, true)
	var drag := InputEventScreenDrag.new()
	drag.position = to
	drag.relative = to - from
	viewport.push_input(drag, true)
	_finger(to, false)
	assert_eq(game.moves, PackedStringArray(["f3","e5"]))
	for sq in ["g2","g4","d8","h4"]:
		_click(game, sq)
	assert_true(game.game_over)
	assert_eq(game.moves, PackedStringArray(["f3","e5","g4","Qh4#"]))
	assert_true(game.btn_restart.visible)
	assert_true(game.status_label.text.contains(tr("XADREZ_CHECKMATE")))
	await wait_process_frames(3)
	_tap(game.btn_moves.get_global_rect().get_center())
	assert_true(game.panel.visible)
	assert_true(game.voltar_do_aparelho())
	assert_false(game.panel.visible)
	_tap(game.btn_restart.get_global_rect().get_center())
	assert_false(game.game_over)
	assert_true(game.moves.is_empty())


func test_alternar_3d_preserva_selecao_e_destino_por_toque() -> void:
	var game := await _game()
	game._on_modo_trocado(false)
	await wait_process_frames(3)
	_tap(game.btn_moves.get_global_rect().get_center())
	assert_false(game.panel.visible)
	_tap(_point(game, "g1"))
	assert_false(game.classic_view)
	_tap(game.btn_view.get_global_rect().get_center())
	await wait_process_frames(3)
	assert_true(game.classic_view)
	assert_eq(game.selected, ChessRules.sq("g1"))
	_tap(_point(game, "f3"))
	assert_eq(game.moves, PackedStringArray(["Nf3"]))
	_tap(game.btn_view.get_global_rect().get_center())
	assert_false(game.classic_view)
	assert_eq(game.pieces_3d.size(), 32)


func test_dedo_na_cabeca_da_peca_escolhe_a_peca_e_nao_a_casa_de_tras() -> void:
	var game := await _game()
	game._on_modo_trocado(false)
	await wait_process_frames(3)
	for sq in ["d2", "d4", "d7", "d5"]:
		_click(game, sq)
	var pe: Vector3 = game.board_3d.to_global(game._cell_pos(ChessRules.sq("d1")))
	var cabeca: Vector2 = game.env_3d.camera.unproject_position(pe + Vector3.UP * ChessPieces3D.ALTURA[ChessRules.QUEEN])
	_tap(cabeca)
	assert_eq(game.selected, ChessRules.sq("d1"))
	# Com a dama escolhida, a mesma casa coberta por ela vira destino.
	_tap(_point(game, "d2"))
	assert_eq(game.moves[-1], "Qd2")


func test_capturada_vai_para_a_fila_e_volta_no_desfazer() -> void:
	DifficultyManager.set_level("xadrez", 0)
	var game := await _game()
	game.estado = ChessRules.empty_state()
	for par in [["e1", 6], ["d1", 5], ["d5", -1], ["h8", -6], ["a7", -1]]:
		game.estado.b[ChessRules.sq(par[0])] = par[1]
	game._sync_pieces()
	_click(game, "d1")
	_click(game, "d5")
	assert_eq(game.capturadas[0], -ChessRules.PAWN)
	assert_eq(game.bandeja.get_child_count(), 1)
	await wait_until(func() -> bool: return not game._pensando, 5.0)
	game._desfazer()
	await wait_process_frames(2)
	assert_true(game.capturadas.is_empty())
	assert_eq(game.bandeja.get_child_count(), 0)


func test_nivel_zero_e_escolha_de_pretas_por_toque() -> void:
	var game := await _game()
	_tap(game.btn_level.get_global_rect().get_center())
	await wait_process_frames(3)
	assert_true(game.panel.visible)
	for target in ["Level0", "Black", "Start"]:
		var btn: Button = game.panel.find_child(target, true, false)
		assert_not_null(btn, target)
		if btn == null:
			return
		_tap(btn.get_global_rect().get_center())
		await wait_process_frames(2)
	assert_false(game.panel.visible)
	assert_eq(game.player_side, ChessRules.BLACK)
	DifficultyManager.reload()
	assert_eq(DifficultyManager.get_level("xadrez"), 0)
	DifficultyManager.set_level("damas", 0)
	assert_eq(DifficultyManager.get_level("damas"), 1)
	await wait_until(func() -> bool: return not game._pensando, 5.0)
	assert_eq(game.moves.size(), 1)
	assert_true(game.btn_undo.disabled)
	assert_true(game.is_player_turn)
	assert_gt(_point(game,"e7").y, _point(game,"e2").y)
	var before := ChessRules.fen(game.estado)
	_tap(_point(game, "e7"))
	_tap(_point(game, "e5"))
	await wait_until(func() -> bool: return not game._pensando, 5.0)
	assert_eq(game.moves.size(), 3)
	assert_false(game.btn_undo.disabled)
	_tap(game.btn_undo.get_global_rect().get_center())
	assert_eq(ChessRules.fen(game.estado), before)
	assert_eq(game.moves.size(), 1)
	assert_true(game.btn_undo.disabled)


func test_worker_joga_pelas_pretas_e_ignora_resposta_de_partida_antiga() -> void:
	DifficultyManager.set_level("xadrez", 10)
	var game := await _game()
	for sq in ["e2","e4"]:
		_click(game, sq)
	assert_true(game._pensando)
	await wait_until(func() -> bool: return not game._pensando, 5.0)
	assert_eq(game.moves, PackedStringArray(["e4","e5"]))
	assert_not_null(game._ponder)
	game._desfazer()
	assert_null(game._ponder)
	assert_eq(game.estado, ChessRules.new_game())
	for sq in ["d2","d4"]:
		_click(game, sq)
	assert_true(game._pensando)
	game.restart_game()
	await wait_seconds(0.6)
	assert_eq(game.estado, ChessRules.new_game())
	assert_true(game.moves.is_empty())
	assert_false(game._pensando)


func test_nivel_dez_executa_mate_forcado_em_dois_no_tabuleiro() -> void:
	DifficultyManager.set_level("xadrez", 10)
	var game := await _game()
	game.player_side = ChessRules.BLACK
	game.estado = ChessRules.empty_state()
	var pieces := {"a8":-4, "f8":-4, "h8":-6, "g7":-1, "h7":-1, "f2":5, "f1":4, "g1":6}
	for square in pieces:
		game.estado.b[ChessRules.sq(square)] = pieces[square]
	game._orientar()
	game._sync_pieces()
	game._vez_da_ia()
	await wait_until(func() -> bool: return not game._pensando, 6.0)
	assert_eq(game.moves, PackedStringArray(["Qxf8+"]))
	assert_true(game.is_player_turn)
	_click(game, "a8")
	_click(game, "f8")
	await wait_until(func() -> bool: return not game._pensando, 6.0)
	assert_eq(game.moves, PackedStringArray(["Qxf8+", "Rxf8", "Rxf8#"]))
	assert_true(game.game_over)
	assert_eq(ChessRules.game_state(game.estado), ChessRules.Result.CHECKMATE)


func test_convidado_valida_lances_e_nao_aciona_ia() -> void:
	NetworkManager._test_activate("xadrez", 2)
	var game := await _game()
	assert_true(game.em_rede)
	assert_false(game.is_player_turn)
	assert_false(game.btn_level.visible)
	game._on_net_move({"from":52, "to":28})
	assert_true(game.moves.is_empty())
	game._on_net_move({"from":52, "to":36})
	assert_true(game.is_player_turn)
	for sq in ["c7","c5"]:
		_click(game, sq)
	assert_eq(game.moves, PackedStringArray(["e4","c5"]))
	assert_eq(NetworkManager.sent_moves.size(), 1)
	assert_false(game._pensando)


func test_desconexao_apos_mate_mantem_resultado_do_convidado() -> void:
	NetworkManager._test_activate("xadrez", 2)
	var game := await _game()
	NetworkManager.move_received.emit({"from":53, "to":45})
	_click(game, "e7")
	_click(game, "e5")
	NetworkManager.move_received.emit({"from":54, "to":38})
	_click(game, "d8")
	_click(game, "h4")
	assert_true(game.game_over)
	var result: String = game.status_label.text
	assert_true(result.contains(tr("XADREZ_CHECKMATE")))
	NetworkManager._on_seat_left(1, 2)
	await wait_process_frames(2)
	assert_eq(game.status_label.text, result)


func test_promocao_interativa_troca_a_peca_e_desbloqueia_a_mesa() -> void:
	var game := await _game()
	game._on_modo_trocado(false)
	game.estado = ChessRules.empty_state()
	game.estado.b[63] = ChessRules.KING
	game.estado.b[8] = ChessRules.PAWN
	game.estado.b[7] = -ChessRules.KING
	game.estado.b[15] = -ChessRules.PAWN
	game._sync_pieces()
	_click(game, "a7")
	_click(game, "a8")
	assert_true(game.promo_modal.visible)
	assert_false(game._pode_tocar())
	assert_eq(game.estado.b[8], ChessRules.PAWN)
	game._on_promo_escolhida(ChessRules.KNIGHT)
	await wait_seconds(0.5)
	assert_eq(game.estado.b[0], ChessRules.KNIGHT)
	assert_true(game.pieces_3d.has(0))
	assert_false(game.promo_modal.visible)
	assert_true(game._pode_tocar())
