extends "res://shared/social/rummy/RummyScreen.gd"


func play(action: String) -> bool:
	if not super.play(action):
		return false
	_track(action, local_text("Você", "You", "Tú"))
	return true


func _redraw(action: String, mine: bool) -> void:
	if action != "restart":
		_track(action, local_text("Você", "You", "Tú") if mine else "")
	super._redraw(action, mine)


## Anota as sequências que apareceram na mesa. O motor publica junto o que a
## máquina jogou depois do descarte: nesse caso só a dupla é conhecida, então
## não adivinha qual dos dois baixou.
func _track(action: String, actor: String) -> void:
	if action in ["draw", "take"] and actor != "":
		_moves.clear()
	var before := {}
	for row: Dictionary in previous.get("rows", []).slice(1):
		before[row.title.get_slice(" •", 0)] = row.cards
	for row: Dictionary in state.rows.slice(1):
		var key: String = row.title.get_slice(" •", 0)
		if before.get(key, []) == row.cards:
			continue
		var who := actor
		if who == "" or action.begins_with("discard"):
			who = state.names[2] if key.begins_with("Nós") else "%s / %s" % [state.names[1], state.names[3]]
		_moves.append(who + " → " + _text(row.title))
