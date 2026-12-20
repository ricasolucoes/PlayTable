extends "res://shared/social/SocialScreen.gd"

const CUP := preload("res://games/dados_blefe/Cup.gd")
var _online := false
var _playing := false
var _pending := false
var _committed := false
var _missing := false
var _saved_status := ""
var _replay_until := 0
var _poll_at := 0
var _due := 0
var _bot_at := 0
var _quantity := 1
var _face := 1
var _total := 0
var _status: Label
var _clock: Label
var _counter: Label
var _bid: Button
var _faces: Array[Button] = []
var _cups := []
var _names: Array[Label] = []
var _controls: VBoxContainer
var _network: Node
var _watching := false
var _advance_at := 0


func _columns(left: Control) -> VBoxContainer:
	var row := BoxContainer.new()
	row.mouse_filter = MOUSE_FILTER_PASS
	row.add_theme_constant_override("separation", 12)
	body.add_child(row)
	row.add_child(left)
	var right := UIKit.vbox(12)
	right.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(right)
	var layout := func():
		var wide := size.x >= 960 and size.x > size.y
		row.vertical = not wide
		right.custom_minimum_size.x = 568 if wide else 0
		left.size_flags_horizontal = SIZE_EXPAND_FILL
		if _playing:
			var height := 196 if size.y >= 1200 or wide else 100
			if _cups.size() > 4:
				height = 108 if size.y >= 1200 else 66
			for cup in _cups:
				cup.custom_minimum_size.y = height
		else:
			left.custom_minimum_size.y = 250 if size.y < 1100 else 355
	resized.connect(layout)
	row.tree_exiting.connect(resized.disconnect.bind(layout))
	layout.call()
	return right


func rules() -> String:
	return local_text(
		"Cada jogador começa com cinco dados. Só você vê os seus. O 1 é uma face comum.\n\nDeclare quantos dados de uma face há, no mínimo, somando todos os copos. Aumente a quantidade ou mantenha a quantidade e escolha uma face maior.\n\nDUVIDO! abre todos os copos. Se a declaração for verdadeira, quem duvidou perde um dado. Se for falsa, perde quem declarou. O perdedor começa a próxima rodada se ainda tiver dados. Vence o último com dados.\n\nOnline, dois já podem começar. Com seis, a partida inicia sozinha. Após 20 segundos o jogo faz a jogada por você. Ao sair, um robô assume seu lugar. Sem custo em PT.",
		"Each player has five dice. Ones are ordinary. Bid how many dice of one face are under all cups. Raise the quantity or the face at the same quantity. Challenge to reveal all dice. If the bid is true, the challenger loses one die. Otherwise the bidder does. The loser starts the next round if still in. Last player with dice wins. Online play starts with 2 to 6 players. Automatic move after 20 seconds. A bot takes over if you leave. No PT required.",
		"Cada persona empieza con cinco dados. El uno no es comodín. Declara cuántos dados de una cara hay como mínimo en total. Sube la cantidad o, a igual cantidad, la cara. Duda para revelar los dados. Si la declaración es cierta, pierde un dado quien dudó. Si no, lo pierde quien declaró. El perdedor empieza la próxima ronda si le quedan dados. Gana la última persona con dados. En línea juegan de 2 a 6. Jugada automática a los 20 segundos. Si sales, juega un robot. Sin costo en PT.")


func _start() -> void:
	_network = WalletService.network
	if _network:
		_network.bluff_changed.connect(_received)
		_network.bluff_retrying.connect(_offline)
		_network.connection_lost.connect(_offline)
	_menu()


func _clear(box: Control) -> void:
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()


func _menu() -> void:
	_leave()
	_watching = false
	_advance_at = 0
	_playing = false
	_bot_at = 0
	_clear(body)
	body.alignment = BoxContainer.ALIGNMENT_CENTER
	var demo := CUP.new()
	var options := _columns(demo)
	demo.shake()
	options.add_child(label(local_text("Cinco dados. Um copo por pessoa.", "Five dice. One cup each.", "Cinco dados. Un cubilete cada uno."), 36))
	options.add_child(label(local_text("Aumente a declaração ou desmascare o blefe.", "Raise the claim or call the bluff.", "Sube la declaración o descubre el engaño."), 28))
	var enter := button(local_text("Mesa online  ·  2 a 6", "Online  ·  2 to 6", "En línea  ·  2 a 6"), _join, true)
	enter.name = "Online"
	enter.disabled = not _network
	options.add_child(enter)
	if not _network:
		options.add_child(label(local_text("Sem conexão com as mesas", "Tables offline", "Mesas sin conexión"), 26))
	var practice := button(local_text("Treinar com 2 robôs", "Practice with 2 bots", "Practicar con 2 robots"), _practice)
	practice.name = "Practice"
	options.add_child(practice)


func _practice() -> void:
	_watching = false
	_advance_at = 0
	_bot_at = 0
	restart()
	_playing = true
	_table()


func _join() -> void:
	_online = true
	state = {}
	_waiting()
	_send("join")


func _send(action: String) -> void:
	# A pessoa ainda pode jogar durante uma consulta. Uma vez enviado,
	# o lance só é liberado pela resposta dele próprio.
	if _committed or _replay_until > 0 or (_missing and action != "watch"):
		return
	_committed = action != "watch"
	_pending = true
	_network.bluff(action, state.get("id", 0), state.get("version", 0))


func _received(view: Dictionary) -> void:
	if not _online:
		return
	if view.has("error"):
		_online = false
		_menu()
		body.add_child(label(local_text("Mesa indisponível no momento.", "Table unavailable.", "Mesa no disponible."), 27))
		return
	_pending = false
	_committed = false
	var now := Time.get_ticks_msec()
	_poll_at = now + 450
	if view.is_empty() or view.get("id") != state.get("id", view.get("id")):
		# Uma resposta vazia não deve abandonar o assento nem procurar
		# outra sala. Confirme a ausência com o último id e versão.
		if state.has("id") and not _missing:
			_missing = true
			_offline()
			return
		_online = false
		_menu()
		body.add_child(label(local_text("Mesa encerrada. Escolha outra mesa para jogar.",
			"Table closed. Choose another table to play.", "Mesa cerrada. Elige otra mesa para jugar."), 27))
		return
	_missing = false
	if not _saved_status.is_empty():
		_status.text = _saved_status
		_saved_status = ""
	var previous: int = state.get("version", -1)
	if view.version < previous:
		return
	_due = now + int(view.ms)
	if view.version == previous:
		return
	var replay: Dictionary = view.get("replay", {})
	if not replay.is_empty() and replay.version > previous and replay.id == view.id \
			and replay.round < view.round and view.result == null:
		view = view.duplicate()
		view.erase("replay")
		if view.turn != view.me or view.ms > 4000:
			_display(replay)
			# Guarde já a versão atual para uma saída ou retomada imediata.
			# O replay só ocupa a tela, sem novos comandos nem consultas.
			state = view
			_replay_until = now + 1500
			_clock.text = local_text("Reprise", "Replay", "Repetición")
		else:
			_display(view)
			_status.text += "\n" + _name_of(replay.result[0]) + local_text(
				" perdeu um dado", " lost a die", " perdió un dado")
		return
	_display(view)


func _display(view: Dictionary) -> void:
	var fresh: bool = state.get("round", 0) != view.get("round", 0)
	state = view
	if not state.has("hands"):
		_playing = false
		_waiting()
	elif fresh or not _playing:
		_playing = true
		_table()
	else:
		_update()


func _offline() -> void:
	if _online and is_instance_valid(_status):
		if _saved_status.is_empty():
			_saved_status = _status.text
		_status.text = local_text("Reconectando…", "Reconnecting…", "Reconectando…")


func _leave() -> void:
	if _online and _network:
		_network.bluff("leave", state.get("id", 0))
	_online = false
	_pending = false
	_committed = false
	_replay_until = 0
	_missing = false
	_saved_status = ""


func _exit_tree() -> void:
	_leave()


func _waiting() -> void:
	_clear(body)
	_status = label(local_text("Procurando mesa…", "Finding table…", "Buscando mesa…"))
	if state.has("players"):
		_status.text = "#%d   ·   %d / 6" % [state.id, state.players]
	body.add_child(_status)
	var demo := CUP.new()
	demo.custom_minimum_size.y = 300
	body.add_child(demo)
	demo.shake()
	if state.get("players", 0) >= 2:
		var start := button(local_text("Começar agora", "Start now", "Empezar"), _send.bind("start"), true)
		start.name = "Start"
		body.add_child(start)
	else:
		body.add_child(label(local_text("Aguardando outra pessoa", "Waiting for another player", "Esperando a otro jugador"), 28))
	body.add_child(button(tr("BTN_BACK"), _menu))


func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	if _replay_until > 0:
		if now < _replay_until:
			return
		_replay_until = 0
		_table()
	if _online and not _pending and now >= _poll_at and not state.get("over", false):
		_send("watch")
	if not _playing:
		return
	if _online and not state.over:
		_clock.text = "%d s" % ceili(maxi(0, _due - now) / 1000.0)
	if _advance_at > 0 and now >= _advance_at and not is_instance_valid(_help):
		_advance_at = 0
		_action("next")
		return
	if _bot_at > 0 and now >= _bot_at:
		_bot_at = 0
		_action("bot")


func _name_of(seat: int) -> String:
	if seat == state.me:
		return local_text("Você", "You", "Tú")
	if not _online:
		return ["", "Bia", "Caio"][seat]
	return ("Bot " if state.bots[seat] else "J") + str(seat + 1)


func _table() -> void:
	_clear(body)
	_cups.clear()
	_names.clear()
	_total = 0
	body.alignment = BoxContainer.ALIGNMENT_CENTER
	var top := UIKit.hbox(10)
	body.add_child(top)
	var group := "#%d" % state.id if _online else local_text("Treino", "Practice", "Práctica")
	top.add_child(label(group + "   ·   " + local_text("Rodada ", "Round ", "Ronda ") + str(state.round), 28))
	_clock = UIKit.rotulo("", 28, UIKit.OURO)
	top.add_child(_clock)
	var grid := GridContainer.new()
	var seats: int = state.hands.size()
	grid.columns = 1 if seats == 2 else 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 12)
	grid.mouse_filter = MOUSE_FILTER_PASS
	var table := UIKit.vbox(10)
	table.add_child(grid)
	for seat in seats:
		var panel := UIKit.cartao()
		panel.size_flags_horizontal = SIZE_EXPAND_FILL
		# Em mesas ímpares a fileira inteira de baixo é reservada ao seu copo.
		if seats % 2 == 1 and seat == state.me:
			table.add_child(panel)
		else:
			grid.add_child(panel)
		var box := UIKit.vbox(0)
		panel.add_child(box)
		var player := label("", 26)
		box.add_child(player)
		_names.append(player)
		var cup := CUP.new()
		cup.custom_minimum_size.y = 108 if seats > 4 else 196
		box.add_child(cup)
		_cups.append(cup)
		var hand: Dictionary = state.hands[seat]
		_total += int(hand.count)
		if seat == state.me:
			cup.reveal(hand.dice, true)
		elif hand.count > 0:
			cup.shake()
		else:
			cup.reveal([], false)
	_status = label("", 31)
	_status.custom_minimum_size.y = 86
	var decision := _columns(table)
	decision.add_child(_status)
	_controls = UIKit.vbox(10)
	_controls.custom_minimum_size.y = 300
	decision.add_child(_controls)
	WalletService.play_effect("dice")
	_update()


func _update() -> void:
	_clear(_controls)
	_faces.clear()
	var claim := ""
	if state.bid != null:
		claim = "%s  ·  %d × %d" % [_name_of(state.bid[2]), state.bid[0], state.bid[1]]
	for seat in state.hands.size():
		var hand: Dictionary = state.hands[seat]
		var player := _names[seat]
		player.text = "%s   ·   %d" % [_name_of(seat), hand.count]
		if seat == state.me and hand.count == 0:
			player.text = local_text("Você foi eliminado", "You are out", "Has quedado fuera")
			_cups[seat].hide()
			if _watching:
				player.text += local_text(" · Assistindo", " · Watching", " · Espectador")
		var active: bool = state.turn == seat and state.result == null
		player.add_theme_color_override("font_color", UIKit.OURO if active else UIKit.TEXTO)
		if state.result != null:
			_cups[seat].reveal(hand.dice, true)
	if state.result != null:
		WalletService.vibrate()
		_status.text = claim + "   →   %d × %d\n" % [state.result[1], state.bid[1]]
		_status.text += _name_of(state.result[0]) + local_text(" perde um dado", " loses a die", " pierde un dado")
		var counts := UIKit.hbox(8)
		for face in range(1, 7):
			var n := 0
			for hand: Dictionary in state.hands:
				n += hand.dice.count(face)
			var tally := label("%d\n×%d" % [face, n], 30)
			if face == state.bid[1]:
				tally.add_theme_color_override("font_color", UIKit.OURO)
			counts.add_child(tally)
		_controls.add_child(counts)
		if state.over:
			_clock.text = ""
			_controls.add_child(label(local_text("Vitória de ", "Winner · ", "Victoria de ") + _name_of(state.winner), 36))
			_after_reveal(local_text("Jogar de novo", "Play again", "Jugar de nuevo"), _menu)
		elif not _online:
			if _watching:
				_advance_at = Time.get_ticks_msec() + 4500
				_controls.add_child(button(local_text("Novo treino", "New practice", "Nueva práctica"), _practice))
			elif state.result[0] == state.me and state.hands[state.me].count == 1:
				_controls.add_child(label(local_text("Você foi eliminado", "You are out", "Has quedado fuera"), 28))
				var choices := UIKit.hbox(10)
				_controls.add_child(choices)
				_after_reveal(local_text("Assistir", "Watch", "Ver partida"), _watch, choices)
				_after_reveal(local_text("Novo treino", "New practice", "Nueva práctica"), _practice, choices)
			else:
				_after_reveal(local_text("Próxima rodada", "Next round", "Siguiente ronda"), _action.bind("next"))
		return
	if state.turn != state.me:
		_status.text = claim + "\n" + local_text("Vez de ", "Turn · ", "Turno de ") + _name_of(state.turn)
		if not _online:
			_bot_at = Time.get_ticks_msec() + 1250
		return
	_status.text = claim + "\n" + local_text("Sua vez", "Your turn", "Tu turno")
	_quantity = 1 if state.bid == null else state.bid[0] + int(state.bid[1] == 6)
	_face = 1 if state.bid == null else int(state.bid[1]) % 6 + 1
	var actions := UIKit.hbox(10)
	if _quantity <= _total:
		var amount := UIKit.hbox(10)
		_controls.add_child(amount)
		amount.add_child(button("−", _step.bind(-1)))
		_counter = label("")
		amount.add_child(_counter)
		amount.add_child(button("+", _step.bind(1)))
		var faces := UIKit.hbox(8)
		_controls.add_child(faces)
		for face in range(1, 7):
			var b := button(str(face), _select.bind(face))
			b.name = "Face%d" % face
			_faces.append(b)
			faces.add_child(UIKit.expandir(b))
		_bid = button("", _action.bind("bid"), true)
		_bid.name = "Bid"
		actions.add_child(UIKit.expandir(_bid))
		_select(_face)
	var challenge := button(local_text("DUVIDO!", "CHALLENGE!", "¡LO DUDO!"), _action.bind("doubt"))
	challenge.name = "Doubt"
	challenge.disabled = state.bid == null
	challenge.add_theme_font_size_override("font_size", 30)
	challenge.custom_minimum_size.y = 94
	var red := challenge.get_theme_stylebox("normal").duplicate() as StyleBoxFlat
	red.bg_color = Color("bd283b")
	red.border_color = Color("ff897a")
	challenge.add_theme_stylebox_override("normal", red)
	challenge.add_theme_stylebox_override("hover", red)
	actions.add_child(UIKit.expandir(challenge))
	_controls.add_child(actions)


func _watch() -> void:
	_watching = true
	_action("next")


func _after_reveal(text: String, action: Callable, choices: HBoxContainer = null) -> void:
	var next := button(text, action, true)
	next.disabled = true
	if choices:
		choices.add_child(UIKit.expandir(next))
	else:
		_controls.add_child(next)
	var delay := 1.1 if WalletService.animations_enabled() else 0.45
	next.create_tween().tween_interval(delay).finished.connect(next.set_disabled.bind(false))


func _step(delta: int) -> void:
	var low := 1 if state.bid == null else int(state.bid[0]) + int(state.bid[1] == 6)
	_quantity = clampi(_quantity + delta, low, _total)
	_select(_face)


func _select(face: int) -> void:
	if state.bid != null and _quantity == state.bid[0]:
		face = maxi(face, state.bid[1] + 1)
	_face = face
	_counter.text = local_text("Quantidade", "Quantity", "Cantidad") + "   %d / %d" % [_quantity, _total]
	for i in _faces.size():
		var b := _faces[i]
		b.disabled = state.bid != null and _quantity == state.bid[0] and i + 1 <= state.bid[1]
		b.add_theme_color_override("font_color", UIKit.OURO if i + 1 == face else UIKit.TEXTO)
		b.add_theme_font_size_override("font_size", 42 if i + 1 == face else 32)
	_bid.text = local_text("Declarar", "Declare", "Declarar") + "   %d × %d" % [_quantity, face]
	_bid.accessibility_name = _bid.text


func _action(action: String) -> void:
	if action == "bid":
		action = "bid/%d/%d" % [_quantity, _face]
	if _online:
		_send(action)
		return
	var previous: int = state.round
	if play(action):
		if state.round != previous:
			_table()
		else:
			_update()
