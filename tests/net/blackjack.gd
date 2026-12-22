extends "res://tests/net/pilot.gd"


func my_turn() -> bool:
	return not table.game_over and not table.btn_hit.disabled


## Pede até 16, e às vezes arrisca mais uma, para haver quem estoure.
func play() -> void:
	var score := BlackjackRules.calculate_hand_value(table.player_hand.get_all())
	if score < 17 or rng.randi_range(0, 4) == 0:
		table._on_btn_hit_pressed()
	else:
		table._on_btn_stand_pressed()


func describe() -> Variant:
	var match_table: RefCounted = table.match_table
	return {
		"hands": match_table.hands.map(_cards),
		"dealer": _cards(match_table.dealer),
		"shoe": _cards(match_table.deck),
		"turn": match_table.turn,
		"results": range(match_table.hands.size()).map(func(seat: int) -> String:
			return match_table.result(seat)["reason"]),
	}


func _cards(pile: CardCollection) -> Array:
	return pile.get_all().map(func(card: Card) -> String: return card.id)
