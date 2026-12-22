extends GutTest

const GAME := preload("res://games/video_poker/VideoPokerGame.tscn")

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


func _deal() -> void:
	game.btn_action.pressed.emit()
	await wait_until(func(): return game.game_phase == "hold", 2.0)
	assert_eq(game.game_phase, "hold")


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


func test_suits_on_table_match_the_hand() -> void:
	await _deal()
	for i in 5:
		var face := CardTable3D.face_of(game.player_hand.cards[i])
		assert_eq(game.cards_3d[i].rank, face[0])
		assert_eq(game.cards_3d[i].suit, face[1])


func test_royal_flush_pays_once_and_next_round_keeps_its_stake() -> void:
	await _deal()
	assert_eq(game.chips, 95)
	for i in 5:
		game.player_hand.cards[i] = Card.new(10 + i, Card.Suit.HEARTS)
	game.hud.hold.pressed.emit()
	assert_eq(game.held_cards.count(true), 5)
	assert_eq(game.btn_action.text, tr("POKER_CONFIRM"))
	game.btn_action.pressed.emit()
	await wait_until(func(): return not game.btn_action.disabled, 2.0)
	assert_eq(game.chips, 4095)
	assert_true(game._result_reported)
	assert_eq(game.deck.cards.size(), 47)
	assert_eq(WalletService.revision(), 0, "o cassino não rende moeda por partida")
	await _deal()
	assert_eq(game.chips, 4090)
	assert_false(game._result_reported)
	assert_eq(game.held_cards.count(true), 0)


func test_tap_drag_and_cancel_only_exchange_unmarked_cards() -> void:
	await _deal()
	var original: Array = game.player_hand.cards.duplicate()
	var first: Vector2 = game._picker.screen_of(0)
	var third: Vector2 = game._picker.screen_of(2)
	var last: Vector2 = game._picker.screen_of(4)
	_touch(first, third, true)
	_touch(first, Vector2(360, 200))
	assert_eq(game.held_cards.count(true), 0)
	_touch(third, first)
	assert_eq(game.held_cards.count(true), 3)
	_touch(last, last)
	assert_eq(game.held_cards.count(true), 4)
	assert_true(game.hud.markers[4].visible)
	game.btn_action.pressed.emit()
	game._on_btn_action_pressed()
	assert_eq(game.chips, 95)
	await wait_until(func(): return game.game_phase == "result", 2.0)
	assert_eq(game.game_phase, "result")
	assert_eq(game.deck.cards.size(), 46)
	assert_eq(WalletService.revision(), 0, "o cassino não rende moeda por partida")
	for i in 5:
		if i == 3:
			assert_false(original.has(game.player_hand.cards[i]))
		else:
			assert_same(game.player_hand.cards[i], original[i])


func test_pay_table_tracks_stake_and_does_not_change_selection() -> void:
	game.hud.get_node("Stakes/Chip10").pressed.emit()
	game.btn_action.pressed.emit()
	game._on_btn_action_pressed()
	assert_eq(game.chips, 90)
	await wait_until(func(): return game.game_phase == "hold", 2.0)
	var pos: Vector2 = game._picker.screen_of(1)
	_touch(pos, pos)
	game.hud.prizes.pressed.emit()
	await wait_process_frames(3)
	assert_true(game.hud.sheet.visible)
	assert_eq(game.hud._rows.size(), 9)
	assert_eq(game.hud._rows["POKER_HAND_ROYAL_FLUSH"].get_child(2).text, "8000")
	assert_true(viewport.get_visible_rect().encloses(game.hud._close.get_global_rect()))
	_touch(pos, pos)
	game._on_btn_action_pressed()
	assert_true(game.voltar_do_aparelho())
	assert_false(game.hud.sheet.visible)
	assert_true(game.held_cards[1])
	assert_eq(game.game_phase, "hold")
	assert_eq(game.current_bet, 10)


func test_no_credit_after_loss_until_player_asks_for_refill() -> void:
	game.hud.get_node("Stakes/Chip100").pressed.emit()
	await _deal()
	assert_eq(game.chips, 0)
	for i in 5:
		game.player_hand.cards[i] = Card.new(2 + 2 * i, Card.Suit.CLUBS if i == 0 else Card.Suit.HEARTS)
	game.hud.hold.pressed.emit()
	game.btn_action.pressed.emit()
	await wait_until(func(): return game.game_phase == "result", 2.0)
	assert_eq(game.chips, 0)
	assert_true(game.btn_bet_plus.disabled)
	assert_eq(game.btn_action.text, tr("POKER_REFILL"))
	game.btn_action.pressed.emit()
	assert_eq(game.game_phase, "bet")
	assert_eq(game.chips, 50)
	assert_eq(game.current_bet, 5)
	assert_eq(WalletService.revision(), 0, "o cassino não rende moeda por partida")


func test_pair_of_jacks_returns_the_stake_without_displaying_profit() -> void:
	await _deal()
	var values := [11, 11, 3, 6, 14]
	for i in 5:
		game.player_hand.cards[i] = Card.new(values[i], Card.Suit.CLUBS if i == 0 else Card.Suit.HEARTS)
	game.hud.hold.pressed.emit()
	game.btn_action.pressed.emit()
	await wait_until(func(): return game.game_phase == "result", 2.0)
	assert_eq(game.chips, 100)
	assert_eq(game.hud.status.text, tr("POKER_RETURN_BET"))
	assert_eq(game.current_bet, 5)


func test_stake_and_card_targets_follow_rotation() -> void:
	viewport.size = Vector2i(1280, 720)
	await wait_process_frames(8)
	var chip: Button = game.hud.get_node("Controls/Stakes/Chip25")
	var center := chip.get_global_rect().get_center()
	_touch(center, center)
	assert_eq(game.current_bet, 25)
	await _deal()
	assert_eq(game.chips, 75)
	for size in [Vector2i(1280, 720), Vector2i(720, 1280)]:
		viewport.size = size
		await wait_process_frames(8)
		for i in 5:
			var pos: Vector2 = game.env_3d.camera.unproject_position(game.cards_3d[i].global_position)
			assert_eq(game._picker.target_at(pos), i)
			_touch(pos, pos)
			assert_eq(game.held_cards[i], size.x > size.y)
			assert_true(viewport.get_visible_rect().encloses(game.hud.markers[i].get_global_rect()))
	assert_eq(game.current_bet, 25)


func _tap_button(button: Button) -> void:
	assert_true(button.is_visible_in_tree())
	assert_false(button.disabled)
	var pos := button.get_global_rect().get_center()
	_touch(pos, pos)
	await wait_process_frames(3)
