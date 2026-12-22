extends GutTest

const GAME := preload("res://games/poker/PokerGame.tscn")
const Gesture := preload("res://games/poker/HoldemGesture.gd")
const Kind := Gesture.Kind

var game
var viewport: SubViewport
var blocked: bool
var levels: Dictionary
var profile: String
var motion_setting: int


func before_each() -> void:
	# Uma mão real passa pela carteira. Isole a partida do perfil e das conquistas.
	motion_setting = Quality3D._reduced_motion
	blocked = GameEventBus.is_blocking_signals()
	GameEventBus.set_block_signals(true)
	levels = DifficultyManager._levels.duplicate(true)
	profile = "user://test_poker_%d_%d" % [Time.get_ticks_usec(), randi()]
	assert_true(WalletService.use_profile(profile))
	viewport = add_child_autofree(SubViewport.new())
	viewport.size = Vector2i(720, 1280)
	viewport.own_world_3d = true
	game = GAME.instantiate()
	viewport.add_child(game)
	await wait_process_frames(3)


func after_each() -> void:
	Quality3D._reduced_motion = motion_setting
	GameEventBus.set_block_signals(blocked)
	SaveManager.set_setting(DifficultyManager.SAVE_KEY, levels)
	DifficultyManager.reload()
	WalletService.use_profile("")
	var path := ProjectSettings.globalize_path(profile)
	if not DirAccess.dir_exists_absolute(path):
		return
	for file in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(file))
	DirAccess.remove_absolute(path)


func _touch(start: Vector2, end: Vector2, cancel := false) -> void:
	var down := InputEventScreenTouch.new()
	down.position = start
	down.pressed = true
	viewport.push_input(down, true)
	if start != end:
		var drag := InputEventScreenDrag.new()
		drag.position = end
		drag.relative = end - start
		viewport.push_input(drag, true)
	var up := InputEventScreenTouch.new()
	up.position = end
	up.canceled = cancel
	viewport.push_input(up, true)


func _tap_button(button: Button) -> void:
	assert_true(button.is_visible_in_tree())
	assert_false(button.disabled)
	var pos := button.get_global_rect().get_center()
	_touch(pos, pos)
	await wait_process_frames(3)


func test_holdem_deals_in_order_and_ai_completes_one_hand() -> void:
	var table = game.holdem
	assert_true(table.visible)
	Quality3D._reduced_motion = 0
	DifficultyManager._levels["poker"] = 3
	table.bot._rng.seed = 761
	seed(24)
	table.deal.pressed.emit()
	assert_true(table.felt.dealing)
	assert_true(table.call_bet.disabled)
	var poses := {}
	var order: Array[int] = []
	for tick in 110:
		if not table.felt.dealing:
			break
		var before: Array = table.felt.visible_hands.duplicate()
		table.felt._process(0.042)
		poses[table.felt.pose] = true
		for i in 5:
			if before[i] != table.felt.visible_hands[i]:
				order.append(i)
	assert_eq(poses.size(), 6)
	assert_eq(order, table.game.order + table.game.order)
	assert_true(table._can_act())
	assert_eq(table.felt.visible_hands, [2, 2, 2, 2, 2])
	await _tap_button(table.raise_bet)
	assert_eq(int(table.slider.value), 4)
	await _tap_button(table.plus)
	assert_eq(int(table.slider.value), 5)
	assert_true(game.voltar_do_aparelho())
	await wait_process_frames(3)
	assert_false(table.raise_row.visible)
	assert_eq(table.game.pot(), 3)
	var seen := {}
	var rivals := {}
	for step in 140:
		if table.game.finished:
			break
		if table.felt.dealing:
			table.felt._process(6)
		elif table._can_act():
			seen[table.game.street] = true
			await _tap_button(table.call_bet)
		else:
			if table.game.actor >= 1:
				rivals[table.game.actor] = true
			table._process(1)
	assert_eq(rivals.size(), 4)
	assert_true(table.game.finished)
	assert_eq(seen.size(), 4)
	assert_true(table.game.showdown)
	assert_eq(table.felt.visible_board, 5)
	assert_eq(WalletService.revision(), 1)
	var previous: int = table.game.seats[0].stack
	await wait_process_frames(4)
	assert_eq(table.game.seats[0].stack, previous)
	await _tap_button(table.deal)
	assert_eq(table.game.number, 2)
	assert_eq(table.game.button, 3)
	assert_false(game._result_reported)


func test_holdem_raise_all_in_and_fold_controls_are_exclusive() -> void:
	var table = game.holdem
	await _tap_button(table.deal)
	table.felt._process(6)
	await _tap_button(table.raise_bet)
	await _tap_button(table.all_in)
	assert_eq(int(table.slider.value), 100)
	await _tap_button(table.confirm)
	assert_eq(table.game.seats[0].stack, 0)
	assert_eq(table.game.pot(), 103)
	assert_false(table.raise_row.visible)
	assert_true(table.fold.disabled)
	table._play("fold")
	assert_false(table.game.seats[0].folded)
	assert_eq(WalletService.revision(), 0)


func test_rules_pause_dealing_and_fold_keeps_the_bots_playing() -> void:
	Quality3D._reduced_motion = 0
	var table = game.holdem
	await _tap_button(table.deal)
	game.show_rules()
	var frame: float = table.felt._elapsed
	var blind: Gesture = table.felt.gestures[table.game.big]
	var hand_time := blind.time
	await wait_process_frames(4)
	assert_eq(table.felt._elapsed, frame)
	assert_eq(blind.time, hand_time)
	assert_true(game.voltar_do_aparelho())
	await wait_process_frames(4)
	assert_eq(table.process_mode, Node.PROCESS_MODE_INHERIT)
	table.felt._process(6)
	await _tap_button(table.fold)
	assert_true(table.game.seats[0].folded)
	for step in 140:
		if table.game.finished:
			break
		if table.felt.dealing:
			table.felt._process(6)
		else:
			table._process(1)
	assert_true(table.game.finished)
	assert_false(table.game.winners.has(0))
	assert_eq(WalletService.revision(), 1)


func test_rivals_peek_after_the_second_card_and_release_objects_from_empty_hands() -> void:
	Quality3D._reduced_motion = 0
	var table = game.holdem
	var felt = table.felt
	table.deal.pressed.emit()
	var peeks := {}
	for tick in 130:
		felt._process(0.05)
		for i in range(1, 5):
			var motion: Gesture = felt.gestures[i]
			if motion.frame() == 3 and not peeks.has(i):
				assert_eq(felt.visible_hands[i], 2)
				assert_eq(motion.lift(), 1.0)
				peeks[i] = tick
	assert_eq(peeks.keys(), [3, 4, 1, 2])
	assert_true(table._can_act())
	table._play("call")
	assert_true(table.game.act(1, "fold"))
	table._after_action(1)
	var fold: Gesture = felt.gestures[1]
	felt._process(0.45)
	assert_eq(fold.frame(), 10)
	assert_eq(fold.lift(), 1.0)
	assert_eq(fold.flight(), 0.0)
	felt._process(0.1)
	assert_eq(fold.frame(), 11)
	assert_gt(fold.flight(), 0.0)
	assert_false(table.game.showdown)
	assert_true(table.game.act(2, "raise", 8))
	table._after_action(2)
	var bet: Gesture = felt.gestures[2]
	felt._process(0.35)
	assert_eq(bet.frame(), 6)
	assert_eq(bet.flight(), 0.0)
	felt._process(0.1)
	assert_eq(bet.frame(), 7)
	assert_gt(bet.flight(), 0.0)
	assert_eq(fold.flight(), 1.0)
	felt._process(1.0)
	assert_eq(bet.frame(), 0)
	assert_eq(bet.remaining_flight(), 0.0)
	assert_eq(table.game.pot(), 13)


func test_ai_showdown_celebrates_the_winner_and_resets_every_seat() -> void:
	Quality3D._reduced_motion = 0
	var table = game.holdem
	var felt = table.felt
	DifficultyManager._levels["poker"] = 3
	table.bot._rng.seed = 761
	seed(48)
	table.deal.pressed.emit()
	for tick in 900:
		if table.game.finished:
			break
		if table._can_act():
			table._play("call")
		table._process(0.04)
		felt._process(0.04)
	assert_true(table.game.showdown)
	assert_eq(table.game.winners, [2])
	assert_eq(table.game.pot(), 400)
	assert_true(table.game.seats[1].folded)
	assert_eq(felt.gestures[1].frame(), 0)
	assert_eq(felt.gestures[2].kind, Kind.WIN)
	assert_eq(felt.gestures[3].kind, Kind.LOSS)
	assert_eq(felt.gestures[4].kind, Kind.LOSS)
	felt._process(1.05)
	assert_eq(felt.gestures[2].frame(), 13)
	assert_eq(felt.gestures[3].frame(), 15)
	assert_eq(felt.gestures[4].frame(), 15)
	assert_eq(WalletService.revision(), 1)
	table._start()
	assert_true(felt.dealing)
	assert_eq(felt._award_time, 1.0)
	for motion in felt.gestures:
		assert_true(motion.kind in [Kind.REST, Kind.BET])


func test_reduced_motion_keeps_split_results_and_skips_card_and_chip_flights() -> void:
	Quality3D._reduced_motion = 1
	var table = game.holdem
	var felt = table.felt
	table.deal.pressed.emit()
	felt._process(0.5)
	assert_eq(felt.visible_hands, [2, 2, 2, 2, 2])
	table._play("call")
	assert_true(table.game.act(1, "fold"))
	table._after_action(1)
	for motion in felt.gestures:
		assert_false(motion.moving())
		assert_eq(motion.remaining_flight(), 0.0)
	# Isole a reação ao saldo de três participantes de potes diferentes.
	for i in range(2, 5):
		table.game.seats[i].paid = 20
		table.game.seats[i].prize = [20, 35, 5][i - 2]
	felt.show_result()
	assert_eq(felt.gestures[2].kind, Kind.DRAW)
	assert_eq(felt.gestures[3].kind, Kind.WIN)
	assert_eq(felt.gestures[4].kind, Kind.LOSS)
	assert_eq(felt._award_time, 1.0)
	assert_false(felt.is_processing())
