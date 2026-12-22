extends GutTest

## Mancala com outro aparelho: a jogada daqui sai, a de fora entra conferida, e
## o tabuleiro vira para quem senta do outro lado.

const GameScene = preload("res://games/mancala/MancalaGame.tscn")


func after_each() -> void:
	NetworkManager.leave()


func _jogo(lugar: int) -> Node:
	NetworkManager._test_activate("mancala", lugar)
	return add_child_autofree(GameScene.instantiate())


func test_manda_a_propria_jogada_e_espera_a_do_outro() -> void:
	var jogo := _jogo(1)
	assert_true(jogo.em_rede and jogo.is_player_turn, "quem abriu a sala começa")
	assert_eq(jogo.status_label.text, tr("NET_YOUR_TURN"))
	jogo.picker.target_tapped.emit(0)
	assert_eq(NetworkManager.sent_moves, [{"pit": 0}])
	assert_false(jogo.is_player_turn)
	assert_false(jogo.picker.enabled, "na vez do outro a mesa não aceita toque")
	assert_eq(jogo.status_label.text, tr("NET_THEIR_TURN") % "Teste")
	jogo._on_player_pit_clicked(7)
	jogo._on_player_pit_clicked(1)
	assert_eq(NetworkManager.sent_moves.size(), 1, "fora da vez nada sai")
	NetworkManager._test_receive({"pit": 7}, 2)
	assert_eq(jogo.pits[7], 0, "a jogada de fora semeou")
	assert_true(jogo.is_player_turn, "e a vez voltou")


func test_recusa_fora_da_vez_ilegal_e_malformada() -> void:
	var jogo := _jogo(1)
	var antes: Array = jogo.pits.duplicate()
	NetworkManager._test_receive({"pit": 7}, 2)
	assert_eq(jogo.pits, antes, "fora da vez")
	jogo._on_player_pit_clicked(0)
	antes = jogo.pits.duplicate()
	antes[8] = 0
	jogo.pits[8] = 0
	for ruim: Variant in [0, 6, 8, 13, 14, -1, 7.0, "7", null, [7], Vector2i(7, 7)]:
		NetworkManager._test_receive({"pit": ruim}, 2)
		assert_eq(jogo.pits, antes, "pit %s" % [ruim])
	NetworkManager._test_receive({}, 2)
	assert_eq(jogo.pits, antes, "vazia")
	assert_false(jogo.is_player_turn)


func test_lance_que_da_nova_jogada_mantem_a_vez_nos_dois_lados() -> void:
	var jogo := _jogo(2)
	assert_false(jogo.is_player_turn, "o convidado espera")
	NetworkManager._test_receive({"pit": 2}, 1)
	assert_eq(jogo.pits[6], 1, "a última caiu no depósito")
	assert_false(jogo.is_player_turn, "e quem abriu joga de novo")
	NetworkManager._test_receive({"pit": 5}, 1)
	assert_true(jogo.is_player_turn)
	jogo.picker.target_tapped.emit(9)
	assert_eq(NetworkManager.sent_moves, [{"pit": 9}])
	assert_true(jogo.is_player_turn == (jogo._lado_local == 1), "a vez segue a conta das sementes")


func test_cada_um_ve_o_proprio_lado_embaixo() -> void:
	for lugar in [1, 2]:
		var jogo := _jogo(lugar)
		jogo.pits[6] = 3
		jogo.pits[13] = 8
		jogo._update_ui()
		assert_eq(jogo.top_bar._celulas[0]["value"], "3" if lugar == 1 else "8", "o meu número vem primeiro")
		var giro: float = jogo.board_root.rotation.y
		jogo._meu_lado = 0
		jogo._layout_board()
		assert_almost_eq(giro - jogo.board_root.rotation.y, PI * (lugar - 1), 0.001)


func test_o_fim_diz_quem_venceu_e_a_saida_devolve_o_modo_local() -> void:
	var jogo := _jogo(2)
	jogo.pits = [0, 0, 0, 0, 0, 1, 10, 0, 0, 0, 0, 0, 2, 20]
	NetworkManager._test_receive({"pit": 5}, 1)
	assert_true(jogo.game_over)
	assert_eq(jogo.status_label.text, tr("RESULT_YOU_WIN") + " · 22 × 11")
	NetworkManager._on_seat_left(1, 2)
	await wait_process_frames(3)
	jogo.restart_game()
	assert_false(jogo.em_rede, "depois da saída a cena volta ao modo local")
	assert_true(jogo.is_player_turn and jogo.vs_ai)
	assert_eq(jogo._meu_lado, 0)
