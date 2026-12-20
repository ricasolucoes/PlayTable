extends GutTest

## A fronteira HTTP é controlada. Fila, decodificação, cena e copos são reais.
const CONNECTION := preload("res://core/services/CasinoConnection.gd")
const GAME := preload("res://games/dados_blefe/Game.tscn")
var _net
var _game


func before_each() -> void:
	_net = CONNECTION.new()
	_net.add_child(_net._http)
	add_child_autofree(_net)
	_net.set_process(false)
	_game = GAME.instantiate()
	add_child_autofree(_game)
	_game.set_process(false)
	_game._network = _net
	_net.bluff_changed.connect(_game._received)
	_net.bluff_retrying.connect(_game._offline)
	_game._join()
	_dispatch()


func after_each() -> void:
	_game._leave()
	await wait_process_frames(2)


func _dispatch() -> void:
	assert_true(_net._request.is_empty())
	assert_false(_net._bluff.is_empty())
	_net._request = {"action":"bluff", "bluff":_net._bluff}
	_net._bluff = {}


func _answer(view: Dictionary) -> void:
	var data := {"status":{"matches":0, "revision":1, "notice_version":0}, "bluff":view}
	_net._completed(HTTPRequest.RESULT_SUCCESS, 200, PackedStringArray(), JSON.stringify(data).to_utf8_buffer())


func _view() -> Dictionary:
	return {"id":38, "version":4, "me":0, "players":2, "bots":[false,false],
		"hands":[{"count":5, "dice":[1, 1, 2, 3, 5]}, {"count":5}],
		"bid":[2, 3, 1], "result":null, "ms":18000, "over":false, "turn":0, "round":1}


func _reveal() -> Dictionary:
	var view := _view()
	view.version = 5
	view.hands[1].dice = [2, 6, 1, 2, 1]
	view.result = [1, 1]
	return view


func test_watch_in_flight_cannot_acknowledge_or_replace_a_challenge() -> void:
	_answer(_view())
	_game._send("watch")
	_dispatch()
	_game._action("doubt")
	_answer(_view())
	assert_true(_game._pending)
	assert_true(_game._committed)
	_game._action("bid")
	_net.bluff("watch", 38, 4)
	assert_eq(_net._bluff, {"action":"doubt","id":38,"version":4})
	_dispatch()
	_answer(_reveal())
	assert_false(_game._pending)
	assert_eq(_game.state.result, [1,1])
	assert_true(_game._cups[1]._shown)


func test_timeout_and_504_retry_exactly_once_per_attempt_with_bounded_delay() -> void:
	_answer(_view())
	_game._action("doubt")
	var exact := {"action":"doubt","id":38,"version":4}
	_net.pending = true
	_net._edits = {"action":"set"}
	for attempt in 6:
		_dispatch()
		_net._completed(HTTPRequest.RESULT_TIMEOUT if attempt == 0 else HTTPRequest.RESULT_SUCCESS,
			0 if attempt == 0 else 504, PackedStringArray(), PackedByteArray())
		assert_eq(_net._bluff, exact)
		assert_eq(_game.state.version, 4)
		assert_true(_game._pending)
		assert_true(_net.pending)
		assert_eq(_net._edits, {"action":"set"})
		assert_lte(_net._next - Time.get_ticks_msec(), 1800)
		assert_eq(_net._retry_ms, 900)
	_dispatch()
	_answer(_reveal())
	assert_true(_net._bluff.is_empty())
	assert_false(_game._pending)
	assert_eq(_game.state.version, 5)


func test_same_version_recovery_preserves_selected_dice_and_seat() -> void:
	_answer(_view())
	_game._select(6)
	var previous: String = _game._status.text
	_game._send("watch")
	_dispatch()
	_net._error()
	assert_ne(_game._status.text, previous)
	_dispatch()
	_answer(_view())
	assert_eq(_game._status.text, previous)
	assert_eq(_game._face, 6)
	assert_false(_game._pending)
	_game._send("watch")
	_dispatch()
	_answer({})
	assert_true(_game._online)
	_game._poll_at = 0
	_game._process(0.0)
	assert_eq(_net._bluff, {"action":"watch","id":38,"version":4})
	_dispatch()
	_answer(_view())
	assert_false(_game._missing)
	assert_eq(_game._face, 6)


func test_expired_seat_never_auto_joins_another_table() -> void:
	_answer(_view())
	for i in 2:
		_game._send("watch")
		_dispatch()
		_answer({})
	assert_false(_game._online)
	assert_true(_net._bluff.is_empty())
	assert_not_null(_game.find_child("Online", true, false))


func test_replay_shows_all_dice_then_polls_the_current_round_only() -> void:
	_answer(_view())
	_game._action("doubt")
	_dispatch()
	var current := _view()
	current.round = 2
	current.version = 6
	current.hands[1].count = 4
	current.bid = null
	current.replay = _reveal()
	_answer(current)
	assert_true(_game._cups[1]._shown)
	assert_eq(_game.state.version, 6)
	_game._action("doubt")
	assert_true(_net._bluff.is_empty())
	_game._replay_until = 1
	_game._poll_at = 0
	_game._process(0.0)
	assert_eq(_net._bluff, {"action":"watch","id":38,"version":6})
	assert_false(_game._cups[1]._shown)
	assert_eq(_game._total, 9)


func test_leaving_while_joining_releases_the_actual_seat() -> void:
	_game._menu()
	_answer(_view())
	assert_eq(_net._bluff, {"action":"leave","id":38,"version":0})
	assert_false(_game._online)
