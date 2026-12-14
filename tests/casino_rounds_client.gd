extends SceneTree

## Cliente de run_casino_rounds.py. A carteira recebe apenas fatos de partidas
## encerradas na cena clássica e joga as cinco modalidades pela mesma conexão.
func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	Engine.max_fps = 30
	var wallet = root.get_node("WalletService")
	root.get_node("SceneManager").process_mode = Node.PROCESS_MODE_DISABLED
	root.get_node("GameEventBus").set_block_signals(true)
	while not wallet.is_healthy():
		await process_frame
	var scene = load("res://games/jogo_da_velha/TicTacToeGame.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	scene.vs_ai = false
	for i in 15:
		# Cada reinício emite dois eventos de abertura no clássico.
		await create_timer(0.55).timeout
		scene.restart_game()
		for cell in [0, 3, 1, 4, 2]:
			scene._on_cell_pressed(cell)
	while wallet.statistics().matches < 15:
		await process_frame
	current_scene = null
	scene.free()
	if wallet.balance() != 60 or not wallet.accept_notice():
		quit(2)
		return
	while not wallet.can_play():
		await process_frame

	print("KENO ", JSON.stringify(wallet.game_config("keno")))
	var receipts := []
	for play in [
		["keno", {"stake": 10}, [1, 42, 80]],
		["baccarat", {"banker": 20}, []],
		["caca_niqueis", {"stake": 10}, []],
		["roda_da_fortuna", {"stake": 10}, []],
		["dragon_tiger", {"dragon": 10}, []],
	]:
		var before: int = wallet.balance()
		var receipt: Dictionary = await wallet.play_round(play[0], play[1], play[2])
		if receipt.has("error") or receipt.get("game") != play[0]:
			printerr(play[0], " ", receipt.get("error", "missing receipt"))
			quit(3)
			return
		if receipt.bets != play[1] or receipt.picks != play[2] or receipt.result.is_empty() \
				or receipt.net != receipt.payout - receipt.stake or receipt.balance != before + receipt.net \
				or wallet.balance() != receipt.balance or receipt.balance < 0:
			quit(4)
			return
		receipts.push_front(receipt)
	if wallet.history() != receipts:
		quit(5)
		return
	print("ROUNDS ", JSON.stringify(receipts))
	quit(0)
