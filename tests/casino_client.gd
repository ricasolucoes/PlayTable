extends SceneTree
## Usado por run_casino_network.py com perfil temporário e servidor de loopback.

func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	Engine.max_fps = 30
	TranslationServer.set_locale("pt_BR")
	var wallet = root.get_node("WalletService")
	root.get_node("SceneManager").process_mode = Node.PROCESS_MODE_DISABLED
	root.get_node("GameEventBus").set_block_signals(true)
	while not wallet.is_healthy():
		await process_frame
	var scene = load("res://games/jogo_da_velha/TicTacToeGame.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	scene.vs_ai = false
	for i in 3:
		scene.restart_game()
		for cell in [0,3,1,4,2]:
			scene._on_cell_pressed(cell)
	while not wallet.is_unlocked():
		await process_frame
	if wallet.balance() != 12 or not wallet.accept_notice():
		quit(2)
		return
	while not wallet.can_play():
		await process_frame
	var automatic := OS.get_environment("PLAYTABLE_TOKEN").is_empty()
	if not wallet.network or wallet.network.automatic != automatic:
		quit(9)
		return
	current_scene = null
	scene.free()
	var id := OS.get_environment("PLAYTABLE_TEST_GAME")
	var dragon := id == "dragon_tiger"
	# Pelo caminho: este script compila antes dos autoloads, e o catálogo
	# depende do BaseGame, que usa o NetworkManager.
	var catalog = load("res://core/configs/GameCatalog.gd")
	var game = load(catalog.find_by_id(id).scene_path).instantiate()
	root.add_child(game)
	current_scene = game
	while wallet.network.room.is_empty():
		await process_frame
	if game._room_id != 1:
		wallet.network.join(1, id)
	while game._room_id != 1 or [1, 6] not in wallet.network.room.tables:
		await process_frame
	var side := OS.get_environment("PLAYTABLE_TEST_SIDE") if dragon else "00"
	var stake := 1 if dragon else 10
	if not dragon:
		game._choose(stake)
	game.place(side)
	while wallet.network.pending:
		await process_frame
	if wallet.network.room.bets != {side: stake} or wallet.balance() != 12 \
			or (dragon and wallet.network.room.deal != null):
		quit(3)
		return
	var folder := OS.get_environment("PLAYTABLE_SCREENSHOTS")
	var seen := {}
	var closed := false
	var backs_open := false
	var landing := Rect2()
	while game.phase != game.Phase.RESULT:
		if dragon and game.phase == game.Phase.OPEN:
			var elapsed: int = Time.get_ticks_msec() - game._origin
			var stage = game.board.get_node("Hands")
			if stage._revealed != 0 or not game._deal.is_empty():
				quit(11)
				return
			if elapsed >= 14000 and elapsed < 16000 and stage._travel == 1.0 and not game.locked:
				backs_open = true
				landing = stage.get_global_rect()
		if dragon and game.phase == game.Phase.CLOSED and not closed:
			closed = true
			game.clear()
			game.place("tiger" if side == "dragon" else "dragon")
			if not game.locked or game.bets != {side: stake} or game._message.text != tr("ROULETTE_CLOSED"):
				quit(5)
				return
		if not folder.is_empty() and not seen.has(game.phase):
			var label: String = id + "-" + game.Phase.keys()[game.phase].to_lower()
			seen[game.phase] = true
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(folder.path_join(label + ".png"))
		await process_frame
	var history: Array = wallet.history()
	if automatic and (not wallet._backend.online_profile()
			or wallet._decode(wallet._backend.snapshot()) != wallet.statistics()):
		quit(10)
		return
	if history.size() != 1 or history[0].game != id or history[0].bets != {side: stake} \
			or wallet.balance() != 12 - stake + history[0].payout:
		quit(4)
		return
	if dragon:
		# Deixar os contêineres reposicionarem o histórico e o texto final.
		for i in 4:
			await process_frame
		if game.board.get_node("Hands").get_global_rect() != landing:
			quit(12)
			return
		var deal: Dictionary = history[0].result
		var cents := 900 if side == "tie" else 200
		if deal.winner != side:
			cents = 50 if deal.winner == "tie" else 0
		if not backs_open or not closed or deal != wallet.network.room.deal or deal != game._deal \
				or history[0].payout * 100 + history[0].get("fraction_after", 0) != cents:
			quit(6)
			return
		print("RECEIPT ", history[0].table_round, " ", JSON.stringify(deal))
		var round_id: int = game._round
		while game._round == round_id:
			await process_frame
		if game.phase != game.Phase.OPEN or game.locked or not game.bets.is_empty() \
				or wallet.network.room.deal != null or wallet.history() != history:
			quit(8)
			return
	else:
		if history[0].pocket != game._pocket:
			quit(7)
			return
		print("RECEIPT ", history[0].table_round, " ", history[0].pocket)
	quit(0)
