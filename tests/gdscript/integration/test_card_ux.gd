extends GutTest

const Pointer := preload("res://tests/gdscript/integration/pointer_events.gd")
const CLASSIC := preload("res://games/paciencia/KlondikeGame.tscn")
const SPIDER := preload("res://games/paciencia_spider/SpiderGame.tscn")
const MEMORY := preload("res://games/memoria/MemoryGame.tscn")
const COLORS := preload("res://games/unolike/UnoLikeGame.tscn")
const HEARTS := preload("res://games/copas/HeartsGame.tscn")
const CardStage := preload("res://shared/casino/CardStage.gd")

var vp: SubViewport
var game


func _mount(scene: PackedScene) -> void:
	vp = SubViewport.new()
	vp.size = Vector2i(720, 1280)
	vp.handle_input_locally = true
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child_autofree(vp)
	game = scene.instantiate()
	vp.add_child(game)
	await wait_process_frames(5)
	game.hide_rules()


func test_each_suit_matches_its_atlas_row_and_ink() -> void:
	for value in range(1, 14):
		for suit in [Card.Suit.SPADES, Card.Suit.HEARTS, Card.Suit.DIAMONDS, Card.Suit.CLUBS]:
			var card := Card.new(value, suit)
			var face := CardTable3D.face_of(card)
			var symbol := card.get_suit_symbol()
			assert_eq(CardAtlas3D.face_uv(card.get_display_value(), symbol),
				CardAtlas3D.face_uv(face[0], face[1]), card.get_short_name())
			assert_eq(CardArt2D.is_red(symbol), card.is_red())
			assert_eq(CardArt2D.suit_symbol(face[1]), symbol)


func _run_fixture() -> void:
	for col in game.tableau:
		col.clear()
	var back := Card.new(8, Card.Suit.SPADES)
	back.is_face_up = false
	game.tableau[0].push_many([back, Card.new(6, Card.Suit.HEARTS), Card.new(5, Card.Suit.SPADES)])
	game.tableau[1].push(Card.new(7, Card.Suit.CLUBS))
	game.tableau[2].push(Card.new(6, Card.Suit.DIAMONDS))
	game._update_ui()


func _top(col: int) -> Vector2:
	return game.tableau_buttons[col].get_global_rect().get_center()


func _exposed(col: int, row: int) -> Vector2:
	var rect: Rect2 = game._picker._rects[col][row]
	var next: Rect2 = game._picker._rects[col][row + 1]
	return Vector2(rect.get_center().x, (rect.position.y + next.position.y) / 2)


func test_tap_exposed_run_then_destination_and_undo_flip() -> void:
	await _mount(CLASSIC)
	_run_fixture()
	Pointer.tap(vp, _exposed(0, 1), 1)
	assert_eq(game.selected_card_idx, 1)
	assert_eq(game._picker._legal, [1])
	Pointer.tap(vp, _top(1), 1)
	assert_eq(game.tableau[1].size(), 3)
	assert_eq(game.tableau[1].peek().value, 5)
	assert_true(game.tableau[0].peek().is_face_up)
	game._on_undo_pressed()
	assert_false(game.tableau[0].get_card(0).is_face_up)
	assert_eq(game.tableau[0].size(), 3)
	assert_eq(game.moves_count, 0)


func test_drag_whole_run_or_just_top_and_cancel() -> void:
	await _mount(CLASSIC)
	_run_fixture()
	var from := _exposed(0, 1)
	Pointer.drag(vp, from, _top(1), 3, true)
	assert_eq(game.moves_count, 0)
	assert_true(game._picker._lifted.is_empty())
	Pointer.drag(vp, from, _top(1), -1)
	assert_eq(game.tableau[1].size(), 3)
	game._on_undo_pressed()
	Pointer.drag(vp, _top(0), _top(2), 3)
	assert_eq(game.tableau[0].size(), 2)
	assert_eq(game.tableau[2].size(), 2)


func test_foundation_cannot_take_the_ace_from_a_selected_run() -> void:
	await _mount(CLASSIC)
	game.tableau[0].clear()
	game.tableau[0].push_many([Card.new(2, Card.Suit.HEARTS), Card.new(1, Card.Suit.SPADES)])
	game._update_ui()
	Pointer.tap(vp, _exposed(0, 0), 0)
	Pointer.tap(vp, game.foundation_buttons[0].get_global_rect().get_center(), 0)
	assert_true(game.foundations[0].is_empty())
	assert_true(game.history.is_empty())
	Pointer.tap(vp, _top(0), 0)
	Pointer.tap(vp, game.foundation_buttons[0].get_global_rect().get_center(), 0)
	assert_eq(game.foundations[0].size(), 1)


func test_hint_selects_a_legal_move_without_changing_the_deal() -> void:
	await _mount(CLASSIC)
	_run_fixture()
	game._on_hint_pressed()
	assert_eq(game.selected_card_idx, 1)
	assert_eq(game._picker._legal, [1])
	assert_eq(game.moves_count, 0)
	Pointer.tap(vp, game.btn_stock.get_global_rect().get_center(), 2)
	assert_eq(game.waste.size(), 1)
	assert_true(game._picker._legal.is_empty())
	game._on_undo_pressed()
	assert_true(game.waste.is_empty())
	assert_eq(game.stock.size(), 24)


func test_classic_long_run_after_resize() -> void:
	await _check_long_run(CLASSIC)


func test_spider_long_run_after_resize() -> void:
	await _check_long_run(SPIDER)


func _check_long_run(scene: PackedScene) -> void:
	await _mount(scene)
	var col: CardPile = game.tableau[5]
	col.pop()
	for i in 12:
		var red: bool = i % 2 == 0 or scene == SPIDER
		col.push(Card.new(13 - i, Card.Suit.HEARTS if red else Card.Suit.CLUBS))
	game._update_ui()
	for size in [Vector2i(720, 1280), Vector2i(720, 960), Vector2i(720, 1600), Vector2i(1280, 720)]:
		vp.size = size
		await wait_process_frames(4)
		var rects: Array = game._picker._rects[5]
		if size.x > size.y:
			assert_gte(game.tableau_buttons[0].size.x, UIKit.TOQUE_MIN)
		for i in range(rects.size() - 12, rects.size() - 1):
			var visible: float = rects[i + 1].position.y - rects[i].position.y
			assert_gte(visible, rects[i].size.y * 0.29, "índice de %s em %s" % [i, size])
			assert_gte(visible, 17.0, "a sequência não pode virar uma faixa ilegível")
		for i in game.tableau.size():
			assert_eq(game._picker.target_at(_top(i)), i)
			assert_lt(game.tableau_buttons[i].get_global_rect().end.y, game.btn_undo.get_global_rect().position.y)


func test_memory_swipe_does_not_flip_and_raw_touch_works() -> void:
	await _mount(MEMORY)
	var center: Vector2 = game.cards[0].get_global_rect().get_center()
	Pointer.drag(vp, center, center + Vector2(0, 36), 1)
	assert_null(game.first_card)
	Pointer.tap(vp, center, 1)
	assert_eq(game.first_card, game.cards[0])


func test_initial_color_hand_shows_all_seven_cards() -> void:
	await _mount(COLORS)
	var strip: Control = game.player_cards_container.get_parent()
	for view: Control in game.player_cards_container.get_children():
		assert_true(strip.get_global_rect().encloses(view.get_global_rect()))
		assert_gte(view.size.x, UIKit.TOQUE_MIN)


func test_hearts_all_thirteen_cards_are_separate_and_tappable() -> void:
	await _mount(HEARTS)
	var table: CardTable3D = game.table
	assert_eq(table.hand_size(0), 13)
	for i in 13:
		var position := table.slot(0, i, 13)
		for j in i:
			var delta := (position - table.slot(0, j, 13)).abs()
			assert_true(delta.x >= Tokens3D.CARD_WIDTH or delta.z >= Tokens3D.CARD_LENGTH)
		var center := table.picker.screen_of("h:%d" % i)
		Pointer.tap(vp, center, 1)
		assert_eq(game.selected_pass, [table.model_at(0, i)])
		Pointer.tap(vp, center, 1)
		assert_true(game.selected_pass.is_empty())


func test_baccarat_third_card_keeps_the_two_hands_readable() -> void:
	var stage := CardStage.new()
	add_child_autofree(stage)
	stage.setup(true)
	var deal := {
		"left": [{"rank": 5, "suit": "H"}, {"rank": 10, "suit": "D"}, {"rank": 11, "suit": "S"}],
		"right": [{"rank": 7, "suit": "C"}, {"rank": 13, "suit": "H"}],
		"winner": "banker", "left_score": 5, "right_score": 7
	}
	stage.render_deal(deal, 1.0, 1.0)
	for size in [Vector2(688, 540), Vector2(688, 740), Vector2(1248, 250)]:
		stage.size = size
		var seen: Array[Rect2] = []
		for face: Control in stage.get_children():
			if not face.visible:
				continue
			assert_true(Rect2(Vector2.ZERO, size).encloses(face.get_rect()))
			for rect in seen:
				assert_false(rect.intersects(face.get_rect()))
				assert_eq(rect.size, face.size)
			seen.append(face.get_rect())
		assert_eq(seen.size(), 5)
