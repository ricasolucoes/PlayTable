extends GutTest

## Cores & Cartas em rede: a regra de 2 a 4 cadeiras e o que a mesa aceita.

const Cena := preload("res://games/unolike/UnoLikeGame.tscn")
const UnoTable := preload("res://games/unolike/UnoTable.gd")

const VERMELHO := Card.ColorType.RED
const AZUL := Card.ColorType.BLUE
const CURINGA := Card.ColorType.WILD


func after_each() -> void:
	NetworkManager.leave()


func _regra(cadeiras: int, semente := 7) -> UnoTable:
	var rng := RandomNumberGenerator.new()
	rng.seed = semente
	return UnoTable.new(cadeiras, rng)


## Mesa em vermelho, com a cadeira da vez segurando `cartas`.
func _por_na_mao(mesa: UnoTable, cartas: Array) -> void:
	mesa.discard_pile.clear()
	mesa.discard_pile.push(_carta(5, VERMELHO))
	mesa.active_color = VERMELHO
	mesa.hands[mesa.turn].clear()
	for carta: Card in cartas:
		mesa.hands[mesa.turn].add(carta)


func _carta(valor: int, cor: Card.ColorType, tipo := "number") -> Card:
	return Card.new(valor, Card.Suit.NONE, cor, tipo)


func _cena(lugar: int, pessoas: int) -> Node:
	NetworkManager._test_activate("unolike", lugar, pessoas)
	return add_child_autofree(Cena.instantiate())


func _lance(seat: int, lance: Dictionary) -> Dictionary:
	return {"t": "act", "seat": seat, "a": lance}


func _baralho(mesa: UnoTable) -> Array:
	var tudo: Array = []
	for pilha: CardCollection in mesa.hands + [mesa.draw_pile, mesa.discard_pile]:
		tudo.append(pilha.cards.map(func(c: Card) -> String: return "%s%d/%d" % [c.card_type, c.value, c.color_type]))
	return tudo


# ---------------------------------------------------------------------- regra

func test_a_mesma_semente_da_a_mesma_mesa() -> void:
	for cadeiras in [2, 3, 4]:
		var mesa := _regra(cadeiras)
		assert_eq(_baralho(mesa), _baralho(_regra(cadeiras)))
		assert_eq(mesa.draw_pile.size(), 107 - 7 * cadeiras)
		assert_ne(mesa.discard_pile.peek().color_type, CURINGA)


func test_pular_e_inverter_com_duas_tres_e_quatro_cadeiras() -> void:
	# [cadeiras, tipo, de quem fica a vez, sentido]
	for caso in [[2, "skip", 0, 1], [3, "skip", 2, 1], [4, "skip", 2, 1],
			[2, "reverse", 0, -1], [3, "reverse", 2, -1], [4, "reverse", 3, -1]]:
		var mesa := _regra(caso[0])
		_por_na_mao(mesa, [_carta(10, VERMELHO, caso[1]), _carta(1, AZUL)])
		mesa.play(0, 0, 0)
		assert_eq([mesa.turn, mesa.direction], [caso[2], caso[3]], str(caso))


func test_com_o_sentido_invertido_pular_anda_para_tras() -> void:
	var mesa := _regra(4)
	mesa.direction = -1
	_por_na_mao(mesa, [_carta(10, VERMELHO, "skip"), _carta(1, AZUL)])
	var saiu := mesa.play(0, 0, 0)
	assert_eq([saiu["victim"], mesa.turn], [3, 2])


func test_quem_compra_perde_a_vez() -> void:
	for caso in [[2, 0], [3, 2], [4, 2]]:
		for carta in [_carta(12, VERMELHO, "draw2"), _carta(54, CURINGA, "wild4")]:
			var mesa := _regra(caso[0])
			_por_na_mao(mesa, [carta, _carta(1, AZUL)])
			var saiu := mesa.play(0, 0, AZUL)
			var quantas := 2 if carta.card_type == "draw2" else 4
			assert_eq([saiu["victim"], saiu["drew"]], [1, quantas])
			assert_eq(mesa.hands[1].size(), 7 + quantas)
			assert_eq(mesa.turn, caso[1])


func test_o_descarte_volta_ao_monte_igual_em_todos() -> void:
	var mesas := [_regra(3), _regra(3)]
	for mesa: UnoTable in mesas:
		while mesa.draw_pile.size() > 1:
			mesa.discard_pile.push(mesa.draw_pile.draw())
		var topo := mesa.discard_pile.peek()
		mesa.draw(0)
		assert_eq(mesa.draw(1), 1, "o monte acabou e o descarte voltou")
		assert_eq(mesa.discard_pile.size(), 1)
		assert_eq(mesa.discard_pile.peek(), topo, "a carta da mesa fica")
	assert_eq(_baralho(mesas[0]), _baralho(mesas[1]))


func test_sem_carta_para_comprar_nem_jogar_a_mesa_empata() -> void:
	var mesa := _regra(2)
	mesa.draw_pile.clear()
	_por_na_mao(mesa, [_carta(1, AZUL)])
	mesa.hands[1].clear()
	mesa.hands[1].add(_carta(5, AZUL))
	assert_eq(mesa.draw(0), 0)
	assert_false(mesa.stuck, "o outro ainda tem o cinco")
	assert_eq(mesa.turn, 1, "e a vez passou")
	mesa.hands[1].clear()
	mesa.hands[1].add(_carta(2, AZUL))
	mesa.draw(1)
	assert_true(mesa.stuck)


# ----------------------------------------------------------------------- cena

func test_a_jogada_daqui_viaja() -> void:
	var jogo := _cena(1, 3)
	assert_eq(jogo.table.count, 3)
	assert_eq(jogo._leques.map(func(l: Dictionary) -> int: return l["seat"]), [1, 2])
	assert_true(jogo.is_player_turn)
	_por_na_mao(jogo.mesa, [_carta(9, VERMELHO), _carta(1, AZUL)])
	jogo._net_mostrar()
	jogo._on_player_card_clicked(1)
	assert_true(NetworkManager.sent_moves.is_empty(), "azul um não entra no vermelho cinco")
	jogo._on_player_card_clicked(0)
	assert_eq(NetworkManager.sent_moves, [_lance(0, {"card": 0})] as Array[Dictionary])
	assert_eq(jogo.mesa.turn, 1)
	assert_false(jogo.is_player_turn)


func test_o_curinga_so_sai_da_mao_com_a_cor() -> void:
	var jogo := _cena(1, 3)
	_por_na_mao(jogo.mesa, [_carta(50, CURINGA, "wild"), _carta(1, AZUL)])
	jogo._net_mostrar()
	jogo._on_player_card_clicked(0)
	assert_true(jogo.color_picker_modal.visible)
	assert_true(NetworkManager.sent_moves.is_empty())
	assert_eq(jogo.mesa.hands[0].size(), 2, "nada mudou para os outros")
	jogo._on_color_chosen(AZUL)
	assert_eq(NetworkManager.sent_moves, [_lance(0, {"card": 0, "color": AZUL})] as Array[Dictionary])
	assert_eq([jogo.mesa.active_color, jogo.mesa.turn], [AZUL, 1])
	assert_false(jogo.color_picker_modal.visible)


func test_recusa_fora_da_vez_ilegal_e_malformado() -> void:
	var jogo := _cena(1, 3)
	NetworkManager._test_receive(_lance(1, {"draw": true}), 2)
	assert_eq(jogo.mesa.turn, 0, "a vez é daqui")
	jogo.mesa.turn = 1
	_por_na_mao(jogo.mesa, [_carta(1, AZUL), _carta(50, CURINGA, "wild"), _carta(9, VERMELHO)])
	jogo._net_mostrar()
	for ruim in [_lance(1, {"card": 0}), _lance(1, {"card": 1}), _lance(1, {"card": 1, "color": CURINGA}),
			_lance(1, {"card": 1, "color": 99}), _lance(1, {"card": 1, "color": "3"}), _lance(1, {"card": 3}),
			_lance(1, {"card": -1}), _lance(1, {"card": "2"}), _lance(1, {"draw": false}), _lance(1, {"draw": 1}),
			_lance(1, {}), {"t": "act", "seat": 1, "a": 5}, {}]:
		NetworkManager._test_receive(ruim, 2)
		assert_eq([jogo.mesa.turn, jogo.mesa.hands[1].size()], [1, 3], str(ruim))
	NetworkManager._test_receive(_lance(1, {"draw": true}), 3)
	assert_eq(jogo.mesa.turn, 1, "o lugar 3 não joga pelo 2")
	NetworkManager._test_receive(_lance(1, {"card": 1, "color": AZUL}), 2)
	assert_eq([jogo.mesa.turn, jogo.active_color], [2, AZUL])
	NetworkManager._test_receive(_lance(2, {"draw": true}), 3)
	assert_eq([jogo.mesa.turn, jogo.mesa.hands[2].size(), jogo.is_player_turn], [0, 8, true])


func test_a_maquina_assume_a_vez_de_quem_saiu() -> void:
	var jogo := _cena(2, 3)
	assert_false(jogo.is_player_turn)
	# Saiu quem abriu a sala, na vez dele: este aparelho vira o anfitrião.
	NetworkManager.players[0]["gone"] = true
	NetworkManager.host_seat = 2
	jogo._on_net_player_left(1)
	jogo._on_net_player_left(1)
	await wait_until(func() -> bool: return not NetworkManager.sent_moves.is_empty(), 5.0)
	assert_eq(NetworkManager.sent_moves[0]["seat"], 0)
	await wait_seconds(0.3)
	var da_cadeira := NetworkManager.sent_moves.filter(func(m: Dictionary) -> bool: return m["seat"] == 0)
	assert_eq(da_cadeira.size(), 1, "dois avisos rendem uma jogada só")


func test_o_resultado_diz_quem_venceu() -> void:
	var jogo := _cena(2, 2)
	_por_na_mao(jogo.mesa, [_carta(9, VERMELHO)])
	NetworkManager._test_receive(_lance(0, {"card": 0}), 1)
	assert_true(jogo.game_over)
	assert_string_contains(jogo.status_label.text, "Teste")
	NetworkManager._test_receive(_lance(1, {"draw": true}), 1)
	assert_eq(jogo.mesa.hands[1].size(), 7, "depois do fim nada entra")


func test_fora_da_rede_nada_muda() -> void:
	var jogo: Node = add_child_autofree(Cena.instantiate())
	assert_false(jogo.em_rede)
	assert_null(jogo.mesa)
	assert_eq([jogo.player_hand.size(), jogo.ai_hand.size()], [7, 7])
	jogo._on_btn_draw_pressed()
	assert_true(NetworkManager.sent_moves.is_empty())
