extends GutTest

var _motion: bool
var _balance: int
var _viewport: SubViewport
var _game


func before_each() -> void:
	_motion = Quality3D.reduced_motion()
	_balance = WalletService.balance()
	Quality3D.set_reduced_motion(true)
	_viewport = SubViewport.new()
	_viewport.size = Vector2i(720, 1280)
	_viewport.handle_input_locally = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child_autofree(_viewport)


func after_each() -> void:
	Quality3D.set_reduced_motion(_motion)
	assert_eq(WalletService.balance(), _balance)


func _mount(id: String) -> void:
	var game := GameCatalog.find_by_id(id)
	assert_not_null(game)
	_game = (load(game.scene_path) as PackedScene).instantiate()
	_viewport.add_child(_game)
	await wait_process_frames(5)
	assert_eq(_game.game_id, id)
	assert_false(_game.state.is_empty())
	assert_false(_game.rules().is_empty())


func _tap(id: String) -> void:
	var b := _game.find_child(id, true, false) as Button
	assert_not_null(b, id)
	if not b:
		return
	assert_false(b.disabled, id)
	assert_true(b.is_visible_in_tree(), id)
	var point := b.get_global_rect().get_center()
	assert_true(_viewport.get_visible_rect().has_point(point), "%s at %s" % [id, point])
	for down in [true, false]:
		var event := InputEventScreenTouch.new()
		event.position = point
		event.pressed = down
		_viewport.push_input(event)
		await wait_process_frames(1)
	await wait_process_frames(4)


func test_ace_tracks_every_swap_then_reveals_and_advances() -> void:
	await _mount("onde_esta_as")
	var order: Array = _game.state.start.duplicate()
	for pair: Array in _game.state.swaps:
		var temp: int = order[pair[0]]
		order[pair[0]] = order[pair[1]]
		order[pair[1]] = temp
		# Cada troca é uma decisão distinta no mesmo botão.
		await wait_seconds(0.32)
		await _tap("Next")
	for i in 3:
		assert_false(_game._cards[i].up)
		assert_eq(_game._cards[i].face, order[i])
	await _tap(_game._cards[order.find(0)].name)
	assert_eq(_game.state.hits, 1)
	assert_eq(_game.state.order, order)
	await _tap("Next")
	assert_eq(_game.state.round, 2)


func test_animated_ace_cannot_be_selected_mid_shuffle() -> void:
	Quality3D.set_reduced_motion(false)
	await _mount("onde_esta_as")
	await _tap("Next")
	assert_null(_game.state.pick)
	for card in _game._cards:
		assert_true(card.disabled)
	if WalletService.animations_enabled():
		await wait_until(func(): return _game._choosing, 6.0)
	else:
		for i in range(1, _game.state.swaps.size()):
			await wait_seconds(0.32)
			await _tap("Next")
	assert_true(_game._choosing)
	await _tap(_game._cards[0].name)
	await wait_until(func(): return _game._advance.visible, 2.0)
	assert_eq(_game.state.pick, 0)
	for i in 3:
		assert_true(_game._cards[i].up)
		assert_eq(_game._cards[i].face, _game.state.order[i])


func test_purrinha_reveals_after_guess_and_rotates_first_player() -> void:
	await _mount("purrinha")
	await _tap("hide1")
	assert_eq(_game.state.own, 1)
	assert_null(_game.state.hidden)
	await _tap("guess3")
	assert_true(_game.state.revealed)
	assert_eq(_game.state.hidden[0], 1)
	await _tap("Next")
	await _tap("hide0")
	assert_eq(_game.state.first, 1)
	for i in [1, 2]:
		var choice := _game.find_child("guess%d" % _game.state.guesses[i], true, false) as Button
		assert_true(choice.disabled)


func test_dice_six_rounds_reveal_simultaneously_and_restart() -> void:
	await _mount("batalha_dados")
	for n in range(1, 7):
		assert_eq(_game.state.round, n)
		assert_null(_game.state.picks)
		assert_eq(_game._dice[0].current_value, _game.state.dice[0])
		assert_eq(_game._dice[1].current_value, _game.state.dice[1])
		await _tap("Face%d" % n)
		assert_eq(_game.state.picks[0], n)
		assert_eq(_game.state.picks.size(), 3)
		assert_eq(_game.state.finished, n == 6)
		await _tap("Next")
	assert_eq(_game.state.round, 1)
	assert_eq(_game.state.score, [0, 0, 0])


func test_stop_private_input_timeout_and_category_review() -> void:
	await _mount("stop")
	await _tap("Start2")
	await _tap("Ready")
	var letter: String = _game.state.letter
	_game._entries[0].text = letter + "ana"
	_game._deadline = 0
	await wait_process_frames(5)
	assert_eq(_game.state.stage, "pass")
	assert_false(_game.state.has("answers"))
	# O prazo foi encurtado artificialmente. Simule a entrega ao próximo jogador.
	await wait_seconds(0.32)
	await _tap("Ready")
	assert_eq(_game._entries[0].text, "")
	assert_eq(_game.state.letter, letter)
	_game._entries[0].text = letter + "ana"
	# O teclado do telefone não pode cobrir o último campo.
	_game._entries[3].grab_focus()
	_game._reserve_keyboard(700.0)
	await wait_process_frames(6)
	assert_lte(_game._entries[3].get_global_rect().end.y, 1280.0 - 700.0)
	_game._reserve_keyboard(0.0)
	# Dois toques no mesmo ponto em menos de 300 ms contam como um só.
	await wait_seconds(0.32)
	await _tap("Submit")
	assert_eq(_game.state.answers[1].points, 5)
	await _tap("Review1")
	assert_eq(_game.state.answers[0].points, 10)
	for i in 4:
		await wait_seconds(0.32)
		assert_eq(int(_game.state.category), i)
		await _tap("Confirm")
		if i == 0:
			var next := _game.find_child("Confirm", true, false) as Button
			var point := next.get_global_rect().get_center()
			for down in [true, false]:
				var event := InputEventScreenTouch.new()
				event.position = point
				event.pressed = down
				_viewport.push_input(event)
			assert_eq(int(_game.state.category), 1)
	assert_eq(_game.state.scores, [10, 0])
	await wait_seconds(0.32)
	await _tap("Next")
	assert_eq(_game.state.round, 2)
