extends SceneTree
## Cliente real do run_bluff_network.py. Não usa credencial pré-configurada.

var _net


func _initialize() -> void:
	_run.call_deferred()


func _request(action: String, view: Dictionary = {}) -> Dictionary:
	_net.bluff(action, view.get("id", 0), view.get("version", 0))
	return await _net.bluff_changed


func _watch(view: Dictionary, key: String, expected: Variant) -> Dictionary:
	while view.get(key) != expected:
		await create_timer(0.20).timeout
		view = await _request("watch", view)
	return view


func _challenge(view: Dictionary, challenger: int) -> Dictionary:
	if view.me == challenger:
		# O transporte é responsável por repetir a solicitação em caso de falha.
		view = await _request("doubt", view)
	while view.result == null:
		await create_timer(0.20).timeout
		view = await _request("watch", view)
	return view


## O teste só deixa o autor da próxima jogada avançar quando todos viram a
## etapa anterior. A comunicação de jogo acontece exclusivamente por HTTP.
func _record(stage: String, view: Dictionary) -> void:
	print("BLUFF ", stage, " ", JSON.stringify(view))
	var prefix := OS.get_environment("PLAYTABLE_BLUFF_SYNC").path_join(stage)
	var marker := FileAccess.open(prefix + str(view.me), FileAccess.WRITE)
	marker.close()
	for seat in 6:
		while not FileAccess.file_exists(prefix + str(seat)):
			await process_frame


func _run() -> void:
	Engine.max_fps = 30
	var wallet = root.get_node("WalletService")
	root.get_node("SceneManager").process_mode = Node.PROCESS_MODE_DISABLED
	root.get_node("GameEventBus").set_block_signals(true)
	if not OS.get_environment("PLAYTABLE_CASINO_URL").begins_with("http://127.0.0.1:") \
			or OS.get_environment("PLAYTABLE_BLUFF_SYNC").is_empty() \
			or not wallet.is_healthy() or wallet.balance() != 0 or wallet.network:
		quit(2)
		return
	# Desbloqueio do perfil descartável pela mesma via usada pelos clássicos.
	var scene = load("res://games/jogo_da_velha/TicTacToeGame.tscn").instantiate()
	root.add_child(scene)
	current_scene = scene
	scene.vs_ai = false
	for i in 3:
		scene.restart_game()
		for cell in [0, 3, 1, 4, 2]:
			scene._on_cell_pressed(cell)
	current_scene = null
	scene.free()
	if wallet.balance() != 12 or not wallet.accept_notice() or not wallet.can_play() \
			or not wallet.network or not wallet.network.automatic:
		quit(3)
		return
	_net = wallet.network
	var view := await _request("join")
	view = await _watch(view, "round", 1)
	var before: Dictionary = wallet.statistics()
	await _record("open", view)
	if view.me == 0:
		view = await _request("bid/2/5", view)
	view = await _watch(view, "turn", 1)
	await _record("bid", view)
	view = await _challenge(view, 1)
	await _record("reveal", view)
	view = await _watch(view, "round", 2)
	await _record("next", view)
	# O perdedor começa. Percorra a mesa para o primeiro desafiante declarar
	# e o primeiro declarante ter a vez de dizer DUVIDO após o assento 5.
	for bidder in range(view.turn, 6):
		if view.me == bidder:
			view = await _request("bid/%d/3" % (bidder + 1), view)
		view = await _watch(view, "turn", (bidder + 1) % 6)
		await _record("raise%d" % bidder, view)
	view = await _challenge(view, 0)
	await _record("reveal2", view)
	view = await _watch(view, "round", 3)
	await _record("end", view)
	if wallet.balance() != 12 or wallet.statistics() != before or not wallet.history().is_empty():
		quit(4)
		return
	quit(0)
