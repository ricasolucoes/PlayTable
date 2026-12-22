extends "res://tests/net/pilot.gd"

## Acerta a segunda carta metade das vezes: ao acaso puro, quinze pares levam
## mais de quatrocentas viradas.


func my_turn() -> bool:
	return not table.game_over and table._minha_vez()


func play() -> void:
	var closed: Array = table.cards.filter(func(card: Control) -> bool: return not card.is_face_up)
	var card: Control = pick(closed)
	if table.first_card != null and rng.randf() < 0.5:
		card = closed.filter(func(other: Control) -> bool:
			return other.symbol_type == table.first_card.symbol_type)[0]
	card.card_clicked.emit(card)


func describe() -> Variant:
	return {"cards": table.cards.map(func(card: Control) -> Array:
			return [card.symbol_type, card.is_face_up, card.is_matched]),
		"pairs": table.pairs_by_seat, "plays": table.moves_count, "player": table.current_player}
