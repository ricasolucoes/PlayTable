extends GutTest

var _path: String
var _blocked: bool
var _levels: Dictionary


func before_each() -> void:
	_path = "user://test_coins_%d_%d" % [Time.get_ticks_usec(), randi()]
	assert_true(WalletService.use_profile(_path))
	_blocked = GameEventBus.is_blocking_signals()
	_levels = DifficultyManager._levels.duplicate(true)
	GameEventBus.set_block_signals(true)


func after_each() -> void:
	GameEventBus.set_block_signals(_blocked)
	SaveManager.set_setting(DifficultyManager.SAVE_KEY, _levels)
	DifficultyManager.reload()
	WalletService.use_profile("")
	var path := ProjectSettings.globalize_path(_path)
	for file in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(file))
	DirAccess.remove_absolute(path)
	await wait_process_frames(3)


func test_each_game_has_exactly_one_credit_per_concluded_match() -> void:
	var games := GameCatalog.get_all_games()
	assert_eq(games.size(), 23)
	for definition in games:
		var id := GameCatalog.game_id_of(definition)
		var scene = load(definition.scene_path).instantiate()
		var before := WalletService.revision()
		var viewport := SubViewport.new()
		viewport.size = Vector2i(720, 1280)
		viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		add_child_autofree(viewport)
		viewport.add_child(scene)
		scene.report_match_result(false, {"score":100})
		scene.report_match_result(true, {"score":200})
		assert_eq(WalletService.revision(), before + 1, id)
		var last: Dictionary = WalletService.transactions().front()
		assert_eq(last.source, id)
		assert_eq(last.kind, "game_reward")
		if id == "poker":
			assert_eq(last.details.points, 0)
		viewport.process_mode = Node.PROCESS_MODE_DISABLED
		if WalletService.revision() % 5 == 0:
			await wait_seconds(1.05)
	await wait_seconds(1.05)


func test_play_three_games_reach_gate_and_accept() -> void:
	var scene = load("res://games/jogo_da_velha/TicTacToeGame.tscn").instantiate()
	add_child_autofree(scene)
	scene.vs_ai = false
	for i in 3:
		scene.restart_game()
		assert_eq(WalletService.balance(), 4 * i)
		for cell in [0,3,1,4,2]:
			scene._on_cell_pressed(cell)
		assert_true(scene.game_over)
		assert_eq(WalletService.balance(), 4 * (i + 1))
	assert_true(WalletService.is_unlocked())
	assert_false(WalletService.can_play())
	assert_true(WalletService.accept_notice())
	assert_true(WalletService.can_play())
	assert_eq(WalletService.balance(), 12)


func test_social_games_preserve_an_unlocked_wallet_after_reopening() -> void:
	var classic := preload("res://games/jogo_da_velha/TicTacToeGame.tscn").instantiate()
	add_child_autofree(classic)
	for i in 3:
		WalletService.begin_game(classic)
		WalletService.prepare_result(classic, {"win": true})
		WalletService.finish_result(classic)
	assert_true(WalletService.accept_notice())
	var balance := WalletService.balance()
	assert_gt(balance, 0)
	var revision := WalletService.revision()
	var history := WalletService.transactions().duplicate(true)
	var viewport := SubViewport.new()
	viewport.size = Vector2i(720, 1280)
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child_autofree(viewport)
	var seen: Array[String] = []
	for definition in GameCatalog.get_casino_games():
		if not definition.title.begins_with("SOCIAL_"):
			continue
		var id := GameCatalog.game_id_of(definition)
		assert_does_not_have(seen, id)
		seen.append(id)
		var scene = load(definition.scene_path).instantiate()
		viewport.add_child(scene)
		await wait_process_frames(2)
		assert_false(scene.state.is_empty(), id)
		# Mesmo um resultado enviado pela via dos clássicos não pode premiar
		# um jogo social. A troca de cena também não deve consumir fichas.
		WalletService.begin_game(scene)
		WalletService.prepare_result(scene, {"win": true, "score": 100})
		WalletService.finish_result(scene)
		scene.queue_free()
		await wait_process_frames(2)
		assert_eq(WalletService.balance(), balance, id)
		assert_eq(WalletService.revision(), revision, id)
	assert_eq(seen.size(), 12)
	assert_true(WalletService.use_profile(_path))
	assert_true(WalletService.can_play())
	assert_eq(WalletService.balance(), balance)
	assert_eq(WalletService.revision(), revision)
	assert_eq(WalletService.transactions(), history)


func test_abandoned_assisted_and_forged_results_have_no_credit() -> void:
	var scene = load("res://games/jogo_da_velha/TicTacToeGame.tscn").instantiate()
	add_child_autofree(scene)
	for flags in [{"abandoned":true},{"assisted":true},{"score":-1},{"score":1.2},{"score":100001}]:
		scene._begin_round()
		scene.report_match_result(true, flags)
	scene._begin_round()
	scene.queue_free()
	WalletService.prepare_result(scene, {"win":true})
	WalletService.finish_result(scene)
	assert_eq(WalletService.revision(), 0)
	assert_eq(WalletService.balance(), 0)
