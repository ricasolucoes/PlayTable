extends GutTest

## A mesa de Buraco, Cacheta e Pife: o que se vê é a vista do motor, e a
## animação sempre termina nela.

var _viewport: SubViewport
var _screen


func before_each() -> void:
	_viewport = SubViewport.new()
	_viewport.size = Vector2i(720, 1280)
	add_child_autofree(_viewport)


func _open(id: String) -> void:
	if is_instance_valid(_screen):
		_screen.free()
	_screen = (load("res://games/%s/Game.tscn" % id) as PackedScene).instantiate()
	_viewport.add_child(_screen)
	await wait_process_frames(5)


func _turn() -> void:
	_screen.act("draw")
	for i in 6:
		if _screen._available("finish"):
			_screen.act("finish")
			return
		_screen.act("hint")
		if _screen._available("lay"):
			_screen.act("lay")
			continue
		if _screen._available("discard"):
			break
		if not _screen.state.buttons.any(func(b): return b.action.begins_with("add:") and _screen.act(b.action)):
			break
	_screen.act("discard")


func _faces(cards: Array) -> Array:
	return cards.map(func(c): return c.value if c is Control else c.face)


func _check(context: String) -> void:
	var table = _screen._table_view
	var state: Dictionary = _screen.state
	for i in range(1, 4):
		assert_eq(table._seats[i].title, state.names[i], context)
		assert_eq(table._fans[i].count, int(state.counts[i]), context)
		assert_eq(table._seats[i].active, state.turn == i, context)
	assert_eq(table._runs.size(), state.rows.size() - 1, context)
	for run in table._runs:
		for row in state.rows.slice(1):
			if row.title.get_slice(" •", 0) == run.key and _screen.game_id == "buraco":
				assert_eq(_faces(run.cards), _faces(row.cards), context)
	var drawn := 0
	for card in table._cards.get_children():
		assert_true(card.visible, context)
		assert_almost_eq(card.modulate.a, 1.0, 0.01, context)
		assert_true(card.scale.is_equal_approx(Vector2.ONE), context)
		drawn += 1
	assert_gt(drawn, 0, context)


func test_a_partida_inteira_fica_igual_a_vista_do_motor() -> void:
	for id in ["buraco", "cacheta", "pife"]:
		await _open(id)
		for i in 120:
			if _screen.state.over:
				break
			if _screen._available("next"):
				_screen.act("next")
			_turn()
			# Cortar a animação leva direto ao estado final.
			_screen._refresh("resize")
			if i % 8 == 0:
				_check("%s %d" % [id, i])
		assert_true(_screen.state.over, id)
		_check(id + " fim")


func test_a_animacao_do_descarte_termina_sozinha() -> void:
	for id in ["buraco", "cacheta", "pife"]:
		await _open(id)
		_turn()
		var length: float = _screen._table_view.length
		if WalletService.animations_enabled():
			assert_gt(length, 0.0, id)
		assert_lt(length, 3.0, id)
		await wait_seconds(length + 0.4)
		assert_false(_screen._table_view.busy(), id)
		_check(id)


func test_a_batida_abre_os_tres_jogos() -> void:
	# A sua batida recolhe a mão e a dos outros não: as duas precisam aparecer.
	var seen := {}
	for attempt in 40:
		if seen.size() == 2:
			break
		await _open("pife")
		for i in 40:
			if _screen.state.over:
				break
			_turn()
		var table = _screen._table_view
		var mine: bool = table.winner() == 0
		if table.winner() < 0 or seen.has(mine):
			continue
		seen[mine] = true
		await wait_seconds(table.length + 0.4)
		assert_false(table.busy())
		assert_eq(table._runs.size(), 3)
		_check("batida")
		assert_null(_screen.find_child("Stock", true, false))
		assert_eq(_screen.find_child("Hand_0", true, false) == null, mine)
		if not mine:
			assert_true(table._seats[table.winner()].winner)
	assert_eq(seen.size(), 2, "batida sua e de um adversário")


func test_a_ordem_dos_descartes_vem_da_frase_do_motor() -> void:
	var table := preload("res://shared/social/rummy/RummyTable.gd")
	var view := {"names": ["Você", "J.R.", "Léo", "Clara"],
		"message": "Você descartou 10♣. J.R. descartou A♦. Clara pegou o descarte. Clara descartou 2♠."}
	assert_eq(table.discards(view), [{"seat": 0, "face": "10♣"}, {"seat": 1, "face": "A♦"}, {"seat": 3, "face": "2♠"}])
