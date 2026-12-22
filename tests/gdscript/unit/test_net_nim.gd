extends GutTest

## Nim com outro aparelho: a mesma mesa nos dois, sem desfazer nem dica, e a
## jogada de fora conferida antes de tirar peça.

const GameScene = preload("res://games/nim/NimGame.tscn")


func after_each() -> void:
	NetworkManager.leave()


func _jogo(lugar: int) -> Node:
	NetworkManager._test_activate("nim", lugar)
	return add_child_autofree(GameScene.instantiate())


func _parado(jogo: Node) -> bool:
	return await wait_until(func() -> bool: return not jogo.net_busy(), 20.0)


func test_manda_a_propria_jogada_e_recebe_a_do_outro() -> void:
	var jogo := _jogo(1)
	assert_true(jogo.em_rede and jogo._vez_daqui(), "quem abriu a sala começa")
	assert_string_starts_with(jogo.status_label.text, tr("NET_YOUR_TURN"))
	jogo._on_heap_selected(2)
	jogo._set_take_count(3)
	jogo.btn_confirm_move.pressed.emit()
	assert_eq(NetworkManager.sent_moves, [{"heap": 2, "take": 3}])
	assert_true(jogo.net_busy(), "com peça no ar a fila espera")
	assert_true(await _parado(jogo))
	assert_string_starts_with(jogo.status_label.text, tr("NET_THEIR_TURN") % "Teste")
	jogo._on_heap_selected(0)
	jogo._on_btn_confirm_move_pressed()
	assert_eq(NetworkManager.sent_moves.size(), 1, "fora da vez nada sai")
	NetworkManager._test_receive({"heap": 1, "take": 4}, 2)
	assert_true(await _parado(jogo))
	assert_eq(jogo.heaps, [3, 0, 2])
	assert_true(jogo._vez_daqui())


func test_recusa_fora_da_vez_ilegal_e_malformada() -> void:
	var jogo := _jogo(1)
	NetworkManager._test_receive({"heap": 0, "take": 1}, 2)
	assert_eq(jogo.heaps, [3, 4, 5], "fora da vez")
	jogo.current_turn = 2
	for ruim: Variant in [{}, {"heap": 0}, {"heap": 0, "take": 0}, {"heap": 0, "take": 4}, {"heap": -1, "take": 1},
			{"heap": 3, "take": 1}, {"heap": 0, "take": -2}, {"heap": 0, "take": 1.0}, {"heap": "0", "take": 1},
			{"heap": null, "take": null}, {"heap": [0], "take": 1}]:
		NetworkManager._test_receive(ruim, 2)
		assert_eq(jogo.heaps, [3, 4, 5], "%s" % [ruim])
	NetworkManager._test_receive({"heap": 0, "take": 3}, 2)
	assert_eq(jogo.heaps, [0, 4, 5], "a legal entra")


func test_em_rede_a_mesa_e_fixa_e_sem_botoes_de_ajuste() -> void:
	for lugar in [1, 2]:
		var jogo := _jogo(lugar)
		jogo.preset_name = "wide_5"
		jogo.is_misere = false
		jogo._start_new_game()
		assert_eq([jogo.heaps, jogo.is_misere], [[3, 4, 5], true], "nada da mesa local entra na rede")
		for botao: Button in [jogo.btn_undo, jogo.btn_hint, jogo.btn_rule_toggle,
				jogo.get_node("UI/Actions/Options")]:
			assert_false(botao.visible, "%s" % botao.name)


func test_quem_tira_a_ultima_perde() -> void:
	for lugar in [1, 2]:
		var jogo := _jogo(lugar)
		jogo.heaps.assign([1, 0, 0])
		jogo._execute_move_animated(0, 1, 1)
		assert_true(await _parado(jogo))
		assert_true(jogo.game_over)
		assert_string_starts_with(jogo.status_label.text,
			tr("NET_OPPONENT_WINS") % "Teste" if lugar == 1 else tr("RESULT_YOU_WIN"))


func test_a_queda_com_peca_no_ar_nao_anuncia_vencedor() -> void:
	var jogo := _jogo(2)
	jogo.heaps.assign([1, 0, 0])
	NetworkManager._test_receive({"heap": 0, "take": 1}, 1)
	NetworkManager._on_ended("lost")
	assert_true(await _parado(jogo))
	assert_eq(jogo.status_label.text, tr("NET_CONNECTION_LOST"))
	assert_true(jogo.vs_ai, "o cartão oferece a máquina, que é o modo da mesa")
	jogo.restart_game()
	assert_false(jogo.em_rede)
	assert_true(jogo.btn_undo.visible and jogo.btn_hint.visible, "e os botões voltam")
