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
	current_scene = null
	scene.free()
	var game = load("res://games/roleta_americana/RouletteGame.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	while wallet.network.room.is_empty():
		await process_frame
	if game._room_id != 1:
		wallet.network.join(1)
	while game._room_id != 1 or game._seats != 6:
		await process_frame
	game.place("00")
	while wallet.network.pending:
		await process_frame
	if wallet.network.room.bets != {"00":10} or wallet.balance() != 12:
		quit(3)
		return
	var folder := OS.get_environment("PLAYTABLE_SCREENSHOTS")
	var seen := {}
	while game.phase != game.Phase.RESULT:
		if not folder.is_empty() and not seen.has(game.phase):
			var label: String = ["sync", "aberta", "em-jogo", "no-mas", "resultado"][game.phase]
			seen[game.phase] = true
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(folder.path_join(label + ".png"))
		await process_frame
	var history: Array = wallet.history()
	if history.size() != 1 or history[0].pocket != game._pocket or wallet.balance() != 2 + history[0].payout:
		quit(4)
		return
	print("RECEIPT ", history[0].table_round, " ", history[0].pocket)
	quit(0)
