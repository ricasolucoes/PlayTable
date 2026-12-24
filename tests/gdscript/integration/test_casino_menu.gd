extends GutTest

## Exercita as telas reais e a carteira nativa em perfil temporário. A troca
## de cenas é interceptada para o Voltar não destruir o próprio runner.
const MAIN := "res://core/telas/MainMenu.tscn"
const MENU := "res://core/telas/MenuCassino.tscn"
const GAMES := "res://core/telas/MenuJogos.tscn"
const PROFILE := "res://core/telas/PerfilScreen.tscn"
const ROULETTE := "res://games/roleta_americana/RouletteGame.tscn"
const CLASSIC := preload("res://games/jogo_da_velha/TicTacToeGame.tscn")
const LAYOUT := preload("res://tools/mobile_layout_audit.gd")

var _profile: String
var _locale: String
var _swapper: Callable
var _path: String
var _destinations: Array[String] = []


func before_each() -> void:
	_locale = TranslationServer.get_locale()
	_swapper = SceneManager.scene_swapper
	_path = SceneManager.current_path
	_destinations.clear()
	SceneManager.scene_swapper = _capture_scene
	_profile = "user://test_casino_menu_%d_%d/wallet" % [Time.get_ticks_usec(), randi()]
	assert_true(WalletService.use_profile(_profile), "carteira nativa em perfil de teste")


func after_each() -> void:
	SceneManager.scene_swapper = _swapper
	SceneManager.current_path = _path
	TranslationServer.set_locale(_locale)
	WalletService.use_profile("")
	# A mudança do perfil emite changed e substitui os controles. Deixe
	# queue_free concluir antes de o GUT contar os nós órfãos.
	await wait_process_frames(2)
	var path := ProjectSettings.globalize_path(_profile)
	if DirAccess.dir_exists_absolute(path):
		for file in DirAccess.get_files_at(path):
			DirAccess.remove_absolute(path.path_join(file))
		DirAccess.remove_absolute(path)
		DirAccess.remove_absolute(path.get_base_dir())


func _capture_scene(scene: Node) -> void:
	_destinations.append(scene.scene_file_path)
	scene.free()


func _mount(path: String, height: int = 1280) -> Node:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(720, height)
	viewport.handle_input_locally = true
	viewport.gui_embed_subwindows = false
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child_autofree(viewport)
	var scene := (load(path) as PackedScene).instantiate()
	viewport.add_child(scene)
	await wait_process_frames(3)
	return scene


func _earn(count: int) -> void:
	var game := CLASSIC.instantiate()
	add_child(game)
	for i in count:
		WalletService.begin_game(game)
		WalletService.prepare_result(game, {"win": false})
		WalletService.finish_result(game)
	game.queue_free()


func _button(screen: Node, id: String) -> Button:
	var button := screen.find_child(id, true, false) as Button
	assert_not_null(button, id)
	return button


func _tap(screen: Node, id: String) -> void:
	var button := _button(screen, id)
	if button == null:
		return
	var viewport := button.get_viewport()
	var parent := button.get_parent()
	while parent:
		if parent is ScrollContainer:
			parent.ensure_control_visible(button)
		parent = parent.get_parent()
	await wait_process_frames(2)
	var point := button.get_global_rect().get_center()
	for down in [true, false]:
		var event := InputEventScreenTouch.new()
		event.position = point
		event.pressed = down
		viewport.push_input(event)
		await wait_process_frames(1)
	if SceneManager.is_navigating():
		await wait_until(func(): return not SceneManager.is_navigating(), 3.0)
	await wait_process_frames(3)


func test_category_and_balance_keep_the_classic_catalog_intact() -> void:
	var game := GameCatalog.find_by_id("roleta_americana")
	assert_not_null(game)
	assert_eq(game.category, &"casino")
	assert_eq(game.scene_path, ROULETTE)
	assert_true(game.has_mode(GameDefinition.Mode.SOLO))
	assert_true(game.has_mode(GameDefinition.Mode.TABLE))
	assert_false(game.has_mode(GameDefinition.Mode.ONLINE))
	assert_does_not_have(GameCatalog.all_game_ids(), "roleta_americana")
	for locale in ["en", "es", "pt_BR"]:
		TranslationServer.set_locale(locale)
		assert_ne(game.display_name(), game.title)
		assert_ne(game.display_description(), game.description)
		assert_ne(tr("CASINO_TITLE"), "CASINO_TITLE")
	var main := await _mount(MAIN, 1600)
	assert_eq(main.find_child("ProgressoCassino", true, false).value, 0.0)
	_earn(7)
	await wait_process_frames(3)
	var progress := main.find_child("ProgressoCassino", true, false) as ProgressBar
	assert_eq(progress.value, 7.0)
	assert_eq(progress.max_value, 10.0)
	assert_eq(progress.accessibility_name, "7/10 moedas — 70% concluído")
	assert_eq(main.find_child("Moedas", true, false).text, "7/10")
	assert_true(_button(main, "BtnMoedas").accessibility_name.contains("7/10"))
	assert_false(main.handle_back(), "o Voltar no topo continua a cargo do Android")
	await _tap(main, "BtnMoedas")
	assert_eq(_destinations, [MENU] as Array[String], "as moedas do topo abrem o Cassino")
	await _tap(main, "BtnCassino")
	assert_eq(_destinations, [MENU, MENU] as Array[String])
	var profile := await _mount(PROFILE)
	assert_eq(profile.find_child("Saldo", true, false).text, "7")
	await _tap(profile, "BtnSaldo")
	assert_true(profile.has_node("CasinoPanel"))
	assert_true(profile.voltar_do_aparelho())


func test_games_tab_opens_the_casino_and_back_returns() -> void:
	var games := await _mount(GAMES)
	var tab := _button(games, "Categoria_casino")
	assert_true(tab.get_global_rect().end.x <= 720.0, "a aba aparece sem correr a fileira")
	await _tap(games, "Categoria_casino")
	assert_eq(_destinations, [MENU] as Array[String])
	assert_eq(games.category, GameMenu.ALL)
	var menu: Node = autofree((load(MENU) as PackedScene).instantiate())
	menu.on_scene_args({"back": GAMES})
	menu._exit_menu()
	await wait_until(func(): return not SceneManager.is_navigating(), 3.0)
	assert_eq(_destinations, [MENU, GAMES] as Array[String])


func test_locked_notice_back_accept_and_reopen() -> void:
	_earn(9)
	var menu := await _mount(MENU)
	assert_not_null(menu.find_child("ProgressoCassino", true, false))
	assert_null(menu.find_child("BtnAceitar", true, false))
	assert_null(menu.find_child("Btn_roleta_americana", true, false))
	_earn(1)
	await wait_process_frames(3)
	assert_not_null(menu.find_child("AvisoCassino", true, false))
	assert_null(menu.find_child("Btn_roleta_americana", true, false))
	assert_null(menu.find_child("BtnAjustes", true, false))
	await _tap(menu, "BtnVoltar")
	assert_eq(_destinations, [MAIN] as Array[String])
	assert_false(WalletService.can_play())
	menu = await _mount(MENU)
	await _tap(menu, "BtnAceitar")
	assert_true(WalletService.can_play())
	assert_eq(WalletService.balance(), 10, "o aceite e o desbloqueio não custam moedas")
	assert_null(menu.find_child("AvisoCassino", true, false))
	assert_true(WalletService.use_profile(_profile), "reabre o mesmo perfil do disco")
	menu = await _mount(MENU)
	assert_null(menu.find_child("AvisoCassino", true, false))
	var revision := WalletService.revision()
	await _tap(menu, "BtnAjustes")
	assert_true(menu.has_node("CasinoPanel"))
	await _tap(menu, "BtnAviso")
	assert_not_null(menu.find_child("AvisoCassino", true, false))
	assert_null(menu.find_child("Btn_roleta_americana", true, false))
	assert_true(menu.voltar_do_aparelho())
	await wait_process_frames(3)
	assert_eq(WalletService.revision(), revision, "rever o aviso não grava outro aceite")
	await _tap(menu, "Btn_roleta_americana")
	assert_eq(_destinations, [MAIN, ROULETTE] as Array[String])


func test_keyboard_can_confirm_notice() -> void:
	_earn(10)
	var menu := await _mount(MENU)
	var accept := _button(menu, "BtnAceitar")
	assert_eq(accept.focus_mode, Control.FOCUS_ALL)
	accept.grab_focus()
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = KEY_ENTER
		event.pressed = down
		menu.get_viewport().push_input(event)
		await wait_process_frames(1)
	assert_true(WalletService.can_play())
	assert_not_null(menu.find_child("Btn_roleta_americana", true, false))


func test_unlock_notification_and_progress_are_updated_once() -> void:
	_earn(9)
	var main := await _mount(MAIN, 1600)
	var toast := RewardToast.new()
	main.add_child(toast)
	watch_signals(WalletService)
	_earn(1)
	assert_signal_emitted_with_parameters(WalletService, "coins_earned", [1, true])
	assert_eq(toast._title.text, tr("CASINO_UNLOCKED"))
	assert_eq(main.find_child("Moedas", true, false).text, "10")
	assert_null(main.find_child("ProgressoCassino", true, false))
	_earn(1)
	assert_signal_emitted_with_parameters(WalletService, "coins_earned", [1, false])
	assert_eq(main.find_child("Moedas", true, false).text, "11")


func test_menu_layout_in_all_states() -> void:
	var views: Array[Node] = []
	for height in [960, 1280, 1600]:
		views.append(await _mount(MENU, height))
	for state in ["locked", "notice", "ready"]:
		if state == "notice":
			_earn(10)
		elif state == "ready":
			assert_true(WalletService.accept_notice())
		await wait_process_frames(4)
		for screen in views:
			var visible := screen.get_viewport().get_visible_rect()
			var context := "%s %s" % [state, visible.size]
			assert_eq(LAYOUT.find_overlaps(screen).size(), 0, context)
			for control in screen.find_children("*", "Control", true, false):
				if not control.is_visible_in_tree() or not (control is Button or control is Label):
					continue
				var rect: Rect2 = control.get_global_rect()
				assert_true(rect.position.x >= 0 and rect.end.x <= visible.end.x, "%s %s" % [context, control.name])
				if control is Button:
					assert_gte(minf(rect.size.x, rect.size.y), UIKit.TOQUE_MIN, context)
					assert_true(control.text != "" or control.accessibility_name != "", context)
					assert_eq(control.focus_mode, Control.FOCUS_ALL, context)
