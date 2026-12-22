extends GutTest

## O Gamão entre dois aparelhos: o que sai daqui, o que é recusado e o que vale.

const Rules := preload("res://games/gamao/BackgammonRules.gd")
const GameScene := preload("res://games/gamao/BackgammonGame.tscn")


func after_each() -> void:
	NetworkManager.leave()


func _mesa(lugar: int) -> BackgammonGame:
	NetworkManager._test_activate("gamao", lugar)
	var jogo: BackgammonGame = add_child_autofree(GameScene.instantiate())
	await wait_process_frames(3)
	await wait_until(func() -> bool: return not jogo._refit_pending, 5.0)
	return jogo


func _parar(jogo: BackgammonGame) -> void:
	await wait_until(func() -> bool: return not jogo.net_busy(), 20.0)


## As brancas na barra e a casa das pretas inteira fechada: nenhum dado entra.
func _fechar_a_entrada(jogo: BackgammonGame) -> void:
	jogo.game_state = Rules.create_initial_state()
	jogo.game_state["board"].fill(0)
	for ponto in range(19, 25):
		jogo.game_state["board"][ponto] = -2
	jogo.game_state["board"][12] = -3
	jogo.game_state["board"][6] = 14
	jogo.game_state["bar_white"] = 1
	jogo._sync_all_checkers_3d()


func test_manda_a_rolagem_e_o_lance_daqui() -> void:
	var jogo := await _mesa(1)
	assert_eq(jogo.status_label.text, tr("NET_YOUR_TURN"))
	jogo._on_btn_roll_dice_pressed()
	var rolagem: Dictionary = NetworkManager.sent_moves[0]
	assert_eq(rolagem, {"t": "roll", "d1": jogo.dice_roll_result["d1"], "d2": jogo.dice_roll_result["d2"]})
	await _parar(jogo)
	var lance: Dictionary = Rules.get_all_legal_single_moves(jogo.game_state, 1, jogo.available_moves)[0]
	jogo._on_position_touched(lance["from"])
	jogo._on_position_touched(lance["to"])
	assert_eq(NetworkManager.sent_moves.size(), 2)
	assert_eq(NetworkManager.sent_moves[1]["from"], lance["from"])
	assert_has([rolagem["d1"], rolagem["d2"]], NetworkManager.sent_moves[1]["die"])
	assert_eq(jogo.move_step_history.size(), 1, "e joga aqui também")


func test_fora_da_vez_nada_sai_e_nada_do_outro_entra() -> void:
	var jogo := await _mesa(2)
	assert_false(jogo.btn_roll_dice.visible, "quem espera não tem dado")
	jogo._on_btn_roll_dice_pressed()
	assert_false(jogo.has_rolled_dice)
	NetworkManager._test_receive({"t": "roll", "d1": 3, "d2": 1}, 1)
	await _parar(jogo)
	jogo._on_position_touched(8)
	assert_eq(jogo.selected_pos, -99, "a peça é do outro")
	assert_eq(NetworkManager.sent_moves, [] as Array[Dictionary])


func test_na_minha_vez_o_outro_nao_joga() -> void:
	var jogo := await _mesa(1)
	NetworkManager._test_receive({"t": "roll", "d1": 3, "d2": 1}, 2)
	assert_false(jogo.has_rolled_dice)


func test_recusa_dado_e_lance_malformados() -> void:
	var jogo := await _mesa(2)
	var antes := Rules.clone_state(jogo.game_state)
	for ruim in [{}, {"t": 5}, {"t": "roll"}, {"t": "roll", "d1": 0, "d2": 3}, {"t": "roll", "d1": 3, "d2": 7},
			{"t": "roll", "d1": "3", "d2": 1}, {"t": "roll", "d1": 3.0, "d2": 1}, {"t": "move", "from": 8, "die": 3}]:
		NetworkManager._test_receive(ruim, 1)
		assert_false(jogo.has_rolled_dice, str(ruim))
	NetworkManager._test_receive({"t": "roll", "d1": 3, "d2": 1}, 1)
	await _parar(jogo)
	for ruim in [{"t": "roll", "d1": 6, "d2": 6}, {"t": "move"}, {"t": "move", "from": "8", "die": 3},
			{"t": "move", "from": 8, "die": 3.0}, {"t": "move", "from": 8, "die": 6},
			{"t": "move", "from": 1, "die": 3}, {"t": "move", "from": 99, "die": 3}, {"t": "move", "from": 0, "die": 3}]:
		NetworkManager._test_receive(ruim, 1)
		assert_false(jogo.net_busy(), str(ruim))
	assert_eq(jogo.game_state, antes, "nada mudou na mesa")
	assert_eq(jogo.available_moves, [3, 1] as Array[int])


func test_aplica_o_lance_legal_e_recebe_a_vez() -> void:
	var jogo := await _mesa(2)
	NetworkManager._test_receive({"t": "roll", "d1": 3, "d2": 1}, 1)
	assert_true(jogo.net_busy(), "o dado ainda rola")
	await _parar(jogo)
	NetworkManager._test_receive({"t": "move", "from": 8, "die": 3}, 1)
	assert_true(jogo.net_busy(), "o próximo lance espera a peça pousar")
	await _parar(jogo)
	assert_eq([jogo.game_state["board"][8], jogo.game_state["board"][5]], [2, 1])
	assert_eq(jogo.available_moves, [1] as Array[int])
	NetworkManager._test_receive({"t": "move", "from": 6, "die": 1}, 1)
	await _parar(jogo)
	assert_eq(jogo.game_state["board"][5], 2)
	assert_eq(jogo.current_player, 2)
	assert_true(jogo.btn_roll_dice.visible)
	assert_eq(jogo.status_label.text, tr("NET_YOUR_TURN"))


func test_a_vez_sem_jogada_passa_para_quem_rolou() -> void:
	var jogo := await _mesa(1)
	_fechar_a_entrada(jogo)
	jogo._on_btn_roll_dice_pressed()
	await wait_until(func() -> bool: return not jogo.is_animating, 20.0)
	assert_true(jogo.net_busy(), "o aviso ainda está à mostra")
	await _parar(jogo)
	assert_eq([jogo.current_player, jogo.has_rolled_dice, jogo.turn_count], [2, false, 1])


func test_a_vez_sem_jogada_passa_para_quem_assiste() -> void:
	var jogo := await _mesa(2)
	_fechar_a_entrada(jogo)
	NetworkManager._test_receive({"t": "roll", "d1": 6, "d2": 6}, 1)
	await wait_until(func() -> bool: return not jogo.is_animating, 20.0)
	assert_true(jogo.net_busy(), "o aviso ainda está à mostra")
	await _parar(jogo)
	assert_eq([jogo.current_player, jogo.has_rolled_dice, jogo.turn_count], [2, false, 1])


func test_em_rede_nao_ha_desfazer_nem_troca_de_modo() -> void:
	var jogo := await _mesa(1)
	assert_false(jogo.btn_undo.visible or jogo.btn_mode_toggle.visible or jogo.btn_diff_toggle.visible)
	jogo._rolar(Rules.roll_of(3, 1))
	await _parar(jogo)
	jogo._on_position_touched(8)
	jogo._on_position_touched(5)
	jogo._on_btn_undo_pressed()
	assert_eq(jogo.game_state["board"][5], 1, "o lance fica")


## Girar o tabuleiro levaria a casa das pretas para longe: em pé, as duas casas
## e as duas saídas ficam na borda de perto, uma de cada lado.
func test_as_pretas_tem_a_casa_e_a_saida_perto() -> void:
	var jogo := await _mesa(2)
	for ponto in range(19, 25):
		assert_gt(jogo.board_root.to_global(jogo._get_point_center_3d(ponto)).z, 0.0, "ponta %d" % ponto)
	assert_gt(jogo.board_root.to_global(jogo._get_bear_off_pos(Rules.PLAYER_BLACK, 0)).z,
		jogo.board_root.to_global(jogo._get_point_center_3d(24)).z)


func test_o_ultimo_lance_do_outro_encerra_a_partida() -> void:
	var jogo := await _mesa(2)
	jogo.game_state["board"].fill(0)
	jogo.game_state["board"][1] = 1
	jogo.game_state["board"][20] = -14
	jogo.game_state["borne_white"] = 14
	jogo.game_state["borne_black"] = 1
	jogo._sync_all_checkers_3d()
	NetworkManager._test_receive({"t": "roll", "d1": 2, "d2": 1}, 1)
	await _parar(jogo)
	NetworkManager._test_receive({"t": "move", "from": 1, "die": 2}, 1)
	await _parar(jogo)
	assert_true(jogo.game_over)
	assert_string_contains(jogo.status_label.text, tr("NET_OPPONENT_WINS") % jogo.net_opponent_name())


func test_a_saida_do_outro_no_meio_do_dado_fica_na_tela() -> void:
	var jogo := await _mesa(2)
	NetworkManager._test_receive({"t": "roll", "d1": 3, "d2": 1}, 1)
	NetworkManager._table_over()
	var aviso := jogo.status_label.text
	assert_true(jogo.game_over)
	await wait_seconds(1.2)
	assert_eq(jogo.status_label.text, aviso, "a animação pendente não escreve por cima")
	jogo.restart_game()
	assert_false(jogo.em_rede, "e jogar de novo é a partida local de sempre")
	assert_true(jogo.btn_mode_toggle.visible and jogo.btn_roll_dice.visible)
