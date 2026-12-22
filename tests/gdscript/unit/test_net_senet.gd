extends GutTest

## Senet com outro aparelho: quem lança manda as varetas, e o passe e o lance
## extra saem iguais nos dois lados sem viajar.

const GameScene = preload("res://games/senet/SenetGame.tscn")


func after_each() -> void:
	NetworkManager.leave()


func _jogo(lugar: int) -> Node:
	NetworkManager._test_activate("senet", lugar)
	return add_child_autofree(GameScene.instantiate())


## So as pecas dadas ficam na mesa.
func _mesa(jogo: Node, pecas: Dictionary) -> void:
	for casa in range(1, 31):
		jogo.board[casa] = pecas.get(casa, 0)
	jogo._sync_pieces_3d()


func test_manda_as_varetas_e_a_peca() -> void:
	var jogo := _jogo(1)
	assert_true(jogo.em_rede and jogo._vez_humana(), "quem abriu a sala começa de ouro")
	assert_eq(jogo.status_label.text, tr("NET_YOUR_TURN"))
	jogo.btn_cast_sticks.pressed.emit()
	assert_eq(NetworkManager.sent_moves.size(), 1)
	var faces: int = NetworkManager.sent_moves[0]["sticks"]
	assert_eq(jogo.current_throw, jogo._ler_varetas(faces)["value"], "as varetas enviadas dão o mesmo lance")
	jogo._picker.target_tapped.emit(9)
	assert_eq(NetworkManager.sent_moves[1], {"from": 9})
	assert_eq(jogo.board[9 + jogo.current_throw], 1)


func test_na_vez_do_outro_nada_sai_daqui() -> void:
	var jogo := _jogo(2)
	assert_eq(jogo.status_label.text, tr("NET_THEIR_TURN") % "Teste")
	assert_true(jogo.btn_cast_sticks.disabled)
	jogo._on_btn_cast_sticks_pressed()
	assert_true(jogo.can_throw, "o convidado não lança pelo outro")
	NetworkManager._test_receive({"sticks": 3}, 1)
	jogo._on_square_clicked(9)
	assert_eq(jogo.board[9], 1, "nem move a peça dele")
	assert_eq(NetworkManager.sent_moves, [])


func test_recusa_lance_e_peca_que_nao_valem() -> void:
	var jogo := _jogo(2)
	for ruim: Variant in [-1, 16, 3.0, "3", null, [3]]:
		NetworkManager._test_receive({"sticks": ruim}, 1)
		assert_true(jogo.can_throw, "varetas %s" % [ruim])
	NetworkManager._test_receive({"from": 9}, 1)
	assert_eq(jogo.board[9], 1, "peça antes das varetas")
	NetworkManager._test_receive({"sticks": 3}, 1)
	assert_eq(jogo.current_throw, 2)
	NetworkManager._test_receive({"sticks": 15}, 1)
	assert_eq(jogo.current_throw, 2, "não lança duas vezes")
	var antes: Dictionary = jogo.board.duplicate()
	for ruim: Variant in [1, 2, 0, 31, 9.0, "9", null, Vector2i(9, 9)]:
		NetworkManager._test_receive({"from": ruim}, 1)
		assert_eq(jogo.board, antes, "peça %s" % [ruim])
	NetworkManager._test_receive({"from": 9}, 1)
	assert_eq(jogo.board[11], 1, "a jogada legal entra")
	assert_true(jogo._vez_humana(), "e com 2 a vez passa")
	assert_false(jogo.btn_cast_sticks.disabled)


func test_lance_extra_mantem_a_vez_do_outro() -> void:
	var jogo := _jogo(2)
	NetworkManager._test_receive({"sticks": 1}, 1)
	NetworkManager._test_receive({"from": 9}, 1)
	assert_false(jogo._vez_humana(), "com 1 ele lança de novo")
	assert_true(jogo.can_throw)
	assert_true(jogo.btn_cast_sticks.disabled)
	assert_eq(jogo.status_label.text, tr("NET_THEIR_TURN") % "Teste")


func test_sem_jogada_a_mesa_segura_a_fila_e_a_vez_passa_sozinha() -> void:
	var jogo := _jogo(2)
	_mesa(jogo, {30: 1, 1: 2})
	NetworkManager._test_receive({"sticks": 0}, 1)
	assert_true(jogo.net_busy(), "o lance fica à vista")
	assert_true(await wait_until(func() -> bool: return not jogo.net_busy(), 10.0))
	assert_false(jogo._vez_humana(), "o 5 sem jogada ainda dá outro lance")
	NetworkManager._test_receive({"sticks": 3}, 1)
	assert_true(await wait_until(func() -> bool: return not jogo.net_busy(), 10.0))
	assert_true(jogo._vez_humana(), "o 2 sem jogada passa a vez")
	assert_eq(NetworkManager.sent_moves, [], "sem ninguém mandar o passe")


func test_o_fim_diz_quem_venceu() -> void:
	for lugar in [1, 2]:
		var jogo := _jogo(lugar)
		_mesa(jogo, {30: 1, 1: 2})
		jogo.player_borne_off = 4
		jogo._lancar(jogo._ler_varetas(1))
		jogo._execute_move(1, 30, 31)
		assert_true(jogo.game_over)
		assert_eq(jogo.status_label.text, tr("RESULT_YOU_WIN") + " · 5/5 × 0/5" if lugar == 1
			else tr("NET_OPPONENT_WINS") % "Teste" + " · 0/5 × 5/5")


func test_a_queda_no_meio_do_passe_nao_mexe_mais_na_mesa() -> void:
	var jogo := _jogo(2)
	_mesa(jogo, {30: 1, 1: 2})
	NetworkManager._test_receive({"sticks": 3}, 1)
	NetworkManager._on_ended("lost")
	assert_true(jogo.game_over)
	await wait_seconds(1.2)
	assert_eq(jogo.status_label.text, tr("NET_CONNECTION_LOST"))
	jogo.restart_game()
	assert_false(jogo.em_rede, "e jogar de novo é no modo local")
	assert_true(jogo._vez_humana() and jogo.can_throw)
