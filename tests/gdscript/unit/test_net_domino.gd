extends GutTest

## Dominó em rede: a regra de 2 a 4 cadeiras e o que a mesa aceita.

const Cena := preload("res://games/domino/DominoGame.tscn")
const DominoTable := preload("res://games/domino/DominoTable.gd")


func after_each() -> void:
	NetworkManager.leave()


func _regra(cadeiras: int, semente := 7) -> DominoTable:
	var rng := RandomNumberGenerator.new()
	rng.seed = semente
	return DominoTable.new(cadeiras, rng)


func _pedra(a: int, b: int) -> Dictionary:
	return {"a": a, "b": b}


## Corrente com as pontas dadas e as mãos no lugar das sorteadas.
func _montar(mesa: DominoTable, esquerda: int, direita: int, maos: Array) -> void:
	mesa.left_end = esquerda
	mesa.right_end = direita
	mesa.turn = 0
	for i in maos.size():
		mesa.hands[i].clear()
		for pedra: Dictionary in maos[i]:
			mesa.hands[i].append(pedra)


func _cena(lugar: int, pessoas: int) -> Node:
	NetworkManager._test_activate("domino", lugar, pessoas)
	return add_child_autofree(Cena.instantiate())


func _lance(seat: int, lance: Dictionary) -> Dictionary:
	return {"t": "act", "seat": seat, "a": lance}


# ---------------------------------------------------------------------- regra

func test_sete_pedras_por_cadeira_e_a_mesma_mesa_para_todos() -> void:
	for cadeiras in [2, 3, 4]:
		var mesa := _regra(cadeiras)
		var outra := _regra(cadeiras)
		assert_eq(mesa.boneyard.size(), 28 - 7 * cadeiras)
		assert_eq([mesa.hands, mesa.boneyard, mesa.chain], [outra.hands, outra.boneyard, outra.chain])
		for i in cadeiras:
			assert_eq(mesa.hands[i].size(), 6 if i == mesa.opener else 7)
		assert_eq(mesa.turn, (mesa.opener + 1) % cadeiras)


func test_a_bucha_mais_alta_abre() -> void:
	for semente in 20:
		var mesa := _regra(4, semente)
		assert_eq(mesa.chain, [_pedra(6, 6)] as Array[Dictionary], "com quatro toda pedra está na mesa")


func test_comprar_nao_gasta_a_vez_e_so_vale_sem_jogada() -> void:
	var mesa := _regra(2)
	_montar(mesa, 6, 6, [[_pedra(1, 2)], [_pedra(3, 6)]])
	assert_true(mesa.can_draw(0))
	assert_false(mesa.can_pass(0), "com monte ninguém passa")
	mesa.draw(0)
	assert_eq([mesa.turn, mesa.hands[0].size()], [0, 2])
	mesa.hands[0].append(_pedra(6, 1))
	assert_false(mesa.can_draw(0), "agora tem jogada")
	assert_false(mesa.can_draw(1), "e a vez não é do outro")


func test_com_quatro_nao_ha_monte_e_quem_nao_tem_jogada_passa() -> void:
	var mesa := _regra(4)
	_montar(mesa, 6, 6, [[_pedra(1, 2)], [_pedra(3, 6), _pedra(0, 0)], [_pedra(1, 1)], [_pedra(2, 2)]])
	assert_false(mesa.can_draw(0))
	assert_true(mesa.can_pass(0))
	mesa.pass_turn(0)
	assert_eq([mesa.turn, mesa.passes], [1, 1])
	assert_true(mesa.memories[0]["vazios"].has(6))
	mesa.play(1, 0, "right")
	assert_eq([mesa.right_end, mesa.passes, mesa.turn], [3, 0, 2])


func test_a_mesa_so_tranca_quando_todos_passam() -> void:
	var mesa := _regra(3)
	mesa.boneyard.clear()
	_montar(mesa, 6, 6, [[_pedra(5, 5)], [_pedra(1, 2)], [_pedra(4, 4)]])
	mesa.pass_turn(0)
	mesa.pass_turn(1)
	assert_false(mesa.over(), "falta o terceiro")
	mesa.pass_turn(2)
	assert_true(mesa.blocked)
	assert_eq(mesa.winners, [1] as Array[int], "três pontos é o menor")


func test_empate_na_mesa_trancada_fica_entre_os_de_menos_pontos() -> void:
	var mesa := _regra(3)
	mesa.boneyard.clear()
	_montar(mesa, 6, 6, [[_pedra(1, 3)], [_pedra(5, 5)], [_pedra(2, 2)]])
	for i in 3:
		mesa.pass_turn(i)
	assert_eq(mesa.winners, [0, 2] as Array[int])


func test_quem_fica_sem_pedra_vence() -> void:
	var mesa := _regra(3)
	_montar(mesa, 6, 2, [[_pedra(2, 5)], [_pedra(1, 1)], [_pedra(1, 0)]])
	mesa.play(0, 0, "right")
	assert_eq(mesa.winners, [0] as Array[int])
	assert_false(mesa.blocked)


# ----------------------------------------------------------------------- cena

func test_a_jogada_daqui_viaja() -> void:
	var jogo := _cena(1, 3)
	assert_eq(jogo.table.count, 3)
	assert_true(jogo._outros.visible)
	_montar(jogo.mesa, 6, 2, [[_pedra(1, 1), _pedra(2, 5), _pedra(0, 0)], [_pedra(3, 3)], [_pedra(4, 4)]])
	jogo._net_mostrar("")
	NetworkManager.sent_moves.clear()
	jogo._on_player_tile_selected(0)
	jogo._on_btn_play_right_pressed()
	assert_true(NetworkManager.sent_moves.is_empty(), "um–um não encaixa")
	jogo._on_player_tile_selected(1)
	jogo._on_btn_play_right_pressed()
	assert_eq(NetworkManager.sent_moves, [_lance(0, {"tile": 1, "side": "right"})] as Array[Dictionary])
	assert_eq([jogo.mesa.turn, jogo.right_end, jogo.player_hand.size()], [1, 5, 2])
	assert_false(jogo.is_player_turn)


func test_recusa_fora_da_vez_ilegal_e_malformado() -> void:
	var jogo := _cena(1, 3)
	_montar(jogo.mesa, 6, 6, [[_pedra(1, 1)], [_pedra(3, 6), _pedra(0, 0)], [_pedra(4, 4), _pedra(4, 5)]])
	jogo._net_mostrar("")
	NetworkManager._test_receive(_lance(1, {"tile": 0, "side": "left"}), 2)
	assert_eq(jogo.mesa.turn, 0, "a vez é daqui")
	jogo.mesa.turn = 1
	jogo._net_mostrar("")
	for ruim in [_lance(1, {"tile": 1, "side": "left"}), _lance(1, {"tile": 0, "side": "meio"}),
			_lance(1, {"tile": 0}), _lance(1, {"tile": 2, "side": "left"}), _lance(1, {"tile": -1, "side": "left"}),
			_lance(1, {"tile": "0", "side": "left"}), _lance(1, {"tile": 0, "side": 1}), _lance(1, {"draw": true}),
			_lance(1, {"draw": 1}), _lance(1, {"pass": true}), _lance(1, {}), {"t": "act", "seat": 1}, {}]:
		NetworkManager._test_receive(ruim, 2)
		assert_eq([jogo.mesa.turn, jogo.mesa.hands[1].size(), jogo.mesa.chain.size()], [1, 2, 1], str(ruim))
	NetworkManager._test_receive(_lance(1, {"tile": 0, "side": "left"}), 3)
	assert_eq(jogo.mesa.turn, 1, "o lugar 3 não joga pelo 2")
	NetworkManager._test_receive(_lance(1, {"tile": 0, "side": "left"}), 2)
	assert_eq([jogo.mesa.turn, jogo.left_end, jogo.mesa.chain.size()], [2, 3, 2])
	NetworkManager._test_receive(_lance(2, {"draw": true}), 3)
	assert_eq([jogo.mesa.turn, jogo.mesa.hands[2].size()], [2, 3], "comprar não passa a vez")


func test_a_maquina_assume_a_vez_de_quem_saiu() -> void:
	var jogo := _cena(2, 3)
	_montar(jogo.mesa, 6, 6, [[_pedra(6, 1), _pedra(0, 0)], [_pedra(1, 1)], [_pedra(4, 4)]])
	jogo._net_mostrar("")
	NetworkManager.sent_moves.clear()
	# Saiu quem abriu a sala, na vez dele: este aparelho vira o anfitrião.
	NetworkManager.players[0]["gone"] = true
	NetworkManager.host_seat = 2
	jogo._on_net_player_left(1)
	jogo._on_net_player_left(1)
	await wait_until(func() -> bool: return not NetworkManager.sent_moves.is_empty(), 5.0)
	await wait_seconds(0.3)
	assert_eq(NetworkManager.sent_moves.size(), 1, "dois avisos rendem uma jogada só")
	assert_eq([NetworkManager.sent_moves[0]["seat"], NetworkManager.sent_moves[0]["a"]["tile"]], [0, 0])


func test_a_mesa_trancada_diz_o_resultado_de_cada_um() -> void:
	for caso in [[1, [[1, 3], [5, 5], [2, 2]], tr("DOMINO_LOCK_DRAW") % 4],
			[2, [[1, 3], [5, 5], [2, 2]], ""],
			[1, [[1, 0], [5, 5], [2, 2]], tr("DOMINO_LOCK_YOU_WIN") % [1, 4]]]:
		var jogo := _cena(caso[0], 3)
		jogo.mesa.boneyard.clear()
		_montar(jogo.mesa, 6, 6, caso[1].map(func(p: Array) -> Array: return [_pedra(p[0], p[1])]))
		jogo._net_mostrar("")
		for i in 3:
			jogo._net_aplicar(i, {"pass": true})
		assert_true(jogo.game_over)
		if caso[2] != "":
			assert_eq(jogo.status_label.text, caso[2])
		else:
			assert_string_contains(jogo.status_label.text, "Teste 1, Teste 3")


func test_fora_da_rede_nada_muda() -> void:
	var jogo: Node = add_child_autofree(Cena.instantiate())
	assert_false(jogo.em_rede)
	assert_null(jogo.mesa)
	assert_null(jogo._outros)
	assert_eq(jogo.player_hand.size() + jogo.ai_hand.size(), 13)
	assert_eq(jogo.boneyard.size(), 14)
	assert_true(NetworkManager.sent_moves.is_empty())
