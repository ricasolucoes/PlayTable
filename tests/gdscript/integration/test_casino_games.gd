extends GutTest

## Cenas reais, carteira nativa e entradas de toque/teclado em uma instalação
## descartável. Somente as verificações geométricas injetam resultados na UI.
const GAMES := ["keno", "baccarat", "caca_niqueis", "roda_da_fortuna", "dragon_tiger"]
const Pointer := preload("res://tests/gdscript/integration/pointer_events.gd")
const MENU := "res://core/telas/MenuCassino.tscn"
const CLASSIC := preload("res://games/caminho_numerico/NumberPathGame.tscn")

var _profile: String
var _locale: String
var _old_motion: bool
var _old_animations: bool
var _swapper: Callable
var _path: String
var _destination: String
var _viewport: SubViewport
var _game


func before_each() -> void:
	_locale = TranslationServer.get_locale()
	_old_motion = WalletService.preference("reduced_motion")
	_old_animations = WalletService.preference("animations")
	WalletService.set_preference("reduced_motion", true)
	_path = SceneManager.current_path
	_swapper = SceneManager.scene_swapper
	SceneManager.scene_swapper = _capture_scene
	_profile = "user://test_casino_games_%d_%d" % [Time.get_ticks_usec(), randi()]
	assert_true(WalletService.use_profile(_profile))
	var classic := CLASSIC.instantiate()
	add_child(classic)
	WalletService.prepare_result(classic, {"win": true, "score": 99900, "level": 1})
	WalletService.finish_result(classic)
	classic.free()
	assert_true(WalletService.accept_notice())
	_viewport = SubViewport.new()
	_viewport.size = Vector2i(720, 1280)
	_viewport.handle_input_locally = true
	_viewport.gui_embed_subwindows = false
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child_autofree(_viewport)


func after_each() -> void:
	if is_instance_valid(_game):
		_game.free()
	SceneManager.scene_swapper = _swapper
	SceneManager.current_path = _path
	TranslationServer.set_locale(_locale)
	WalletService.set_preference("reduced_motion", _old_motion)
	WalletService.set_preference("animations", _old_animations)
	WalletService.use_profile("")
	await wait_process_frames(2)
	var path := ProjectSettings.globalize_path(_profile)
	for file in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(file))
	DirAccess.remove_absolute(path)


func _capture_scene(scene: Node) -> void:
	_destination = scene.scene_file_path
	scene.free()


func _mount(id: String) -> void:
	if is_instance_valid(_game):
		_game.free()
	var path := MENU if id.is_empty() else GameCatalog.find_by_id(id).scene_path
	_game = (load(path) as PackedScene).instantiate()
	_viewport.add_child(_game)
	await wait_process_frames(4)
	if not id.is_empty() and id != "roleta_americana":
		assert_eq(_game.game_id, id)
		assert_not_null(_game.board)
		assert_false(_game.locked)


func _button(id: String) -> Button:
	var button := _game.find_child(id, true, false) as Button
	assert_not_null(button, id)
	return button


func test_arrastar_ficha_para_aposta_de_cartas() -> void:
	for id in ["baccarat", "dragon_tiger"]:
		await _mount(id)
		var from := _button("Chip10").get_global_rect().get_center()
		var target := _button("Bet_tie").get_global_rect().get_center()
		Pointer.drag(_viewport, from, target, 2)
		Pointer.drag(_viewport, from, target, -1)
		assert_eq(_game.bets, {"tie": 20}, id)
		_game.undo()
		assert_eq(_game.bets, {"tie": 10}, id)


func _tap(id: String) -> void:
	var button := _button(id)
	if not button:
		return
	var parent := button.get_parent()
	while parent:
		if parent is ScrollContainer:
			parent.ensure_control_visible(button)
		parent = parent.get_parent()
	await wait_process_frames(2)
	var point := button.get_global_rect().get_center()
	assert_true(_viewport.get_visible_rect().has_point(point), "%s · %s" % [id, point])
	for down in [true, false]:
		var event := InputEventScreenTouch.new()
		event.position = point
		event.pressed = down
		_viewport.push_input(event)
		await wait_process_frames(1)
	if SceneManager.is_navigating():
		await wait_until(func(): return not SceneManager.is_navigating(), 3.0)
	await wait_process_frames(2)


func _confirm(expected: int) -> Dictionary:
	var rev := WalletService.revision()
	var before := WalletService.balance()
	if _game.game_id == "dragon_tiger":
		assert_null(_game.find_child("Submit", true, false))
		_game.set_process(false)
		var selection: Dictionary = _game.bets.duplicate()
		_game._tick(16999)
		assert_false(_game.locked)
		assert_eq(WalletService.revision(), rev)
		_game._tick(17000)
		assert_true(_game.locked)
		assert_string_contains(_game._message.text, tr("ROULETTE_CLOSED"))
		_game.clear()
		_game.place("dragon")
		assert_eq(_game.bets, selection)
		_game._tick(20000)
		assert_eq(_game.phase, _game.Phase.RESULT)
	else:
		assert_false(_button("Submit").disabled)
		await _tap("Submit")
		if _game.locked:
			await wait_until(func(): return not _game.locked, 5.0)
		assert_false(_game.locked)
	assert_eq(WalletService.revision(), rev + 1)
	var history := WalletService.history()
	assert_false(history.is_empty())
	if history.is_empty():
		return {}
	var r: Dictionary = history.front()
	assert_eq(r.game, _game.game_id)
	assert_eq(r.state, "completed")
	assert_false(r.user_id.is_empty())
	assert_false(r.request_id.is_empty())
	assert_gte(r.completed_at, r.timestamp)
	assert_gte(r.rules_version, 1)
	assert_gte(r.paytable_version, 1)
	assert_eq(r.stake, expected)
	assert_eq(r.net, r.payout - expected)
	assert_eq(r.balance, before + r.net)
	assert_gte(r.balance, 0)
	assert_eq(WalletService.balance(), r.balance)
	return r


func test_lobby_registers_all_games_and_opens_the_new_scenes() -> void:
	assert_eq(GameCatalog.get_casino_games().size(), 7)
	await _mount("")
	for definition in GameCatalog.get_casino_games():
		var id := GameCatalog.game_id_of(definition)
		var game := GameCatalog.find_by_id(id)
		assert_not_null(game)
		assert_eq(game.category, &"casino")
		assert_does_not_have(GameCatalog.all_game_ids(), id)
		for locale in ["pt_BR", "en", "es"]:
			TranslationServer.set_locale(locale)
			assert_ne(game.display_name(), game.title)
			assert_ne(game.display_description(), game.description)
		TranslationServer.set_locale(_locale)
		await _tap("Btn_" + id)
		assert_eq(_destination, game.scene_path)
	await _tap("Btn_poker")
	assert_eq(_destination, "res://games/poker/PokerGame.tscn")
	await _mount("keno")
	await _tap("Back")
	assert_eq(_destination, MENU)


func test_all_five_games_use_one_wallet_and_persist_their_receipts() -> void:
	WalletService.set_preference("animations", true)
	WalletService.set_preference("reduced_motion", false)
	var initial := WalletService.balance()
	var net := 0
	var receipts := []
	var requests := {}
	for id in GAMES:
		await _mount(id)
		assert_eq(WalletService.game_config(id).minimum, 1)
		await _tap("Chip10")
		await _tap("Chip1")
		var expected := 1
		match id:
			"keno":
				assert_true(_button("Submit").disabled)
				await _tap("Number1")
				await _tap("Number80")
			"baccarat":
				await _tap("Bet_banker")
				assert_false(_button("Submit").disabled)
				await _tap("Bet_player")
				await _tap("Bet_tie")
				await _tap("Undo")
				assert_eq(_game.bets, {"banker": 1, "player": 1})
				await _tap("Undo")
				assert_eq(_game.bets, {"banker": 1})
			"dragon_tiger":
				await _tap("Bet_dragon")
				await _tap("Clear")
				assert_true(_game.bets.is_empty())
				await _tap("Bet_tiger")
				await _tap("Bet_tie")
				expected = 2
			"caca_niqueis":
				assert_true(_button("Minus").disabled)
				await _tap("Plus")
				assert_eq(_game.bets.stake, 2)
				await _tap("Minus")
		assert_eq(WalletService.balance(), initial + net)
		var receipt := await _confirm(expected)
		if receipt.is_empty():
			return
		assert_does_not_have(requests, receipt.request_id)
		requests[receipt.request_id] = true
		receipts.push_front(receipt)
		net += receipt.net
		var result: Dictionary = receipt.result
		match id:
			"keno":
				assert_eq(receipt.picks, [1, 80])
				assert_eq(result.drawn.size(), 20)
				var hits := 0
				for n in result.drawn:
					var mark := "✓" if n in receipt.picks else "•"
					assert_eq(_button("Number%d" % n).text, mark + str(n))
					hits += int(n in receipt.picks)
				assert_eq(result.hits, hits)
				assert_eq(receipt.paytable_version, 2)
				assert_eq(result.multiplier_tenths, 158 if hits == 2 else 0)
				assert_eq(receipt.payout * 100 + receipt.fraction_after - receipt.fraction_before,
					result.multiplier_tenths * 10)
			"baccarat", "dragon_tiger":
				var sides := ["player", "banker"] if id == "baccarat" else ["dragon", "tiger"]
				for side in 2:
					var cards: Array = result.left if side == 0 else result.right
					for i in cards.size():
						var face: Node = _game.board.find_child("%s%d" % [sides[side], i + 1], true, false)
						assert_true(face.revealed)
						assert_eq(face.card, cards[i])
				if id == "dragon_tiger":
					_game._tick(24000)
					assert_false(_game.locked)
					assert_true(_game.bets.is_empty())
				# As fichas do acerto mostram exatamente o que o recibo pagou.
				var returned := 0
				for side_id: String in receipt.bets:
					returned += receipt.bets[side_id] * _game.board._returns[side_id][result.winner]
				assert_eq(returned, preload("res://core/telas/CasinoUI.gd").payout_cents(receipt), id)
				# Repetir ignora toques até 400 ms depois de Limpar, contra toque duplo.
				await wait_seconds(0.45)
				await _tap("Repeat")
				assert_eq(_game.bets, receipt.bets)
				assert_eq(_game.board._winner, "", "a marca da rodada anterior some na próxima seleção")
				assert_eq(WalletService.balance(), receipt.balance)
			"caca_niqueis":
				assert_eq(_game.board.displayed_symbols(), result.symbols)
			"roda_da_fortuna":
				assert_eq(_game.board.pointer_segment(), result.segment)
	assert_eq(WalletService.statistics().rounds, 5)
	_game.free()
	assert_true(WalletService.use_profile(_profile))
	assert_eq(WalletService.history(), receipts)
	assert_eq(WalletService.balance(), initial + net)


func test_fractional_returns_and_losses_are_shown_even_when_a_coin_is_completed() -> void:
	var ui := preload("res://core/telas/CasinoUI.gd")
	var receipt := {"game": "baccarat", "stake": 1, "payout": 2, "fraction_before": 50,
		"fraction_after": 45, "result": {"winner": "banker", "left_score": 0, "right_score": 9}}
	assert_eq(ui.payout_cents(receipt), 195)
	assert_eq(ui.payout_cents({"payout": 38}), 3800)
	for locale in ["pt_BR", "en", "es"]:
		TranslationServer.set_locale(locale)
		var text := ui.round_result(receipt)
		assert_string_contains(text, "1.95\u00a0PT" if locale == "en" else "1,95\u00a0PT")
		assert_string_contains(text, "+0.95\u00a0PT" if locale == "en" else "+0,95\u00a0PT")
		assert_eq(WalletService.format_cents(-50), "−0.50" if locale == "en" else "−0,50")
	TranslationServer.set_locale(_locale)


func test_keno_localized_rules_and_historical_receipts() -> void:
	var ui := preload("res://core/telas/CasinoUI.gd")
	await _mount("keno")
	for locale in ["pt_BR", "en", "es"]:
		TranslationServer.set_locale(locale)
		var factor := "3.8×" if locale == "en" else "3,8×"
		var lines: Array = _game.board.rules()
		assert_eq(lines.size(), 12)
		assert_true(lines[2].ends_with("1 → " + factor))
		assert_true(lines[11].contains("5000"))
		var receipt := {"game": "keno", "picks": [1], "result": {"hits": 1, "multiplier": 3}}
		assert_true(ui.summary(receipt).ends_with("3×"))
		receipt.result = {"hits": 1, "multiplier_tenths": 38}
		assert_true(ui.summary(receipt).ends_with(factor))
	TranslationServer.set_locale(_locale)


func test_keno_quick_pick_is_editable_and_never_charges() -> void:
	await _mount("keno")
	var rev := WalletService.revision()
	for i in 4:
		await _tap("RandomLess")
	assert_true(_button("RandomLess").disabled)
	for count in range(1, 11):
		if count > 1:
			await _tap("RandomMore")
		await _tap("RandomPicks")
		var picks: Array = _game.board.picks()
		assert_eq(picks.size(), count)
		for n in picks:
			assert_between(n, 1, 80)
			assert_eq(picks.count(n), 1)
	assert_true(_button("RandomMore").disabled)
	var current: Array = _game.board.picks()
	await _tap("Number%d" % current.front())
	assert_eq(_game.board.picks().size(), 9)
	await _tap("ClearPicks")
	assert_true(_game.board.picks().is_empty())
	assert_true(_button("Submit").disabled)
	assert_eq(WalletService.revision(), rev)


func test_invalid_rounds_keep_the_entire_wallet_unchanged() -> void:
	var before := WalletService.statistics()
	for args in [
		["keno", {"stake": 10}, []],
		["keno", {"stake": 10}, [1, 1]],
		["keno", {"stake": 10}, [1.5]],
		["keno", {"stake": 10}, [81]],
		["baccarat", {"banker": 0}, []],
		["baccarat", {"player": 10, "winner": 10}, []],
		["dragon_tiger", {"tiger": -10}, []],
		["dragon_tiger", {"dragon": 10, "tiger": 100000}, []],
		["caca_niqueis", {"stake": 10, "payout": 400}, []],
		["caca_niqueis", {"stake": 10}, [1, 2, 3]],
		["roda_da_fortuna", {"stake": 10.5}, []],
		["roda_da_fortuna", {"stake": 10}, [7]],
		["roleta_americana", {"red": 10}, []],
	]:
		var receipt := await WalletService.play_round(args[0], args[1], args[2])
		assert_has(receipt, "error", str(args))
		assert_eq(WalletService.statistics(), before)
	assert_true(WalletService.history().is_empty())


func test_all_125_reel_positions_and_12_pointer_landings_match_receipts() -> void:
	await _mount("caca_niqueis")
	var symbols := {"cherry": 8, "lemon": 4, "bell": 12, "diamond": 16, "seven": 40}
	for a in symbols:
		for b in symbols:
			for c in symbols:
				var line: Array[String] = [a, b, c]
				var value: int = symbols[a] if a == b and b == c else (2 if a == b else 0)
				await _game.board.present({"result": {"symbols": line, "multiplier": value}}, false)
				assert_eq(_game.board.displayed_symbols(), line)
	await _mount("roda_da_fortuna")
	var units := [2, 0, 4, 1, 0, 2, 0, 8, 0, 1, 4, 0]
	var rotor := _game.board.find_child("Rotor", true, false) as Control
	for i in units.size():
		await _game.board.present({"result": {"segment": i, "half_units": units[i]}}, false)
		assert_eq(_game.board.pointer_segment(), i)
		assert_almost_eq(sin(rotor.rotation + i * TAU / 12), 0.0, 0.00001)
	assert_true(WalletService.history().is_empty(), "a apresentação nunca liquida uma rodada")


func test_baccarat_explica_ficha_maior_que_o_restante() -> void:
	await _mount("baccarat")
	var amount := WalletService.balance() - 1
	_game.bets = {"player": amount}
	_game._chip = 5
	_game.place("banker")
	assert_eq(_game.bets, {"player": amount})
	assert_eq(_game._message.text, tr("CASINO_SMALLER_CHIP") % WalletService.format_coins(1))
	_game._choose(1)
	_game.place("banker")
	assert_eq(_game._stake(), WalletService.balance())
	assert_eq(_game._message.text, "")


func test_segundo_toque_em_limpar_nao_repete_a_aposta() -> void:
	await _mount("baccarat")
	_game._last = {"stake": 1, "bets": {"player": 1}}
	_game.place("tie")
	assert_true(_button("Clear").is_visible_in_tree())
	assert_false(_button("Repeat").is_visible_in_tree())
	_game.clear()
	assert_true(_button("Repeat").is_visible_in_tree())
	_game._repeat_pressed()
	assert_true(_game.bets.is_empty(), "o mesmo gesto que limpou não recoloca as fichas")
	_game._cleared_ms -= 400
	_game._repeat_pressed()
	assert_eq(_game.bets, {"player": 1})


func test_nome_do_jogo_cabe_inteiro_na_barra() -> void:
	for id in GAMES:
		await _mount(id)
		for size in [Vector2i(720, 1280), Vector2i(1280, 720)]:
			_viewport.size = size
			await wait_process_frames(4)
			var title: Label = _game._title
			var px := title.get_theme_font_size("font_size")
			assert_gte(px, 26, "%s · %s" % [id, size])
			assert_lte(title.get_line_count(), 2, "%s · %s" % [id, size])
			assert_eq(title.get_visible_line_count(), title.get_line_count(), "%s · %s" % [id, size])


func test_dragon_deals_backs_before_closing_and_only_flips_in_place() -> void:
	WalletService.set_preference("animations", true)
	WalletService.set_preference("reduced_motion", false)
	await _mount("dragon_tiger")
	_game.set_process(false)
	var stage: Control = _game.board.get_node("Hands")
	var dragon: Node = stage.get_node("dragon1")
	var tiger: Node = stage.get_node("tiger1")
	_game._tick(13999)
	assert_false(dragon.visible)
	assert_false(tiger.visible)
	_game._tick(14500)
	assert_true(dragon.visible)
	assert_lt(dragon.scale.y, 1.0)
	assert_false(tiger.visible)
	_game._tick(15500)
	assert_eq(dragon.scale, Vector2.ONE)
	assert_true(tiger.visible)
	assert_lt(tiger.scale.y, 1.0)
	_game._tick(16000)
	await wait_process_frames(4)
	assert_false(_game.locked)
	assert_true(_game._deal.is_empty())
	for face in [dragon, tiger]:
		assert_true(face.visible)
		assert_eq(face.scale, Vector2.ONE)
		assert_false(face.revealed)
		assert_true(face.card.is_empty())
	var landing := [dragon.position, tiger.position]
	var hidden := stage.accessibility_name
	_game._tick(17000)
	await wait_process_frames(4)
	assert_string_contains(_game._message.text, tr("ROULETTE_CLOSED"))
	assert_eq([dragon.position, tiger.position], landing)
	assert_eq(dragon.scale, Vector2.ONE)
	assert_eq(tiger.scale, Vector2.ONE)
	_game._tick(19100)
	assert_true(_button("History").disabled)
	assert_true(_button("Balance").disabled)
	assert_eq([dragon.position, tiger.position], landing)
	assert_eq(stage.accessibility_name, hidden)
	for face in [dragon, tiger]:
		assert_lt(face.scale.x, 1.0)
		assert_eq(face.scale.y, 1.0)
		assert_false(face.revealed)
	_game._tick(20000)
	assert_false(_button("History").disabled)
	assert_false(_button("Balance").disabled)
	assert_eq([dragon.position, tiger.position], landing)
	assert_true(dragon.revealed)
	assert_true(tiger.revealed)
	assert_ne(stage.accessibility_name, hidden)
	_game._tick(24000)
	for face in [dragon, tiger]:
		assert_false(face.revealed)
		assert_true(face.card.is_empty())
		assert_false(face.visible)


func test_dragon_spectator_sees_cards_without_spending_or_repeating() -> void:
	await _mount("dragon_tiger")
	_game.set_process(false)
	var before := WalletService.statistics()
	_game._tick(16000)
	var dragon: Node = _game.board.find_child("dragon1", true, false)
	assert_true(dragon.visible)
	assert_false(dragon.revealed)
	assert_eq(dragon.scale, Vector2.ONE)
	_game._tick(17000)
	assert_true(_game.locked)
	_game._tick(19999)
	assert_false(dragon.revealed)
	assert_eq(dragon.scale, Vector2.ONE)
	_game._tick(20000)
	assert_eq(_game._deal.left.size(), 1)
	assert_eq(_game._deal.right.size(), 1)
	assert_true(dragon.revealed)
	assert_true(_game.board.find_child("tiger1", true, false).revealed)
	_game._tick(24000)
	assert_true(_game._deal.is_empty())
	assert_true(_button("Repeat").disabled)
	assert_eq(WalletService.statistics(), before)


func test_odds_and_rules_are_reachable_from_every_question_mark() -> void:
	var revision := WalletService.revision()
	for id in GAMES + ["roleta_americana"]:
		await _mount(id)
		if id == "keno":
			await _tap("Number1")
			await _tap("Number2")
		elif id == "baccarat":
			await _tap("Bet_banker")
		elif id == "roleta_americana":
			_game.place("red")
		for locale in ["pt_BR", "en", "es"]:
			TranslationServer.set_locale(locale)
			await _tap("Help")
			var panel := _game.get_node("CasinoPanel") as CanvasLayer
			assert_eq(_button("Chances").text, tr("CASINO_ODDS_TITLE"))
			assert_ne(_button("Chances").text, "CASINO_ODDS_TITLE")
			var summaries := panel.find_children("Summary", "HBoxContainer", true, false)
			assert_gt(summaries.size(), 0, id)
			for summary: HBoxContainer in summaries:
				assert_true(summary.is_visible_in_tree())
				assert_eq(summary.get_child_count(), 3)
				for metric in summary.get_children():
					assert_false(metric.get_child(0).text.begins_with("CASINO_"))
					assert_true(metric.get_child(1).text.ends_with("%"))
			if id == "keno":
				assert_eq(summaries.size(), 10)
				assert_string_contains(_button("Expand0").text, "2")
				await _tap("Expand0")
				assert_false(panel.find_child("Details", true, false).is_visible_in_tree())
			elif id in ["baccarat", "roleta_americana"]:
				var first: Label = summaries.front().get_parent().get_child(0)
				assert_eq(first.text, tr("CARD_BANKER" if id == "baccarat" else "ROULETTE_EVEN_MONEY"))
			await _tap("HowTo")
			assert_false(summaries.front().is_visible_in_tree())
			await _tap("Chances")
			assert_true(summaries.front().is_visible_in_tree())
			await _tap("ClosePanel")
	assert_eq(WalletService.revision(), revision)


func test_help_history_keyboard_and_touch_targets_after_resize() -> void:
	for id in GAMES:
		await _mount(id)
		_button("Help").grab_focus()
		for down in [true, false]:
			var event := InputEventKey.new()
			event.keycode = KEY_ENTER
			event.pressed = down
			_viewport.push_input(event)
			await wait_process_frames(2)
		assert_true(_game.has_node("CasinoPanel"), id)
		await _tap("ClosePanel")
		await _tap("History")
		assert_true(_game.has_node("CasinoPanel"), id)
		await _tap("ClosePanel")
		for size in [Vector2i(720, 960), Vector2i(720, 1600), Vector2i(1280, 720),
				Vector2i(1920, 1080), Vector2i(720, 1280)]:
			_viewport.size = size
			await wait_process_frames(4)
			var visible := _viewport.get_visible_rect()
			for b in _game.find_children("*", "Button", true, false):
				if not b.is_visible_in_tree():
					continue
				var context := "%s · %s · %s" % [id, size, b.name]
				assert_true(b.text != "" or b.accessibility_name != "", context)
				assert_eq(b.focus_mode, Control.FOCUS_ALL, context)
				assert_gte(minf(b.size.x, b.size.y), UIKit.TOQUE_MIN, context)
				var parent: Node = b.get_parent()
				var target: Control = b
				while parent:
					if parent is ScrollContainer:
						target = parent
					parent = parent.get_parent()
				assert_true(visible.encloses(target.get_global_rect()), context)
			if id == "keno":
				var grid := _game.find_child("KenoGrid", true, false) as GridContainer
				assert_eq(grid.get_child_count(), 80)
				if size.x == 1920:
					assert_eq(grid.columns, 10)
				elif size.x == 720:
					assert_between(grid.columns, 5, 7)


func test_interrupted_animation_cannot_replay_or_lose_a_round() -> void:
	WalletService.set_preference("animations", true)
	WalletService.set_preference("reduced_motion", false)
	await _mount("roda_da_fortuna")
	await _tap("Submit")
	if WalletService.animations_enabled():
		assert_true(_game.locked)
		assert_true(_button("Submit").disabled)
		await _tap("Submit")
	assert_eq(WalletService.statistics().rounds, 1)
	var receipt: Dictionary = WalletService.history().front()
	_game.free()
	await wait_process_frames(2)
	assert_true(WalletService.use_profile(_profile))
	assert_eq(WalletService.history(), [receipt])
	assert_eq(WalletService.balance(), receipt.balance)
