extends "res://tests/net/pilot.gd"

## Os jogos do `SocialMatch`. O piloto escolhe entre o que a vista oferece, e
## compara a partida inteira: a vista de todas as cadeiras, não só a daqui.


func my_turn() -> bool:
	return not table._waiting_echo and not options().is_empty()


func play() -> void:
	var touch: String = pick(options())
	match table.game_id:
		"purrinha", "stop":
			table._act(touch)
		"batalha_dados":
			if touch == "next":
				table._advance_round()
			else:
				table._choose(int(touch.get_slice("/", 1)))
		"dados_blefe":
			table.play(touch)
		_:
			if touch == "hint":
				# A tela não oferece a dica em rede; o piloto pede direto ao motor.
				table._native.prepare(touch)
				table._adopt(table._native.view())
			else:
				table.act(touch)


func options() -> Array:
	var state: Dictionary = table.state
	match table.game_id:
		"purrinha":
			if state.revealed:
				return [] if state.finished else ["next"]
			if state.own == null:
				return range(int(state.left[0]) + 1).map(func(n: int) -> String: return "hide/%d" % n)
			if state.turn != 0:
				return []
			return range(10).filter(func(n: int) -> bool: return not state.guesses.has(float(n)) and n <= state.left.reduce(func(a: float, b: float) -> float: return a + b)) \
					.map(func(n: int) -> String: return "guess/%d" % n)
		"batalha_dados":
			if state.picks != null:
				return [] if state.finished else ["next"]
			if state.pick != null:
				return []
			return state.available[0].map(func(n: float) -> String: return "choose/%d" % n)
		"stop":
			match state.stage:
				"write":
					return [] if state.sent else ['send/["%s1","%sa","",""]' % [state.letter, state.letter]]
				"review":
					return ["confirm", "toggle/1"] if state.judge else []
				"result":
					return [] if state.finished else ["next"]
			return []
		"dados_blefe":
			if state.over or state.result != null:
				return [] if state.over else ["next"]
			if state.turn != state.me:
				return []
			var bid: Variant = state.bid
			var raise := "bid/1/1"
			if bid != null:
				raise = "bid/%d/%d" % ([bid[0], bid[1] + 1] if bid[1] < 6 else [bid[0] + 1, 1])
			return [raise, "doubt"] if bid != null else [raise]
	var found: Array = []
	for entry: Dictionary in state.buttons:
		if entry.action not in ["sort", "clear"]:
			found.append(entry.action)
	# Com carta marcada, faz a jogada que ela abre em vez de pedir outra dica.
	var ready := found.filter(func(a: String) -> bool: return a == "discard" or a == "lay" or a.begins_with("add:"))
	if not ready.is_empty():
		return ready
	for card: Dictionary in state.hand:
		if card.has("action") and not str(card.action).begins_with("card:"):
			found.append(card.action)
	return found


func describe() -> Variant:
	var seats: Array = []
	for seat in range(1, net.players.size() + 1):
		var view: Dictionary = JSON.parse_string(table._native.view_from(seat))
		# As marcas da tela de cada um não fazem parte da partida.
		view.erase("buttons")
		view.erase("status")
		for card: Variant in view.get("hand", []):
			card.erase("selected")
		seats.append(view)
	return seats
