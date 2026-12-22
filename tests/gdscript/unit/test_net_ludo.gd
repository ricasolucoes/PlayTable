extends GutTest

## Ludo em rede: quem joga cada cor, o que a mesa aceita e a saída de alguém.

const Cena := preload("res://games/ludo/LudoGame.tscn")


func after_each() -> void:
	NetworkManager.leave()


func _mesa(lugar: int, pessoas: int) -> Node:
	NetworkManager._test_activate("ludo", lugar, pessoas)
	return add_child_autofree(Cena.instantiate())


func _lance(cor: int, lance: Dictionary) -> Dictionary:
	return {"t": "act", "seat": cor, "a": lance}


## O dado para na hora, sem esperar a animação.
func _parar_dado(jogo: Node) -> void:
	jogo.dice_3d.cancel_roll()
	jogo._on_dice_roll_finished(jogo.dice_3d.current_value)


func test_as_pessoas_sentam_na_ordem_e_a_maquina_completa() -> void:
	var jogo := _mesa(2, 3)
	assert_true(jogo.em_rede)
	assert_eq(jogo.table.kinds, [SeatTable.Kind.REMOTE, SeatTable.Kind.LOCAL, SeatTable.Kind.REMOTE, SeatTable.Kind.AI])
	assert_false(jogo.can_roll, "quem abriu a sala começa")
	var base: Vector3 = jogo.pawns_3d[1][0].global_position
	assert_true(base.x < 0.0 and base.z > 0.0, "a base da pessoa daqui fica perto, à esquerda")


func test_o_dado_daqui_viaja_e_a_vez_anda_igual() -> void:
	var jogo := _mesa(1, 2)
	jogo._on_btn_dice_pressed()
	assert_eq(NetworkManager.sent_moves.size(), 1)
	var enviado: Dictionary = NetworkManager.sent_moves[0]
	assert_eq(enviado["seat"], 0)
	assert_between(enviado["a"]["roll"], 1, 6)
	assert_true(jogo.net_busy(), "com o dado no ar nada mais entra")
	jogo._on_btn_dice_pressed()
	assert_eq(NetworkManager.sent_moves.size(), 1, "um dado por vez")


func test_a_escolha_do_peao_viaja_uma_vez() -> void:
	var jogo := _mesa(1, 2)
	jogo.players_pawns[0] = [3, 10, -1, -1]
	NetworkManager.sent_moves.clear()
	jogo._net_aplicar(0, {"roll": 2})
	_parar_dado(jogo)
	jogo._on_peao_tocado(1)
	assert_eq(NetworkManager.sent_moves, [_lance(0, {"pawn": 1})] as Array[Dictionary])
	assert_eq(jogo.players_pawns[0], [3, 12, -1, -1])
	assert_eq(jogo.current_turn, 1)


func test_recusa_fora_da_vez_ilegal_e_malformado() -> void:
	var jogo := _mesa(1, 3)
	NetworkManager._test_receive(_lance(1, {"roll": 6}), 2)
	assert_eq(jogo._espera, jogo.Espera.DADO, "a vez é do vermelho, daqui")
	jogo.current_turn = 1
	jogo._net_pedir_dado()
	for ruim in [_lance(1, {"roll": 0}), _lance(1, {"roll": 7}), _lance(1, {"roll": "6"}), _lance(1, {"roll": 3.0}),
			_lance(1, {"pawn": 0}), _lance(1, {}), {"t": "act", "seat": 1}, {"t": "act", "seat": 9, "a": {"roll": 6}}, {}]:
		NetworkManager._test_receive(ruim, 2)
		assert_eq(jogo._espera, jogo.Espera.DADO, str(ruim))
	NetworkManager._test_receive(_lance(1, {"roll": 6}), 3)
	assert_eq(jogo._espera, jogo.Espera.DADO, "o lugar 3 não joga pelo 2")
	assert_eq(jogo.players_pawns[1], [-1, -1, -1, -1])


func test_aplica_o_dado_e_o_peao_de_quem_esta_fora() -> void:
	var jogo := _mesa(1, 2)
	jogo.current_turn = 1
	jogo.players_pawns[1] = [4, 9, -1, -1]
	jogo._net_pedir_dado()
	NetworkManager._test_receive(_lance(1, {"roll": 3}), 2)
	assert_true(jogo.net_busy())
	_parar_dado(jogo)
	assert_eq(jogo._espera, jogo.Espera.PEAO)
	assert_true(jogo._movable_atual.is_empty(), "o tabuleiro daqui não pergunta pela jogada de fora")
	for ruim in [2, 4, -1, "0"]:
		NetworkManager._test_receive(_lance(1, {"pawn": ruim}), 2)
		assert_eq(jogo.players_pawns[1], [4, 9, -1, -1], str(ruim))
	NetworkManager._test_receive(_lance(1, {"pawn": 0}), 2)
	assert_eq(jogo.players_pawns[1], [7, 9, -1, -1])
	assert_eq(jogo.current_turn, 2)


func test_as_tres_tiradas_na_base_valem_para_todos() -> void:
	var jogo := _mesa(1, 2)
	jogo.current_turn = 1
	jogo._net_pedir_dado()
	for tirada in 2:
		NetworkManager._test_receive(_lance(1, {"roll": 2}), 2)
		_parar_dado(jogo)
		assert_eq([jogo.current_turn, jogo._espera], [1, jogo.Espera.DADO])
	NetworkManager._test_receive(_lance(1, {"roll": 2}), 2)
	_parar_dado(jogo)
	assert_true(jogo.net_busy(), "a terceira encerra a vez depois do aviso")


func test_a_maquina_assume_a_vez_de_quem_saiu() -> void:
	var jogo := _mesa(1, 3)
	jogo.current_turn = 2
	jogo._net_pedir_dado()
	NetworkManager.players[2]["gone"] = true
	jogo._on_net_player_left(3)
	jogo._on_net_player_left(3)
	NetworkManager.sent_moves.clear()
	await wait_until(func() -> bool: return not NetworkManager.sent_moves.is_empty(), 5.0)
	assert_eq(NetworkManager.sent_moves.size(), 1, "dois avisos rendem uma jogada só")
	assert_eq(NetworkManager.sent_moves[0]["seat"], 2)


func test_quem_vira_anfitriao_passa_a_jogar_pela_maquina() -> void:
	var jogo := _mesa(2, 3)
	jogo.current_turn = 3
	jogo._net_pedir_dado()
	assert_false(jogo.table.ai_runs_here(3))
	NetworkManager.players[0]["gone"] = true
	NetworkManager.host_seat = 2
	jogo._on_net_player_left(1)
	await wait_until(func() -> bool: return not NetworkManager.sent_moves.is_empty(), 5.0)
	assert_eq(NetworkManager.sent_moves[0]["seat"], 3)


func test_o_resultado_diz_quem_venceu() -> void:
	var jogo := _mesa(1, 2)
	jogo.players_pawns[1] = [32, 32, 32, 32]
	assert_true(jogo._check_win(1))
	assert_string_contains(jogo.status_label.text, "Teste")
	jogo._start_new_game()
	jogo.players_pawns[0] = [32, 32, 32, 32]
	assert_true(jogo._check_win(0))
	assert_eq(jogo.status_label.text, tr("RESULT_YOU_WIN"))


func test_fora_da_rede_nada_muda() -> void:
	var jogo: Node = add_child_autofree(Cena.instantiate())
	assert_false(jogo.em_rede)
	assert_eq(jogo.board_root.rotation.y, 0.0)
	assert_false(jogo.net_busy())
	jogo._on_btn_dice_pressed()
	assert_true(NetworkManager.sent_moves.is_empty())
