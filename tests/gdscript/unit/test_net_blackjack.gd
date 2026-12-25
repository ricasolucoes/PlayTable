extends GutTest

## 21 em rede: várias mãos contra a mesma banca, uma pessoa por vez.

const GAME := preload("res://games/blackjack/BlackjackGame.tscn")
const Mesa := preload("res://games/blackjack/BlackjackTable.gd")

var _motion: bool


func before_each() -> void:
	_motion = Quality3D.reduced_motion()
	Quality3D.set_reduced_motion(true)


func after_each() -> void:
	NetworkManager.leave()
	Quality3D.set_reduced_motion(_motion)


## O baralho que distribui `mãos` e depois `compras`, nesta ordem. A última mão
## é a da banca.
func _baralho(maos: Array, compras: Array = []) -> Deck:
	var ordem: Array = []
	for volta in 2:
		for mao in maos:
			ordem.append(mao[volta])
	ordem.append_array(compras)
	var deck := Deck.new()
	ordem.reverse()
	for valor in ordem:
		deck.add_card(Card.new(valor, Card.Suit.SPADES))
	return deck


func _mesa(maos: Array, compras: Array = []) -> Mesa:
	return Mesa.new(maos.size() - 1, _baralho(maos, compras))


func _motivos(mesa: Mesa) -> Array:
	return range(mesa.hands.size()).map(func(i: int) -> String: return mesa.result(i)["reason"])


# --------------------------------------------------------------- a mesa sem cena

func test_a_vez_segue_as_cadeiras_e_a_banca_fecha() -> void:
	var mesa := _mesa([[10, 6], [10, 9], [9, 3], [10, 6]], [8, 9, 5])
	assert_eq(mesa.turn, 0)
	assert_null(mesa.hit(1), "fora da vez")
	assert_false(mesa.stand(2), "fora da vez")
	assert_not_null(mesa.hit(0))
	assert_eq(mesa.turn, 1, "24 estoura e passa a vez")
	assert_false(mesa.dealer_draws(), "a banca espera todos")
	assert_true(mesa.stand(1))
	mesa.hit(2)
	assert_eq(mesa.turn, -1, "com 21 não há o que pedir")
	assert_true(mesa.dealer_draws())
	mesa.dealer_hit()
	assert_false(mesa.dealer_draws())
	assert_eq(_motivos(mesa), ["player_bust", "dealer_higher", "push"])
	assert_eq(mesa.state_key(0, true), "BLACKJACK_SEAT_BUST")
	assert_eq(mesa.state_key(1, true), "BLACKJACK_SEAT_LOSE")
	assert_eq(mesa.state_key(2, true), "BLACKJACK_SEAT_PUSH")


func test_natural_nao_joga_e_a_banca_so_compra_por_quem_depende_dela() -> void:
	var mesa := _mesa([[1, 13], [10, 6], [10, 6]], [10])
	assert_eq(mesa.turn, 1, "o natural pula a vez")
	mesa.hit(1)
	assert_eq(mesa.turn, -1)
	assert_false(mesa.dealer_draws(), "um natural e um estouro já estão decididos")
	assert_eq(_motivos(mesa), ["blackjack", "player_bust"])


func test_natural_da_banca_encerra_antes_da_primeira_carta() -> void:
	var mesa := _mesa([[1, 13], [10, 9], [1, 12]])
	assert_eq(mesa.turn, -1)
	assert_false(mesa.dealer_draws())
	assert_eq(_motivos(mesa), ["push", "dealer_blackjack"])


func test_cinco_maos_ate_o_estouro_cabem_num_baralho() -> void:
	for semente in 40:
		var deck := Deck.create_standard_52()
		var rng := RandomNumberGenerator.new()
		rng.seed = semente
		MatchSync.shuffle_with(deck.cards, rng)
		var mesa := Mesa.new(5, deck)
		while mesa.turn >= 0:
			assert_not_null(mesa.hit(mesa.turn))
		while mesa.dealer_draws():
			mesa.dealer_hit()
		var usadas := mesa.dealer.size()
		for mao in mesa.hands:
			usadas += mao.size()
		assert_eq(usadas + deck.size(), 52)


# ----------------------------------------------------------------------- a cena

## Abre a cena no lugar pedido com uma mesa marcada. A distribuição da cena usa
## a semente da sala, então a mesa conhecida entra logo depois dela.
func _partida(lugar: int, maos: Array, compras: Array = []) -> Node:
	NetworkManager._test_activate("blackjack", lugar, maos.size() - 1)
	var jogo: Node = add_child_autofree(GAME.instantiate())
	jogo.match_table = _mesa(maos, compras)
	jogo.player_hand = jogo.match_table.hands[lugar - 1]
	jogo.dealer_hand = jogo.match_table.dealer
	await wait_until(func() -> bool: return not jogo.net_busy() or jogo.game_over, 5.0)
	return jogo


func _parada(cadeira: int, pedir: Variant = false) -> Dictionary:
	return {"t": "act", "seat": cadeira, "a": {"hit": pedir}}


func test_dois_aparelhos_dao_as_mesmas_cartas() -> void:
	var vistas: Array = []
	for lugar in [1, 3]:
		NetworkManager._test_activate("blackjack", lugar, 3)
		var jogo: Node = add_child_autofree(GAME.instantiate())
		vistas.append(jogo.match_table.hands.map(func(mao: CardHand) -> Dictionary: return mao.to_dict()))
		assert_eq(jogo.player_hand, jogo.match_table.hands[lugar - 1])
		assert_eq(jogo._others.get_child_count(), 2, "as outras duas pessoas")
	assert_eq(vistas[0], vistas[1])


func test_manda_a_propria_jogada_e_espera_os_outros() -> void:
	var jogo := await _partida(1, [[10, 2], [10, 7], [10, 7]], [5])
	assert_eq(jogo.status_label.text, tr("NET_YOUR_TURN"))
	jogo._on_btn_hit_pressed()
	assert_true(jogo.net_busy(), "a carta ainda está chegando")
	await wait_until(func() -> bool: return not jogo.net_busy(), 5.0)
	jogo._on_btn_stand_pressed()
	assert_eq(NetworkManager.sent_moves, [_parada(0, true), _parada(0)])
	assert_eq(jogo.player_hand.size(), 3)
	assert_eq(jogo.status_label.text, tr("NET_THEIR_TURN") % jogo.net_name(2))
	assert_true(jogo.btn_hit.disabled)
	jogo._on_btn_hit_pressed()
	assert_eq(NetworkManager.sent_moves.size(), 2, "fora da vez não sai nada")


func test_recusa_jogada_de_fora_da_vez_de_outra_pessoa_ou_malformada() -> void:
	var jogo := await _partida(3, [[10, 2], [10, 7], [10, 7], [10, 7]], [5])
	for ruim in [[_parada(1), 2], [_parada(0), 2], [_parada(2), 3], [_parada(9), 1], [_parada(-1), 1],
			[_parada(0, "sim"), 1], [_parada(0, 1), 1], [_parada(0, null), 1],
			[{"t": "act", "seat": "0", "a": {"hit": true}}, 1], [{"t": "act", "seat": [0], "a": {}}, 1],
			[{"t": "act", "seat": 0, "a": 5}, 1], [{"t": "act", "seat": 0}, 1], [{}, 1]]:
		NetworkManager._test_receive(ruim[0], ruim[1])
	assert_eq(jogo.match_table.turn, 0)
	assert_eq(jogo.match_table.hands[0].size(), 2)
	assert_true(jogo.btn_hit.disabled, "a vez é do lugar 1")
	NetworkManager._test_receive(_parada(0, true), 1)
	assert_eq(jogo.match_table.hands[0].size(), 3)
	assert_true(jogo.net_busy())


func test_quem_sai_para_e_a_mesa_continua() -> void:
	var jogo := await _partida(1, [[10, 9], [10, 2], [10, 3], [10, 8]])
	jogo._on_btn_stand_pressed()
	NetworkManager._on_seat_left(3, 1)
	await wait_process_frames(3)
	assert_eq(jogo.match_table.turn, 1, "a vez continua com o lugar 2")
	NetworkManager._on_seat_left(2, 1)
	await wait_until(func() -> bool: return jogo.game_over, 8.0)
	assert_eq(jogo.match_table.hands[1].size(), 2, "quem saiu não compra")
	assert_eq(jogo.match_table.hands[2].size(), 2)
	assert_eq(jogo.status_label.text, tr("BLACKJACK_YOU_WIN_ROUND"))
	jogo.restart_game()
	assert_eq(jogo.match_table.hands.size(), 3, "a distribuição não muda com a saída")
	assert_false(jogo._others.visible, "ninguém mais para mostrar")


func test_empate_com_a_banca_fecha_em_rede_sem_mexer_na_escada() -> void:
	watch_signals(GameEventBus)
	var jogo := await _partida(1, [[10, 8], [10, 7], [10, 8]])
	jogo._on_btn_stand_pressed()
	NetworkManager._test_receive(_parada(1), 2)
	await wait_until(func() -> bool: return jogo.game_over, 8.0)
	var resultado: Dictionary = get_signal_parameters(GameEventBus, "match_completed")[1]
	assert_eq(resultado["mode"], "online")
	assert_true(resultado["draw"])
	assert_false(resultado["win"])
	assert_false(resultado.has("difficulty_delta"), "a escada nao conta em rede")


func test_as_maos_dos_outros_cabem_e_sao_legiveis_no_telefone() -> void:
	# Fila com muita gente, lugares ao lado da crupiê e tela deitada.
	for caso in [[Vector2i(720, 1280), 5], [Vector2i(720, 1280), 3], [Vector2i(1280, 720), 6]]:
		var viewport := SubViewport.new()
		viewport.size = caso[0]
		viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		add_child_autofree(viewport)
		NetworkManager._test_activate("blackjack", 1, caso[1])
		NetworkManager.players[1]["name"] = "Maximiliana Albuquerque"
		var jogo: Node = GAME.instantiate()
		viewport.add_child(jogo)
		await wait_process_frames(6)
		var fila: Control = jogo._others
		assert_eq(fila.get_child_count(), caso[1] - 1)
		for i in fila.get_child_count():
			var lugar := fila.get_child(i) as Control
			var area := lugar.get_global_rect()
			var onde := "%s, lugar %d: %s" % [caso, i, area]
			assert_true(Rect2(Vector2.ZERO, caso[0]).encloses(area), onde)
			assert_false(area.intersects(jogo.status_label.get_global_rect()), "cobre o estado: " + onde)
			for lado in 2:
				assert_false(area.intersects(jogo.stage.hand_area(lado)), "cobre a mão: " + onde)
			for j in i:
				assert_false(area.intersects(fila.get_child(j).get_global_rect()), "cobre o vizinho: " + onde)
			var rotulos := lugar.find_children("*", "Label", true, false).filter(
				func(l: Label) -> bool: return l.visible)
			assert_gte(rotulos.size(), 2, "nome e soma")
			for rotulo: Label in rotulos:
				assert_gte(rotulo.get_theme_font_size("font_size"), 26)
				assert_true(area.encloses(rotulo.get_global_rect()), "texto fora do lugar: " + onde)
		# As mãos ficam entre a borda da mesa e os botões, com as cartas dentro.
		for lado in 2:
			var mao: Rect2 = jogo.stage.hand_area(lado)
			assert_lte(mao.end.y, jogo.btn_hit.get_global_rect().position.y)
			for carta: Control in jogo.stage._hands[lado]:
				assert_true(mao.grow(1.0).encloses(Rect2(jogo.stage.global_position + carta.spot.position, carta.spot.size)))
		NetworkManager.leave()


func test_a_sala_que_cai_no_meio_devolve_o_botao_de_recomecar() -> void:
	var jogo := await _partida(1, [[10, 5], [10, 6], [10, 7]])
	assert_false(jogo.btn_restart.visible)
	NetworkManager._on_ended("host_left")
	await wait_process_frames(3)
	assert_true(jogo.game_over)
	assert_true(jogo.btn_restart.visible, "da para jogar contra a banca")
	assert_true(jogo.btn_hit.disabled and jogo.btn_stand.disabled)
