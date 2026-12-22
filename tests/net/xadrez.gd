extends "res://tests/net/pilot.gd"

## Ao acaso o xadrez não acaba: depois de alguns lances o piloto prefere
## capturar, e o material insuficiente ou o mate encerram a partida.


func my_turn() -> bool:
	return int(table.estado["turn"]) == table._meu()


func play() -> void:
	var moves := Array(ChessRules.all_legal_moves(table.estado)).map(
		func(m: int) -> Dictionary: return ChessRules.decode(m, table.estado["b"]))
	var takes := moves.filter(func(m: Dictionary) -> bool: return m["capture"] != 0)
	# Sem o modal: o piloto já escolheu a peça da promoção.
	table._confirmar_humano(pick(takes if not takes.is_empty() else moves))


func describe() -> Variant:
	return {"b": table.estado["b"], "turn": table.estado["turn"], "full": table.estado["full"]}
