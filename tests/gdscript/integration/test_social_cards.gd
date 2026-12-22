extends GutTest

const TRUCO := ["truco_paulista", "truco_mineiro"]
const Pointer := preload("res://tests/gdscript/integration/pointer_events.gd")
const RUMMY := ["buraco", "cacheta", "pife"]

var _viewport: SubViewport
var _screen


func before_each() -> void:
	_viewport = SubViewport.new()
	_viewport.size = Vector2i(720, 1280)
	_viewport.handle_input_locally = true
	_viewport.gui_embed_subwindows = false
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child_autofree(_viewport)


func _open(id: String) -> void:
	if is_instance_valid(_screen):
		_screen.free()
	var definition := GameCatalog.find_by_id(id)
	assert_not_null(definition, id)
	assert_eq(definition.category, &"cards")
	_screen = (load(definition.scene_path) as PackedScene).instantiate()
	_viewport.add_child(_screen)
	await wait_process_frames(5)
	assert_eq(_screen.game_id, id)
	assert_false(_screen.state.is_empty(), id)
	assert_false(_screen.rules().is_empty(), id)
	assert_not_null(_screen.find_child("Score", true, false), id)


func _tap(id: String) -> void:
	var b := _screen.find_child(id, true, false) as Button
	assert_not_null(b, "%s · %s" % [_screen.game_id, id])
	if not b:
		return
	var parent := b.get_parent()
	while parent:
		if parent is ScrollContainer:
			parent.ensure_control_visible(b)
		parent = parent.get_parent()
	await wait_process_frames(2)
	var center := b.get_global_rect().get_center()
	assert_true(_viewport.get_visible_rect().has_point(center), id)
	for down in [true, false]:
		var event := InputEventScreenTouch.new()
		event.position = center
		event.pressed = down
		_viewport.push_input(event)
		await wait_process_frames(1)
	await wait_process_frames(4)


func _drag_card(source: String, target: String, finger: int) -> void:
	var from: Control = _screen.find_child(source, true, false)
	var to: Control = _screen.find_child(target, true, false)
	Pointer.drag(_viewport, from.get_global_rect().get_center(), to.get_global_rect().get_center(), finger)
	await wait_process_frames(4)


func test_os_textos_das_decisoes_preservam_valores_e_nomes() -> void:
	var text := preload("res://shared/social/CardText.gd")
	assert_eq(text.display("Duda pediu 3!", "en"), "Duda called 3!")
	assert_eq(text.display("Duda pediu 4!", "es"), "Duda pidió 4!")
	assert_eq(text.display("Descartar 10♣", "en"), "Discard 10♣")
	assert_eq(text.display("Vaza 1 de 3 · Sua vez", "en"), "Trick 1 of 3 · Your turn")
	assert_eq(text.display("Você 2 × 0 Banca", "es"), "Tú 2 × 0 Banca")


func test_arrastar_carta_da_mao_para_a_mesa() -> void:
	for id in TRUCO:
		await _open(id)
		await _drag_card("Hand_0", "Table", 1)
		assert_eq(_screen.state.hand.size(), 2, id)
	await _open("fodinha")
	await _tap("Action_guess_0")
	await _drag_card("Hand_0", "Table", -1)
	assert_true(_screen.state.hand.is_empty())


func test_arrastar_monte_para_mao_e_descartar() -> void:
	for id in RUMMY:
		await _open(id)
		var n: int = _screen.state.hand.size()
		await _drag_card("Stock", "Hand", 0)
		assert_eq(_screen.state.hand.size(), n + 1, id)
		var table: Control = _screen.body.get_node("Table")
		var before: Dictionary = _screen.state.duplicate(true)
		_screen._drop_card(_screen.state.hand[0].action, table.global_position + Vector2.ONE)
		assert_eq(_screen.state, before, id)
		await _drag_card("Hand_0", "DiscardPile", -1)
		assert_eq(_screen.state.hand.size(), n, id)


func test_truco_shows_public_reference_then_plays_a_trick() -> void:
	for id in TRUCO:
		await _open(id)
		assert_eq(_screen.state.rows[0].cards.size(), 4 if id == "truco_mineiro" else 1)
		assert_eq(_screen.state.hand.size(), 3)
		await _tap("Hand_0")
		assert_eq(_screen.state.hand.size(), 2)
		# A IA adversária pode pedir um aumento antes de concluir a vaza.
		for level in 4:
			if not _screen.find_child("Action_accept", true, false):
				break
			await _tap("Action_accept")
		if _screen.state.rows[1].cards.size() == 4:
			await _tap("Action_next")
			assert_eq(_screen.state.hand.size(), 2)
		else:
			assert_not_null(_screen.find_child("Action_next", true, false))


func test_fodinha_runs_a_prediction_and_a_complete_hand() -> void:
	await _open("fodinha")
	await _tap("Action_guess_0")
	await _tap("Hand_0")
	assert_eq(_screen.state.rows[1].cards.size(), 4)
	assert_true(_screen.state.hand.is_empty())
	await _tap("Action_next")
	assert_eq(_screen.state.hand.size(), 2)


func test_seven_hides_the_dealer_and_restarts_after_three_points() -> void:
	await _open("sete_e_meio")
	for i in 5:
		assert_eq(_screen.state.rows[0].cards[0].face, "?")
		await _tap("Action_stand")
		assert_ne(_screen.state.rows[0].cards[0].face, "?")
		if _screen.state.over:
			break
		await _tap("Action_next")
	assert_true(_screen.state.over)
	await _tap("Action_restart")
	assert_false(_screen.state.over)
	assert_eq(_screen.state.rows[0].cards[0].face, "?")


func test_rummy_draw_select_clear_and_discard() -> void:
	var before := WalletService.balance()
	for id in RUMMY:
		await _open(id)
		var initial := 11 if id == "buraco" else 9
		assert_eq(_screen.state.hand.size(), initial)
		await _tap("Action_draw")
		assert_eq(_screen.state.hand.size(), initial + 1)
		var origin: Vector2 = _screen.find_child("Hand_0", true, false).global_position
		await _tap("Hand_0")
		assert_true(_screen.state.hand[0].selected)
		assert_eq(_screen.find_child("Hand_0", true, false).global_position, origin, id)
		await _tap("Action_clear")
		assert_false(_screen.state.hand[0].selected)
		await _tap("Hand_0")
		await _tap("Action_discard")
		assert_eq(_screen.state.hand.size(), initial)
	assert_eq(WalletService.balance(), before)


func test_card_piles_and_multiple_pages_keep_commands_and_selection() -> void:
	await _open("buraco")
	await _tap("Stock")
	await _tap("Hand_0")
	assert_true(_screen.state.hand[0].selected)
	# Exercita a geometria de um lixo grande sem depender de uma distribuição.
	var extra: Array = _screen.state.hand.slice(1, 6)
	_screen.state.hand.append_array(extra)
	_screen._refresh("resize")
	await wait_process_frames(4)
	await _tap("NextCards")
	assert_null(_screen.find_child("Hand_0", true, false))
	assert_eq(_screen.find_child("Hand_12", true, false).get_meta("action"), extra[0].action)
	await _tap("PreviousCards")
	assert_true(_screen.find_child("Hand_0", true, false).get_meta("selected"))
	await _open("pife")
	await _tap("DiscardPile")
	assert_eq(_screen.state.hand.size(), 10)


func test_layout_keeps_targets_readable_and_reachable() -> void:
	for id in TRUCO + RUMMY + ["fodinha", "sete_e_meio"]:
		await _open(id)
		for dimensions in [Vector2i(720, 1280), Vector2i(1280, 720), Vector2i(960, 720), Vector2i(720, 1560)]:
			_viewport.size = dimensions
			await wait_process_frames(5)
			for b in _screen.find_children("*", "Button", true, false):
				if not b.is_visible_in_tree():
					continue
				var context := "%s · %s · %s" % [id, dimensions, b.name]
				assert_false(b.accessibility_name.is_empty(), context)
				assert_gte(minf(b.size.x, b.size.y), UIKit.TOQUE_MIN, context)
				assert_gte(b.global_position.x, 0.0, context)
				assert_lte(b.get_global_rect().end.x, float(dimensions.x), context)
				assert_lte(b.get_global_rect().end.y, float(dimensions.y), context)
