extends "res://tests/net/pilot.gd"


func my_turn() -> bool:
	return not table.game_over and table.holdem._can_act()


## Paga quase sempre; às vezes aumenta, e às vezes aposta tudo, para haver potes
## paralelos e quem saia da mesa.
func play() -> void:
	var holdem: Control = table.holdem
	var luck := rng.randi_range(0, 19)
	if luck == 0:
		holdem.fold.pressed.emit()
	elif luck < 6 and not holdem.raise_bet.disabled:
		holdem.raise_bet.pressed.emit()
		if luck == 1:
			holdem.all_in.pressed.emit()
		elif luck < 4:
			holdem.plus.pressed.emit()
		holdem.confirm.pressed.emit()
	else:
		holdem.call_bet.pressed.emit()


func describe() -> Variant:
	var game: RefCounted = table.holdem.game
	return {
		"hand": game.number,
		"button": game.button,
		"blinds": [game.small, game.big],
		"order": game.order,
		"actor": game.actor,
		"street": game.street,
		"board": _cards(game.board),
		"deck": _cards(game.deck.cards),
		"winners": game.winners,
		"seats": game.seats.map(func(seat: RefCounted) -> Dictionary:
			return {"hand": _cards(seat.hand), "stack": seat.stack, "paid": seat.paid,
				"folded": seat.folded, "prize": seat.prize, "score": seat.score}),
	}


func _cards(pile: Array) -> Array:
	return pile.map(func(card: Card) -> String: return card.id)
