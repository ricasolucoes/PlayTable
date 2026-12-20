extends GutTest

var _view: SubViewport
var _game
var _balance: int


func before_each() -> void:
	_balance = WalletService.balance()
	_view = SubViewport.new()
	_view.size = Vector2i(720, 1280)
	_view.handle_input_locally = true
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child_autofree(_view)
	_game = load(GameCatalog.find_by_id("dados_blefe").scene_path).instantiate()
	_view.add_child(_game)
	await wait_process_frames(5)


func after_each() -> void:
	assert_eq(WalletService.balance(), _balance)


func _tap(id: String) -> void:
	var b := _game.find_child(id, true, false) as Button
	assert_not_null(b, id)
	if not b:
		return
	assert_false(b.disabled, id)
	var p := b.get_global_rect().get_center()
	assert_true(_view.get_visible_rect().has_point(p), id)
	for down in [true, false]:
		var event := InputEventScreenTouch.new()
		event.position = p
		event.pressed = down
		_view.push_input(event)
		await wait_process_frames(1)
	await wait_process_frames(4)


func test_practice_faces_private_dice_and_reveal() -> void:
	await _tap("Help")
	assert_true(_game._help.visible)
	_game.voltar_do_aparelho()
	await wait_process_frames(2)
	await _tap("Practice")
	assert_eq(_game._cups.size(), 3)
	assert_true(_game._cups[0]._shown)
	assert_false(_game._cups[1]._shown)
	assert_eq(_game._cups[0]._stage.get_child_count(), 9)
	assert_true(_game.find_child("Doubt", true, false).disabled)
	await _tap("Face5")
	await _tap("Bid")
	assert_eq(_game.state.bid, [1, 5, 0])
	while _game.state.result == null and _game.state.turn != 0:
		_game._bot_at = 0
		_game._action("bot")
	if _game.state.result == null:
		await _tap("Doubt")
	assert_not_null(_game.state.result)
	for cup in _game._cups:
		assert_true(cup._shown)
		assert_eq(cup._stage.get_child_count(), 9)
	_game._action("next")
	# A troca de rodada libera os copos e controles anteriores com queue_free.
	await wait_process_frames(2)
	assert_eq(_game.state.round, 2)
	assert_eq(_game._total, 14)


func test_six_places_and_last_legal_challenge() -> void:
	_game._playing = true
	_game.state.hands.append_array([{"count":5},{"count":5},{"count":5}])
	_game.state.bid = [30, 6, 5]
	_game.state.bots = [false, false, false, false, false, false]
	_game.state.id = 1
	_game._online = true
	_game._pending = true
	_game._table()
	await wait_process_frames(5)
	assert_eq(_game._cups.size(), 6)
	assert_null(_game.find_child("Bid", true, false))
	var challenge := _game.find_child("Doubt", true, false) as Button
	assert_false(challenge.disabled)
	assert_true(_view.get_visible_rect().encloses(challenge.get_global_rect()))
	_game._online = false
