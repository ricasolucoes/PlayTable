extends GutTest

## Batalha Naval em rede: as frotas se cruzam antes do primeiro tiro, e cada
## tiro recebido passa pelas mesmas regras do tiro daqui.

const GAME := preload("res://games/batalha_naval/BattleshipGame.tscn")

## Cinco navios deitados, um por linha.
const FROTA := [
	[Vector2i(0, 0), false], [Vector2i(1, 0), false], [Vector2i(2, 0), false],
	[Vector2i(3, 0), false], [Vector2i(4, 0), false]]

var _motion: bool


func before_each() -> void:
	_motion = Quality3D.reduced_motion()
	Quality3D.set_reduced_motion(true)


func after_each() -> void:
	NetworkManager.leave()
	Quality3D.set_reduced_motion(_motion)


func _sala(lugar: int) -> Node:
	NetworkManager._test_activate("batalha_naval", lugar)
	return add_child_autofree(GAME.instantiate())


func _batalha(lugar: int) -> Node:
	var jogo := _sala(lugar)
	jogo._on_btn_random_pressed()
	jogo._on_btn_start_pressed()
	_receber(3 - lugar, {"t": "fleet", "ships": FROTA})
	NetworkManager.sent_moves.clear()
	return jogo


func _receber(de_quem: int, carga: Dictionary) -> void:
	NetworkManager._test_receive(carga, de_quem)


func _frota_com(indice: int, navio: Variant) -> Array:
	var frota := FROTA.duplicate(true)
	frota[indice] = navio
	return frota


func test_a_frota_viaja_e_chega_igual() -> void:
	var grid := BattleshipRules.create_empty_grid()
	var frota := BattleshipRules.place_all_ships_random(grid)
	var copia := BattleshipRules.create_empty_grid()
	var chegou := BattleshipRules.fleet_from_wire(BattleshipRules.fleet_to_wire(frota), copia)
	assert_eq(copia.cells, grid.cells)
	for i in frota.size():
		assert_eq(chegou[i]["name"], frota[i]["name"])
		assert_eq(chegou[i]["cells"], frota[i]["cells"])


func test_frota_ilegal_ou_malformada_e_recusada() -> void:
	var grid := BattleshipRules.create_empty_grid()
	assert_eq(BattleshipRules.fleet_from_wire(FROTA, grid).size(), 5, "navios encostados valem")
	var ruins := {
		"nada": null,
		"texto": "frota",
		"navio a menos": FROTA.slice(1),
		"navio a mais": FROTA + [[Vector2i(6, 0), false]],
		"em cima de outro": _frota_com(4, [Vector2i(3, 2), false]),
		"fora do mapa": _frota_com(0, [Vector2i(0, 6), false]),
		"antes do mapa": _frota_com(0, [Vector2i(-1, 0), true]),
		"sem direção": _frota_com(0, [Vector2i(0, 0)]),
		"tipo errado": _frota_com(0, ["0", 0]),
		"navio que não é lista": _frota_com(0, 7),
	}
	for nome in ruins:
		assert_eq(BattleshipRules.fleet_from_wire(ruins[nome], grid), [], nome)


func test_quem_termina_primeiro_manda_a_frota_e_espera() -> void:
	var jogo := _sala(1)
	jogo._on_btn_random_pressed()
	jogo._on_btn_start_pressed()
	assert_eq(jogo.fase, jogo.Fase.ESPERANDO)
	assert_eq(jogo.status_label.text, tr("BATTLESHIP_WAIT_FLEET") % "Teste")
	assert_eq(NetworkManager.sent_moves, [
		{"t": "fleet", "ships": BattleshipRules.fleet_to_wire(jogo.player_ships)}])
	var pronta: Array = jogo.player_grid.cells.duplicate()
	jogo._on_btn_random_pressed()
	jogo._on_fleet_cell_clicked(0, 0)
	jogo._on_fleet_cell_released(9, 9)
	assert_eq(jogo.player_grid.cells, pronta, "a frota enviada não muda mais")
	_receber(2, {"t": "fleet", "ships": _frota_com(4, [Vector2i(3, 2), false])})
	assert_eq(jogo.fase, jogo.Fase.ESPERANDO, "frota ilegal não começa a batalha")
	_receber(2, {"t": "fleet", "ships": FROTA})
	assert_eq(jogo.fase, jogo.Fase.BATALHA)
	assert_true(jogo.is_player_turn, "o lugar 1 atira primeiro")
	assert_eq(jogo.status_label.text, tr("NET_YOUR_TURN"))


func test_a_frota_que_chega_antes_fica_guardada_e_escondida() -> void:
	var jogo := _sala(2)
	_receber(1, {"t": "fleet", "ships": FROTA})
	assert_eq(jogo.fase, jogo.Fase.POSICIONANDO)
	assert_string_contains(jogo.level_label.text, "Teste")
	jogo._on_btn_random_pressed()
	jogo._on_btn_start_pressed()
	assert_eq(jogo.fase, jogo.Fase.BATALHA)
	assert_false(jogo.is_player_turn)
	assert_eq(jogo.status_label.text, tr("NET_THEIR_TURN") % "Teste")
	assert_eq(jogo._radar_marks.get_child_count(), 0)
	assert_eq(jogo._radar_wrecks.get_child_count(), 0)


func test_o_tiro_daqui_viaja_e_passa_a_vez_mesmo_acertando() -> void:
	var jogo := _batalha(1)
	jogo._begin_aim(4, 0)
	jogo._release_aim(4, 0)
	assert_eq(NetworkManager.sent_moves, [{"t": "shot", "at": Vector2i(4, 0)}])
	assert_eq(jogo.ai_grid.get_cell(4, 0), 3)
	assert_false(jogo.is_player_turn)
	assert_true(jogo.net_busy(), "a resposta espera o resultado sair da tela")
	jogo._on_radar_cell_clicked(4, 1)
	assert_eq(NetworkManager.sent_moves.size(), 1, "um tiro por vez")
	await wait_until(func() -> bool: return not jogo.net_busy(), 5.0)
	assert_eq(jogo.status_label.text, tr("NET_THEIR_TURN") % "Teste")
	assert_eq(jogo._fleet_marks.get_child_count(), 0, "a máquina não responde em rede")


func test_o_tiro_do_outro_so_vale_na_vez_dele_e_uma_vez_por_casa() -> void:
	var jogo := _batalha(2)
	var antes: Array = jogo.player_grid.cells.duplicate()
	for ruim in [null, "A1", 3, Vector2i(-1, 0), Vector2i(10, 0), Vector2(1, 1), [1, 1]]:
		_receber(1, {"t": "shot", "at": ruim})
	assert_eq(jogo.player_grid.cells, antes)
	assert_false(jogo.net_busy())
	_receber(1, {"t": "shot", "at": Vector2i(5, 5)})
	assert_true(jogo.net_busy())
	await wait_until(func() -> bool: return jogo.is_player_turn, 5.0)
	assert_true(jogo.player_grid.get_cell(5, 5) in [2, 3])
	_receber(1, {"t": "shot", "at": Vector2i(6, 6)})
	assert_true(jogo.player_grid.get_cell(6, 6) in [0, 1], "fora da vez")
	jogo._on_radar_cell_clicked(9, 9)
	await wait_until(func() -> bool: return not jogo.net_busy(), 5.0)
	_receber(1, {"t": "shot", "at": Vector2i(5, 5)})
	assert_false(jogo.net_busy(), "casa repetida")


func test_o_ultimo_navio_encerra_com_o_resultado_de_cada_lado() -> void:
	var jogo := _batalha(1)
	for navio in jogo.ai_ships:
		for casa in navio["cells"]:
			if casa != Vector2i(4, 1):
				BattleshipRules.register_shot(jogo.ai_grid, casa, jogo.ai_ships)
	jogo._on_radar_cell_clicked(4, 1)
	await wait_until(func() -> bool: return jogo.game_over, 5.0)
	assert_eq(jogo.status_label.text, tr("RESULT_YOU_WIN"))
	assert_false(jogo.net_busy())

	NetworkManager.restart_received.emit()
	assert_eq(jogo.fase, jogo.Fase.POSICIONANDO)
	assert_true(jogo.ai_ships.is_empty(), "a revanche espera outra frota")


func test_a_queda_no_meio_do_tiro_nao_vira_resultado() -> void:
	var jogo := _batalha(2)
	_receber(1, {"t": "shot", "at": Vector2i(5, 5)})
	NetworkManager.peer_left.emit()
	assert_true(jogo.game_over)
	var aviso: String = jogo.status_label.text
	await wait_seconds(0.5)
	assert_false(jogo.is_player_turn)
	assert_eq(jogo.status_label.text, aviso)
	NetworkManager.leave()
	jogo.restart_game()
	assert_false(jogo.em_rede)
	assert_eq(jogo.ai_ships.size(), 5, "sozinho, joga contra a máquina")
