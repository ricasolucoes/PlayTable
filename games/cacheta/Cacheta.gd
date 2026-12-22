extends "res://shared/social/rummy/RummyScreen.gd"


func _start() -> void:
	room.set_felt(TableRoom.FELT_NAVY)
	super._start()


func act(action: String) -> bool:
	if action == "hint" and _available("finish"):
		if _available("clear"):
			super.act("clear")
		_say(local_text(
			"3 + 3 + 4 cartas. Bata sem descartar!",
			"3 + 3 + 4 cards. Go out without discarding!",
			"3 + 3 + 4 cartas. ¡Cierra sin descartar!"))
		return true
	return super.act(action)


func _text(value: String) -> String:
	var translated := super._text(value)
	if value == state.status and state.rows.size() > 1:
		var count := 0
		for group: Dictionary in state.rows.slice(1):
			count += group.cards.size()
		var title := local_text("Fim da partida", "Game over", "Fin de partida") if state.over else local_text("Fim da mão", "Hand over", "Fin de mano")
		return "%s · +%d\n%s" % [title, 2 if count == 10 else 1, translated]
	return translated


func _caption(entry: Dictionary) -> String:
	match entry.action:
		"finish": return _text(entry.label) + " · +2"
		"clear": return local_text("Limpar", "Clear", "Quitar") if _available("finish") else _text(entry.label)
	return _text(entry.label)
