extends GutTest

## A mesa do Truco lê frases do motor. Uma partida inteira ao acaso confere que
## a leitura bate com o que o motor disse e que cortar a animação não muda nada.
const GAMES := ["truco_paulista", "truco_mineiro"]
const Reading := preload("res://shared/social/truco/TrucoReading.gd")
const Pointer := preload("res://tests/gdscript/integration/pointer_events.gd")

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
	_screen = (load("res://games/%s/Game.tscn" % id) as PackedScene).instantiate()
	_viewport.add_child(_screen)
	await wait_process_frames(4)


func _commands() -> Array:
	var all := []
	for entry: Dictionary in _screen.state.hand + _screen.state.buttons:
		if entry.has("action"):
			all.append(entry.action)
	return all


func _check(context: String) -> void:
	var view: Reading = _screen.view
	assert_eq(view.names.size(), 4, context)
	assert_false(view.names.has(""), context)
	assert_true(str(_screen.state.score).begins_with("Nós %d × %d Elas" % [view.score[0], view.score[1]]), context)
	assert_true(view.steps.has(view.value), context)
	assert_lte(view.tricks.size(), 3, context)
	assert_between(view.held(1) + view.held(2) + view.held(3), 0, 9, context)
	if view.phase == Reading.Phase.OFFER:
		assert_true(view.caller in [1, 3], context)
		assert_true(view.steps.has(view.asked), context)
	if view.plays.size() == 4 and view.tricks[-1] != Reading.TIE:
		assert_eq(view.trick_winner() % 2, view.tricks[-1], context)
	if view.phase in [Reading.Phase.END_HAND, Reading.Phase.OVER]:
		assert_eq(view.hand_winner() == Reading.TIE, view.message.begins_with("Três empates"), context)


## O que está sobre a mesa: valor e lugar de cada carta visível.
func _laid_out() -> Array:
	var cards := []
	for card: Control in _screen._table_view._cards.get_children():
		if card.visible:
			cards.append("%s %s" % [card.value, card.position.round()])
	cards.sort()
	return cards


func test_partidas_ao_acaso_leem_a_vista_e_podem_ser_apressadas() -> void:
	for id in GAMES:
		await _open(id)
		var turns := 0
		while not _screen.state.over and turns < 160:
			turns += 1
			var action: String = _commands().pick_random()
			var context := "%s · %s · %s" % [id, action, _screen.state.status]
			assert_true(_screen.act(action), context)
			_check(context)
			# Parte das jogadas interrompe a animação anterior no meio.
			if turns % 3 == 0:
				await wait_process_frames(2)
		assert_true(_screen.state.over, id)
		assert_not_null(_screen.find_child("Action_restart", true, false), id)
		_screen._table_view.settle()
		var resting := _laid_out()
		_screen._refresh("resize")
		assert_eq(_laid_out(), resting, id)


func test_soltar_a_carta_de_volta_na_mao_desiste_da_jogada() -> void:
	for id in GAMES:
		await _open(id)
		var card: Control = _screen.find_child("Hand_0", true, false)
		var from := card.get_global_rect().get_center()
		Pointer.drag(_viewport, from, from + Vector2(130, 20), 0)
		await wait_process_frames(2)
		assert_eq(_screen.state.hand.size(), 3, id)


func test_as_adversarias_ficam_dos_lados_e_o_parceiro_em_frente() -> void:
	for id in GAMES:
		await _open(id)
		for extent in [Vector2i(720, 1280), Vector2i(1280, 720)]:
			_viewport.size = extent
			await wait_process_frames(4)
			var table: Control = _screen._table_view
			var middle := table.size.x * 0.5
			var seats: Array = table._seats
			# O lado de cada uma segue para onde o retrato olha: o centro da mesa.
			var right: TableSeat = seats[1] if seats[1].position.x > middle else seats[3]
			var left: TableSeat = seats[3] if right == seats[1] else seats[1]
			assert_gt(right.position.x, middle, id)
			assert_lt(left.get_rect().end.x, middle, id)
			assert_almost_eq(seats[2].get_rect().get_center().x, middle, 1.0, id)
			for i in range(1, 4):
				assert_eq(seats[i].title, _screen.view.names[i], id)
				assert_true(Rect2(Vector2.ZERO, table.size).encloses(seats[i].get_rect()), "%s · %s" % [id, extent])
