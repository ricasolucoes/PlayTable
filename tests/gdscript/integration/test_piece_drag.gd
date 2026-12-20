extends GutTest

const Pointer := preload("res://tests/gdscript/integration/pointer_events.gd")
const DOMINO := preload("res://games/domino/DominoGame.tscn")
const HANOI := preload("res://games/hanoi/HanoiGame.tscn")
const PEG := preload("res://games/solitario/PegSolitaireGame.tscn")
const KLONDIKE := preload("res://games/paciencia/KlondikeGame.tscn")
const SPIDER := preload("res://games/paciencia_spider/SpiderGame.tscn")
const SENET := preload("res://games/senet/SenetGame.tscn")
const COLORS := preload("res://games/unolike/UnoLikeGame.tscn")
const NAVAL := preload("res://games/batalha_naval/BattleshipGame.tscn")
var vp: SubViewport
var game


func before_each() -> void:
	vp = SubViewport.new()
	vp.size = Vector2i(720, 1280)
	vp.handle_input_locally = true
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child_autofree(vp)


func after_each() -> void:
	game = null
	await wait_process_frames(2)


func _mount(scene: PackedScene) -> void:
	game = scene.instantiate()
	vp.add_child(game)
	await wait_process_frames(5)


func test_rolagem_rapida_considera_a_soltura_no_mesmo_quadro(
		finger = use_parameters([-1, 0])) -> void:
	var strip := ScrollContainer.new()
	strip.size = Vector2(400, 200)
	vp.add_child(strip)
	DragScroll.attach(strip)
	var content := Control.new()
	content.custom_minimum_size = Vector2(350, 700)
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.add_child(content)
	await wait_process_frames(3)
	var start := Vector2(160, 170)
	var end := Vector2(160, 30)
	Pointer.press(vp, start, finger)
	Pointer.press(vp, end, finger, false)
	assert_eq(strip.scroll_vertical, 140)
	Pointer.press(vp, start, finger)
	Pointer.move(vp, start, Vector2(160, 130), finger)
	Pointer.press(vp, end, finger, false)
	assert_eq(strip.scroll_vertical, 280)
	Pointer.press(vp, start, finger)
	Pointer.press(vp, end, finger, false, true)
	assert_eq(strip.scroll_vertical, 280)


func _domino() -> void:
	await _mount(DOMINO)
	game._round += 1 # invalida somente o timer da abertura aleatória substituída
	game.is_player_turn = true
	game.board_chain.assign([{"a": 2, "b": 5}, {"a": 5, "b": 6}])
	game.left_end = 2
	game.right_end = 6
	game.player_hand.assign([{"a": 2, "b": 6}, {"a": 1, "b": 2}, {"a": 0, "b": 0}])
	game._render_table_tiles_3d()
	game._update_ui()
	await wait_process_frames(4)


func _tile(index: int) -> Vector2:
	return game.player_hand_container.get_child(index).get_global_rect().get_center()


func _end(left: bool) -> Vector2:
	var tile: Node3D = game.table_tiles_root.get_child(0 if left else -1)
	return vp.get_camera_3d().unproject_position(tile.global_position)


func test_domino_rapido_sem_movimento_intermediario(finger = use_parameters([-1, 0])) -> void:
	await _domino()
	Pointer.press(vp, _tile(0), finger)
	Pointer.press(vp, _end(false), finger, false)
	assert_eq(game.board_chain.back(), {"a": 6, "b": 2})
	assert_eq(game.player_hand.size(), 2)
	assert_false(game.is_player_turn)


func test_domino_mouse_esquerda() -> void:
	await _domino()
	Pointer.drag(vp, _tile(0), _end(true), -1)
	assert_eq(game.board_chain.front(), {"a": 6, "b": 2})
	assert_eq(game.player_hand.size(), 2)
	assert_false(game.is_player_turn)
	Pointer.drag(vp, _tile(0), _end(false), -1)
	assert_eq(game.board_chain.size(), 3, "sem segunda jogada durante a vez da IA")


func test_domino_toque_direita() -> void:
	await _domino()
	Pointer.drag(vp, _tile(0), _end(false), 3)
	assert_eq(game.board_chain.back(), {"a": 6, "b": 2})
	assert_eq(game.right_end, 2)
	assert_eq(game.player_hand.size(), 2)


func test_domino_soltar_no_centro_da_bucha_de_abertura() -> void:
	await _domino()
	game.board_chain.assign([{"a": 2, "b": 2}])
	game.right_end = 2
	game._render_table_tiles_3d()
	game._update_ui()
	await wait_process_frames(4)
	Pointer.drag(vp, _tile(1), _end(true), 1)
	assert_eq(game.board_chain.size(), 2)


func test_domino_mao_grande_com_compra_e_corrente_em_varias_linhas() -> void:
	await _domino()
	game.board_chain.assign([{"a":2,"b":5}, {"a":5,"b":0}, {"a":0,"b":1},
		{"a":1,"b":4}, {"a":4,"b":3}, {"a":3,"b":5}, {"a":5,"b":6}])
	game.player_hand.assign([{"a":0,"b":0}, {"a":0,"b":3}, {"a":0,"b":4},
		{"a":1,"b":1}, {"a":1,"b":3}, {"a":1,"b":5}, {"a":3,"b":3}, {"a":4,"b":4},
		{"a":4,"b":5}, {"a":5,"b":5}])
	game.boneyard.assign([{"a":0,"b":6}])
	game._render_table_tiles_3d()
	game._update_ui()
	await wait_process_frames(4)
	Pointer.tap(vp, game.btn_draw.get_global_rect().get_center(), -1)
	await wait_process_frames(5)
	assert_eq(game.player_hand.size(), 11)
	var point := _tile(10)
	assert_true(game.hand_scroll.get_global_rect().has_point(point), "a nova pedra fica visível")
	var end := vp.get_camera_3d().unproject_position(game.end_halos.position_of(1))
	Pointer.drag(vp, point, end, 4)
	assert_eq(game.right_end, 0)


func test_domino_revela_jogada_fora_da_faixa_e_permite_rolar_a_mao() -> void:
	await _domino()
	game.player_hand.assign([{"a":0,"b":0}, {"a":0,"b":3}, {"a":0,"b":4},
		{"a":1,"b":1}, {"a":1,"b":3}, {"a":1,"b":5}, {"a":3,"b":3}, {"a":4,"b":4},
		{"a":4,"b":5}, {"a":5,"b":5}, {"a":2,"b":3}])
	game._update_ui()
	await wait_process_frames(4)
	var strip: Rect2 = game.hand_scroll.get_global_rect()
	assert_true(strip.has_point(_tile(10)), "a única opção aparece ao receber a vez")
	var start := _tile(5)
	Pointer.press(vp, start, 4)
	game.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	# O percurso inclui as onze pedras com a largura mínima de toque.
	var distance: float = game.player_hand_container.size.x - strip.size.x
	Pointer.drag(vp, start, start + Vector2.RIGHT * distance, 1)
	await wait_process_frames(4)
	assert_true(strip.has_point(_tile(0)))
	Pointer.press(vp, start, 4, false)
	start = _tile(5)
	Pointer.drag(vp, start, start + Vector2.LEFT * distance, -1)
	await wait_process_frames(4)
	assert_true(strip.has_point(_tile(10)))
	Pointer.drag(vp, _tile(10), _end(true), -1)
	assert_eq(game.left_end, 3)


func test_domino_emulacao_cancelamento_e_perda_de_foco() -> void:
	await _domino()
	var start := _tile(0)
	var end := _end(false)
	Pointer.press(vp, start, 1)
	Pointer.move(vp, start, end, 1)
	game.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	Pointer.press(vp, end, 1, false)
	assert_eq(game.board_chain.size(), 2)
	Pointer.press(vp, start, 1)
	Pointer.press(vp, start, -1, true, false, true)
	Pointer.move(vp, start, end, 1)
	Pointer.tap(vp, _tile(1), 3)
	assert_eq(game.selected_tile_idx, -1)
	Pointer.press(vp, end, 1, false)
	Pointer.press(vp, end, -1, false, false, true)
	assert_eq(game.board_chain.size(), 3)
	assert_eq(game.right_end, 2)


func test_domino_passe_com_monte_vazio_fecha_por_pontos() -> void:
	await _domino()
	game.boneyard.clear()
	game.player_hand.assign([{"a":0,"b":0}])
	game.ai_hand.assign([{"a":3,"b":4}])
	game.consecutive_passes = 1
	game._update_ui()
	await wait_process_frames(3)
	Pointer.tap(vp, game.btn_pass.get_global_rect().get_center(), 0)
	assert_true(game.game_over)
	assert_false(game.btn_pass.visible)
	game.restart_game()
	assert_false(game.game_over)
	assert_eq(game.board_chain.size(), 1)
	assert_eq(game.consecutive_passes, 0)


func test_domino_cancelamento_ponta_errada_e_fora_da_mesa() -> void:
	await _domino()
	Pointer.drag(vp, _tile(0), _end(false), 3, true)
	Pointer.drag(vp, _tile(1), _end(false), -1)
	Pointer.drag(vp, _tile(0), Vector2(20, 10), 3)
	assert_eq(game.selected_tile_idx, -1)
	assert_eq(game.board_chain.size(), 2)
	assert_eq(game.player_hand.size(), 3)
	Pointer.drag(vp, _tile(1), _end(true), 0)
	assert_eq(game.left_end, 1)


func test_domino_sem_encaixe_preserva_compra_e_passe() -> void:
	await _domino()
	game.player_hand.assign([{"a": 0, "b": 0}])
	game.boneyard.assign([{"a": 1, "b": 3}])
	game._update_ui()
	await wait_process_frames(3)
	Pointer.tap(vp, _tile(0), 0)
	assert_true(game.btn_draw.visible)
	game._on_btn_draw_pressed()
	await wait_process_frames(3)
	Pointer.tap(vp, _tile(1), -1)
	assert_true(game.btn_pass.visible)
	assert_eq(game.selected_tile_idx, -1)


func test_domino_seleciona_e_toca_na_ponta() -> void:
	await _domino()
	Pointer.tap(vp, _tile(1), 2)
	await wait_process_frames(3)
	assert_true(game.btn_play_left.visible)
	assert_false(game.btn_play_right.visible)
	Pointer.tap(vp, _end(true), 2)
	assert_eq(game.left_end, 1)


func test_domino_nao_remove_pedra_ao_receber_lado_invalido() -> void:
	await _domino()
	game._on_player_tile_selected(1)
	game._play_player_tile("right")
	assert_eq(game.player_hand.size(), 3)
	assert_eq(game.right_end, 6)


func test_hanoi_arrasta_disco_atraves_da_area_livre_do_painel(
		caso = use_parameters([[1280, -1], [1446, 0], [1565, 1]])) -> void:
	vp.size = Vector2i(720, caso[0])
	await _mount(HANOI)
	game.hide_rules()
	await wait_process_frames(4)
	Pointer.drag(vp, game.picker.screen_of(0), game.picker.screen_of(2), caso[1])
	assert_eq(game.move_count, 1)
	assert_eq(game.pegs[2], [1])


func test_picker_3d_outro_dedo_nao_rouba_arrasto_e_cancelar_devolve_peca() -> void:
	await _mount(PEG)
	var picker: DragPicker3D = game.picker
	var start := picker.screen_of(Vector2i(3, 1))
	var end := picker.screen_of(Vector2i(3, 3))
	Pointer.drag(vp, start, end, 2, true)
	assert_eq(PegSolitaireRules.count_pegs(game.grid_data), 32)
	Pointer.press(vp, start, 2)
	Pointer.move(vp, start, end, 2)
	Pointer.tap(vp, start, 4)
	assert_true(picker.is_dragging())
	Pointer.press(vp, end, 2, false)
	assert_eq(PegSolitaireRules.count_pegs(game.grid_data), 31)


func test_klondike_arrasta_descarte_ate_fundacao_e_coluna_ate_coluna() -> void:
	await _mount(KLONDIKE)
	game.waste.push(Card.new(1, Card.Suit.SPADES))
	game.tableau[0].clear()
	game.tableau[1].clear()
	game.tableau[0].push(Card.new(4, Card.Suit.SPADES))
	game.tableau[1].push(Card.new(5, Card.Suit.HEARTS))
	game.tableau[0].peek().is_face_up = true
	game.tableau[1].peek().is_face_up = true
	game._update_ui()
	await wait_process_frames(3)
	Pointer.drag(vp, game.btn_waste.get_global_rect().get_center(),
		game.foundation_buttons[0].get_global_rect().get_center(), 1)
	assert_eq(game.foundations[0].size(), 1)
	Pointer.drag(vp, game.tableau_buttons[0].get_global_rect().get_center(),
		game.tableau_buttons[1].get_global_rect().get_center(), -1)
	assert_eq(game.tableau[1].size(), 2)
	assert_eq(game.moves_count, 2)


func test_spider_arrasta_sequencia_e_desfaz() -> void:
	await _mount(SPIDER)
	for col in 2:
		game.tableau[col].clear()
		for n in ([5, 4] if col == 0 else [6]):
			var card := Card.new(n, Card.Suit.SPADES)
			card.is_face_up = true
			game.tableau[col].push(card)
	game._update_ui()
	await wait_process_frames(3)
	Pointer.drag(vp, game.tableau_buttons[0].get_global_rect().get_center(),
		game.tableau_buttons[1].get_global_rect().get_center(), 1)
	assert_eq(game.tableau[1].size(), 3)
	game._on_undo_pressed()
	assert_eq(game.tableau[0].size(), 2)


func test_senet_somente_move_ao_soltar_na_casa_legal() -> void:
	await _mount(SENET)
	game.vs_ai = false
	game.can_throw = false
	game.current_throw = 2
	game.valid_moves = game._get_valid_moves(1, 2)
	var start := vp.get_camera_3d().unproject_position(game.pieces_3d[9].global_position)
	var end := vp.get_camera_3d().unproject_position(game.board_3d.get_cell_position_3d(1, 9, 0.12))
	Pointer.drag(vp, start, Vector2(20, 10), 1)
	assert_eq(game.board[9], 1)
	Pointer.drag(vp, start, end, 1)
	assert_eq(game.board[11], 1)


func test_senet_arrasta_para_fora_na_retirada_exata() -> void:
	await _mount(SENET)
	game.vs_ai = false
	game.board[9] = 0
	game.board[30] = 1
	game._sync_pieces_3d()
	game.can_throw = false
	game.valid_moves = game._get_valid_moves(1, 1)
	await wait_process_frames(3)
	var start: Vector2 = game._picker.screen_of(30)
	var end: Vector2 = game._picker.screen_of(31)
	assert_true(vp.get_visible_rect().has_point(end))
	if end.is_finite():
		Pointer.drag(vp, start, end, -1)
	assert_eq(game.player_borne_off, 1)


func test_carta_colorida_arrasta_no_descarte() -> void:
	await _mount(COLORS)
	var card := Card.new(3, Card.Suit.NONE, game.active_color, "uno")
	game.player_hand.clear()
	game.player_hand.add(card)
	game.player_hand.add(Card.new(4, Card.Suit.NONE, game.active_color, "uno"))
	game._update_ui()
	await wait_process_frames(3)
	var from: Vector2 = game.player_cards_container.get_child(0).get_global_rect().get_center()
	var to := vp.get_camera_3d().unproject_position(game._color_marker.global_position)
	Pointer.drag(vp, from, to, 1)
	assert_eq(game.discard_pile.peek(), card)


func test_domino_compra_e_joga_por_toque_cru_nos_botoes() -> void:
	await _domino()
	game.player_hand.assign([{"a": 0, "b": 0}])
	game.boneyard.assign([{"a": 1, "b": 2}])
	game._update_ui()
	await wait_process_frames(3)
	Pointer.tap(vp, game.btn_draw.get_global_rect().get_center(), 3)
	await wait_process_frames(3)
	assert_eq(game.player_hand.size(), 2)
	if game.player_hand.size() != 2:
		return
	Pointer.tap(vp, _tile(1), 3)
	await wait_process_frames(3)
	Pointer.tap(vp, game.btn_play_left.get_global_rect().get_center(), 3)
	assert_eq(game.left_end, 1)


func test_domino_partida_completa_com_gestos_e_ia() -> void:
	await _mount(DOMINO)
	var speed := Engine.time_scale
	Engine.time_scale = 6.0
	for turn in 48:
		await wait_until(func(): return game.is_player_turn or game.game_over, 3.0)
		await wait_process_frames(3)
		var chain: Array = game.board_chain
		assert_eq(chain.size() + game.player_hand.size() + game.ai_hand.size() + game.boneyard.size(), 28)
		assert_eq(chain.front().a, game.left_end)
		assert_eq(chain.back().b, game.right_end)
		for i in range(1, chain.size()):
			assert_eq(chain[i - 1].b, chain[i].a)
		if game.game_over:
			break
		var finger := -1 if turn % 2 == 0 else 2
		var before: int = game.player_hand.size()
		var legal := DominoRules.get_playable_indices(game.player_hand, game.left_end, game.right_end)
		if legal.is_empty():
			if game.boneyard.is_empty():
				Pointer.tap(vp, game.btn_pass.get_global_rect().get_center(), finger)
				assert_true(game.game_over or not game.is_player_turn)
			else:
				Pointer.tap(vp, game.btn_draw.get_global_rect().get_center(), finger)
				assert_eq(game.player_hand.size(), before + 1, "compra")
		else:
			var visible := legal.filter(func(i): return game.hand_scroll.get_global_rect().has_point(_tile(i)))
			assert_false(visible.is_empty(), "pelo menos uma jogada visível ao receber a vez")
			if visible.is_empty():
				break
			var idx: int = visible[0]
			var tile: Dictionary = game.player_hand[idx]
			var left: bool = game.left_end in [tile.a, tile.b]
			var ring: Vector3 = game.end_halos.position_of(0 if left else 1)
			var dest := vp.get_camera_3d().unproject_position(ring)
			assert_true(vp.get_visible_rect().has_point(dest), "ponta acessível")
			Pointer.drag(vp, _tile(idx), dest, finger)
			assert_eq(game.player_hand.size(), before - 1, "jogada %d em %s" % [turn, dest])
			if game.player_hand.size() == before:
				break
	Engine.time_scale = speed
	assert_true(game.game_over, "termina por batida ou bloqueio")


func test_arrasto_naval_da_ficha_e_da_mira_sem_mouse_emulado() -> void:
	await _mount(NAVAL)
	var start: Vector2 = game._fichas[1].get_global_rect().get_center()
	var fleet: Board3D = game.fleet_board
	var camera := vp.get_camera_3d()
	var point := camera.unproject_position(fleet.to_global(fleet.get_cell_position_3d(0, 9)))
	Pointer.drag(vp, start, point, 3, true)
	assert_true(game.player_ships.is_empty())
	Pointer.press(vp, start, 3)
	Pointer.move(vp, start, point, 3)
	game.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	Pointer.press(vp, point, 3, false)
	assert_true(game.player_ships.is_empty())
	Pointer.drag(vp, start, point, 3)
	assert_eq(game.player_ships.size(), 1)
	assert_eq(game.player_grid.get_cell(0, 9), 1)
	game._on_btn_random_pressed()
	game._on_btn_start_pressed()
	await wait_process_frames(4)
	var radar: Board3D = game.radar_board
	start = camera.unproject_position(radar.to_global(radar.get_cell_position_3d(2, 3)))
	point = camera.unproject_position(radar.to_global(radar.get_cell_position_3d(6, 7)))
	Pointer.drag(vp, start, point, 1, true)
	assert_true(game.is_player_turn)
	Pointer.drag(vp, start, point, 1)
	assert_true(game.ai_grid.get_cell(2, 3) in [0, 1])
	assert_true(game.ai_grid.get_cell(6, 7) in [2, 3])


func test_arrasto_caminho_rapido_nao_pula_casas_e_para_ao_perder_foco() -> void:
	var board := NumberPathBoard.new()
	board.size = Vector2(600, 600)
	vp.add_child(board)
	board.setup_puzzle(3, 3, {"width":3, "height":3, "obstacles":[],
		"clues":{Vector2i.ZERO:1, Vector2i(2,2):2}})
	var start := board._get_cell_center_pos(Vector2i.ZERO)
	var end := board._get_cell_center_pos(Vector2i(2,0))
	Pointer.press(vp, start, 2)
	Pointer.move(vp, start, end, 2)
	assert_eq(board.model.player_path.size(), 3)
	board.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	Pointer.move(vp, end, board._get_cell_center_pos(Vector2i(2,1)), 2)
	assert_eq(board.model.player_path.size(), 3)
	Pointer.press(vp, end, 2, false)
	Pointer.drag(vp, end, board._get_cell_center_pos(Vector2i(2,1)), -1)
	assert_eq(board.model.player_path.size(), 4)
