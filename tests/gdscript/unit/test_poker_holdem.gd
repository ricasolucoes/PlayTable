extends GutTest

const Rules := preload("res://games/poker/HoldemRules.gd")
const Rank := preload("res://games/poker/HoldemRank.gd")
const Bot := preload("res://games/poker/HoldemAI.gd")


func _cards(text: String) -> Array[Card]:
	var cards: Array[Card] = []
	for token in text.split(" "):
		cards.append(Card.new(2 + "23456789TJQKA".find(token[0]), 1 + "HDCS".find(token[1])))
	return cards


func test_uses_best_five_and_all_kickers() -> void:
	assert_eq(Rank.name_key(Rank.score(_cards("AS 2S 3S 4S 5S 6C 7C"))), "POKER_HAND_STRAIGHT_FLUSH")
	assert_eq(Rank.name_key(Rank.score(_cards("AS KS QS JS TS 9S 9C"))), "POKER_HAND_ROYAL_FLUSH")
	assert_gt(Rank.score(_cards("2C 3S 4D 5H 6C AD KS")), Rank.score(_cards("2C 3S 4D 5H KC AD KS")))
	assert_gt(Rank.score(_cards("KS KD KC 2C 2D 2H 6S")), Rank.score(_cards("QS QD QC KH KS AS JS")))
	assert_gt(Rank.score(_cards("AS AD KH KC QH QD 5H")), Rank.score(_cards("AH AC KH KC 8H 9D JH")))
	assert_gt(Rank.score(_cards("AS AH KD QC JC 2D 3H")), Rank.score(_cards("AC AD KS QS TC 2H 3D")))
	assert_gt(Rank.score(_cards("AS KS QS 8S 6S 4S 2S")), Rank.score(_cards("AS KS QS 8S 5S 4S 2S")))
	assert_gt(Rank.score(_cards("2C 2H 2D 2S AH KD 5C")), Rank.score(_cards("2C 2H 2D 2S KS 9H 5D")))
	assert_eq(Rank.score(_cards("AH KC QS JD TC 8C 2C")), Rank.score(_cards("AH KC QS JD TC 9S TD")))


func test_two_rounds_blinds_burn_cards_and_button_rotation() -> void:
	var game := Rules.new()
	assert_true(game.start_hand())
	assert_false(game.start_hand())
	assert_eq(game.actor, 0)
	assert_eq(game.button, 2)
	assert_eq(game.pot(), 3)
	assert_eq(game.deck.cards.size(), 42)
	assert_false(game.act(2, "fold"))
	assert_false(game.act(0, "raise", 3))
	assert_false(game.act(0, "raise", 101))
	assert_false(game.advance())
	for i in 5:
		assert_true(game.act(i, "call"))
	for n in [3, 4, 5]:
		assert_true(game.advance())
		assert_eq(game.board.size(), n)
		assert_eq(game.actor, 3)
		for j in 5:
			assert_true(game.act(game.actor, "call"))
	assert_true(game.advance())
	assert_true(game.showdown)
	assert_false(game.advance())
	assert_eq(game.deck.cards.size(), 34)
	var ids := {}
	for s in game.seats:
		for card in s.hand:
			ids[card.id] = true
	for card in game.board:
		ids[card.id] = true
	assert_eq(ids.size(), 15)
	assert_true(game.start_hand())
	assert_eq(game.button, 3)
	assert_eq(game.actor, 1)
	assert_eq(game.board.size(), 0)


func test_all_fold_before_flop_and_excess_is_refunded() -> void:
	var game := Rules.new()
	game.start_hand()
	assert_true(game.act(0, "raise", 100))
	for i in range(1, 5):
		assert_true(game.act(i, "fold"))
	assert_true(game.advance())
	assert_false(game.showdown)
	assert_eq(game.seats[0].stack, 103)
	assert_eq(game.winners.size(), 1)
	assert_eq(game.winners[0], 0)
	assert_true(game.board.is_empty())


func test_short_all_in_does_not_reopen_a_full_raise() -> void:
	var game := Rules.new()
	game.seats[1].stack = 12
	game.start_hand()
	assert_true(game.act(0, "raise", 10))
	assert_true(game.act(1, "raise", 12))
	assert_eq(game.options().minimum, 20)
	for i in [2, 3, 4]:
		game.act(i, "fold")
	assert_eq(game.actor, 0)
	assert_false(game.options().raise)
	assert_false(game.act(0, "raise", 20))
	assert_true(game.act(0, "call"))
	assert_eq(game.actor, -1)


func test_main_and_side_pot_go_to_different_hands() -> void:
	var game := Rules.new()
	game.seats[0].stack = 20
	game.seats[1].stack = 60
	game.start_hand()
	game.act(0, "raise", 20)
	game.act(1, "raise", 60)
	game.act(2, "call")
	game.act(3, "fold")
	game.act(4, "fold")
	for i in 3:
		assert_true(game.advance())
	game.board = _cards("2C 3H 8S TC JD")
	game.seats[0].hand = _cards("AS AH")
	game.seats[1].hand = _cards("QS QH")
	game.seats[2].hand = _cards("9H 9D")
	game.advance()
	assert_eq(game.seats[0].prize, 63)
	assert_eq(game.seats[1].prize, 80)
	assert_eq(game.seats[2].stack, 40)
	assert_eq(game.winners.size(), 2)


func test_board_can_split_pot_with_odd_chip_left_of_button() -> void:
	var game := Rules.new()
	game.start_hand()
	for i in 5:
		game.act(i, "call" if i in [0, 4] else "fold")
	while game.street < 3:
		game.advance()
		game.act(4, "call")
		game.act(0, "call")
	game.board = _cards("TS JS QS KS AS")
	game.advance()
	assert_eq(game.seats[4].prize, 3)
	assert_eq(game.seats[0].prize, 2)
	assert_eq(game.seats[3].prize, 0)


func test_heads_up_button_posts_small_blind_and_acts_last_after_flop() -> void:
	var game := Rules.new()
	for i in [1, 3, 4]:
		game.seats[i].stack = 0
	game.start_hand()
	assert_eq(game.small, 2)
	assert_eq(game.button, 2)
	assert_eq(game.actor, 2)
	assert_eq(game.deck.cards.size(), 48)
	game.act(2, "call")
	game.act(0, "call")
	game.advance()
	assert_eq(game.actor, 0)


func test_ia_only_uses_its_own_cards_and_common_board() -> void:
	var bot := Bot.new()
	var board := _cards("AS KS QS JS TS")
	assert_almost_eq(bot.equity(_cards("2H 3D"), board, 4, 12), 0.2, 0.0001)
	assert_eq(bot.equity(_cards("AS KS"), _cards("QS JS TS 3C 6D"), 3, 20), 1.0)
	var game := Rules.new()
	game.start_hand()
	game.act(0, "call")
	bot._rng.seed = 72
	var first := bot.decide(1, game.seats[1].hand, game.board, game.options(), 4)
	game.seats[0].hand = _cards("AS KS")
	game.deck.cards.clear()
	bot._rng.seed = 72
	assert_eq(bot.decide(1, game.seats[1].hand, game.board, game.options(), 4), first)


func test_many_hands_conserve_chips_without_stalled_turns() -> void:
	var game := Rules.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 8251
	for hand in 300:
		if game.table_over():
			game = Rules.new()
		assert_true(game.start_hand())
		for step in 150:
			if game.finished:
				break
			if game.actor < 0:
				game.advance()
			else:
				var opts := game.options()
				var r := rng.randf()
				if opts.raise and r < 0.24:
					game.act(game.actor, "raise", rng.randi_range(opts.minimum, opts.maximum))
				else:
					game.act(game.actor, "fold" if r > 0.74 and opts.cost > 0 else "call")
		assert_true(game.finished)
		var total := 0
		for seat in game.seats:
			total += seat.stack
			assert_gte(seat.stack, 0)
		assert_eq(total, Rules.START * Rules.COUNT)
