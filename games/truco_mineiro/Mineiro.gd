extends "res://shared/social/TrucoScreen.gd"


func _refresh(action: String) -> void:
	if state.get("status", "") != "Mão de 10":
		super._refresh(action)
		return
	# A mão especial ainda não tem valor aceito. A referência textual
	# basta para comparar as cartas de Caio com as do jogador.
	var original := state
	state = original.duplicate(true)
	state.score = str(state.score).replace("Vale 2", state.status)
	state.status = "Você"
	state.rows = [{"title":state.rows[0].title, "cards":[]}, state.rows[2]]
	state.message = ""
	for entry: Dictionary in state.buttons:
		if entry.action == "accept":
			entry.label = local_text("Jogar por 4", "Play for 4", "Jugar por 4")
		elif entry.action == "fold":
			entry.label = local_text("Correr · Elas +2", "Fold · Them +2", "Retirarse · Ellas +2")
	super._refresh(action)
	state = original


func _pending() -> bool:
	# Na decisão especial, os dois valores já aparecem nos botões.
	return state.get("status", "") != "Você" and super._pending()
