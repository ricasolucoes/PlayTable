extends GutTest

## A Memória entre dois a quatro aparelhos: o que sai daqui, o que é recusado, o
## que vale e o que acontece com a cadeira de quem sai.

const GameScene := preload("res://games/memoria/MemoryGame.tscn")


func after_each() -> void:
	NetworkManager.leave()


func _mesa(lugar: int, pessoas: int = 3) -> Node:
	NetworkManager._test_activate("memoria", lugar, pessoas)
	return add_child_autofree(GameScene.instantiate())


## Dois índices com o mesmo símbolo, ou com símbolos diferentes.
func _duas(jogo: Node, iguais: bool) -> Array[int]:
	for i in jogo.cards.size():
		for j in range(i + 1, jogo.cards.size()):
			var a: Node = jogo.cards[i]
			var b: Node = jogo.cards[j]
			if not a.is_matched and not b.is_matched and (a.symbol_type == b.symbol_type) == iguais:
				return [i, j]
	return []


func _receber(lugar: int, carta: Variant) -> void:
	NetworkManager._test_receive({"t": "act", "seat": lugar - 1, "a": {"card": carta}}, lugar)


func _parar(jogo: Node) -> void:
	await wait_until(func() -> bool: return not jogo.net_busy(), 20.0)


## Um lance inteiro de quem está no lugar, esperando a mesa entre as cartas.
func _lance(jogo: Node, lugar: int, iguais: bool) -> void:
	for carta in _duas(jogo, iguais):
		_receber(lugar, carta)
		await _parar(jogo)


func _simbolos(jogo: Node) -> Array:
	return jogo.cards.map(func(carta: Node) -> int: return carta.symbol_type)


func test_o_baralho_e_a_grade_nao_dependem_do_aparelho() -> void:
	DifficultyManager.set_level("memoria", 1)
	var um: Node = _mesa(1)
	var primeiro := _simbolos(um)
	DifficultyManager.set_level("memoria", 10)
	var dois: Node = _mesa(2)
	assert_eq(primeiro.size(), 30)
	assert_eq(_simbolos(dois), primeiro, "a mesma semente dá a mesma mesa")
	DifficultyManager.set_level("memoria", DifficultyManager.DEFAULT_LEVEL)


func test_manda_a_carta_daqui() -> void:
	var jogo := _mesa(1)
	assert_eq(jogo.status_label.text, tr("NET_YOUR_TURN"))
	jogo.cards[7].card_clicked.emit(jogo.cards[7])
	assert_eq(NetworkManager.sent_moves, [{"t": "act", "seat": 0, "a": {"card": 7}}] as Array[Dictionary])
	assert_eq(jogo.first_card, jogo.cards[7])


func test_fora_da_vez_a_carta_nao_vira() -> void:
	var jogo := _mesa(2)
	jogo.cards[7].card_clicked.emit(jogo.cards[7])
	_receber(3, 7)
	assert_null(jogo.first_card)
	assert_eq(NetworkManager.sent_moves.size(), 0)
	NetworkManager._test_receive({"t": "act", "seat": 0, "a": {"card": 7}}, 3)
	assert_null(jogo.first_card, "nem jogando pela cadeira de outro")


func test_recusa_carta_malformada_ou_ja_aberta() -> void:
	var jogo := _mesa(2)
	for ruim in [null, "7", 7.0, -1, 30, [7]]:
		_receber(1, ruim)
		assert_null(jogo.first_card, str(ruim))
	NetworkManager._test_receive({"t": "act", "seat": 0, "a": 7}, 1)
	NetworkManager._test_receive({"card": 7}, 1)
	assert_null(jogo.first_card)
	_receber(1, 7)
	await _parar(jogo)
	_receber(1, 7)
	assert_eq(jogo.moves_count, 0, "a mesma carta não faz par consigo")


func test_a_carta_do_outro_aparece_virada_e_o_par_e_dele() -> void:
	var jogo := _mesa(2)
	var par := _duas(jogo, true)
	_receber(1, par[0])
	assert_true(jogo.net_busy(), "a próxima espera a carta parar")
	await _parar(jogo)
	assert_true(jogo.cards[par[0]].is_face_up)
	_receber(1, par[1])
	await _parar(jogo)
	assert_eq(jogo.pairs_by_seat, [1, 0, 0] as Array[int])
	assert_eq(jogo.current_player, 1, "quem acerta joga de novo")


func test_o_par_errado_segura_a_mesa_e_passa_a_vez() -> void:
	var jogo := _mesa(2)
	var duas := _duas(jogo, false)
	_receber(1, duas[0])
	await _parar(jogo)
	_receber(1, duas[1])
	await wait_seconds(0.5)
	assert_true(jogo.net_busy(), "o par errado ainda está à mostra")
	await _parar(jogo)
	assert_false(jogo.cards[duas[0]].is_face_up or jogo.cards[duas[1]].is_face_up)
	assert_eq(jogo.current_player, 2)
	assert_eq(jogo.status_label.text, tr("NET_YOUR_TURN"))


func test_a_vez_roda_por_todas_as_cadeiras() -> void:
	var jogo := _mesa(4, 4)
	for lugar in [1, 2, 3]:
		assert_eq(jogo.current_player, lugar)
		await _lance(jogo, lugar, false)
	assert_eq(jogo.current_player, 4)
	assert_true(jogo._minha_vez())


func test_quem_sai_com_uma_carta_aberta_perde_a_vez() -> void:
	var jogo := _mesa(3)
	_receber(1, 7)
	await _parar(jogo)
	NetworkManager._drop_player(1, 2)
	await _parar(jogo)
	assert_false(jogo.cards[7].is_face_up, "a carta aberta fecha")
	assert_eq(jogo.current_player, 2)
	assert_false(jogo.game_over)
	await _lance(jogo, 2, false)
	assert_eq(jogo.current_player, 3)
	var duas := _duas(jogo, false)
	for carta in duas:
		jogo.cards[carta].card_clicked.emit(jogo.cards[carta])
		await _parar(jogo)
	assert_eq(jogo.current_player, 2, "a cadeira vazia é pulada")


func test_quem_fica_sozinho_termina_a_partida() -> void:
	var jogo := _mesa(2, 2)
	await _lance(jogo, 1, true)
	NetworkManager._drop_player(1, 2)
	assert_false(jogo.game_over)
	assert_eq(jogo.current_player, 2)
	jogo.pairs_found = jogo.TOTAL_PAIRS - 1
	for carta in _duas(jogo, true):
		jogo.cards[carta].card_clicked.emit(jogo.cards[carta])
		await _parar(jogo)
	assert_true(jogo.game_over)
	assert_string_contains(jogo.status_label.text, tr("RESULT_YOU_WIN"), "quem saiu não vence")


func test_o_placar_final_aponta_quem_venceu() -> void:
	var jogo := _mesa(2)
	jogo.pairs_by_seat.assign([3, 4, 7])
	jogo._handle_game_won()
	assert_string_contains(jogo.status_label.text, tr("NET_OPPONENT_WINS") % jogo.net_name(3))
	assert_eq(MemoryRules.leaders([5, 5, 2] as Array[int], [0, 1, 2] as Array[int]), [0, 1] as Array[int])
	assert_eq(MemoryRules.leaders([9, 5, 2] as Array[int], [1, 2] as Array[int]), [1] as Array[int])


func test_a_sala_que_cai_devolve_a_dupla_local() -> void:
	var jogo := _mesa(2, 2)
	NetworkManager._table_over()
	assert_true(jogo.game_over)
	jogo.restart_game()
	assert_false(jogo.em_rede)
	assert_true(jogo.is_local_multiplayer)
	assert_eq(jogo.cards.size(), MemoryRules.total_pairs_for_level(jogo.difficulty_level) * 2)
	jogo.cards[0].card_clicked.emit(jogo.cards[0])
	assert_eq(jogo.first_card, jogo.cards[0], "e o toque vale para os dois lados")
