extends GutTest

const GAME := preload("res://games/batalha_naval/BattleshipGame.tscn")
const Audio := preload("res://games/batalha_naval/NavalAudio.gd")
const HUD := preload("res://games/batalha_naval/NavalHUD.gd")
const Badge := preload("res://games/batalha_naval/ShipBadge.gd")
const Hull := preload("res://games/batalha_naval/NavalHull.gd")

var _sound: bool
var _motion: bool
var _level: int


func before_each() -> void:
	_sound = AudioManager.sound_enabled
	_motion = Quality3D.reduced_motion()
	_level = DifficultyManager.get_level("batalha_naval")


func after_each() -> void:
	AudioManager.sound_enabled = _sound
	Quality3D.set_reduced_motion(_motion)
	DifficultyManager.set_level("batalha_naval", _level)


func _battle() -> Node:
	var game: Node = add_child_autofree(GAME.instantiate())
	game._on_btn_random_pressed()
	game._on_btn_start_pressed()
	return game


func _release_outside(game: Node) -> void:
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.position = Vector2.ZERO
	game._input(release)


func test_cada_miniatura_corresponde_ao_conves_e_ao_navio_arrastado() -> void:
	var game: Node = add_child_autofree(GAME.instantiate())
	var regions: Array[Rect2] = []
	for i in BattleshipRules.SHIP_DEFS.size():
		var definition: Dictionary = BattleshipRules.SHIP_DEFS[i]
		var region := Badge.region(definition.name)
		assert_true(Rect2(Vector2.ZERO, Badge.ATLAS.get_size()).encloses(region))
		for prior in regions:
			assert_false(prior.intersects(region))
		regions.append(region)
		game._on_ficha_pressed(i)
		game._on_fleet_cell_clicked(i * 2, 5)
		assert_eq(game._fantasma.deck.region_rect, region)
		assert_false(game._fantasma.is_processing())
		game._on_fleet_cell_released(i * 2, 5)
		var hull: Hull = game._player_hull_nodes[i]
		assert_same(hull.deck.texture, Badge.ATLAS)
		assert_eq(hull.deck.region_rect, region)
		assert_eq(game._badges[i].ship.name, definition.name)
		assert_lt(hull.deck.scale.y * region.size.y * hull.deck.pixel_size, game.fleet_board.cell_size)
	assert_eq(game.player_grid.count_matching(1), 17)
	await wait_process_frames(1)


func test_balanco_e_impacto_respeitam_as_casas_e_param_ao_afundar() -> void:
	Quality3D.set_reduced_motion(false)
	var game: Node = add_child_autofree(GAME.instantiate())
	game._on_btn_random_pressed()
	var initial: Array = game.player_grid.cells.duplicate()
	var hull: Hull = game._player_hull_nodes[0]
	var origin: Vector3 = game._hull_geometry(game.fleet_board, game.player_ships[0]).center
	hull._process(0.55)
	assert_lt(hull.position.distance_to(origin), game.fleet_board.cell_size * 0.05)
	hull.impact(false)
	hull._process(0.06)
	assert_gt(absf(hull.rotation.x), 0.1)
	hull.impact(true)
	hull._process(1.0)
	assert_false(hull.is_processing())
	assert_eq(hull.deck.modulate, Hull.WRECK)
	assert_null(hull._foam)
	assert_eq(hull.position, origin)
	assert_eq(game.player_grid.cells, initial)
	await wait_process_frames(1)


func test_arrasto_preserva_a_ponta_segurada_e_nao_move_os_vizinhos() -> void:
	var game: Node = add_child_autofree(GAME.instantiate())
	game._on_btn_rotate_pressed()
	for col in [0, 2, 4, 6, 8]:
		game._on_fleet_cell_clicked(4, col)
		game._on_fleet_cell_released(4, col)
	var untouched: Node = game._player_hull_nodes[1]
	game._on_fleet_cell_clicked(2, 0)
	assert_true(game._vertical)
	assert_eq(game._preview[0], Vector2i(2, 0))
	game._on_fleet_cell_hovered(4, 1)
	assert_eq(game._preview[0], Vector2i(4, 1))
	game._on_fleet_cell_released(4, 1)
	assert_eq(game.player_ships.back().cells.back(), Vector2i(8, 1))
	assert_same(untouched, game._player_hull_nodes[0])
	assert_eq(game.player_grid.count_matching(1), 17)


func test_arrasto_invalido_ou_cancelado_restaura_a_frota() -> void:
	var game: Node = add_child_autofree(GAME.instantiate())
	game._on_btn_random_pressed()
	var initial: Array = game.player_grid.cells.duplicate()
	var a: Vector2i = game.player_ships[0].cells[0]
	var b: Vector2i = game.player_ships[1].cells[0]
	game._on_fleet_cell_clicked(a.x, a.y)
	_release_outside(game)
	assert_eq(game.player_grid.cells, initial)
	assert_false(game.btn_start.disabled)
	game._on_fleet_cell_clicked(a.x, a.y)
	game._on_fleet_cell_released(b.x, b.y)
	assert_eq(game.player_grid.cells, initial)
	assert_eq(game.player_ships.size(), 5)
	assert_eq(game._fleet_ghost.get_child_count(), 0)
	assert_false(game.btn_start.disabled)


func test_girar_duas_vezes_nao_desloca_navio_de_tamanho_par() -> void:
	var game: Node = add_child_autofree(GAME.instantiate())
	game._on_ficha_pressed(1)
	game._on_fleet_cell_hovered(4, 5)
	var original: Array = game._preview.duplicate()
	game._on_btn_rotate_pressed()
	game._on_btn_rotate_pressed()
	assert_eq(game._preview, original)


func test_mira_aceita_correcao_e_cancelamento_e_bloqueia_segundo_disparo() -> void:
	var game := _battle()
	game._begin_aim(0, 0)
	game._aim(9, 9)
	assert_string_contains(game.status_label.text, "J10")
	game.radar_board.picker.mouse_exited.emit()
	assert_eq(game.radar_board._sea.get_shader_parameter("target"), Vector2(9, 9))
	_release_outside(game)
	assert_eq(game.radar_board._sea.get_shader_parameter("target"), Vector2(-1, -1))
	game._release_aim(9, 9)
	assert_eq(game._radar_marks.get_child_count(), 0)
	game._begin_aim(0, 0)
	game._release_aim(9, 9)
	game._on_radar_cell_clicked(0, 0)
	assert_true(game.ai_grid.get_cell(0, 0) in [0, 1])
	assert_true(game.ai_grid.get_cell(9, 9) in [2, 3])
	assert_eq(game._radar_marks.get_child_count(), 1)
	assert_false(game.is_player_turn)
	game._on_fleet_cell_clicked(0, 0)
	assert_eq(game.status_label.text, tr("BATTLESHIP_FIRING") % "J10")
	await wait_until(func(): return game.is_player_turn, 5.0)
	assert_eq(game.ai_memoria.tiros.size(), 1)
	assert_eq(game._fleet_marks.get_child_count(), 1)
	assert_string_contains(game._hud._outgoing.text, "J10")
	assert_false(game._hud._incoming.text.is_empty())
	game._on_radar_cell_clicked(9, 9)
	assert_true(game.is_player_turn)
	assert_eq(game._radar_marks.get_child_count(), 1)
	assert_eq(game.status_label.text, tr("BATTLESHIP_ALREADY_SHOT"))


func test_perder_o_foco_cancela_arrasto_e_disparo_sem_gastar_a_vez() -> void:
	var game: Node = add_child_autofree(GAME.instantiate())
	game._on_btn_random_pressed()
	var pos: Vector2i = game.player_ships[0].cells.front()
	game._on_fleet_cell_clicked(pos.x, pos.y)
	game.fleet_board.picker.mouse_exited.emit()
	assert_eq(game._fleet_ghost.get_child_count(), 1)
	game._cancel_gesture()
	assert_eq(game._fleet_ghost.get_child_count(), 0)
	assert_eq(game.player_grid.count_matching(1), 17)
	game._on_btn_start_pressed()
	game._begin_aim(5, 2)
	game._cancel_gesture()
	game._release_aim(5, 2)
	assert_true(game.is_player_turn)
	assert_eq(game._radar_marks.get_child_count(), 0)
	await wait_process_frames(1)


func test_reinicio_cancela_o_contra_ataque_e_os_marcadores() -> void:
	watch_signals(GameEventBus)
	var game := _battle()
	assert_signal_emit_count(GameEventBus, "match_started", 1)
	game._on_radar_cell_clicked(1, 2)
	await wait_until(func(): return not game._hud._outgoing.text.is_empty(), 2.0)
	game.restart_game()
	game._on_btn_random_pressed()
	game._on_btn_start_pressed()
	assert_signal_emit_count(GameEventBus, "match_started", 2)
	await wait_seconds(1.3)
	assert_true(game.is_player_turn)
	assert_eq(game.player_grid.count_matching(1), 17)
	assert_true(game.ai_memoria.tiros.is_empty())
	assert_eq(game._fleet_marks.get_child_count(), 0)
	assert_eq(game._radar_marks.get_child_count(), 0)
	assert_eq(game._hud._outgoing.text, "")


func test_sem_movimento_o_impacto_e_imediato_e_a_frota_oculta_permanece_oculta() -> void:
	Quality3D.set_reduced_motion(true)
	var game := _battle()
	for hull in game._player_hull_nodes.values():
		assert_false(hull.is_processing())
		assert_null(hull._foam)
	var ship: Dictionary = game.ai_ships[0]
	var pos: Vector2i = ship.cells[0]
	game._on_radar_cell_clicked(pos.x, pos.y)
	assert_eq(ship.hits, 1)
	assert_eq(game._radar_wrecks.get_child_count(), 0)
	assert_eq(game._radar_marks.get_child(0).get_child_count(), 1, "sem projétil, onda ou gotas")
	assert_true(game._radar_marks.get_child(0)._mark.visible)
	assert_eq(game.status_label.text, tr("BATTLESHIP_HIT"))
	assert_false(game.radar_board._sea.get_shader_parameter("motion"))
	await wait_process_frames(1)


func test_ultimo_impacto_encerra_sem_resposta_e_permite_reiniciar_apos_fechar_cartao() -> void:
	var game := _battle()
	var last: Vector2i = game.ai_ships.back().cells.back()
	for ship in game.ai_ships:
		for cell in ship.cells:
			if cell != last:
				BattleshipRules.register_shot(game.ai_grid, cell, game.ai_ships)
	game._on_radar_cell_clicked(last.x, last.y)
	await wait_until(func(): return game.result_panel.is_showing(), 5.0)
	assert_true(game.game_over)
	assert_true(game._result_reported)
	assert_true(game.ai_memoria.tiros.is_empty())
	assert_true(game._hud._ships.back().sunk)
	game.result_panel.dismiss()
	assert_true(game.btn_restart.is_visible_in_tree())
	game.restart_game()
	assert_eq(game.fase, game.Fase.POSICIONANDO)
	assert_false(game.game_over)
	assert_false(game._result_reported)
	assert_false(game._hud._ships.back().sunk)
	assert_true(game.player_ships.is_empty())
	await wait_process_frames(1)


func test_afundar_o_ultimo_navio_aliado_encerra_sem_devolver_o_turno() -> void:
	var game := _battle()
	var last: Vector2i = game.player_ships.back().cells.back()
	for ship in game.player_ships:
		for cell in ship.cells:
			if cell != last:
				BattleshipRules.register_shot(game.player_grid, cell, game.player_ships)
	game.is_player_turn = false
	game._fire_ai(last)
	await wait_until(func(): return game.player_ships.back().sunk and not game._hud._incoming.text.is_empty(), 2.0)
	assert_eq(game.status_label.text, tr("BATTLESHIP_LAST_LOSS") % tr(game.player_ships.back().name))
	assert_false(game.is_player_turn)
	await wait_until(func(): return game.result_panel.is_showing(), 3.0)
	assert_true(game.game_over)
	assert_true(game._result_reported)
	assert_eq(game.status_label.text, tr("BATTLESHIP_LOSE"))
	game._on_radar_cell_clicked(1, 2)
	assert_eq(game._radar_marks.get_child_count(), 0)


func test_disparo_fora_do_mapa_nao_altera_a_grade_nem_o_turno() -> void:
	var game := _battle()
	var initial: Array = game.ai_grid.cells.duplicate()
	for cell in [Vector2i(-1, 0), Vector2i(0, -1), Vector2i(10, 9), Vector2i(9, 10)]:
		game._on_radar_cell_clicked(cell.x, cell.y)
	assert_eq(game.ai_grid.cells, initial)
	assert_true(game.is_player_turn)
	assert_eq(game._radar_marks.get_child_count(), 0)
	await wait_process_frames(1)


func test_audio_tem_envelope_sem_corte_e_respeita_silencio() -> void:
	var audio: Audio = add_child_autofree(Audio.new())
	for cue in Audio.Cue.values():
		var stream := Audio.sound(cue)
		assert_same(stream, Audio.sound(cue))
		var bytes := stream.data
		assert_eq(bytes.decode_s16(0), 0)
		assert_lt(absi(bytes.decode_s16(bytes.size() - 2)), 50)
		var peak := 0
		for i in range(0, bytes.size(), 2):
			peak = maxi(peak, absi(bytes.decode_s16(i)))
		assert_between(peak, 1800, 30000, "sinal audível sem saturação")
	AudioManager.sound_enabled = false
	audio.play(Audio.Cue.CANNON)
	assert_null(audio._voices[0].stream)
	AudioManager.sound_enabled = true
	audio.play(Audio.Cue.CANNON, true)
	assert_same(audio._voices[0].stream, Audio.sound(Audio.Cue.CANNON))
	assert_lt(audio._voices[0].pitch_scale, 1.0)
	audio.stop()
	assert_false(audio._voices[0].playing)


func test_mapas_cabem_sem_reserva_invisivel_e_a_mira_coincide_com_as_cem_casas() -> void:
	for size in [Vector2i(720, 960), Vector2i(720, 1280), Vector2i(720, 1600), Vector2i(1280, 720), Vector2i(960, 720)]:
		var viewport := SubViewport.new()
		viewport.size = size
		viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		add_child_autofree(viewport)
		var game := GAME.instantiate()
		viewport.add_child(game)
		await wait_process_frames(3)
		game._on_btn_random_pressed()
		game._on_btn_start_pressed()
		game._hud.record(false, Vector2i(9, 9), true, {"name": "SHIP_DESTROYER"})
		game._hud.record(true, Vector2i(9, 9), true, {"name": "SHIP_DESTROYER"})
		await wait_process_frames(3)
		var cam: Camera3D = game.env_3d.camera
		# Simula o espaço que uma legenda mais longa ocupava antes de trocar o idioma.
		game._hud._enemy.size.x += 40
		game._hud.arrange(cam, game.radar_board, game.fleet_board, game._wide)
		var bands: Vector2 = game.measure_hud_bands()
		assert_lt(bands.y, 40.0, "rodapé liberado na batalha")
		var bounds := Rect2(0, bands.x, size.x, size.y - bands.x - bands.y)
		var radar: Rect2 = game._hud._bounds(cam, game.radar_board)
		var fleet: Rect2 = game._hud._bounds(cam, game.fleet_board)
		assert_true(bounds.encloses(radar), str(size))
		assert_true(bounds.encloses(fleet), str(size))
		assert_false(radar.intersects(fleet))
		assert_false(game._hud._enemy.get_rect().intersects(game._hud._outgoing.get_rect()))
		assert_false(game._hud._ally.get_rect().intersects(game._hud._incoming.get_rect()))
		if size == Vector2i(720, 1280):
			assert_gt(radar.size.x, 560.0, "o radar ocupa a maior parte da largura")
		for r in 10:
			for c in 10:
				var board: Board3D = game.radar_board
				var point := cam.unproject_position(board.to_global(board.get_cell_position_3d(r, c)))
				assert_eq(game.radar_board.screen_cell(cam, point), Vector2i(r, c), HUD.coordinate(Vector2i(r, c)))
