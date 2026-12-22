extends GutTest

const GAME := preload("res://games/roleta_americana/RouletteGame.tscn")
const Pointer := preload("res://tests/gdscript/integration/pointer_events.gd")
const CLASSIC := preload("res://games/caminho_numerico/NumberPathGame.tscn")
const Wheel := preload("res://games/roleta_americana/RouletteWheel.gd")
var _profile: String
var _viewport: SubViewport
var _old_motion: bool
var _old_animations: bool
var _game


func before_each() -> void:
	_profile = "user://test_roulette_%d_%d" % [Time.get_ticks_usec(), randi()]
	assert_true(WalletService.use_profile(_profile))
	_old_motion = WalletService.preference("reduced_motion")
	_old_animations = WalletService.preference("animations")
	WalletService.set_preference("reduced_motion", true)
	var classic := CLASSIC.instantiate()
	add_child(classic)
	WalletService.prepare_result(classic, {"win": true, "score": 9900, "level": 1})
	WalletService.finish_result(classic)
	classic.free()
	assert_true(WalletService.accept_notice())
	_viewport = SubViewport.new()
	_viewport.size = Vector2i(720, 1280)
	_viewport.handle_input_locally = true
	_viewport.gui_embed_subwindows = false
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child_autofree(_viewport)
	_game = GAME.instantiate()
	_viewport.add_child(_game)
	await wait_process_frames(4)
	assert_false(_game.table.locked)


func after_each() -> void:
	WalletService.set_preference("reduced_motion", _old_motion)
	WalletService.set_preference("animations", _old_animations)
	WalletService.use_profile("")
	var path := ProjectSettings.globalize_path(_profile)
	for file in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(file))
	DirAccess.remove_absolute(path)


func _tap(point: Vector2) -> void:
	for down in [true, false]:
		var event := InputEventScreenTouch.new()
		event.position = point
		event.pressed = down
		_viewport.push_input(event)
		await wait_process_frames(1)


func _button(id: String) -> void:
	var button := _game.find_child(id, true, false) as Button
	assert_not_null(button, id)
	if button:
		await _tap(button.get_global_rect().get_center())
		await wait_process_frames(3)


func _pick(id: String) -> void:
	await _tap(_game.table.get_global_transform_with_canvas() * _game.table.bet_position(id))


func test_roleta_rapida_sem_movimento_intermediario(finger = use_parameters([-1, 0])) -> void:
	var chip: Control = _game.find_child("Chip10", true, false)
	var table = _game.table
	var number: Vector2 = table.global_position + table.bet_position("17")
	Pointer.press(_viewport, chip.get_global_rect().get_center(), finger)
	Pointer.press(_viewport, number, finger, false)
	assert_eq(_game.bets, {"17": 10})
	Pointer.press(_viewport, number, finger)
	Pointer.press(_viewport, table.global_position + table.bet_position("red"), finger, false)
	assert_eq(_game.bets, {"red": 10})
	assert_eq(_game.total, 10)


func test_drag_chip_from_strip_to_felt_once_per_gesture() -> void:
	var from: Vector2 = _game.find_child("Chip10", true, false).get_global_rect().get_center()
	var table = _game.table
	var zero: Vector2 = table.global_position + table.bet_position("00")
	var corner: Vector2 = table.global_position + table.bet_position("1-2-4-5")
	Pointer.drag(_viewport, from, zero, 2)
	assert_eq(_game.bets, {"00": 10})
	Pointer.drag(_viewport, from, corner, -1)
	assert_eq(_game.bets, {"00": 10, "1-2-4-5": 10})
	Pointer.drag(_viewport, from, corner, 1, true)
	Pointer.drag(_viewport, from, Vector2(2, 2), -1)
	assert_eq(_game.total, 20)
	_game.undo()
	assert_eq(_game.bets, {"00": 10})
	Pointer.press(_viewport, from, 2)
	Pointer.move(_viewport, from, corner, 2)
	_game._tick(17000)
	Pointer.press(_viewport, corner, 2, false)
	assert_eq(_game.bets, {"00": 10})


func test_arrasto_horizontal_da_faixa_nao_aposta_e_mouse_funciona_apos_toque() -> void:
	var start: Vector2 = _game.find_child("Chip50", true, false).get_global_rect().get_center()
	Pointer.drag(_viewport, start, start + Vector2.LEFT * 100, 1)
	await wait_process_frames(3)
	assert_gt(_game._strip.scroll_horizontal, 0)
	Pointer.drag(_viewport, start, start + Vector2.RIGHT * 100, -1)
	await wait_process_frames(3)
	assert_eq(_game._strip.scroll_horizontal, 0)
	assert_eq(_game.total, 0)


func test_mover_aposta_ja_colocada_preserva_total_e_desfazer() -> void:
	var table = _game.table
	var start: Vector2 = table.global_position + table.bet_position("red")
	var end: Vector2 = table.global_position + table.bet_position("black")
	_game.place("red")
	_game.place("red")
	_game.place("black")
	Pointer.drag(_viewport, start, end, 3)
	assert_eq(_game.bets, {"black": 3})
	assert_eq(_game.total, 3)
	_game.undo()
	assert_eq(_game.bets, {"red": 2, "black": 1})
	assert_eq(_game.total, 3)
	# Dois eventos consecutivos, sem movimento intermediário em um quadro lento.
	Pointer.press(_viewport, start, -1)
	Pointer.press(_viewport, end, -1, false)
	assert_eq(_game.bets, {"black": 3})
	assert_eq(_game.total, 3)


func test_todas_as_posicoes_aceitam_arrasto_de_ficha_com_mouse_e_toque() -> void:
	var start: Vector2 = _game.find_child("Chip1", true, false).get_global_rect().get_center()
	var original := WalletService.balance()
	for id in WalletService.bet_options():
		var end: Vector2 = _game.table.global_position + _game.table.bet_position(id)
		for finger in [-1, 2]:
			Pointer.drag(_viewport, start, end, finger)
			var expected := {}
			expected[id] = 1
			assert_eq(_game.bets, expected, "%s · %d" % [id, finger])
			_game.undo()
	assert_eq(_game.total, 0)
	assert_eq(WalletService.balance(), original)


func test_touch_edit_confirm_repeat_and_recover_round() -> void:
	var original := WalletService.balance()
	assert_true(_game.find_child("Chip500", true, false).disabled)
	assert_true(_game.find_child("Chip1", true, false).selected)
	await _pick("00")
	await _pick("00")
	assert_eq(_game.bets, {"00":2})
	await _button("Undo")
	assert_eq(_game.bets, {"00":1})
	await _button("Clear")
	assert_eq(_game.total, 0)
	await _button("Chip50")
	await _pick("1-2-4-5")
	assert_eq(_game.bets, {"1-2-4-5":50})
	assert_eq(WalletService.balance(), original)
	var revision := WalletService.revision()
	assert_null(_game.find_child("Spin", true, false))
	_game._tick(16999)
	assert_false(_game._busy())
	assert_eq(WalletService.revision(), revision)
	_game._tick(17000)
	assert_true(_game._busy())
	assert_eq(_game._message.text, tr("ROULETTE_CLOSED"))
	assert_eq(WalletService.revision(), revision + 1)
	assert_eq(_game.total, 50)
	_game._tick(20000)
	var receipt: Dictionary = WalletService.history()[0]
	assert_eq(receipt.stake, 50)
	assert_eq(receipt.balance, original - 50 + receipt.payout)
	assert_eq(_game.wheel._pocket, receipt.pocket)
	assert_eq(_game.table._winner, receipt.pocket)
	assert_eq(WalletService.spin(receipt.bets, revision), receipt)
	assert_eq(WalletService.statistics().rounds, 1)
	assert_true(WalletService.use_profile(_profile))
	assert_eq(WalletService.history()[0], receipt)
	assert_eq(WalletService.balance(), receipt.balance)
	_game._tick(24000)
	assert_eq(_game.total, 0)
	await _button("Repeat")
	assert_eq(_game.bets, receipt.bets)
	assert_eq(WalletService.revision(), revision + 1)
	await _button("Undo")
	assert_eq(_game.total, 0)
	await _button("History")
	assert_true(_game.has_node("CasinoPanel"))
	await _button("ClosePanel")
	assert_false(_game.has_node("CasinoPanel"))


func test_real_animation_blocks_changes_after_no_more_bets_and_survives_exit() -> void:
	WalletService.set_preference("reduced_motion", false)
	WalletService.set_preference("animations", true)
	_game.place("red")
	_game._tick(10000)
	assert_false(_game._busy())
	_game._tick(17000)
	assert_true(_game._busy())
	_game._tick(17040)
	_game.place("black")
	_game.clear()
	_game.undo()
	assert_eq(_game.bets, {"red":1})
	assert_eq(WalletService.statistics().rounds, 1)
	var result: Dictionary = WalletService.history().front()
	_game.free()
	await wait_process_frames(2)
	assert_true(WalletService.use_profile(_profile))
	_game = GAME.instantiate()
	_viewport.add_child(_game)
	assert_eq(_game._last.pocket, result.pocket)
	assert_eq(_game.total, 0)
	assert_eq(WalletService.balance(), result.balance)
	assert_eq(WalletService.statistics().rounds, 1)


func test_spectator_sees_new_round_without_wallet_movement() -> void:
	var revision := WalletService.revision()
	_game._tick(20000)
	assert_has(Wheel.ORDER, _game.wheel._pocket)
	assert_eq(_game._recent.get_child_count(), 1)
	_game._tick(24000)
	assert_false(_game._busy())
	assert_eq(_game.total, 0)
	assert_eq(WalletService.revision(), revision)


func test_keyboard_and_large_targets_for_small_intersections() -> void:
	await _button("Bets")
	await _button("Type9")
	await _button("Position1-2-4-5")
	assert_eq(_game.bets, {"1-2-4-5":1})
	assert_false(_game.has_node("CasinoPanel"))
	_game.table.grab_focus()
	for key in [KEY_RIGHT, KEY_ENTER]:
		var event := InputEventKey.new()
		event.keycode = key
		event.pressed = true
		_viewport.push_input(event)
		await wait_process_frames(1)
	assert_eq(_game.total, 2)
	assert_ne(_game.table.accessibility_name, "")
	await _button("Settings")
	assert_true(_game.has_node("CasinoPanel"))
	await _button("ClosePanel")
	assert_eq(_game.total, 2)


func test_all_touch_areas_and_controls_survive_resize() -> void:
	var valid := WalletService.bet_options()
	assert_eq(valid.size(), 161)
	for size in [Vector2i(720,1280), Vector2i(720,960), Vector2i(720,1620),
			Vector2i(1024,1366), Vector2i(1280,720), Vector2i(1440,850), Vector2i(3072,1280)]:
		_viewport.size = size
		await wait_process_frames(4)
		var rect := Rect2(Vector2.ZERO, Vector2(size))
		var table: Rect2 = _game.table.get_global_rect()
		assert_gte(table.size.y, 140.0)
		for item in [_game._header, _game.table, _game._actions, _game._message, _game._recent,
				_game._total, _game.wheel, _game._strip]:
			var bounds: Rect2 = item.get_global_rect()
			assert_true(rect.encloses(bounds), "%s %s %s" % [size, item.name, bounds])
			if item != _game.table:
				assert_false(bounds.intersects(table), "%s %s %s" % [size, item.name, bounds])
		for id in valid:
			var point: Vector2 = _game.table.bet_position(id)
			assert_eq(_game.table.bet_at(point), id, "%s %s" % [size, id])
		for button in _game.find_children("*", "Button", true, false):
			assert_true(button.text != "" or button.accessibility_name != "", button.name)
			assert_gte(minf(button.size.x, button.size.y), 88.0, button.name)


func test_wheel_matches_business_rules_and_every_landing() -> void:
	assert_eq(Wheel.ORDER, WalletService._config.pockets)
	for pocket in Wheel.ORDER:
		_game.wheel.render_time(20000, pocket, true)
		var radians: float = _game.wheel._rotor + Wheel.ORDER.find(pocket) * Wheel.STEP
		assert_almost_eq(radians, _game.wheel._ball, 0.0001, pocket)
		assert_eq(_game.wheel._pocket, pocket)
		_game.wheel.render_time(23000, pocket, false)
		assert_eq(_game.wheel._rotor, 0.0)
		assert_almost_eq(_game.wheel._ball, Wheel.ORDER.find(pocket) * Wheel.STEP, 0.0001, pocket)


func test_fichas_recolhidas_seguem_a_tabela_de_pagamento() -> void:
	var pockets := {36: 1, 18: 2, 12: 3, 9: 4, 7: 5, 6: 6, 3: 12, 2: 18}
	var options := WalletService.bet_options()
	for id: String in options:
		var covered := Wheel.ORDER.filter(func(pocket: String) -> bool: return _game.table.covers(id, pocket))
		assert_eq(covered.size(), pockets[int(options[id])], id)
	assert_true(_game.table.covers("column3", "36"))
	assert_true(_game.table.covers("dozen1", "12"))
	assert_false(_game.table.covers("even", "00"))
	assert_false(_game.table.covers("0-1", "00"))


func test_bola_chega_sem_saltos_na_casa_sorteada() -> void:
	for pocket in Wheel.ORDER:
		_game.wheel.render_time(16990, "", true)
		var angle: float = _game.wheel._ball
		var radius: float = _game.wheel._radius
		for ms in range(17000, 20010, 10):
			_game.wheel.render_time(ms, pocket, true)
			var moved := absf(angle_difference(angle, _game.wheel._ball))
			if moved > 0.12 or absf(radius - _game.wheel._radius) > 0.03:
				fail_test("%s salta em %d ms" % [pocket, ms])
				return
			angle = _game.wheel._ball
			radius = _game.wheel._radius
	pass_test("bola contínua nas 38 casas")


func test_animacao_recolhe_fichas_sem_mexer_na_carteira() -> void:
	WalletService.set_preference("reduced_motion", false)
	WalletService.set_preference("animations", true)
	_game.set_process(false)
	_game._refresh()
	_game.place("red")
	_game.place("17")
	assert_eq(_game.bets, {"red": 1, "17": 1})
	_game._tick(17000)
	var balance := WalletService.balance()
	_game._tick(20000)
	_game._tick(20950)
	assert_true(_game._collected)
	await wait_seconds(1.2)
	assert_eq(_game.table._shown("red"), 0)
	assert_eq(_game.table._shown("17"), 0)
	assert_eq(WalletService.balance(), balance)
	_game._tick(24000)
	assert_eq(_game.bets, {})
	_game.place("red")
	await wait_seconds(0.6)
	assert_eq(_game.table._shown("red"), 1)


func test_rotor_and_ball_move_in_opposite_directions_until_cutoff() -> void:
	var wheel = _game.wheel
	wheel.render_time(8000, "", true)
	assert_false(wheel._visible_ball)
	wheel.render_time(11000, "", true)
	var rotor: float = wheel._rotor
	var ball: float = wheel._ball
	wheel.render_time(11100, "", true)
	assert_true(wheel._visible_ball)
	assert_gt(wheel._rotor, rotor)
	assert_lt(wheel._ball, ball)
	assert_eq(wheel._pocket, "")
	wheel.render_time(18000, "00", true)
	assert_eq(wheel._pocket, "")
	wheel.render_time(20000, "00", true)
	assert_eq(wheel._pocket, "00")


func test_invalid_stakes_unknown_combination_and_wrong_revision() -> void:
	var rev := WalletService.revision()
	for bad in [{"00":-10}, {"1":0}, {"1":10.5}, {"1":true}, {"red":"10"}, {0:10},
			{"1-5":10}, {"1":0.5}, {"0":1000}, {"1":10, "red":1000}]:
		assert_eq(WalletService.spin(bad, rev), {})
	assert_eq(WalletService.spin({"1":10}, rev + 1), {})
	assert_eq(WalletService.revision(), rev)
	assert_eq(WalletService.history(), [])
	assert_eq(WalletService.statistics().spent, 0)
