extends "res://tests/net/pilot.gd"


func my_turn() -> bool:
	return not table.game_over and table.em_rede and table._vez_humana() \
		and table._espera != table.Espera.NADA


func play() -> void:
	if table._espera == table.Espera.DADO:
		table._on_peao_tocado("dado")
		return
	# O peão mais adiantado: sorteando entre os quatro a partida não acaba.
	var idx: int = table._movable_atual[0]
	for other: int in table._movable_atual:
		if table.players_pawns[table.current_turn][other] > table.players_pawns[table.current_turn][idx]:
			idx = other
	table._on_peao_tocado(idx)
	# Duas peças na mesma casa: a mesa pergunta qual anda.
	if table._choices[0].visible:
		table._choices[rng.randi_range(0, 1)].pressed.emit()


func describe() -> Variant:
	return {"pawns": table.players_pawns, "turn": table.current_turn, "roll": table.last_roll,
		"tries": table.tentativas_restantes}
