extends SceneTree

## Captura várias telas num processo só. Abrir o motor custa mais que desenhar
## a cena, e um processo por jogo levava minutos com a máquina ocupada.
##
## Não chame direto: `tools/shots.sh` isola o perfil antes.
##
## Usage: -- <pasta> <LxA> <quadros> <item> [<item>...]
##   item = nome=res://cena.tscn[@metodo|arg|arg,metodo,wait|quadros]
## Um método que devolve sinal ou corrotina é aguardado.

const SETTLE := 24


func _initialize() -> void:
	var argv := OS.get_cmdline_user_args()
	if argv.size() < 4:
		push_error("usage: -- <pasta> <LxA> <quadros> <nome=cena[@passos]>...")
		quit(1)
		return
	var out_dir := argv[0]
	var dims := argv[1].split("x")
	var extent := Vector2i(int(dims[0]), int(dims[1]))
	var frames := int(argv[2])
	DirAccess.make_dir_recursive_absolute(out_dir)
	# Com sincronização vertical, o macOS segura os quadros de janela coberta e
	# a captura ficava parada por minutos.
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	DisplayServer.window_set_size(extent)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	root.content_scale_size = extent
	root.size = extent
	await process_frame
	TranslationServer.set_locale(OS.get_environment("SHOT_LOCALE") if OS.has_environment("SHOT_LOCALE") else "pt_BR")
	await _unlock()
	var failures := 0
	for i in range(3, argv.size()):
		if not await _shoot(argv[i], out_dir, frames):
			failures += 1
	print("SHOTS_DONE falhas=%d" % failures)
	quit(1 if failures else 0)


## O cassino só abre com dez moedas e o aviso aceito. O perfil é descartável.
func _unlock() -> void:
	var wallet := root.get_node_or_null("WalletService")
	if wallet == null or not wallet.is_available() or not wallet.use_profile("user://test_shots/wallet"):
		return
	var game: Node = load("res://games/jogo_da_velha/TicTacToeGame.tscn").instantiate()
	root.add_child(game)
	for i in 20:
		wallet.begin_game(game)
		wallet.prepare_result(game, {"win": true})
		wallet.finish_result(game)
	wallet.accept_notice()
	game.queue_free()
	for i in 3:
		await process_frame


func _shoot(item: String, out_dir: String, frames: int) -> bool:
	var title := item.get_slice("=", 0)
	var rest := item.substr(title.length() + 1)
	var scene_path := rest.get_slice("@", 0)
	var steps := rest.substr(scene_path.length() + 1).split(",", false)
	var packed := load(scene_path) as PackedScene
	if packed == null:
		printerr("SHOT_FAIL %s: cena não carregou" % title)
		return false
	var scene := packed.instantiate()
	# Sem foco na janela a árvore pausa, e a foto pegaria a animação congelada.
	scene.process_mode = Node.PROCESS_MODE_ALWAYS
	root.add_child(scene)
	for i in SETTLE:
		await process_frame
	# As regras abrem sozinhas na primeira partida e cobririam a mesa.
	for panel in root.find_children("*", "RulesPanel", true, false):
		if panel.is_open():
			panel.close()
	for step in steps:
		var parts := step.strip_edges().split("|")
		if parts[0] == "wait":
			for i in int(parts[1]):
				await process_frame
			continue
		if not scene.has_method(parts[0]):
			printerr("SHOT_FAIL %s: sem o método %s" % [title, parts[0]])
			scene.queue_free()
			await process_frame
			return false
		var args := []
		for i in range(1, parts.size()):
			args.append(_value(parts[i]))
		await scene.callv(parts[0], args)
		for i in 12:
			await process_frame
	for i in frames:
		await process_frame
	await RenderingServer.frame_post_draw
	var error := root.get_texture().get_image().save_png(out_dir.path_join(title + ".png"))
	print("SHOT_%s %s" % ["OK" if error == OK else "FAIL", title])
	scene.queue_free()
	for i in 3:
		await process_frame
	return error == OK


func _value(raw: String) -> Variant:
	match raw:
		"null": return null
		"true": return true
		"false": return false
	if raw.is_valid_int():
		return int(raw)
	return float(raw) if raw.is_valid_float() else raw
